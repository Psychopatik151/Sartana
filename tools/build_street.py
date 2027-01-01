"""Раскладывает Куркчі у школы №8 и Жовтневу до детсада №166: рельеф, покрытия, заборы, деревья, столбы.

Запуск из корня проекта (pip install numpy pillow shapely scipy bpy):
    python tools/build_street.py
Сначала нужен python tools/build_roads.py profile. Результат:
    raw_data/street/      куски высот и цвета для tools/build_roads.py build
    raw_data/height_street.r16   вся карта высот с правками, для домов на фоне
    tools/street_layout.json     что и где стоит
    assets/models/roads/street_surface.glb   дорога, дорожки, разметка, провода
Границы участков, заборы, деревья и столбы условные: в открытых данных их нет.
"""
import hashlib
import json
import math
import random
import sys
from pathlib import Path

import bpy
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter
from shapely import contains_xy
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union

sys.path.insert(0, "tools")
import surfaces  # noqa: E402
from surfaces import WIDTH, add_mesh, polys, sampler, segments  # noqa: E402

X0, Z0, W, H = 96, -64, 832, 672  # рабочий прямоугольник в метрах, вершина на метр
MAIN, SIDE, WALK = WIDTH["road"]["tertiary"] / 2, WIDTH["road"]["residential"] / 2, WIDTH["sidewalk"]["footway"] / 2
SIDE_WALK = SIDE + WIDTH["verge"] + WIDTH["sidewalk"]["residential"]  # внешний край тротуара боковой улицы
MAIN_FENCE, SIDE_FENCE = MAIN + 4.7, SIDE_WALK + 1.35  # заборы от оси дороги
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


def mask(geom, scale=1, grow=0.0):
    return surfaces.mask(geom, (X0, Z0, W, H), scale, grow)


# ---------- исходные линии ----------
plan = surfaces.load_plan()
rect = box(60, -90, X0 + W + 30, Z0 + H + 30)
roads, foot, service = [], [], []
for name, kind, dirt, whole in plan["lines"]:
    for line in segments(whole.intersection(rect)):
        if kind in surfaces.STREETS and not dirt:
            roads.append((name, line, WIDTH["road"][kind] / 2))
        elif kind == "footway" and line.length > 60:
            foot.append(line)
        elif kind == "service":
            service.append(line)
main_line = LineString([(258, 43), (287, 122), (293, 140), (326, 229), (335, 257), (348, 297), (356, 321),
                        (373, 370), (382, 400), (427, 548)])
second = LineString([(326, 229), (339, 225), (420, 203), (466, 191), (529, 175), (737, 119)])  # Жовтнева до детсада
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
kinder = Polygon([(747, 52), (746, 89), (738, 93), (746, 118), (808, 119), (811, 93), (812, 48)])  # двор детсада №166
track = Polygon(next(a["points"] for a in VEC["areas"] if a["class"] == "track"))
zone = unary_union([street.buffer(85), second.buffer(55), kinder.buffer(14), school_yard.buffer(25), *[b["poly"].buffer(6) for b in BUILD]])
yy, xx = np.mgrid[0:H, 0:W]
weight = 1 - smooth(distance_transform_edt(mask(zone) < 0.5) / 45)

# ---------- покрытия ----------
inside = zone.buffer(35)
lane = GATE_PATH.buffer(1.9).difference(unary_union([f.buffer(WALK) for f in foot]))  # у калитки плитка, не асфальт
asphalt = unary_union([plan["asphalt"], plan["walks"].difference(lane)]).intersection(inside).difference(houses.buffer(.3))
steps = Polygon([yard(-6, 0), yard(6, 0), yard(6, 2), yard(-6, 2)])
asphalt = asphalt.union(Polygon([yard(-31, 0), yard(-31, 2), yard(31, 2), yard(31, 0)])).difference(houses.buffer(.02))  # отмостка
forecourt = Polygon([yard(-17.5, 2), yard(-17.5, 30), yard(18, 30), yard(18, 2)]).intersection(school_yard.buffer(-.2))
forecourt = forecourt.union(Polygon([yard(-6, 0), yard(-6, 3), yard(6, 3), yard(6, 0)]))
asphalt = asphalt.difference(forecourt)
paving = unary_union([GATE_PATH.buffer(3.4, cap_style="flat"), forecourt])
museum = next(b for b in BUILD if b.get("kind") == "museum")
near_foot = foot and min(foot, key=lambda l: l.distance(Point(museum["door"])))
paving = paving.union(LineString([museum["door"], near_foot.interpolate(near_foot.project(Point(museum["door"])))]).buffer(1.0))
garden = next(b for b in BUILD if b.get("kind") == "kindergarten")
paving = paving.union(LineString([garden["door"], (754, 86)]).buffer(1.6, cap_style="square"))
paving = paving.difference(unary_union([asphalt, houses.buffer(0.02)]))
shop = next(b for b in BUILD if b.get("kind") == "shop")
shop_to = main_line.interpolate(main_line.project(Point(shop["door"])))
apron = LineString([shop["door"], shop_to]).buffer(5, cap_style="flat")
gravel = unary_union([plan["gravel"].intersection(inside), apron])
gravel = gravel.difference(unary_union([asphalt, paving, houses.buffer(0.2)]))
hard = unary_union([asphalt, paving, gravel])

