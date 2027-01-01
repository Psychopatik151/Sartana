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
ROAD_W = {"tertiary": 7.0, "residential": 5.5}
VEC = json.load(open("tools/street_vectors.json", encoding="utf-8"))
BUILD = json.load(open("tools/models/street_buildings.json", encoding="utf-8"))["near"]
MANIFEST = {m["id"]: m for m in json.load(open("tools/models/houses_manifest.json", encoding="utf-8"))}
SCHOOL_ID, SCHOOL_AT = "w449497050", (407.0, 278.0)
GATE_PATH = LineString([(350.5, 296.3), (361, 293), (380.9, 286.3)])  # от дороги к крыльцу школы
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
steps = Polygon([(375.5, 274.5), (379.0, 292.6), (386, 295), (389, 283)])
paving = unary_union([GATE_PATH.buffer(1.8, cap_style="flat"),
                      LineString([(376.6, 273.5), (383.6, 295.0)]).buffer(3.2, cap_style="flat"),
                      LineString([(362.6, 261.9), next(b["door"] for b in BUILD if b.get("kind") == "museum")]).buffer(1.1)])
museum = next(b for b in BUILD if b.get("kind") == "museum")
near_foot = foot and min(foot, key=lambda l: l.distance(Point(museum["door"])))
paving = paving.union(LineString([museum["door"], near_foot.interpolate(near_foot.project(Point(museum["door"])))]).buffer(1.0))
paving = paving.difference(unary_union([asphalt, houses.buffer(0.05)]))
shop = next(b for b in BUILD if b.get("kind") == "shop")
shop_to = main_line.interpolate(main_line.project(Point(shop["door"])))
apron = LineString([shop["door"], shop_to]).buffer(5, cap_style="flat")
gravel = unary_union([l.buffer(1.75) for l in service] + [apron]).intersection(inside)
gravel = gravel.difference(unary_union([asphalt, paving, houses.buffer(0.2)]))
hard = unary_union([asphalt, paving, gravel, court])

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
def finish(name, verts, faces, uvs, material):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(x, -z, y) for x, y, z in verts], [], faces)
    layer = mesh.uv_layers.new(name="UVMap")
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
    finish(name, verts, faces, uvs, material)
    return len(faces)


def strip(line, a, b_, width):
    part = LineString([line.interpolate(a), *[Point(c) for c in line.coords if a < line.project(Point(c)) < b_], line.interpolate(b_)])
    return part.buffer(width / 2, cap_style="flat")


bpy.ops.wm.read_factory_settings(use_empty=True)
counts = [drape("road_asphalt-col", asphalt, "asphalt"), drape("path_paving-col", paving, "paving"),
          drape("drive_gravel-col", gravel, "gravel", cell=3), drape("court-col", court, "asphalt", cell=4)]
cross_at = main_line.project(Point(348, 297))
crossings = [cross_at, main_line.project(Point(329, 238)) + 4]
paint = []
for at in crossings:
    p, q = main_line.interpolate(at - .5), main_line.interpolate(at + .5)
    dx, dz = q.x - p.x, q.y - p.y
    for k in range(-3, 4):
        cx, cz = (p.x + q.x) / 2 - dz * k, (p.y + q.y) / 2 + dx * k
        if abs(k) <= 3:
            paint.append(LineString([(cx - dx * 2, cz - dz * 2), (cx + dx * 2, cz + dz * 2)]).buffer(.22, cap_style="flat"))
d = main_line.project(Point(287, 122))
knots = [main_line.project(Point(l.coords[i])) for n, l, _ in roads for i in (0, -1)
         if "Куркчі" not in (n or "") and main_line.distance(Point(l.coords[i])) < 2]
while d < main_line.length - 110:
    if all(abs(d + 1 - c) > 6 for c in crossings) and all(abs(d + 1 - k) > 7 for k in knots):
        paint.append(strip(main_line, d, d + 2, .12))
    d += 6
counts.append(drape("paint", unary_union(paint), "paint_white", lift=.042, skirt=False))

# ---------- предметы ----------
items, pieces, walls = [], {}, []


def put(model, x, z, yaw=0.0, y=None, scale=1.0, group="Предметы"):
    items.append([group, model, round(x, 3), round(height(x, z) if y is None else y, 3), round(z, 3), round(yaw, 4), round(scale, 3)])


