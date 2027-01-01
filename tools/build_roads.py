"""Дороги и тротуары всего посёлка по данным OpenStreetMap. Запуск из корня проекта:

    python tools/build_roads.py pack      # raw_data/segment.parquet и building.parquet -> tools/village_roads.json
    python tools/build_roads.py profile   # план покрытий и ровный профиль под дорогами, до tools/build_street.py
    python tools/build_roads.py build     # сетки дорог, высоты и цвет всей карты, после tools/build_street.py

Ширина дорог и тротуаров задаётся в tools/road_widths.json. Тротуары вдоль улиц, где их нет
в OpenStreetMap, условные. Результат: assets/models/roads/village_roads.glb, world/sidewalks.json,
raw_data/roads/ для tools/build_terrain.gd.
"""
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter
from shapely.geometry import LineString, Polygon, box
from shapely.ops import unary_union

sys.path.insert(0, "tools")
from surfaces import add_mesh, drape, load_plan, make_plan, mask, polys, sampler  # noqa: E402

HALF, SIZE, CHUNK = 2048, 4096, 256
MAP = (-HALF, -HALF, SIZE, SIZE)
OUT = Path("raw_data/roads")


def pack():
    import geopandas as gpd
    import pyarrow.parquet as pq
    import shapely

    def layer(name):
        t = pq.read_table(f"raw_data/{name}.parquet").to_pandas()
        g = gpd.GeoDataFrame(t, geometry=shapely.from_wkb(t.geometry), crs=4326).to_crs(32637)
        g["geometry"] = shapely.transform(g.geometry.values, lambda p: (p - [400680, 5225730]) * [1, -1])
        return g[g.intersects(box(-HALF, -HALF, HALF, HALF))]

    roads, out = layer("segment"), []
    for _, r in roads[roads.subtype == "road"].iterrows():
        surface = [s["value"] for s in r.road_surface] if r.road_surface is not None else []
        inside = r.geometry.intersection(box(-HALF, -HALF, HALF, HALF))
        for g in inside.geoms if hasattr(inside, "geoms") else [inside]:
            if g.geom_type == "LineString" and g.length > 1:
                out.append({"name": r.names["primary"] if r.names else None, "class": r["class"],
                            "dirt": bool(surface) and surface[0] in ("unpaved", "gravel", "dirt", "ground"),
                            "points": [[round(v, 2) for v in p] for p in g.coords]})
    near = unary_union([LineString(r["points"]) for r in out]).buffer(12)
    shapely.prepare(near)
    houses = [[[round(v, 2) for v in p] for p in g.exterior.coords[:-1]] for b in layer("building").geometry
              for g in polys(b) if near.intersects(g)]
    json.dump({"roads": out, "buildings": houses}, open("tools/village_roads.json", "w", encoding="utf-8"),
              ensure_ascii=False, separators=(",", ":"))
    print("дорог", len(out), "домов рядом", len(houses))


def profile():
    """В карте высот крыши и деревья стоят буграми. Под дорогами берём сильно сглаженный рельеф."""
    OUT.mkdir(parents=True, exist_ok=True)
    plan = make_plan()
    full = np.fromfile("raw_data/height.r16", "<u2").reshape(SIZE, SIZE).astype("float32") / 65535 * 200 - 50
    hard = unary_union([plan["asphalt"], plan["gravel"], plan["walks"]])
    smooth = gaussian_filter(full, 18)
    far = distance_transform_edt(mask(hard, MAP) < .5)
    w = np.clip((34 - far) / 24, 0, 1)
    w = w * w * (3 - 2 * w)
    np.save(OUT / "profile.npy", (full + (smooth - full) * w).astype("float32"))
    for k in ("asphalt", "gravel", "walks"):
        print(k, "га", round(plan[k].area / 1e4, 1), "в домах м2", round(plan[k].intersection(plan["houses"]).area, 2))


def build():
    import bpy
    plan = load_plan()
    street = Path("raw_data/street")
    layout = json.load(open("tools/street_layout.json", encoding="utf-8"))
    x0, z0, w, h = layout["rect"]
    at = np.s_[z0 + HALF:z0 + HALF + h, x0 + HALF:x0 + HALF + w]
    ground = np.load(OUT / "profile.npy")
    ground[at] = np.load(street / "ground.npy")
    done = Polygon(layout["inside"][0], layout["inside"][1:])  # здесь покрытия уже сделал build_street.py
    height = sampler(ground, -HALF, -HALF)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    total = 0
    parts = {k: plan[k].difference(done) for k in ("asphalt", "gravel", "walks")}
    for key, name, material in (("asphalt", "road_asphalt", "asphalt"), ("walks", "sidewalk_asphalt", "asphalt"), ("gravel", "road_gravel", "gravel")):
        for i in range(-8, 8):
            for j in range(-8, 8):
                piece = parts[key].intersection(box(i * CHUNK, j * CHUNK, (i + 1) * CHUNK, (j + 1) * CHUNK))
                if polys(piece):
                    v, f = drape(piece, height, cell=5.0)
                    total += add_mesh(f"{name}_{i + 8}_{j + 8}-col", v, f, material)
    paint = []
    for name, kind, dirt, line in plan["lines"]:
        if kind == "tertiary":
            for d in np.arange(8, line.length - 10, 6):
                a, b = line.interpolate(d), line.interpolate(d + 2)
                paint.append(LineString([a, b]).buffer(.06, cap_style="flat"))
    v, f = drape(unary_union(paint).difference(done.buffer(3)), height, lift=.045, cell=4.0, skirt=False)
    total += add_mesh("paint", v, f, "paint_white")
    bpy.ops.export_scene.gltf(filepath="assets/models/roads/village_roads.glb", export_yup=True, export_apply=True)
    json.dump([{"street": n, "width": wd, "points": [[round(c, 2) for c in p] for p in g.coords]} for n, wd, g in plan["side_lines"]],
              open("world/sidewalks.json", "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))

    color = np.asarray(Image.open("raw_data/color.png").convert("RGB"), "float32").copy()
    color[at] = np.fromfile(street / "color.rgb", "uint8").reshape(h, w, 3)
    roads = unary_union([parts["asphalt"], parts["walks"]])

    def over(geom, rgb, amount=1.0, grow=0.0):
        m = mask(geom, MAP, 2, grow)[..., None] * amount
        color[:] = color + (np.array(rgb, "float32") - color) * m
    over(roads, (150, 140, 118), .8, 1.2)
    over(plan["dirt"].difference(done), (140, 116, 84))
    over(parts["gravel"], (146, 136, 118))
    over(roads, (122, 118, 112))
    hard = unary_union([parts["asphalt"], parts["walks"], parts["gravel"]])
    inner = mask(hard, MAP) > .5
    ground -= np.where(inner, .1, .05 * (distance_transform_edt(~inner) < 1.5))  # земля ниже покрытий, чтобы не проступала
    ground[at] -= np.load(street / "lowered.npy")
    ground.astype("<f4").tofile(OUT / "height.f32")
    color.astype("uint8").tofile(OUT / "color.rgb")
    print("граней", total)


if __name__ == "__main__":
    {"pack": pack, "profile": profile, "build": build}[sys.argv[1]]()