# ---------- высоты ----------
full = np.load("raw_data/roads/profile.npy")
cut = np.s_[Z0 + 2048:Z0 + 2048 + H, X0 + 2048:X0 + 2048 + W]
raw = (np.fromfile("raw_data/height.r16", "<u2").reshape(4096, 4096)[cut] / 65535 * 200 - 50).astype("float32")
# В исходной карте высот большие здания стоят буграми. Убираем их и сглаживаем остальное.
bumps = unary_union([b["poly"].buffer(22 if b["area"] > 900 else 4) for b in BUILD if b["area"] > 200])
keep = 1 - mask(bumps) * 0.995
base = gaussian_filter(raw * keep, 22) / gaussian_filter(keep, 22)
ground = full[cut] + (base - full[cut]) * weight
road_dist = distance_transform_edt(mask(plan["asphalt"].union(plan["walks"])) < 0.5)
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


height = sampler(ground, X0, Z0)


# ---------- меши покрытий ----------
def finish(name, verts, faces, uvs, material):
    return add_mesh(name, verts, faces, material, uvs)


def drape(name, geom, material, lift=0.03, cell=2.0, skirt=True):
    return add_mesh(name, *surfaces.drape(geom.simplify(0.02), height, lift, cell, skirt), material)


def strip(line, a, b_, width):
    part = LineString([line.interpolate(a), *[Point(c) for c in line.coords if a < line.project(Point(c)) < b_], line.interpolate(b_)])
    return part.buffer(width / 2, cap_style="flat")


bpy.ops.wm.read_factory_settings(use_empty=True)
counts = [drape("road_asphalt-col", asphalt, "asphalt"), drape("path_paving-col", paving, "paving"),
          drape("drive_gravel-col", gravel, "gravel", cell=3)]
cross_at = main_line.project(Point(348, 297))
crossings = [cross_at, main_line.project(Point(329, 238)) + 4]
paint = []
for at in crossings:
    p, q = main_line.interpolate(at - .5), main_line.interpolate(at + .5)
    dx, dz = q.x - p.x, q.y - p.y
    for k in range(-int(MAIN - .4), int(MAIN - .4) + 1):
        cx, cz = (p.x + q.x) / 2 - dz * k, (p.y + q.y) / 2 + dx * k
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
    others = [l.buffer(MAIN_FENCE if "Куркчі" in (n or "") else SIDE_FENCE, join_style="mitre") for n, l, w in roads
              if line.distance(l.interpolate(.5, normalized=True)) > 1]  # кроме самой этой улицы
    free = path.intersection(region).difference(unary_union(
        others + [f.buffer(WALK + 1.38) for f in foot] + [g.buffer(WIDTH["road"]["service"] / 2 + 1) for g in service]
        + [school_yard.buffer(8 if line.distance(second) < 1 else 1), houses.buffer(.35), publics, apron] + [g.buffer(1.5) for g in fence_lines]))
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


frontage(main_line, -1, MAIN_FENCE)
for f in foot:
    if f.length > 100:
        frontage(f if f.coords[0][1] < f.coords[-1][1] else f.reverse(), 1, WALK + 1.4)
for name, l, w in roads:
    if "Куркчі" not in (name or "") and min(l.distance(street), l.distance(second)) < 30:
        frontage(l, 1, SIDE_FENCE)
        frontage(l, -1, SIDE_FENCE)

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

# двор детсада: сетчатый забор, ворота там, где подходит дорожка от Шевченка
ring = kinder.exterior if kinder.exterior.is_ccw else kinder.exterior.reverse()
ring = LineString(ring.coords)
m = ring.project(Point(742.1, 91))
gx, gz, dx, dz = at_line(ring, m)
start = ring.interpolate(m - 2.25)
gate_kin = LineString([(start.x, start.y), (start.x + dx * 4.5, start.y + dz * 4.5)])
for g in segments(ring.difference(unary_union([gate_kin.buffer(.05), houses.buffer(.5), hard.buffer(.2)]))):
    if g.length > 1:
        fence(g, "fence_mesh", 1.6)
        fence_lines.append(g)
