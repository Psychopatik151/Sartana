"""Раскладывает улицу Генерала Куркчі у школы №8: рельеф, покрытия, заборы, деревья, столбы.

Запуск из корня проекта (pip install numpy pillow shapely scipy bpy):
    python tools/build_street.py
Нужен raw_data/height.r16 (см. tools/build_maps.py). Результат:
    raw_data/street/      куски высот и цвета для tools/build_street.gd
    raw_data/height_street.r16   вся карта высот с правками, для домов на фоне
    tools/street_layout.json     что и где стоит
    assets/models/roads/street_surface.glb   дорога, дорожки, разметка, провода
Границы участков, заборы, деревья и столбы условные: в открытых данных их нет.
"""
import hashlib
import json
import math
import random
from pathlib import Path

import bpy
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter
from shapely import constrained_delaunay_triangles, contains_xy
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.ops import unary_union

X0, Z0, W, H = 96, -64, 640, 672  # рабочий прямоугольник в метрах, вершина на метр
ROAD_W = {"tertiary": 7.0, "residential": 5.5}  # старая ширина: по ней стоят заборы и деревья
WIDE = {7.0: 9.0, 5.5: 7.0}  # ширина асфальта в игре
VEC = json.load(open("tools/street_vectors.json", encoding="utf-8"))
BUILD = json.load(open("tools/models/street_buildings.json", encoding="utf-8"))["near"]
MANIFEST = {m["id"]: m for m in json.load(open("tools/models/houses_manifest.json", encoding="utf-8"))}
SCHOOL_ID, SCHOOL_AT = "w449497050", (407.0, 278.0)
FRONT, ALONG = (385.4, 285.0), (.3163, .9487)  # середина фасада школы и направление вдоль него, на юг


def yard(u, d):
    """Точка школьного двора: u метров вдоль фасада к югу от входа, d метров от фасада к улице."""
    return FRONT[0] + ALONG[0] * u - ALONG[1] * d, FRONT[1] + ALONG[1] * u + ALONG[0] * d


GATE_PATH = LineString([yard(0, 37.2), yard(0, 18)])  # от дороги через калитку
rnd = random.Random(8)


def rng_for(key):
    return random.Random(int(hashlib.sha1((str(key) + "sartana_v1").encode()).hexdigest()[:8], 16))


def smooth(a):
    a = np.clip(a, 0, 1)
    return a * a * (3 - 2 * a)


def polys(g):
    return [p for p in (g.geoms if hasattr(g, "geoms") else [g]) if p.geom_type == "Polygon" and p.area > 0.02]


def segments(g):
    return [p for p in (g.geoms if hasattr(g, "geoms") else [g]) if p.geom_type == "LineString" and p.length > 0.05]


def mask(geom, scale=1, grow=0.0):
    """Доля пикселя, занятая фигурой. Центр пикселя стоит на целых метрах."""
    img = Image.new("L", (W * scale, H * scale))
    draw = ImageDraw.Draw(img)
    for p in polys(geom.buffer(grow) if grow else geom):
        to = lambda ring: [((x - X0 + .5) * scale - .5, (z - Z0 + .5) * scale - .5) for x, z in ring.coords]
        draw.polygon(to(p.exterior), fill=255)
        for hole in p.interiors:
            draw.polygon(to(hole), fill=0)
    a = np.asarray(img, "float32") / 255
    return a.reshape(H, scale, W, scale).mean((1, 3)) if scale > 1 else a


# ---------- исходные линии ----------
roads, foot, service = [], [], []
for r in VEC["roads"]:
    line = LineString(r["points"])
    if r["class"] in ROAD_W:
        roads.append((r["name"], line, ROAD_W[r["class"]] / 2))
    elif r["class"] == "footway" and line.length > 60:
        foot.append(line)
    elif r["class"] == "service":
        service.append(line)
main_line = LineString([(258, 43), (287, 122), (293, 140), (326, 229), (335, 257), (348, 297), (356, 321),
                        (373, 370), (382, 400), (427, 548)])
street = LineString([main_line.interpolate(d) for d in range(50, int(main_line.length) - 110, 4)])
for b in BUILD:
    b["poly"] = Polygon([(b["x"] + x * math.cos(b["yaw"]) + z * math.sin(b["yaw"]),
                          b["z"] - x * math.sin(b["yaw"]) + z * math.cos(b["yaw"])) for x, z in b["footprint_local"]])
    if b["id"] in MANIFEST:
        dx, dz = MANIFEST[b["id"]]["door"]
        b["kind"] = MANIFEST[b["id"]]["kind"]
        b["door"] = (b["x"] + dx * math.cos(b["yaw"]) + dz * math.sin(b["yaw"]),
                     b["z"] - dx * math.sin(b["yaw"]) + dz * math.cos(b["yaw"]))
houses = unary_union([b["poly"] for b in BUILD])
school = next(b for b in BUILD if b["id"] == SCHOOL_ID)
school_yard = Polygon(next(a["points"] for a in VEC["areas"] if a["class"] == "school"))
court, pitch = [Polygon(a["points"]) for a in VEC["areas"] if a["class"] == "pitch"][:2]
track = Polygon(next(a["points"] for a in VEC["areas"] if a["class"] == "track"))
zone = unary_union([street.buffer(85), school_yard.buffer(25), *[b["poly"].buffer(6) for b in BUILD]])
yy, xx = np.mgrid[0:H, 0:W]
weight = 1 - smooth(distance_transform_edt(mask(zone) < 0.5) / 45)

# ---------- покрытия ----------
inside = zone.buffer(35)
asphalt = unary_union([l.buffer(w, cap_style="flat", join_style="round") for _, l, w in roads]
                      + [Point(l.coords[i]).buffer(w) for _, l, w in roads for i in (0, -1)]
                      + [l.buffer(0.9) for l in foot]).intersection(inside).difference(houses.buffer(0.3))
steps = Polygon([yard(-6, 0), yard(6, 0), yard(6, 2), yard(-6, 2)])
asphalt = asphalt.union(Polygon([yard(-31, 0), yard(-31, 2), yard(31, 2), yard(31, 0)])).difference(houses.buffer(.02))  # отмостка
forecourt = Polygon([yard(-17.5, 2), yard(-17.5, 30), yard(18, 30), yard(18, 2)]).intersection(school_yard.buffer(-.2))
forecourt = forecourt.union(Polygon([yard(-6, 0), yard(-6, 3), yard(6, 3), yard(6, 0)]))
asphalt = asphalt.difference(forecourt)
paving = unary_union([GATE_PATH.buffer(3.4, cap_style="flat"), forecourt])
museum = next(b for b in BUILD if b.get("kind") == "museum")
near_foot = foot and min(foot, key=lambda l: l.distance(Point(museum["door"])))
paving = paving.union(LineString([museum["door"], near_foot.interpolate(near_foot.project(Point(museum["door"])))]).buffer(1.0))
paving = paving.difference(unary_union([asphalt, houses.buffer(0.02)]))
shop = next(b for b in BUILD if b.get("kind") == "shop")
shop_to = main_line.interpolate(main_line.project(Point(shop["door"])))
apron = LineString([shop["door"], shop_to]).buffer(5, cap_style="flat")
gravel = unary_union([l.buffer(1.75) for l in service] + [apron]).intersection(inside)
gravel = gravel.difference(unary_union([asphalt, paving, houses.buffer(0.2)]))
hard = unary_union([asphalt, paving, gravel])

# ---------- высоты ----------
full = np.fromfile("raw_data/height.r16", "<u2").reshape(4096, 4096) / 65535 * 200 - 50
raw = full[Z0 + 2048:Z0 + 2048 + H, X0 + 2048:X0 + 2048 + W].astype("float32")
# В исходной карте высот большие здания стоят буграми. Убираем их и сглаживаем остальное.
bumps = unary_union([b["poly"].buffer(22 if b["area"] > 900 else 4) for b in BUILD if b["area"] > 200])
keep = 1 - mask(bumps) * 0.995
base = gaussian_filter(raw * keep, 22) / gaussian_filter(keep, 22)
ground = raw + (base - raw) * weight
road_dist = distance_transform_edt(mask(unary_union([l.buffer(w) for _, l, w in roads] + [f.buffer(0.9) for f in foot])) < 0.5)
off_road = smooth((road_dist - 0.5) / 4)
for b in sorted(BUILD, key=lambda b: -b["area"]):
    grow, blend = (9, 9) if b["id"] == SCHOOL_ID else (2.5, 6)
    m = mask(b["poly"], grow=grow) > 0.5
    edge = mask(b["poly"], grow=1.5) > 0.5
    b["y"] = float(base[edge].mean())
    if b["id"] == SCHOOL_ID:
        b["y"] = float(base[int(286 - Z0), int(372 - X0)])
    w_pad = (1 - smooth(distance_transform_edt(~m) / blend)) * off_road
    ground += (b["y"] - ground) * w_pad