def many(model, x, z, yaw=0.0, sx=1.0, s=1.0, y=None):
    pieces.setdefault(model, []).append([round(v, 3) for v in (x, height(x, z) if y is None else y, z, yaw, sx * s, s)])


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
            lo = min(height(ax, az), height(ax + dx * step, az + dz * step))
            many("props/" + model, ax, az, yaw_of(dx, dz), step / 2, y=lo)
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
    others = [l.buffer(w + 3.2) for _, l, w in roads if l.intersection(path.buffer(1)).length < 20]
    free = path.intersection(region).difference(unary_union(
        others + [f.buffer(1.7) for f in foot] + [g.buffer(3) for g in service]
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
            put(f"props/gate_{color}", x, z, yaw_of(dx, dz), group="Заборы")
            put(f"props/wicket_{color}", x + dx * 3.5, z + dz * 3.5, yaw_of(dx, dz), group="Заборы")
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
entrances = unary_union([GATE_PATH.buffer(2.6), *[g.buffer(2.4) for g in service],
                         LineString([museum["door"], near_foot.interpolate(near_foot.project(Point(museum["door"])))]).buffer(1.6)])
ring = school_yard.exterior
if not ring.is_ccw:
    ring = ring.reverse()
for g in segments(LineString(ring.coords).difference(unary_union([entrances, houses.buffer(.4), asphalt.buffer(.3)]))):
    if g.length > 1:
        fence(g, "fence_school", 1.3)
        fence_lines.append(g)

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
wires_v, wires_f = [], []
spots = list(poles)
for i, (x, z) in enumerate(spots):
    a, c = spots[max(i - 1, 0)], spots[min(i + 1, len(spots) - 1)]
    n = math.dist(a, c)
    dx, dz = (c[0] - a[0]) / n, (c[1] - a[1]) / n
    put("props/pole_concrete", x, z, facing(dx, dz), group="Столбы")
    poles[i] = (x, z, facing(dx, dz), height(x, z))
for a, c in zip(poles, poles[1:]):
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
        put("props/pole_lamp", px, pz, facing(-dz, dx), group="Столбы")
        lamps.append((px, pz))
    d += 45

# остановки, знаки, школьный двор
stops = []
for x, z in ((366, 372), (340, 255)):
    s = main_line.project(Point(x, z))
    px, pz, dx, dz = at_line(main_line, s)
    side = 1 if (x - px) * dz - (z - pz) * dx > 0 else -1  # 1: восток
    put("props/bus_stop", px + side * dz * 6.4, pz - side * dx * 6.4, facing(-side * dz, side * dx), group="Остановки")
    stops.append((px + side * dz * 6.4, pz - side * dx * 6.4))
for at in crossings[:1]:
    for side, shift in ((1, 3.2), (-1, -3.2)):
        x, z, dx, dz = at_line(main_line, at + shift)
        put("props/sign_crossing", x + side * dz * 4.3, z - side * dx * 4.3, facing(dx * side, dz * side))
        x, z, dx, dz = at_line(main_line, at + shift * 14)
        put("props/sign_children", x + side * dz * 4.3, z - side * dx * 4.3, facing(dx * side, dz * side))
for name, model, near in (("Жовтнева", "zhovtneva", (326, 229)), ("Партизанська", "partyzanska", (382, 400)),
                          ("Лермонтова", "lermontova", (290, 131))):
    s = main_line.project(Point(near))
    x, z, dx, dz = at_line(main_line, s - 6)
    sx, sz = x - dz * 5.4, z + dx * 5.4
    put(f"props/street_sign_{model}", sx, sz, facing(-dx, -dz))
    put("props/street_sign", sx + dx * .1 - dz * 1.2, sz + dz * .1 + dx * 1.2, facing(dz, -dx))
ux, uz = .316, .949  # вдоль фасада школы, с севера на юг
for k in (-1, 1):
    for m in (9, 17, 25):
        put("vegetation/tree_spruce", 381 + ux * k * m - 7.5, 285.6 + uz * k * m + 2.5, rnd.uniform(0, 6), scale=rnd.uniform(.8, 1.05), group="Деревья")
    for m in (0.35, 0.62, 0.85):
        p, q = GATE_PATH.interpolate(m, True), GATE_PATH.interpolate(m + .02, True)
        n = math.dist((p.x, p.y), (q.x, q.y))
        gx, gz = (q.x - p.x) / n, (q.y - p.y) / n
        if m < .8:
            put("vegetation/flowers_bed", p.x - gz * k * 2.5, p.y + gx * k * 2.5, yaw_of(gx, gz), group="Клумбы")
    put("props/bench", 374.2 + ux * k * 8.5, 287.8 + uz * k * 8.5, facing(uz, -ux))
    put("props/trash_bin", 374.2 + ux * k * 10.3, 287.8 + uz * k * 10.3)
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

# газовая труба над западным забором
west = main_line.offset_curve(7.9)
pipe = west.intersection(region).difference(unary_union(
    [l.buffer(w + 4) for n, l, w in roads if "Куркчі" not in (n or "")] + [publics, apron, gravel.buffer(1)]
    + [Point(x, z).buffer(1) for x, z, *_ in poles] + [Point(x, z).buffer(4) for x, z in stops]))
for g in segments(pipe):
    for k in range(int(g.length // 4)):
        (x, z, _, _), (x2, z2, _, _) = at_line(g, k * 4), at_line(g, k * 4 + 4)
        many("props/gas_pipe", x, z, yaw_of(x2 - x, z2 - z))

# ---------- деревья и трава ----------
doors = unary_union([Point(b["door"]).buffer(3) for b in BUILD if "door" in b])
busy = unary_union([hard.buffer(1.3), houses.buffer(2.6), doors, steps.buffer(4), track.buffer(1), pitch]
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
    for side, off in ((-1, 6.3), (1, 6.9)):
        x, z, dx, dz = at_line(main_line, d + rnd.uniform(-2, 2))
        plant(rnd.choices(["tree_acacia", "tree_walnut", "tree_apricot", "tree_cherry"], [4, 2, 5, 3])[0],
              x + side * dz * off, z - side * dx * off, 7, rnd.uniform(.75, 1.05))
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
grass_zone = zone.difference(unary_union([hard.buffer(.15), houses.buffer(.3), steps.buffer(.4), track, pitch]))
verge = grass_zone.intersection(street.buffer(17).union(school_yard))
ax, az, bx, bz = verge.bounds
pts = np.random.default_rng(8).uniform((ax, az), (bx, bz), (70000, 2))
patch = gaussian_filter(np.random.default_rng(9).standard_normal((H, W)), 4)
patch /= patch.std()
for x, z in pts[contains_xy(verge, pts[:, 0], pts[:, 1])]:
    if patch[int(z - Z0), int(x - X0)] > -0.5:
        many("vegetation/grass_clump", x, z, rnd.uniform(0, 6.28), s=rnd.uniform(.5, 1.1))
for g in fence_lines:
    for k in np.arange(0, g.length, 1.1):
        if rnd.random() < .45:
            q = g.interpolate(k)
            x, z = q.x + rnd.uniform(-.5, .5), q.y + rnd.uniform(-.5, .5)
            if verge.contains(Point(x, z)) and unary_union(gates).distance(q) > 1:
                many("vegetation/weeds_tall", x, z, rnd.uniform(0, 6.28), s=rnd.uniform(.4, .9))

# ---------- дома ----------
put("school/school", *SCHOOL_AT, y=school["y"], group="Школа")
for b in BUILD:
    if b["id"] in MANIFEST:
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
green, dry = np.array((104, 122, 62), "float32"), np.array((158, 148, 96), "float32")
mix = np.clip(.45 + .22 * dapple(7, 1) + .12 * dapple(1.2, 2), 0, 1)
color = green + (dry - green) * mix
color = over(color, mask(houses, 4, 2.2), (142, 128, 100), .75)
for b in BUILD:
    if "door" in b and b["kind"] == "dwelling" and gates:
        g = min(gates, key=lambda q: q.distance(Point(b["door"])))
        if g.distance(Point(b["door"])) < 30:
            color = over(color, mask(LineString([b["door"], g.centroid]).buffer(1.3), 4), (150, 134, 106), .8)
            x1, z1 = g.centroid.coords[0]
            r0 = hard_roads.boundary.interpolate(hard_roads.boundary.project(g.centroid))
            color = over(color, mask(LineString([(x1, z1), r0]).buffer(2.0), 4), (150, 138, 112), .8)
color = over(color, mask(hard_roads, 4, 1.1), (150, 140, 118), .8)
color = over(color, mask(track, 4), (152, 112, 84))
color = over(color, mask(track, 4, -5), (112, 126, 66))
color = over(color, mask(pitch, 4), (150, 138, 104))
color = over(color, mask(gravel, 4), (146, 136, 118))
color = over(color, mask(paving, 4), (150, 145, 136))
color = over(color, mask(asphalt.union(court), 4), (100, 99, 98))
color *= 1 + .05 * dapple(1, 3)
color = np.clip(old + (color - old) * weight[..., None], 0, 255).astype("uint8")

lowered = ground - .1 * (mask(hard, grow=.35) > .5)  # земля чуть ниже покрытий, чтобы не проступала
out = Path("raw_data/street")
out.mkdir(parents=True, exist_ok=True)
lowered.astype("<f4").tofile(out / "height.f32")
color.tofile(out / "color.rgb")
Image.fromarray(color).save(out / "color.png")
full[Z0 + 2048:Z0 + 2048 + H, X0 + 2048:X0 + 2048 + W] = ground
np.rint((full + 50) / 200 * 65535).astype("<u2").tofile("raw_data/height_street.r16")
json.dump({"rect": [X0, Z0, W, H], "items": items, "multi": pieces, "walls": walls},
          open("tools/street_layout.json", "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
Path("assets/models/roads").mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath="assets/models/roads/street_surface.glb", export_yup=True, export_apply=True)
print("школа на высоте %.2f" % school["y"], "граней покрытий", counts, "предметов", len(items),
      "повторов", {k: len(v) for k, v in pieces.items()}, "стен", len(walls))