level = height(gx, gz)
put("props/gate_blue", start.x, start.y, yaw_of(dx, dz), y=level, group="Детсад")
put("props/wicket_blue", start.x + dx * 3.5, start.y + dz * 3.5, yaw_of(dx, dz), y=level, group="Детсад")
gates.append(gate_kin)
yard_busy = unary_union([houses.buffer(3.2), hard.buffer(2.6), kinder.exterior.buffer(3)])
for x, z, model, turned in ((802, 74, "gazebo", 0), (801, 106, "gazebo", 0), (753, 63, "gazebo", 0), (798, 92, "horizontal_bars", .3),
                            (801, 84, "bench", -1.57), (752, 102, "bench", 1.57), (754, 74, "horizontal_bars", 1.5)):
    if kinder.contains(Point(x, z)) and not yard_busy.contains(Point(x, z)):
        put("props/" + model, x, z, turned, group="Детсад")
for z in (81.5, 90.5):
    put("vegetation/flowers_bed", 761.5, z, 0, group="Кусты")
# лавочки у калиток и колодец на Жовтневой
for g in gates:
    c = g.centroid
    near = second.interpolate(second.project(c))
    if c.distance(second) < SIDE_FENCE + .5 and rnd.random() < .45:
        dx, dz = g.coords[1][0] - g.coords[0][0], g.coords[1][1] - g.coords[0][1]
        n = math.hypot(dx, dz)
        nx, nz = (near.x - c.x) / c.distance(near), (near.y - c.y) / c.distance(near)
        x, z = c.x + dx / n * 3.7 + nx * .5, c.y + dz / n * 3.7 + nz * .5
        if not hard.buffer(.3).contains(Point(x, z)):
            put("props/bench", x, z, facing(nx, nz), group="Лавочки")

# столбы, провода, фонари
blocked = unary_union([asphalt.buffer(.5), gravel, paving, houses.buffer(1)] + [g.buffer(.6) for g in gates])
poles, lamps, wires_v, wires_f = [], [], [], []


def power_line(line, side, offset, start, stop, every=34):
    """Столбы вдоль улицы и провода между ними; side: 1 правая сторона по ходу линии, -1 левая."""
    row, d = [], start
    while d < stop:
        for shift in (0, 1.5, -1.5, 3, -3, 4.5, -4.5, 6):
            x, z, dx, dz = at_line(line, d + shift)
            px, pz = x - side * dz * offset, z + side * dx * offset
            if not blocked.contains(Point(px, pz)):
                row.append((px, pz))
                break
        d += every
    spots = list(row)
    for i, (x, z) in enumerate(spots):
        a, c = spots[max(i - 1, 0)], spots[min(i + 1, len(spots) - 1)]
        n = math.dist(a, c)
        dx, dz = (c[0] - a[0]) / n, (c[1] - a[1]) / n
        put("props/pole_concrete", x, z, facing(dx, dz), group="Столбы")
        row[i] = (x, z, facing(dx, dz), height(x, z))
    for a, c in zip(row, row[1:]):
        for lx in (-.8, -.3, .3, .8):
            ends = []
            for x, z, yaw, y in (a, c):
                ends.append((x + lx * math.cos(yaw) + .12 * math.sin(yaw), y + 8.16, z - lx * math.sin(yaw) + .12 * math.cos(yaw)))
            first = len(wires_v)
            for k in range(9):
                t = k / 8
                p = [ends[0][q] + (ends[1][q] - ends[0][q]) * t for q in range(3)]
                p[1] -= 2.4 * t * (1 - t)
                for ang in (0, 2.094, 4.189):
                    s = math.cos(a[2]), -math.sin(a[2])
                    wires_v.append((p[0] + s[0] * .012 * math.cos(ang), p[1] + .012 * math.sin(ang), p[2] + s[1] * .012 * math.cos(ang)))
            for k in range(8):
                for q in range(3):
                    i0, i1 = first + k * 3 + q, first + k * 3 + (q + 1) % 3
                    wires_f.append([i0, i1, i1 + 3, i0 + 3])
    poles.extend(row)


def lamp_row(line, side, offset, start, stop, every=45):
    d = start
    while d < stop:
        x, z, dx, dz = at_line(line, d)
        px, pz = x - side * dz * offset, z + side * dx * offset
        if not blocked.contains(Point(px, pz)):
            put("props/pole_lamp", px, pz, facing(side * dz, -side * dx), group="Столбы")
            lamps.append((px, pz))
        d += every