ground = ground.astype("float32")


def height(x, z):
    fx, fz = min(max(x - X0, 0), W - 1.001), min(max(z - Z0, 0), H - 1.001)
    i, j = int(fx), int(fz)
    u, v = fx - i, fz - j
    g = ground
    return float((g[j, i] * (1 - u) + g[j, i + 1] * u) * (1 - v) + (g[j + 1, i] * (1 - u) + g[j + 1, i + 1] * u) * v)


# ---------- меши покрытий ----------
def finish(name, verts, faces, uvs, material, second_uv=False):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(x, -z, y) for x, y, z in verts], [], faces)
    for title in ("UVMap", "Detail")[:1 + second_uv]:  # второй слой для мелкого зерна асфальта
        layer = mesh.uv_layers.new(name=title)
        for loop in mesh.loops:
            layer.data[loop.index].uv = uvs[loop.vertex_index]
    mat = bpy.data.materials.get(material) or bpy.data.materials.new(material)
    mesh.materials.append(mat)
    mesh.validate()
    bpy.context.scene.collection.objects.link(bpy.data.objects.new(name, mesh))


def drape(name, geom, material, lift=0.03, cell=2.0, skirt=True):
    """Кладёт фигуру на землю: режет на клетки и берёт высоту в каждой вершине."""
    verts, faces, uvs, index = [], [], [], {}

    def vertex(x, z, y):
        key = (round(x, 3), round(z, 3), round(y, 3))
        if key not in index:
            index[key] = len(verts)
            verts.append((x, y, z))
            uvs.append((x, -z))
        return index[key]

    for p in polys(geom.simplify(0.02)):
        ax, az, bx, bz = p.bounds
        for i in range(math.floor(ax / cell), math.ceil(bx / cell)):
            for j in range(math.floor(az / cell), math.ceil(bz / cell)):
                square = box(i * cell, j * cell, (i + 1) * cell, (j + 1) * cell)
                if not p.intersects(square):
                    continue
                for q in polys(p.intersection(square)):
                    for t in polys(constrained_delaunay_triangles(q)):
                        c = list(t.exterior.coords)[:3]
                        area = (c[1][0] - c[0][0]) * (c[2][1] - c[0][1]) - (c[2][0] - c[0][0]) * (c[1][1] - c[0][1])
                        if area > 0:  # в игре Z смотрит на юг, верх требует обратного обхода
                            c.reverse()
                        faces.append([vertex(x, z, height(x, z) + lift) for x, z in c])
        for ring in [p.exterior, *p.interiors] if skirt else []:
            ring = ring.segmentize(cell)
            pts = list(ring.coords)
            for (x1, z1), (x2, z2) in zip(pts, pts[1:]):
                a, b_ = height(x1, z1) + lift, height(x2, z2) + lift
                quad = [vertex(x1, z1, a), vertex(x2, z2, b_), vertex(x2, z2, b_ - .3), vertex(x1, z1, a - .3)]
                mx, mz = (x1 + x2) / 2, (z1 + z2) / 2
                # нормаль наружу: слева или справа от ребра лежит сама фигура
                n = (-(z2 - z1), x2 - x1)
                s = math.hypot(*n) or 1
                outward = not p.contains(Point(mx + n[0] / s * .01, mz + n[1] / s * .01))
                faces.append(quad if outward else quad[::-1])
    finish(name, verts, faces, uvs, material, material.startswith("asphalt_"))
    return len(faces)


def strip(line, a, b_, width):
    part = LineString([line.interpolate(a), *[Point(c) for c in line.coords if a < line.project(Point(c)) < b_], line.interpolate(b_)])
    return part.buffer(width / 2, cap_style="flat")


bpy.ops.wm.read_factory_settings(use_empty=True)
cross_at = main_line.project(Point(348, 297))


def wide_part(s):
    """1 на широком участке от 1-го Травня до Партизанської, 0 дальше: там заборы стоят теснее."""
    return float(smooth(s / 40) * smooth((388 - s) / 38))


crossings = [cross_at, main_line.project(Point(329, 238)) + 4]
paint = []
for at in crossings:
    p, q = main_line.interpolate(at - .5), main_line.interpolate(at + .5)
    dx, dz = q.x - p.x, q.y - p.y
    for k in range(-9, 5):  # минус: к школе
        cx, cz = (p.x + q.x) / 2 - dz * k, (p.y + q.y) / 2 + dx * k
        paint.append(LineString([(cx - dx * 2, cz - dz * 2), (cx + dx * 2, cz + dz * 2)]).buffer(.22, cap_style="flat"))  # осевой линии нет, только переходы



def reach_west(s):
    """Край асфальта Куркчі со стороны домов, метры от старой оси. У школы улица шире и сдвинута к школе."""
    if -7.3 < s - cross_at < 16.3:  # асфальт доходит до парковки магазина
        return 4.6
    return 4.5 - 1.0 * wide_part(s)


def reach_east(s):
    return 4.5 + 5.5 * wide_part(s)


def walk_west(s):
    """Дальний край тротуара у домов: у школы он шириной 3 м."""
    return 6.6 + .45 * wide_part(s)


def shop_plot(a=-7.3, b_=16.3, near=4.55, far=36.0):
    """Магазин с парковкой напротив ворот школы строит scripts/school_market.gd: вдоль улицы от перехода и вглубь от оси."""
    return Polygon([(348 + .3163 * u - .9487 * v, 297 + .9487 * u + .3163 * v) for u, v in ((a, near), (b_, near), (b_, far), (a, far))])


SHOP = shop_plot()

# ---------- предметы ----------
items, pieces, walls = [], {}, []


def put(model, x, z, yaw=0.0, y=None, scale=1.0, group="Предметы"):
    items.append([group, model, round(x, 3), round(height(x, z) if y is None else y, 3), round(z, 3), round(yaw, 4), round(scale, 3)])


def many(model, x, z, yaw=0.0, sx=1.0, s=1.0, y=None, rise=0.0):
    pieces.setdefault(model, []).append([round(v, 3) for v in (x, height(x, z) if y is None else y, z, yaw, sx * s, s, rise)])


def at_line(line, s):
    """Точка линии и единичный вектор вдоль неё."""
    p, a, b_ = line.interpolate(s), line.interpolate(max(s - .5, 0)), line.interpolate(min(s + .5, line.length))
    n = math.hypot(b_.x - a.x, b_.y - a.y)
    return p.x, p.y, (b_.x - a.x) / n, (b_.y - a.y) / n


def yaw_of(dx, dz):
    return math.atan2(-dz, dx)  # локальная ось X модели вдоль (dx, dz)


def facing(dx, dz):
    return math.atan2(dx, dz)  # локальная ось Z модели, её лицо, вдоль (dx, dz)


def fence(line, model, tall=1.9):
    """Ставит секции забора вдоль линии; улица должна быть по +Z секции."""
    pts = list(line.simplify(0.15).coords)
    for (x1, z1), (x2, z2) in zip(pts, pts[1:]):
        length = math.dist((x1, z1), (x2, z2))
        if length < .4:
            continue
        n = max(1, round(length / 2))
        dx, dz = (x2 - x1) / length, (z2 - z1) / length
        step = length / n
        for i in range(n):
            ax, az = x1 + dx * step * i, z1 + dz * step * i
            a, b_ = height(ax, az), height(ax + dx * step, az + dz * step)
            # секция скошена по уклону (rise), поэтому соседние стыкуются без ступенек
            many("props/" + model, ax, az, yaw_of(dx, dz), step / 2, y=a, rise=(b_ - a) / 2)
        for i in range(0, n, 4):  # коллизия кусками до 8 м, чтобы шла по склону
            m = min(4, n - i) * step
            cx, cz = x1 + dx * (step * i + m / 2), z1 + dz * (step * i + m / 2)
            walls.append([round(v, 3) for v in (cx, height(cx, cz) + tall / 2 - .3, cz, yaw_of(dx, dz), m, tall + .6)])


hard_roads = unary_union([l.buffer(w) for _, l, w in roads])
fence_lines, side_fences, gates = [], [], []
publics = unary_union([b["poly"].buffer(7).convex_hull for b in BUILD if b.get("kind") in ("shop", "public")])
region = zone.buffer(4)