power_line(main_line, 1, MAIN + 1.4, 12, main_line.length - 105)
power_line(second, -1, SIDE + 1.2, 16, second.length - 6)
finish("wires", wires_v, wires_f, [(0, 0)] * len(wires_v), "metal_dark")
lamp_row(main_line, -1, MAIN + 1.3, 30, main_line.length - 105)
lamp_row(second, 1, SIDE_WALK + .55, 32, second.length - 8)

# остановки, знаки, школьный двор
stops = []
for x, z in ((366, 372), (340, 255)):
    s = main_line.project(Point(x, z))
    px, pz, dx, dz = at_line(main_line, s)
    side = 1 if (x - px) * dz - (z - pz) * dx > 0 else -1  # 1: восток
    put("props/bus_stop", px + side * dz * (MAIN + 2.9), pz - side * dx * (MAIN + 2.9), facing(-side * dz, side * dx), group="Остановки")
    stops.append((px + side * dz * (MAIN + 2.9), pz - side * dx * (MAIN + 2.9)))
for at in crossings[:1]:
    for side, shift in ((1, 3.2), (-1, -3.2)):
        x, z, dx, dz = at_line(main_line, at + shift)
        put("props/sign_crossing", x + side * dz * (MAIN + .75), z - side * dx * (MAIN + .75), facing(dx * side, dz * side))
        x, z, dx, dz = at_line(main_line, at + shift * 14)
        put("props/sign_children", x + side * dz * (MAIN + .75), z - side * dx * (MAIN + .75), facing(dx * side, dz * side))
for name, model, near in (("Жовтнева", "zhovtneva", (326, 229)), ("Партизанська", "partyzanska", (382, 400)),
                          ("Лермонтова", "lermontova", (290, 131))):
    s = main_line.project(Point(near))
    x, z, dx, dz = at_line(main_line, s - 6)
    sx, sz = x - dz * (MAIN + 1.9), z + dx * (MAIN + 1.9)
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
for u in (-6.3, 6.3):
    put("props/trash_bin", *yard(u, 2.6), inward)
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
west = main_line.offset_curve(MAIN_FENCE - .7).intersection(region)
north = second.offset_curve(-(SIDE_FENCE - .7), join_style="mitre").intersection(region)
pipe = unary_union([part.difference(unary_union(
    [l.buffer(w + 4) for n, l, w in roads if own not in (n or "")] + [publics, apron, gravel.buffer(1), houses.buffer(.3)]
    + [Point(x, z).buffer(1) for x, z, *_ in poles] + [Point(x, z).buffer(4) for x, z in stops]))
    for part, own in ((west, "Куркчі"), (north, "Жовтнева"))])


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
over_gate, low = 4.1, 2.35
for g in segments(pipe):
    if g.length < 14:
        continue
    g = g.simplify(.15)
    spans = []  # над воротами труба поднимается П-образно
    for q in gates:
        c = q.centroid
        if g.distance(c) < 2:
            m = g.project(c)
            spans.append([m - 2.9, m + 2.9])
    spans.sort()
    merged = []
    for a, b_ in spans:
        if merged and a - merged[-1][1] < 3:
            merged[-1][1] = b_
        else:
            merged.append([a, b_])
    merged = [[max(a, .8), min(b_, g.length - .8)] for a, b_ in merged if b_ > 2 and a < g.length - 2]
    samples = np.arange(0, g.length + 1, 1.0)
    levels = gaussian_filter(np.array([height(*g.interpolate(v).coords[0]) for v in samples]), 6, mode="nearest")
    level = lambda v: float(np.interp(v, samples, levels))
    bends = [g.project(Point(c)) for c in g.coords[1:-1]]
    stations = [0.0]  # опоры: концы, колена и промежутки не длиннее 4 м
    for a, b_ in zip([0.0, *[v for m in merged for v in m]], [*[v for m in merged for v in m], g.length]):
        n = max(1, math.ceil((b_ - a) / 4))
        stations += [a + (b_ - a) * k / n for k in range(1, n + 1)]
    path = []
    def at(v, h):
        q = g.interpolate(v)
        return q.x, level(v) + h, q.y
    path.append(at(0, -.6))
    for v in sorted({*stations, *bends}):
        for m in merged:
            if abs(v - m[0]) < 1e-6:
                path += [at(v, low), at(v, over_gate)]
                break
            if abs(v - m[1]) < 1e-6:
                path += [at(v, over_gate), at(v, low)]
                break
        else:
            path.append(at(v, over_gate if any(a < v < b_ for a, b_ in merged) else low))
    path.append(at(g.length, -.6))
    tube(pipe_v, pipe_f, fillet(path), .045)
    for v in stations:
        if 0 < v < g.length and not any(a < v < b_ for a, b_ in merged):
            x, y, z = at(v, low)
            tube(pipe_v, pipe_f, [(x, height(x, z) - .8, z), (x, y - .03, z)], .03, 6)
            walls.append([round(q, 3) for q in (x, y - 1.1, z, 0, .08, 2.6)])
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


def tree_row(line, start, stop, sides):
    """Ряд деревьев на обочине; sides: сторона, отступ, породы с весами, размер."""
    d = start
    while d < stop:
        for side, off, kinds, size in sides:
            x, z, dx, dz = at_line(line, d + rnd.uniform(-2, 2))
            if line is main_line and side > 0 and -32 < (x - FRONT[0]) * ALONG[0] + (z - FRONT[1]) * ALONG[1] < 36:
                continue  # на фото перед школой открытая трава
            plant(rnd.choices(["tree_acacia", "tree_walnut", "tree_apricot", "tree_cherry"], kinds)[0],
                  x + side * dz * off, z - side * dx * off, 7, rnd.uniform(*size))
        d += 10


tree_row(main_line, 4, main_line.length - 100, ((-1, MAIN + 2.1, [0, 0, 2, 5], (.6, .8)), (1, MAIN + 3.2, [4, 2, 5, 3], (.75, 1.05))))
tree_row(second, 20, second.length - 12, ((1, SIDE + 2.0, [0, 0, 3, 5], (.6, .8)),))
p = school_yard.buffer(-4).exterior
for k in range(0, int(p.length), 8):  # тополя по краю школьного двора
    q = p.interpolate(k)
    if q.y > 315:
        plant("tree_poplar", q.x, q.y, 6, rnd.uniform(.8, 1.05))
yard = zone.difference(unary_union([school_yard, hard_roads.buffer(SIDE_FENCE - SIDE + .4)]))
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
verge = grass_zone.intersection(unary_union([street.buffer(17), second.buffer(15), school_yard, kinder]))
ax, az, bx, bz = verge.bounds
pts = np.random.default_rng(8).uniform((ax, az), (bx, bz), (int(70000 * W / 640), 2))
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
green, dry = np.array((96, 112, 58), "float32"), np.array((168, 145, 104), "float32")
mix = np.clip(.15 + .6 * pad[..., None] + .16 * dapple(5, 1) + .1 * dapple(1.2, 2), 0, 1)
color = green + (dry - green) * mix
color = over(color, mask(houses, 4, 2.2), (142, 128, 100), .75)
color = over(color, mask(street.buffer(16).union(second.buffer(12)).difference(hard_roads), 4), (164, 138, 98), .55)  # сухая трава у дороги, как на фото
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
color = over(color, mask(hard_roads, 4, 1.1), (150, 140, 118), .8)
color = over(color, mask(track, 4), (152, 112, 84))
color = over(color, mask(track, 4, -5), (112, 126, 66))
color = over(color, mask(pitch, 4), (72, 124, 62))  # зелёное поле видно со спутника
color = over(color, mask(court, 4), (176, 156, 126))
color = over(color, mask(gravel, 4), (146, 136, 118))
color = over(color, mask(paving, 4), (160, 142, 126))
color = over(color, mask(asphalt, 4), (122, 118, 112))
color *= 1 + .05 * dapple(1, 3)
color = np.clip(old + (color - old) * weight[..., None], 0, 255).astype("uint8")

out = Path("raw_data/street")
out.mkdir(parents=True, exist_ok=True)
np.save(out / "ground.npy", ground)
np.save(out / "lowered.npy", .1 * (mask(hard) > .5).astype("float32"))  # земля чуть ниже покрытий, чтобы не проступала
color.tofile(out / "color.rgb")
Image.fromarray(color).save(out / "color.png")
full[Z0 + 2048:Z0 + 2048 + H, X0 + 2048:X0 + 2048 + W] = ground
np.rint((full + 50) / 200 * 65535).astype("<u2").tofile("raw_data/height_street.r16")
json.dump({"rect": [X0, Z0, W, H], "inside": [[list(c) for c in r.coords] for r in (inside.exterior, *inside.interiors)], "items": items, "multi": pieces, "walls": walls},
          open("tools/street_layout.json", "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
Path("assets/models/roads").mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath="assets/models/roads/street_surface.glb", export_yup=True, export_apply=True)
print("школа на высоте %.2f" % school["y"], "граней покрытий", counts, "предметов", len(items),
      "повторов", {k: len(v) for k, v in pieces.items()}, "стен", len(walls))