def frontage(line, side, offset):
    """Забор вдоль улицы: делит линию между домами, оставляет ворота и калитки."""
    path = line.offset_curve(-side * offset, join_style="mitre") if offset else line
    if path.geom_type != "LineString":
        path = max(segments(path), key=lambda g: g.length)
    path = path.simplify(.3)
    if side < 0:
        path = path.reverse()  # улица всегда по левую руку модели (+Z)
    # у перекрёстка забор кончается ровно на линии забора соседней улицы
    others = [l.buffer(8.6 if "Куркчі" in (n or "") else 7.6, join_style="mitre") for n, l, w in roads if l.intersection(path.buffer(1)).length < 20]
    free = path.intersection(region).difference(unary_union(
        others + [f.buffer(2.28) for f in foot] + [g.buffer(3) for g in service]
        + [school_yard.buffer(1), houses.buffer(.35), publics, apron] + [g.buffer(1.5) for g in fence_lines]))
    homes = []
    for b in BUILD:
        if b.get("kind") != "dwelling" or b["poly"].distance(path) > 30:
            continue
        s = path.project(Point(b["x"], b["z"]))
        x, z, dx, dz = at_line(path, s)
        if (b["x"] - x) * dz - (b["z"] - z) * dx > 0 and .5 < s < path.length - .5:  # дом за забором, не через улицу
            homes.append((s, b))
    homes.sort(key=lambda h: h[0])
    if not homes:
        return
    cuts = [0] + [(a[0] + c[0]) / 2 for a, c in zip(homes, homes[1:])] + [path.length]
    last = None
    for i, (s, b) in enumerate(homes):
        r = rng_for(b["id"])
        style = r.choices(["fence_profsheet_green", "fence_profsheet_brown", "fence_slate", "fence_picket_blue",
                           "fence_picket_green", "fence_brick"], [4, 4, 4, 2, 3, 2])[0]
        if style == last:
            style = "fence_slate" if last != "fence_slate" else "fence_profsheet_green"
        last = style
        color = {"fence_profsheet_green": "green", "fence_profsheet_brown": "brown", "fence_brick": "brown",
                 "fence_picket_green": "green"}.get(style, "blue")
        parcel = strip(path, cuts[i], cuts[i + 1], .02) if cuts[i + 1] - cuts[i] > 1 else None
        if parcel is None:
            continue
        runs = [g for g in segments(free.intersection(parcel.buffer(.05)))]
        spots = []
        for g in runs:
            a, c = sorted((path.project(Point(g.coords[0])), path.project(Point(g.coords[-1]))))
            t = a + .6
            while t + 5.1 < c:
                x, z, _, _ = at_line(path, t + 2.3)
                spots.append((math.dist((x, z), b["door"]), t))
                t += .5
        if spots:
            t = min(spots)[1]
            x, z, dx, dz = at_line(path, t)
            x2, z2, _, _ = at_line(path, t + 4.5)
            n = math.dist((x, z), (x2, z2))
            dx, dz = (x2 - x) / n, (z2 - z) / n
            level = height(x + dx * 2.2, z + dz * 2.2)
            put(f"props/gate_{color}", x, z, yaw_of(dx, dz), y=level, group="Заборы")
            put(f"props/wicket_{color}", x + dx * 3.5, z + dz * 3.5, yaw_of(dx, dz), y=level, group="Заборы")
            hole = LineString([(x, z), (x + dx * 4.5, z + dz * 4.5)])
            gates.append(hole)
            runs = [q for g in runs for q in segments(g.difference(hole.buffer(.03)))]
        for g in runs:
            if path.project(Point(g.coords[0])) > path.project(Point(g.coords[-1])):
                g = g.reverse()
            if g.length > 1:
                fence(g, style)
                fence_lines.append(g)
        if 0 < i:
            x, z, dx, dz = at_line(path, cuts[i])
            deep = LineString([(x, z), (x + dz * 26, z - dx * 26)])
            left = segments(deep.difference(unary_union([houses.buffer(.4), hard, hard_roads.buffer(3), school_yard]
                                                        + [g.buffer(.5) for g in side_fences])))
            if left and left[0].distance(Point(x, z)) < 1 and left[0].length > 5:
                side_fences.append(left[0])
                fence(left[0], r.choice(["fence_mesh", "fence_mesh", "fence_slate"]), 1.6)


frontage(main_line, -1, 8.6)
for f in foot:
    if f.length > 100:
        frontage(f if f.coords[0][1] < f.coords[-1][1] else f.reverse(), 1, 2.3)
for name, l, w in roads:
    if "Куркчі" not in (name or "") and l.distance(street) < 30:
        frontage(l, 1, 7.6)
        frontage(l, -1, 7.6)

# школьная ограда
fence_at = min(np.arange(15, 35, .05), key=lambda d_: school_yard.exterior.distance(Point(yard(0, d_))))
gate_hole = LineString([yard(-7.9, fence_at), yard(1.5, fence_at)])
entrances = unary_union([gate_hole.buffer(1.2, cap_style="flat"), *[g.buffer(2.4) for g in service],
                         LineString([museum["door"], near_foot.interpolate(near_foot.project(Point(museum["door"])))]).buffer(1.6)])
ring = school_yard.exterior
if not ring.is_ccw:
    ring = ring.reverse()
for g in segments(LineString(ring.coords).difference(unary_union([entrances, houses.buffer(.4), asphalt.buffer(.3)]))):
    if g.length > 1:
        fence(g, "fence_school", 1.9)
        fence_lines.append(g)
        for k in range(int(g.length // 8) + 1):  # кирпичные столбы
            x, z, dx, dz = at_line(g, min(k * 8, g.length))
            put("props/pillar_school", x, z, yaw_of(dx, dz), group="Школьная ограда")
turn = yaw_of(*ALONG)
for u, model, angle in ((-7.55, "pillar_school", 0), (-7.2, "gate_school", 0), (-4.2, "gate_school", 0), (-1.1, "post_school", 0),
                        (-1.0, "wicket_school", 1.25), (1.2, "pillar_school", 0)):  # калитка открыта внутрь
    put("props/" + model, *yard(u, fence_at), turn + angle, group="Школьная ограда")
gates.append(gate_hole)

# столбы, провода, фонари
blocked = unary_union([asphalt.buffer(.5), gravel, paving, houses.buffer(1)] + [g.buffer(.6) for g in gates])
poles, d = [], 12.0
while d < main_line.length - 105:
    for shift in (0, 1.5, -1.5, 3, -3, 4.5, -4.5, 6):
        x, z, dx, dz = at_line(main_line, d + shift)
        px, pz = x - dz * 5.6, z + dx * 5.6  # западная обочина
        if not blocked.contains(Point(px, pz)):
            poles.append((px, pz))
            break
    d += 34
wires_v, wires_f, wired = [], [], []
spots = list(poles)
for i, (x, z) in enumerate(spots):
    a, c = spots[max(i - 1, 0)], spots[min(i + 1, len(spots) - 1)]
    n = math.dist(a, c)
    dx, dz = (c[0] - a[0]) / n, (c[1] - a[1]) / n
    poles[i] = (x, z, facing(dx, dz), height(x, z))
    x, z = x - dz * 1.65, z + dx * 1.65  # столб стоит в клумбе, за тротуаром
    put("props/pole_concrete", x, z, facing(dx, dz), group="Столбы")
    wired.append((x, z, facing(dx, dz), height(x, z)))
for a, c in zip(wired, wired[1:]):
    for lx in (-.8, -.3, .3, .8):
        ends = []
        for x, z, yaw, y in (a, c):
            ends.append((x + lx * math.cos(yaw) + .12 * math.sin(yaw), y + 8.16, z - lx * math.sin(yaw) + .12 * math.cos(yaw)))
        start = len(wires_v)
        for k in range(9):
            t = k / 8
            p = [ends[0][q] + (ends[1][q] - ends[0][q]) * t for q in range(3)]
            p[1] -= 2.4 * t * (1 - t)
            for ang in (0, 2.094, 4.189):
                s = math.cos(a[2]), -math.sin(a[2])
                wires_v.append((p[0] + s[0] * .012 * math.cos(ang), p[1] + .012 * math.sin(ang), p[2] + s[1] * .012 * math.cos(ang)))
        for k in range(8):
            for q in range(3):
                i0, i1 = start + k * 3 + q, start + k * 3 + (q + 1) % 3
                wires_f.append([i0, i1, i1 + 3, i0 + 3])
finish("wires", wires_v, wires_f, [(0, 0)] * len(wires_v), "metal_dark")
d = 30.0
lamps = []
while d < main_line.length - 105:
    x, z, dx, dz = at_line(main_line, d)
    px, pz = x + dz * 5.2, z - dx * 5.2
    if not blocked.contains(Point(px, pz)):
        far = reach_east(d) + .8
        put("props/pole_lamp", x + dz * far, z - dx * far, facing(-dz, dx), group="Столбы")
        lamps.append((px, pz))
    d += 45

# остановки, знаки, школьный двор
stops = []
for x, z in ((366, 372), (340, 255)):
    s = main_line.project(Point(x, z))
    px, pz, dx, dz = at_line(main_line, s)
    side = 1 if (x - px) * dz - (z - pz) * dx > 0 else -1  # 1: восток
    back = reach_east(s) + 1.75 if side > 0 else 8.2  # на западной стороне остановка стоит за тротуаром
    put("props/bus_stop", px + side * dz * back, pz - side * dx * back, facing(-side * dz, side * dx), group="Остановки")
    stops.append((px + side * dz * 6.4, pz - side * dx * 6.4))
for at in crossings[:1]:
    for side, shift in ((1, 3.2), (-1, -3.2)):
        x, z, dx, dz = at_line(main_line, at + shift)
        off = (reach_east if side > 0 else reach_west)(at + shift) + .5
        put("props/sign_crossing", x + side * dz * off, z - side * dx * off, facing(dx * side, dz * side))
        x, z, dx, dz = at_line(main_line, at + shift * 14)
        off = (reach_east if side > 0 else reach_west)(at + shift * 14) + .5
        put("props/sign_children", x + side * dz * off, z - side * dx * off, facing(dx * side, dz * side))
for name, model, near in (("Жовтнева", "zhovtneva", (326, 229)), ("Партизанська", "partyzanska", (382, 400)),
                          ("Лермонтова", "lermontova", (290, 131))):
    s = main_line.project(Point(near))
    x, z, dx, dz = at_line(main_line, s - 6)
    sx, sz = x - dz * 7.5, z + dx * 7.5
    put(f"props/street_sign_{model}", sx, sz, facing(-dx, -dz))
    put("props/street_sign", sx + dx * .1 - dz * 1.2, sz + dz * .1 + dx * 1.2, facing(dz, -dx))
inward, outward = facing(ALONG[1], -ALONG[0]), facing(-ALONG[1], ALONG[0])
for u, d in ((-25.5, 4.5), (-30, 5.5), (27, 5)):
    put("vegetation/tree_spruce_blue", *yard(u, d), rnd.uniform(0, 6), scale=rnd.uniform(.75, .95), group="Деревья")
for u, d in ((-12.5, 16.5), (20.5, 15.5)):
    put("props/gazebo", *yard(u, d), outward + math.pi, group="Школьный двор")
for k in range(14):  # живая изгородь за оградой
    put("vegetation/bush_a", *yard(3.2 + k * 1.45, fence_at - 1.3), rnd.uniform(0, 6), scale=rnd.uniform(.75, 1), group="Кусты")
for k in range(16):  # заросшая клумба справа от входа
    put("vegetation/" + rnd.choice(["bush_a", "bush_a", "bush_lilac"]), *yard(rnd.uniform(20, 30), rnd.uniform(4, 11)),
        rnd.uniform(0, 6), scale=rnd.uniform(.6, 1), group="Кусты")
for k in range(5):
    put("vegetation/flowers_bed", *yard(18.6, 4 + k * 2.1), yaw_of(ALONG[1], -ALONG[0]), group="Кусты")
box_ = track.minimum_rotated_rectangle
c = list(box_.exterior.coords)
e = max(((math.dist(c[i], c[i + 1]), c[i], c[i + 1]) for i in range(2)))
gx, gz = (e[2][0] - e[1][0]) / e[0], (e[2][1] - e[1][1]) / e[0]
m0 = box_.centroid
for k in (-1, 1):
    put("props/football_goal", m0.x + gx * k * 24, m0.y + gz * k * 24, facing(-gx * k, -gz * k), group="Спортплощадка")
c = list(court.minimum_rotated_rectangle.exterior.coords)
e = max(((math.dist(c[i], c[i + 1]), c[i], c[i + 1]) for i in range(2)))
gx, gz = (e[2][0] - e[1][0]) / e[0], (e[2][1] - e[1][1]) / e[0]
m0 = court.centroid
for k in (-1, 1):
    put("props/basketball_hoop", m0.x + gx * k * (e[0] / 2 - 2), m0.y + gz * k * (e[0] / 2 - 2), facing(-gx * k, -gz * k), group="Спортплощадка")
for k in range(3):
    put("props/horizontal_bars", 424 + k * 2.2, 352 + k * 5.5, 1.2, group="Спортплощадка")

# газовая труба над западным забором: вся идёт высоко, не опускаясь у ворот, въездов и перекрёстков
pipe = main_line.offset_curve(7.9).intersection(region)
GAS_HIGH, GAS_STEP = 4.8, 8.0  # высота трубы и самый длинный обычный пролёт, м
no_post = unary_union([l.buffer(w + 2) for n, l, w in roads if "Куркчі" not in (n or "")]
                      + [l.buffer(3.3) for l in service] + [q.buffer(1.2) for q in gates] + [SHOP]
                      + [Point(x, z).buffer(.6) for x, z, *_ in poles] + [Point(x, z).buffer(4) for x, z in stops])
shop_posts = [Point(348 + .3163 * u - .9487 * 7.9, 297 + .9487 * u + .3163 * 7.9) for u in (1.2, 8.9)]  # две стойки на въезде к магазину


def fillet(points, r=.14, n=4):
    """Скругляет углы ломаной, получаются колена трубы."""
    out = [points[0]]
    for p, q, t in zip(points, points[1:], points[2:]):
        p, q, t = (np.array(v, float) for v in (p, q, t))
        a, c = p - q, t - q
        la, lc = np.linalg.norm(a), np.linalg.norm(c)
        if la < 1e-6 or lc < 1e-6 or np.dot(a, c) / la / lc < -.9995:
            out.append(tuple(q))
            continue
        k = min(r, la * .45, lc * .45)
        s0, s1 = q + a / la * k, q + c / lc * k
        out += [tuple((1 - w) ** 2 * s0 + 2 * w * (1 - w) * q + w * w * s1) for w in np.linspace(0, 1, n + 1)]
    return out + [points[-1]]


def tube(verts, faces, points, r, n=8):
    """Цельная труба по точкам: кольца лежат в плоскости стыка и не расходятся."""
    pts = [np.array(p, float) for p in points]
    pts = [p for i, p in enumerate(pts) if not i or np.linalg.norm(p - pts[i - 1]) > 1e-4]
    dirs = [(b - a) / np.linalg.norm(b - a) for a, b in zip(pts, pts[1:])]
    side = np.cross(dirs[0], (0, 1, 0) if abs(dirs[0][1]) < .9 else (1, 0, 0))
    first = len(verts)
    for i, p in enumerate(pts):
        d0, d1 = dirs[max(i - 1, 0)], dirs[min(i, len(dirs) - 1)]
        t = (d0 + d1) / np.linalg.norm(d0 + d1)
        side = side - t * np.dot(side, t)
        side /= np.linalg.norm(side)
        up = np.cross(side, t)
        for k in range(n):
            w = k * math.tau / n
            verts.append(tuple(p + (side * math.cos(w) + up * math.sin(w)) * r))
    for i in range(len(pts) - 1):
        for k in range(n):
            a, b_ = first + i * n + k, first + i * n + (k + 1) % n
            faces.append([a, a + n, b_ + n, b_])
    faces.append([first + k for k in range(n)])
    faces.append([first + (len(pts) - 1) * n + k for k in reversed(range(n))])


pipe_v, pipe_f = [], []
for g in segments(pipe):
    if g.length < 14:
        continue
    g = g.simplify(.15)
    samples = np.arange(0, g.length + 1, 1.0)
    levels = gaussian_filter(np.array([height(*g.interpolate(v).coords[0]) for v in samples]), 6, mode="nearest")

    def at(v, h=GAS_HIGH):
        q = g.interpolate(v)
        return q.x, float(np.interp(v, samples, levels)) + h, q.y

    fixed = sorted(g.project(q) for q in shop_posts if g.distance(q) < 1)
    stations = [0.0]  # стойки: не дальше GAS_STEP, если есть куда поставить
    while stations[-1] < g.length:
        v = stations[-1]
        stop = min([q for q in fixed if q > v + .1] + [g.length])
        n = max(1, math.ceil((stop - v) / GAS_STEP))
        free = [q for q in np.arange(v + 2, stop, .25) if not no_post.contains(g.interpolate(q))]
        close = [q for q in free if q <= v + (stop - v) / n + 1e-6]
        stations.append(stop if n == 1 else max(close) if close else min([*free, stop]))
    bends = [g.project(Point(c)) for c in g.coords[1:-1]]
    tube(pipe_v, pipe_f, fillet([at(0, -.6), *[at(v) for v in sorted({*stations, *bends})], at(g.length, -.6)]), .045)
    for v in stations[1:-1]:
        x, y, z = at(v)
        tube(pipe_v, pipe_f, [(x, height(x, z) - .8, z), (x, y - .03, z)], .04, 8)
        walls.append([round(q, 3) for q in (x, y - 2.35, z, 0, .1, 5.0)])
finish("gas_pipe", pipe_v, pipe_f, [(v[0], v[1]) for v in pipe_v], "paint_yellow")

# проверка: заборы не должны пересекать друг друга, ворота и дома
solid_lines = fence_lines + side_fences + gates
for i, a in enumerate(solid_lines):
    for b_ in solid_lines[i + 1:]:
        if a.crosses(b_) and min(Point(q).distance(b_) for q in (a.coords[0], a.coords[-1])) > .15 and min(
                Point(q).distance(a) for q in (b_.coords[0], b_.coords[-1])) > .15:
            print("пересечение заборов", [round(v) for v in a.intersection(b_).centroid.coords[0]])
    if a.intersection(houses).length > .1:
        print("забор в доме", [round(v) for v in a.centroid.coords[0]])

# ---------- деревья и трава ----------
# Где зелено, а где сухо: спутник Sentinel-2, июль-август 2021, пиксель 10 м, угол растра x=60, z=-100
tone = np.asarray(Image.open("tools/street_tone.png").convert("RGB"), "float32")
pad = np.clip((tone[..., 0] - tone[..., 1] + 14) / 30, 0, 1)
pad = np.pad(np.asarray(Image.fromarray(pad).resize((840, 800), Image.BICUBIC)), ((0, 200), (0, 200)), "edge")
pad = pad[Z0 + 100:Z0 + 100 + H, X0 - 60:X0 - 60 + W]
doors = unary_union([Point(b["door"]).buffer(3) for b in BUILD if "door" in b])
busy = unary_union([hard.buffer(1.3), houses.buffer(2.6), doors, steps.buffer(4), track.buffer(1), pitch, court, forecourt.buffer(1),
                    Polygon([yard(-40, 0), yard(-40, 9), yard(32, 12), yard(32, 0)])]
                   + [g.buffer(1.2) for g in fence_lines + side_fences] + [g.buffer(3.5) for g in gates]
                   + [Point(p[0], p[1]).buffer(2.5) for p in poles + lamps] + [Point(x, z).buffer(4.5) for x, z in stops])
taken = [(i[2], i[4]) for i in items if "tree" in i[1]]


def plant(model, x, z, gap, scale):
    if busy.contains(Point(x, z)) or not zone.buffer(-4).contains(Point(x, z)) or any(math.dist(t, (x, z)) < gap for t in taken):
        return False
    taken.append((x, z))
    put("vegetation/" + model, x, z, rnd.uniform(0, 6.28), scale=scale, group="Деревья")
    return True


d = 4.0
while d < main_line.length - 100:  # ряд деревьев на обочине
    for side, off in ((-1, 5.1), (1, 6.9)):
        x, z, dx, dz = at_line(main_line, d + rnd.uniform(-2, 2))
        if side > 0 and -32 < (x - FRONT[0]) * ALONG[0] + (z - FRONT[1]) * ALONG[1] < 36:
            continue  # на фото перед школой открытая трава
        plant(rnd.choices(["tree_acacia", "tree_walnut", "tree_apricot", "tree_cherry"], [4, 2, 5, 3] if side > 0 else [0, 0, 2, 5])[0],
              x + side * dz * off, z - side * dx * off, 7, rnd.uniform(.75, 1.05) if side > 0 else rnd.uniform(.6, .8))
    d += 10
p = school_yard.buffer(-4).exterior
for k in range(0, int(p.length), 8):  # тополя по краю школьного двора
    q = p.interpolate(k)
    if q.y > 315:
        plant("tree_poplar", q.x, q.y, 6, rnd.uniform(.8, 1.05))
yard = zone.difference(unary_union([school_yard, hard_roads.buffer(8)]))
ax, az, bx, bz = yard.bounds
n = 0
for _ in range(9000):
    x, z = rnd.uniform(ax, bx), rnd.uniform(az, bz)
    if n < 190 and yard.contains(Point(x, z)) and plant(
            rnd.choices(["tree_apricot", "tree_cherry", "tree_walnut", "bush_lilac", "bush_a", "grapevine"], [6, 6, 2, 3, 3, 1])[0],
            x, z, 6.5, rnd.uniform(.75, 1.1)):
        n += 1
# дальние деревья без коллизии
far_zone = box(X0 + 20, Z0 + 20, X0 + W - 20, Z0 + H - 20).difference(zone)
far_boxes = [Polygon(f["footprint_world"]).buffer(2.5) if "footprint_world" in f else Point(f["x"], f["z"]).buffer(f["L"] / 2 + 2)
             for f in json.load(open("tools/models/street_buildings.json", encoding="utf-8"))["far"]]
far_busy = unary_union([hard_roads.buffer(4), *far_boxes])
n = 0
while n < 330:
    x, z = rnd.uniform(X0 + 20, X0 + W - 20), rnd.uniform(Z0 + 20, Z0 + H - 20)
    if far_zone.contains(Point(x, z)) and not far_busy.contains(Point(x, z)):
        s = rnd.uniform(.8, 1.15)
        many("vegetation/" + rnd.choices(["tree_apricot", "tree_walnut", "tree_acacia", "tree_cherry", "tree_poplar"], [5, 3, 4, 4, 1])[0],
             x, z, rnd.uniform(0, 6.28), s=s)
        n += 1
grass_zone = zone.difference(unary_union([hard.buffer(.15), houses.buffer(.3), steps.buffer(.4), track, pitch,
                                            *[Point(b["door"]).buffer(2.4) for b in BUILD if "door" in b]]))
verge = grass_zone.intersection(street.buffer(17).union(school_yard))
ax, az, bx, bz = verge.bounds
pts = np.random.default_rng(8).uniform((ax, az), (bx, bz), (70000, 2))
patch = gaussian_filter(np.random.default_rng(9).standard_normal((H, W)), 4)
patch /= patch.std()
for x, z in pts[contains_xy(verge, pts[:, 0], pts[:, 1])]:
    if patch[int(z - Z0), int(x - X0)] > pad[int(z - Z0), int(x - X0)] * 1.6 - .9:
        many("vegetation/grass_clump", x, z, rnd.uniform(0, 6.28), s=rnd.uniform(.5, 1.1))
for g in fence_lines:
    for k in np.arange(0, g.length, 1.1):
        if rnd.random() < .45:
            q = g.interpolate(k)
            x, z = q.x + rnd.uniform(-.5, .5), q.y + rnd.uniform(-.5, .5)
            if verge.contains(Point(x, z)) and unary_union(gates).distance(q) > 1:
                many("vegetation/weeds_tall", x, z, rnd.uniform(0, 6.28), s=rnd.uniform(.4, .9))

# ---------- широкие улицы, тротуары и клумбы ----------
# Заборы, дома и деревья выше расставлены по старой ширине. Здесь полоса между ними делится заново:
# асфальт, щебёночная обочина, белёный бордюр, тротуар, клумба у забора. Свой генератор, чтобы деревья не сдвинулись.
bed_rnd = random.Random(21)
WALK, BACK, FENCE = .54, 2.1, 3.9  # от края асфальта: начало тротуара, его конец, клумба до забора


def band(west, east, a=0.0, b_=None):
    """Полоса вдоль Куркчі: края заданы функциями от расстояния вдоль улицы, запад положительный."""
    b_ = main_line.length if b_ is None else b_
    left, right = [], []
    for v in [*np.arange(a, b_, 2.0), b_]:
        x, z, dx, dz = at_line(main_line, v)
        left.append((x - dz * west(v), z + dx * west(v)))
        right.append((x + dz * east(v), z - dx * east(v)))
    return Polygon(left + right[::-1]).buffer(0)


kurkchi = [(l, w) for n, l, w in roads if "Куркчі" in (n or "")]
others = [(l, w) for n, l, w in roads if "Куркчі" not in (n or "")]
plain = lambda rows: unary_union([l.buffer(WIDE[w * 2] / 2, cap_style="flat", join_style="round") for l, w in rows]
                                 + [Point(l.coords[i]).buffer(WIDE[w * 2] / 2) for l, w in rows for i in (0, -1)])
wide = plain(kurkchi).difference(band(lambda v: 9, lambda v: 9, .01, 390)).union(band(reach_west, reach_east, 0, 390.5)).union(plain(others))
wide = wide.buffer(4).buffer(-4)  # скруглённые углы перекрёстков
# Жовтнева за школой, где школьный туалет: старая дорога без тротуаров, бордюров и клумб
broken = max((l for n, l, w in roads if "Жовтнева" in (n or "") and l.distance(street) < 30 and l.centroid.x > 326), key=lambda l: l.length)
quiet = broken.buffer(9, cap_style="flat").difference(band(lambda v: 9, lambda v: reach_east(v) + 3.2))
fronts = [(l, w) for n, l, w in roads if "Куркчі" not in (n or "") and l.distance(street) < 30]
west_side = main_line.buffer(8.4, single_sided=True, cap_style="flat")
along = unary_union([west_side] + [l.buffer(w + .75 + FENCE, cap_style="flat") for l, w in fronts]).intersection(region)
service_cut = unary_union([l.buffer(3.0) for l in service])
front_yard = GATE_PATH.buffer(3.4, cap_style="flat")
paths = unary_union([f.buffer(1.1, cap_style="flat") for f in foot]).intersection(inside).difference(
    unary_union([wide.buffer(.3), houses.buffer(.3), forecourt]))
at = main_line.interpolate(crossings[1])
side_path = min(foot, key=lambda f: f.distance(at))
links = [LineString([at, side_path.interpolate(side_path.project(at))]).buffer(1.2, cap_style="flat")]  # от перехода к тротуару
stop_pads = []
for x, z in stops:
    px, pz, dx, dz = at_line(main_line, main_line.project(Point(x, z)))
    side = 1 if (x - px) * dz - (z - pz) * dx > 0 else -1
    near, far = (reach_east(main_line.project(Point(x, z))) - .5, 13.3) if side > 0 else (3, 9.9)
    stop_pads.append(Polygon([(px + side * dz * o + dx * t, pz - side * dx * o + dz * t) for o, t in ((near, -3.4), (far, -3.4), (far, 3.4), (near, 3.4))]))
walls_near = unary_union([houses.buffer(.35), school_yard.buffer(.15)])
west_walk = band(walk_west, lambda v: 0).intersection(region)
walk = wide.buffer(BACK).intersection(along).difference(quiet).union(west_walk).difference(unary_union([wide.buffer(WALK), service_cut]))
walk = unary_union([walk, paths, *links, *stop_pads]).difference(unary_union([wide.buffer(.02), walls_near, front_yard]))
walk = unary_union([p for p in polys(walk) if p.area > 2])

# въезды к воротам: бетон от асфальта до забора, на широкой восточной обочине щебень
drives, tracks = [], []
for g in [q for q in gates[:-1] if not SHOP.contains(q.centroid)]:  # последние ворота школьные, к ним ведёт плитка
    (x1, z1), (x2, z2) = g.coords[0], g.coords[-1]
    c = g.centroid
    edge = wide.boundary.interpolate(wide.boundary.project(c))
    n = math.hypot(edge.x - c.x, edge.y - c.y) + 1.2
    dx, dz = -(z2 - z1) / g.length, (x2 - x1) / g.length
    if (edge.x - c.x) * dx + (edge.y - c.y) * dz < 0:
        dx, dz = -dx, -dz
    reach = min(n, 3.45) if n > 7 else n
    slab = lambda a, b_, grow: Polygon([(x1 + dx * a, z1 + dz * a), (x2 + dx * a, z2 + dz * a), (x2 + dx * b_, z2 + dz * b_), (x1 + dx * b_, z1 + dz * b_)]).buffer(grow, join_style="mitre")
    drives.append(slab(-.1, reach, .05))
    if n > 7:
        tracks.append(slab(reach, n, -.4))
drives = unary_union(drives).difference(unary_union([wide.buffer(.02), houses.buffer(.1)]))
tracks = unary_union(tracks).difference(unary_union([wide, walk, drives, houses.buffer(.1)]))
walk = walk.difference(unary_union([drives, SHOP]))

# обочина с рваным краем: щебень наезжает на асфальт и на траву
def ragged(line, low, high, step=.9):
    """Полоса вдоль линии, ширина которой гуляет от low до high в обе стороны."""
    out, value = [], bed_rnd.uniform(low, high)
    pts = [line.interpolate(v) for v in np.arange(0, line.length, step)] + [line.interpolate(line.length)]
    for a, b_ in zip(pts, pts[1:]):
        value = min(max(value + bed_rnd.uniform(-.09, .09), low), high)
        out.append(LineString([a, b_]).buffer(value, quad_segs=4))
    return unary_union(out).buffer(.2).buffer(-.35).buffer(.15).simplify(.03)


edges = segments(wide.boundary.intersection(inside)) if wide.boundary.geom_type != "LineString" else [wide.boundary]
shoulder = unary_union([ragged(e, .08, .5) for e in edges]).union(
    wide.buffer(WALK - .1).difference(wide).intersection(walk.buffer(1)))
shoulder = shoulder.difference(SHOP.buffer(.05)).difference(quiet).union(unary_union([ragged(e, .06, .38, .6) for e in segments(wide.boundary.intersection(quiet))]))
knots_in = unary_union([drives.buffer(.1), shop_plot(-7.1, 16.1, 3.4, 5), *links, *stop_pads, front_yard.buffer(.1)])
road = wide.intersection(inside).difference(unary_union([shoulder.difference(knots_in), houses.buffer(.3)]))
shoulder = shoulder.difference(unary_union([road, walk, drives, paving, houses.buffer(.2)]))
asphalt_yard = asphalt.difference(unary_union([wide, walk, *[f.buffer(1.15) for f in foot]]).buffer(.01))  # отмостка и прочее
asphalt_yard = unary_union([p for p in polys(asphalt_yard) if p.intersects(school["poly"].buffer(4))])
aprons = service_cut.intersection(wide.buffer(BACK + 1.2).union(west_walk.buffer(.3))).intersection(unary_union([walk.buffer(3.2), along.buffer(1)]))  # щебень въезда доходит до торцов тротуара
paving = unary_union([paving, front_yard.difference(houses.buffer(.02))]).difference(unary_union([wide, walk, drives]))  # сплошь от дороги до площади
gravel = unary_union([gravel, shoulder, tracks, aprons]).difference(unary_union([road, walk, drives, paving, asphalt_yard, houses.buffer(.2)]))

# клумбы: участки по 7-14 м с промежутками травы
solid = unary_union([road, walk, drives, paving, gravel, asphalt_yard])
no_bed = unary_union([service_cut, SHOP, apron, front_yard.buffer(.5), walls_near, hard_roads, wide.buffer(.6), drives.buffer(.12), tracks.buffer(.1), *links, *[q.buffer(.3) for q in stop_pads],
                      Point(367, 304.3).buffer(1.9),  # лавочка прохожих из world/npc_kurkchi.tscn
                      *[Point(b["door"]).buffer(2) for b in BUILD if "door" in b]])
plots = []


def plots_along(line, strip_, share):
    """Режет полосу поперёк на участки и оставляет часть травой."""
    d_ = bed_rnd.uniform(0, 3)
    while d_ < line.length - 3:
        size = bed_rnd.uniform(7, 14)
        if bed_rnd.random() < share:
            for q in polys(strip_.intersection(strip(line, d_, min(d_ + size, line.length), 40))):
                plots.append(q)
        d_ += size + bed_rnd.choice((0.3, 0.3, 2.5, 5))


by_fence = wide.buffer(FENCE).difference(wide.buffer(BACK + .07)).difference(unary_union([walk.buffer(.07), no_bed]))
plots_along(main_line, band(lambda v: 8.4, lambda v: 0).difference(unary_union([band(lambda v: walk_west(v) + .07, lambda v: 0), walk.buffer(.07), no_bed])).intersection(region), .85)
for l, w in fronts:
    rest = by_fence.intersection(l.buffer(w + .75 + FENCE, cap_style="flat")).intersection(region)
    plots_along(l, rest.difference(unary_union([west_side, *plots]).buffer(.3)), .8)
for f in foot:
    if f.length > 100:
        band = f.buffer(2.75, cap_style="flat").difference(unary_union([walk.buffer(.07), no_bed, *[g.buffer(.2) for g in fence_lines], *plots]))
        band = band.intersection(region)
        plots_along(f, band.intersection(f.buffer(2.75, single_sided=True, cap_style="flat")), .6)
        plots_along(f, band.intersection(f.buffer(-2.08, single_sided=True, cap_style="flat")), .75)
plots = [q for p in plots for q in polys(p.buffer(-.2, join_style="mitre").buffer(.2, join_style="mitre")) if q.area > 1.6]
plots = [q for q in plots if not q.representative_point().within(quiet)]
beds = unary_union(plots)

# бордюры: белёный камень у дороги и вокруг клумб, серый старый у травы
kerbs = {"kerb_white": ([], [], []), "kerb_grey": ([], [], [])}


def kerb(line, material, half, top, block):
    """Камни вдоль линии: каждый чуть сдвинут, наклонён и отстоит на шов."""
    verts, faces, uvs = kerbs[material]
    d_ = 0.0
    while d_ < line.length - .12:
        size = min(block * bed_rnd.uniform(.92, 1.06), line.length - d_)
        a, b_ = line.interpolate(d_ + .012), line.interpolate(d_ + size - .012)
        d_ += size
        n = math.dist((a.x, a.y), (b_.x, b_.y))
        if n < .08:
            continue
        ux, uz = (b_.x - a.x) / n, (b_.y - a.y) / n
        slip, rise = bed_rnd.uniform(-.018, .018), bed_rnd.uniform(-.022, .012)
        v0 = bed_rnd.uniform(0, 4)
        ring = []
        for q, lean in ((a, bed_rnd.uniform(-.008, .008)), (b_, bed_rnd.uniform(-.008, .008))):
            y = height(q.x, q.y)
            for o, h in ((half, -.15), (half - .012, top + rise + lean), (-half + .012, top + rise + lean), (-half, -.15)):
                ring.append((q.x - uz * (o + slip), y + h, q.y + ux * (o + slip)))
        for k, (w0, w1) in enumerate(((0, .3), (.3, .3 + 2 * half), (.3 + 2 * half, .6 + 2 * half))):
            i = len(verts)
            verts.extend([ring[k], ring[k + 1], ring[k + 5], ring[k + 4]])
            uvs.extend([(v0, w0), (v0, w1), (v0 + n, w1), (v0 + n, w0)])
            faces.append([i + 3, i + 2, i + 1, i])
        for end, turn_ in ((ring[:4], False), (ring[4:], True)):
            i = len(verts)
            verts.extend(end)
            uvs.extend([(v0, 0), (v0, .3), (v0 + 2 * half, .3), (v0 + 2 * half, 0)])
            faces.append([i + k for k in (reversed(range(4)) if turn_ else range(4))])


def tidy(g):
    """Склеивает куски линии, чтобы камни шли подряд."""
    from shapely import line_merge
    return [q for q in segments(line_merge(unary_union(segments(g)))) if q.length > .35]


open_way = unary_union([drives.buffer(.02), SHOP, *links, front_yard, service_cut, paving.buffer(.05)])
stone_w = wide.buffer(WALK - .09).boundary.intersection(walk.buffer(.25)).difference(unary_union([open_way, *[l.buffer(.9) for l in foot]]))
for q in tidy(stone_w):
    kerb(q, "kerb_white", .09, .145, .95)
fence_edge = unary_union([g.buffer(.45) for g in fence_lines + side_fences] + [houses.buffer(.5)])
for p in plots:
    for q in tidy(p.exterior.difference(fence_edge)):
        kerb(q, "kerb_white", .06, .15, .5)
back = walk.buffer(.06).boundary.difference(unary_union(
    [beds.buffer(.12), wide.buffer(WALK + .3), open_way.buffer(.05), tracks.buffer(.05), gravel.buffer(.01).intersection(service_cut), *stop_pads]))
for q in tidy(back):
    kerb(q, "kerb_grey", .05, .1, .95)

# заплаты
patches = []
for l, w in [(main_line, 3.5), *fronts]:  # поперёк: минус к школе
    at_school = l is main_line
    d_ = bed_rnd.uniform(4, 16)
    while d_ < l.length - 8:
        long_, across = bed_rnd.uniform(1.2, 4.5), bed_rnd.uniform(.8, 2.0)
        o = bed_rnd.uniform(-(reach_east(d_) if at_school else w) + .6, w - 2.2 if at_school else w - .6)
        x, z, dx, dz = at_line(l, d_)
        patches.append(Polygon([(x + dx * (t + bed_rnd.uniform(-.12, .12)) - dz * (o + s_ + bed_rnd.uniform(-.1, .1)),
                                 z + dz * (t + bed_rnd.uniform(-.12, .12)) + dx * (o + s_ + bed_rnd.uniform(-.1, .1)))
                                for t, s_ in ((0, 0), (long_, 0), (long_, across), (0, across))]).buffer(0))
        d_ += bed_rnd.uniform(13, 34)
paint = unary_union(paint).intersection(road)
in_road = road.buffer(-.15).intersection(zone)
patches = unary_union(patches).intersection(in_road).difference(paint.buffer(.03))

bad_road = road.intersection(quiet)
bad_road = max(polys(bad_road), key=lambda q: q.area)
good_road = road.difference(bad_road)
counts = [drape("road_asphalt-col", good_road, "asphalt_worn"), drape("road_broken-col", bad_road, "asphalt_street"), drape("walk_asphalt-col", walk, "asphalt_walk", lift=.08, cell=1.5),
          drape("yard_asphalt-col", asphalt_yard, "asphalt"), drape("path_paving-col", paving, "paving"),
          drape("drive_gravel-col", gravel, "gravel", lift=.024), drape("drive_concrete-col", drives, "concrete_old", lift=.07, cell=1.5),
          drape("bed_soil", beds, "soil", lift=.05, cell=1.5, skirt=False),
          drape("paint", paint, "paint_worn", lift=.042, skirt=False),
          drape("patches", patches, "asphalt_patch", lift=.038, skirt=False)]
for name, data in kerbs.items():
    finish(name, *data, name)
    counts.append(len(data[1]))

# лежачие полицейские по обе стороны перехода у ворот школы: резиновые секции по полметра, чёрные и жёлтые
BUMP_AT, BUMP_LONG, BUMP_TALL, SECTION = 5.0, .9, .06, .5
bumps_ = {"bump_black": ([], [], []), "bump_yellow": ([], [], [])}
for shift in (-BUMP_AT, BUMP_AT):
    x, z, dx, dz = at_line(main_line, crossings[0] + shift)
    for k in range(-round((reach_east(crossings[0]) - .4) / SECTION), round((reach_west(crossings[0]) - .4) / SECTION)):
        verts, faces, uvs = bumps_["bump_yellow" if k % 2 else "bump_black"]
        rows = []
        for o in (k * SECTION + .006, (k + 1) * SECTION - .006):
            row = []
            for t in np.linspace(-1, 1, 9):
                px, pz = x + dx * t * BUMP_LONG / 2 - dz * o, z + dz * t * BUMP_LONG / 2 + dx * o
                row.append((px, height(px, pz) + .022 + (BUMP_TALL + .008) * math.cos(t * math.pi / 2) ** .8, pz))
            rows.append(row)
        for i in range(8):
            n = len(verts)
            verts += [rows[0][i], rows[0][i + 1], rows[1][i + 1], rows[1][i]]
            uvs += [(q[0], -q[2]) for q in verts[-4:]]
            faces.append([n, n + 1, n + 2, n + 3][::-1])
        for row, turn_ in ((rows[0], False), (rows[1], True)):  # торцы
            n = len(verts)
            verts += row
            uvs += [(q[0], -q[2]) for q in row]
            faces.append([n + i for i in (reversed(range(9)) if turn_ else range(9))])
for name, data in bumps_.items():
    finish("speed_" + name + "-col", *data, name)

# что стояло на месте нового асфальта и тротуаров
solid = unary_union([road, walk, drives, paving, gravel, asphalt_yard])
trunk = unary_union([road, walk, drives]).buffer(.3)
# на участке магазина нет забора, ворот и растений
items = [i for i in items if not SHOP.contains(Point(i[2], i[4]))]
for model, rows in pieces.items():
    half = 1 if "fence" in model else 0
    pieces[model] = [r for r in rows if not SHOP.contains(Point(r[0] + half * math.cos(r[3]), r[2] - half * math.sin(r[3])))]
cut_walls = []
for w_ in walls:
    if w_[4] <= .1:  # стойки газовой трубы
        if w_[5] > 4 or not SHOP.contains(Point(w_[0], w_[2])):
            cut_walls.append(w_)
        continue
    cx, cy, cz, a, size, tall = w_
    ux, uz = math.cos(a) * size / 2, -math.sin(a) * size / 2
    line = LineString([(cx - ux, cz - uz), (cx + ux, cz + uz)])
    if not line.intersects(SHOP):
        cut_walls.append(w_)
        continue
    for q in segments(line.difference(SHOP)):
        c = q.centroid
        cut_walls.append([round(c.x, 3), round(height(c.x, c.y) + tall / 2 - .6, 3), round(c.y, 3), a, round(q.length, 3), tall])
walls = cut_walls
kept, moved = [], []
lamps_at = unary_union([Point(i[2], i[4]).buffer(1.5) for i in items if i[0] in ("Столбы", "Остановки")])
for item in items:
    spot = Point(item[2], item[4])
    if item[0] in ("Деревья", "Кусты") and trunk.contains(spot):
        at = main_line.project(spot)
        x, z, dx, dz = at_line(main_line, at)
        east = (spot.x - x) * dz - (spot.y - z) * dx > 0
        new = None
        if spot.distance(main_line) < (9 if east else 7.2):
            for step in (0, 2, -2, 4, -4, 6, -6):  # ряд деревьев переезжает: у школы на газон, у домов в клумбу
                x, z, dx, dz = at_line(main_line, at + step)
                off = -(reach_east(at + step) + 1.5) if east else 7.6
                q = Point(x - dz * off, z + dx * off)
                if not trunk.contains(q) and not SHOP.buffer(1).contains(q) and not lamps_at.contains(q) and all(math.dist(o, q.coords[0]) > 4 for o in moved):
                    new = q
                    break
        if new is None:
            print("убрано с дороги:", item[1], round(spot.x), round(spot.y))
            continue
        moved.append(new.coords[0])
        item[2:5] = [round(new.x, 3), round(height(new.x, new.y), 3), round(new.y, 3)]
    kept.append(item)
items = kept
for model in ("vegetation/grass_clump", "vegetation/weeds_tall"):
    rows = np.array([(r[0], r[2]) for r in pieces[model]])
    gone = contains_xy(solid.union(beds).buffer(.1), rows[:, 0], rows[:, 1])
    pieces[model] = [r for r, g in zip(pieces[model], gone) if not g]

# посадки в клумбах
stems = [(i[2], i[4]) for i in items if i[0] in ("Деревья", "Столбы", "Предметы")]
for p in plots:
    kind = bed_rnd.choices(["bushes", "iris", "flowers", "mixed"], [3, 2, 3, 4])[0]
    room = p.buffer(-.22)
    if room.is_empty:
        continue
    used = [s for s in stems if p.distance(Point(s)) < 1]
    ax, az, bx, bz = room.bounds
    for model, share, gap, sizes in (("bush_a", {"bushes": .5, "mixed": .28}.get(kind, .07), 1.25, (.42, .72)),
                                     ("iris_clump", {"iris": 2.2, "mixed": .8}.get(kind, .25), .5, (.7, 1.15)),
                                     ("flowers_clump", {"flowers": 3.2, "mixed": 1.5}.get(kind, .35), .4, (.75, 1.25)),
                                     ("grass_clump", .9, .3, (.4, .8))):
        todo = room.area * share
        todo = int(todo) + (bed_rnd.random() < todo % 1)
        for _ in range(todo * 12):
            if todo <= 0:
                break
            x, z = bed_rnd.uniform(ax, bx), bed_rnd.uniform(az, bz)
            if room.contains(Point(x, z)) and all(math.dist(u, (x, z)) > gap for u in used):
                used.append((x, z))
                many("vegetation/" + model, x, z, bed_rnd.uniform(0, 6.28), s=bed_rnd.uniform(*sizes), y=height(x, z) + .03)
                todo -= 1
# трава пробивается у бордюров
for q in tidy(stone_w) + tidy(back):
    for s in np.arange(0, q.length, .55):
        if bed_rnd.random() < .5:
            o = q.interpolate(s)
            many("vegetation/grass_clump", o.x + bed_rnd.uniform(-.14, .14), o.y + bed_rnd.uniform(-.14, .14), bed_rnd.uniform(0, 6.28),
                 s=bed_rnd.uniform(.22, .5))
# обочина Жовтневой заросла там, где раньше лежал тротуар
verge = wide.buffer(2.6).difference(unary_union([wide.buffer(.1), solid, beds, *[g.buffer(.3) for g in fence_lines]])).intersection(quiet).intersection(region)
ax, az, bx, bz = verge.bounds
for _ in range(11000):
    x, z = bed_rnd.uniform(ax, bx), bed_rnd.uniform(az, bz)
    if verge.contains(Point(x, z)):
        many("vegetation/" + ("weeds_tall" if bed_rnd.random() < .06 else "grass_clump"), x, z, bed_rnd.uniform(0, 6.28), s=bed_rnd.uniform(.35, .85))
json.dump({"road": list(bad_road.exterior.coords), "line": list(broken.coords)}, open("tools/broken_street.json", "w"))  # для tools/models/make_street_wear.py
asphalt, hard = unary_union([road, asphalt_yard]), unary_union([solid, beds])

# ---------- дома ----------
put("school/school", *SCHOOL_AT, y=school["y"], group="Школа")
for b in BUILD:
    if b["id"] in MANIFEST and b["id"] != "w335597550":  # на месте этого корпуса забор, см. build_tractor_yard.gd
        put("houses/" + MANIFEST[b["id"]]["file"][:-4], b["x"], b["z"], b["yaw"], y=b["y"],
            group="Музей" if b["kind"] == "museum" else "Дома")

# ---------- цвет земли ----------
def dapple(size, seed):
    n_ = gaussian_filter(np.random.default_rng(seed).standard_normal((H, W)), size)
    return (n_ / n_.std())[..., None]


def over(img, m, rgb, amount=1.0):
    return img + (np.array(rgb, "float32") - img) * (m * amount)[..., None]


old = np.asarray(Image.open("raw_data/color.png").convert("RGB"), "float32")
old = old[Z0 + 2048:Z0 + 2048 + H, X0 + 2048:X0 + 2048 + W]
green, dry = np.array((96, 112, 58), "float32"), np.array((168, 145, 104), "float32")
mix = np.clip(.15 + .6 * pad[..., None] + .16 * dapple(5, 1) + .1 * dapple(1.2, 2), 0, 1)
color = green + (dry - green) * mix
color = over(color, mask(houses, 4, 2.2), (142, 128, 100), .75)
color = over(color, mask(street.buffer(16).difference(hard_roads), 4), (164, 138, 98), .55)  # сухая трава у дороги, как на фото
dark_yard = Polygon([(462, 207), (484, 292), (545, 275), (533, 200)])  # тёмный двор за школой
color = over(color, mask(dark_yard, 4), (116, 104, 94), .8)
color = over(color, mask(school_yard.difference(Polygon(track).buffer(6)).intersection(box(300, 200, 470, 335)), 4), (174, 158, 134), .6)
for b in BUILD:
    if "door" in b and b["kind"] == "dwelling" and gates:
        g = min(gates, key=lambda q: q.distance(Point(b["door"])))
        if g.distance(Point(b["door"])) < 30:
            color = over(color, mask(LineString([b["door"], g.centroid]).buffer(1.3), 4), (150, 134, 106), .8)
            x1, z1 = g.centroid.coords[0]
            r0 = hard_roads.boundary.interpolate(hard_roads.boundary.project(g.centroid))
            color = over(color, mask(LineString([(x1, z1), r0]).buffer(2.0), 4), (150, 138, 112), .8)
color = over(color, mask(wide, 4, .6), (150, 140, 118), .8)
color = over(color, mask(track, 4), (152, 112, 84))
color = over(color, mask(track, 4, -5), (112, 126, 66))
color = over(color, mask(pitch, 4), (72, 124, 62))  # зелёное поле видно со спутника
color = over(color, mask(court, 4), (176, 156, 126))
color = over(color, mask(gravel, 4), (146, 136, 118))
color = over(color, mask(paving, 4), (160, 142, 126))
color = over(color, mask(beds, 4), (104, 86, 62))
color = over(color, mask(unary_union([walk, drives]), 4), (134, 130, 122))
color = over(color, mask(asphalt, 4), (122, 118, 112))
color *= 1 + .05 * dapple(1, 3)
color = np.clip(old + (color - old) * weight[..., None], 0, 255).astype("uint8")

lowered = ground - .1 * (mask(hard) > .5)  # земля чуть ниже покрытий, чтобы не проступала
out = Path("raw_data/street")
out.mkdir(parents=True, exist_ok=True)
lowered.astype("<f4").tofile(out / "height.f32")
color.tofile(out / "color.rgb")
Image.fromarray(color).save(out / "color.png")
full[Z0 + 2048:Z0 + 2048 + H, X0 + 2048:X0 + 2048 + W] = ground
np.rint((full + 50) / 200 * 65535).astype("<u2").tofile("raw_data/height_street.r16")
# выломанная дыра в ограде стадиона: две секции и проём в стене заменяет модель из world/stadium_strip.tscn
HOLE, HOLE_WIDTH = (465.065, 370.5), 1.7
pieces["props/fence_school"] = [r for r in pieces["props/fence_school"]
                                if math.dist((r[0] + math.cos(r[3]), r[2] - math.sin(r[3])), HOLE) > 1.3]
for w in walls:
    for side in (-1, 1):
        end = w[0] + side * math.cos(w[3]) * w[4] / 2, w[2] - side * math.sin(w[3]) * w[4] / 2
        if math.dist(end, HOLE) < .3:
            w[0] = round(w[0] - side * math.cos(w[3]) * HOLE_WIDTH / 4, 3)
            w[2] = round(w[2] + side * math.sin(w[3]) * HOLE_WIDTH / 4, 3)
            w[4] = round(w[4] - HOLE_WIDTH / 2, 3)

json.dump({"rect": [X0, Z0, W, H], "items": items, "multi": pieces, "walls": walls},
          open("tools/street_layout.json", "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
Path("assets/models/roads").mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath="assets/models/roads/street_surface.glb", export_yup=True, export_apply=True)
print("школа на высоте %.2f" % school["y"], "граней покрытий", counts, "предметов", len(items),
      "повторов", {k: len(v) for k, v in pieces.items()}, "стен", len(walls))
