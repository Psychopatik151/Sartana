"""Раскладка места у братской могилы гражданской войны: развилка Куркчі и Еллінської (бывшей Радянської).

Запуск из корня проекта: python3 tools/build_memorial_layout.py   (нужны numpy, shapely)
Пишет tools/memorial_layout.json, по нему tools/build_memorial.gd ставит всё на рельеф и собирает world/memorial.tscn.

Оси дорог и дома из OpenStreetMap / Overture Maps. Островок, плиты, заборы, столбы и деревья промерены по фотографиям
2019 и 2021 годов и виду сверху. Замер шёл в точках, 11,7 точки на метр, P() переводит их в метры игры.
"""
import json
import math
import random

from shapely import constrained_delaunay_triangles
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union

SCALE = 11.7
TILT = .01675  # сетка карты повёрнута к северу на градус
rnd = random.Random(1919)


def P(px, py):
    a, b = (px - 605.5) / SCALE, (py - 454.0) / SCALE
    return round(150.9 + 5.6 + a - TILT * b, 3), round(-140.22 - .5 + TILT * a + b, 3)


def line(*pts):
    return LineString([P(*p) for p in pts])


def area(*pts):
    return Polygon([P(*p) for p in pts])


CENTRE = P(536, 425)  # середина постамента
FACE = math.radians(17.0)  # памятник смотрит на восток, чуть к северу, на Куркчі
U, V = (math.cos(FACE), -math.sin(FACE)), (math.sin(FACE), math.cos(FACE))


def at(u, v):
    """u метров перед памятником, v метров вправо от него."""
    return round(CENTRE[0] + U[0] * u + V[0] * v, 3), round(CENTRE[1] + U[1] * u + V[1] * v, 3)


def plate(u0, u1, v0, v1):
    return Polygon([at(u0, v0), at(u1, v0), at(u1, v1), at(u0, v1)])


B = json.load(open("tools/models/memorial_buildings.json", encoding="utf-8"))


def foot(b):
    return Polygon([(b["x"] + x * math.cos(b["yaw"]) + z * math.sin(b["yaw"]), b["z"] - x * math.sin(b["yaw"]) + z * math.cos(b["yaw"])) for x, z in b["footprint_local"]])


homes = unary_union([foot(b) for b in B["near"] + B["far"]])

# ---------- дороги ----------
KURKCHI = LineString([(230.4, -32.5), (225.9, -44.8), (198.3, -120.7), (188.9, -144.2), (183.4, -155.8), (178.6, -165.7), (172.2, -178.9), (135.0, -244.6), (122.0, -270.3)])
WEST = LineString([(122.0, -136.2), (114.3, -134.2), (30.0, -112.0)])
EAST = LineString([(172.2, -178.9), (188.2, -183.8), (262.0, -206.5)])
FRIENDS = LineString([(135.0, -244.6), (118.0, -239.9)]), LineString([(135.0, -244.6), (152.0, -250.9)])  # Дружня
SOUTH_LANE = LineString([(114.6, -131.5), (121.6, -84.9)])
LYCEUM_LANE = LineString([(200.5, -121.4), (217.1, -126.7), (229.4, -130.6)])
WALK = LineString([(238.1, -61.5), (217.1, -126.7), (190.0, -180.3)])
ISLAND = area((453, 430), (545, 367), (570, 358), (660, 327), (705, 441), (595, 472), (545, 483), (502, 487), (474, 490))
junction = area((846, 128), (836, 172), (822, 192), (765, 232), (660, 268), (560, 302), (400, 385), (250, 470), (150, 503), (150, 581),
                (250, 548), (400, 524), (560, 505), (700, 480), (800, 449), (880, 437), (940, 440), (975, 462), (1030, 560), (1080, 540), (1000, 250), (900, 100))
asphalt = unary_union([KURKCHI.buffer(4.0, cap_style="flat"), LineString([(235.0, -19.9), *KURKCHI.coords[:2]]).buffer(4.3, cap_style="flat"),  # до улицы у школы
                        WEST.buffer(3.2, cap_style="flat"), EAST.buffer(3.1, cap_style="flat"),
                       *[l.buffer(2.9, cap_style="flat") for l in FRIENDS], Point(135, -244.6).buffer(4), junction]).buffer(1.5).buffer(-3).buffer(1.5)
asphalt = asphalt.simplify(.06).difference(ISLAND.buffer(-.12))
# заплаты и старые стыки на развилке
patches = unary_union([area((745, 300), (790, 285), (806, 330), (760, 344)), area((470, 505), (540, 497), (541, 503), (471, 511)),
                       area((905, 250), (925, 246), (955, 330), (936, 338)), area((620, 300), (668, 284), (671, 292), (623, 308))])
gravel = unary_union([SOUTH_LANE.buffer(1.6, cap_style="flat"), LYCEUM_LANE.buffer(1.75, cap_style="flat")]).difference(unary_union([asphalt, homes.buffer(.6)]))
walk = WALK.buffer(.9, cap_style="flat").difference(unary_union([asphalt, gravel]))
# утоптанная обочина к югу, с неё сделан общий снимок
dirt = area((640, 502), (700, 483), (800, 452), (880, 440), (938, 443), (972, 466), (1006, 520), (985, 560), (960, 482), (800, 524), (640, 568)).difference(unary_union([asphalt.buffer(.05), ISLAND]))

# ---------- островок ----------
slab = unary_union([plate(1.15, 3.7, -1.85, -.95), plate(3.6, 8.1, -1.85, 2.15), plate(-1.95, 1.95, -1.95, 1.95), plate(2.2, 3.7, 1.95, 2.95)])
tile = plate(2.05, 4.35, -4.9, -1.85).intersection(ISLAND.buffer(-.13))
pedestal = plate(-1.2, 1.2, -1.2, 1.2)
# вторая клумба вдоль обочины, где на фото 2019 года росли тополя
verge = LineString([P(497, 314), P(486, 318), P(428, 356), P(384, 372), P(345, 404), P(338, 409)]).buffer(.95).difference(asphalt.buffer(.45)).buffer(-.2).buffer(.2)
bed = ISLAND.buffer(-.14).difference(unary_union([slab, tile])).buffer(-.02).buffer(.02).union(verge.buffer(-.05))
inner_kerbs = [LineString([at(1.95, -.9), at(3.6, -.9), at(3.6, 1.95), at(2.0, 1.95)]), LineString([at(3.7, 2.2), at(8.15, 2.2), at(8.15, -1.9), at(4.4, -1.9)])]
kerbs = [LineString(ISLAND.exterior.coords), LineString(verge.simplify(.08).exterior.coords), *inner_kerbs,
         line((400, 386), (560, 303), (660, 269), (765, 233), (822, 193), (836, 172), (846, 128), (838, 92)),
         line((540, 507), (700, 481), (800, 450), (880, 438), (940, 441), (975, 463), (1000, 508)),
         line((398, 525), (262, 547))]

# ---------- растения ----------
keep = unary_union([slab.buffer(.15), tile.buffer(.15), pedestal.buffer(.3)])
soil_in = ISLAND.buffer(-.55).difference(keep)
yucca = []


def grow(u, v, size):
    p = at(u, v)
    if soil_in.contains(Point(p)):
        yucca.append([p[0], p[1], round(rnd.uniform(0, 6.28), 2), size])


for u, v, size in ((5.2, -2.9, 1.25), (6.6, -3.0, 1.35), (8.6, -2.6, 1.3), (9.6, -1.4, 1.45), (10.5, -.1, 1.35), (9.1, .3, 1.15), (10.9, 1.6, 1.2), (9.5, 2.7, 1.3), (7.9, 3.4, 1.05),
                   (5.8, 3.3, 1.2), (4.6, 3.6, 1.0), (1.2, 3.0, 1.1), (-.4, 3.1, 1.25), (-2.0, 2.8, 1.1), (-3.2, 1.6, 1.2), (-3.0, .0, 1.0), (-4.4, 2.4, 1.15), (-4.8, .8, .95),
                   (1.1, -2.9, 1.1), (-.3, -2.7, 1.2), (-1.7, -2.6, 1.0), (7.6, -3.4, 1.0), (11.3, -1.5, 1.0), (2.8, .3, .8), (2.7, 1.3, .7), (5.0, -3.8, .9), (-5.6, 2.0, 1.0), (1.0, -3.9, .9), (11.0, 2.9, .9)):
    grow(u, v, size)
roses = [[*at(u, v), s] for u, v, s in ((-2.9, -1.3, .5), (2.9, 3.35, .48), (-2.6, 3.6, .55), (-5.4, 1.2, .5), (1.3, 3.9, .42), (6.9, 3.7, .45))]
# клумба: вдоль бордюра цветы рядами, внутри пятнами, юкка и розы возвышаются над ними
yucca = [y for y in yucca if ISLAND.exterior.distance(Point(y[0], y[1])) > 1.25]
roses = []
flowers = {k: [] for k in ("petunia_white", "petunia_pink", "petunia_violet", "marigold", "marigold_yellow", "salvia", "rose")}
taken = []


def plant(kind, x, z, size, gap):
    q = Point(x, z)
    if any(math.hypot(x - y[0], z - y[1]) < .5 * y[3] + .1 for y in yucca) or keep.distance(q) < .12 or any(math.hypot(x - a, z - b) < gap for a, b in taken):
        return
    taken.append((x, z))
    flowers[kind].append([round(x, 3), round(z, 3), round(rnd.uniform(0, 6.28), 2), round(size * rnd.uniform(.9, 1.12), 2)])


def row(ring, kinds, step, size, run=1):
    """Ряд цветов вдоль линии, сорта чередуются по run кустиков."""
    n = int(ring.length / step)
    for i in range(n):
        q = ring.interpolate((i + .5) * ring.length / n)
        plant(kinds[i // run % len(kinds)], q.x, q.y, size, step * .7)


for zone in (ISLAND, verge):
    for d, kinds, step, run in ((.36, ("petunia_white", "petunia_pink"), .34, 4), (.7, ("marigold",), .36, 1), (1.05, ("salvia",), .38, 1)):
        inner = zone.buffer(-d)
        for part in getattr(inner, "geoms", [inner]):
            if not part.is_empty:
                row(part.exterior, kinds, step, 1.0, run)
row(plate(3.5, 8.25, -2.0, 2.3).buffer(.12).exterior, ("petunia_violet",), .36, 1.0)
row(Point(CENTRE).buffer(2.75).exterior, ("rose",), .85, 1.0)
row(Point(CENTRE).buffer(2.25).exterior, ("petunia_violet", "petunia_white"), .36, 1.0, 3)
x0, z0, x1, z1 = ISLAND.bounds
for i in range(int((x1 - x0) / .44)):
    for j in range(int((z1 - z0) / .44)):
        x, z = x0 + (i + .5 * (j % 2)) * .44 + rnd.uniform(-.05, .05), z0 + j * .44 + rnd.uniform(-.05, .05)
        if ISLAND.buffer(-1.3).contains(Point(x, z)):
            tone = math.sin(x * .95 + 1.3 * math.sin(z * .6)) + math.sin(z * 1.05 + x * .35)
            plant("petunia_pink" if tone > .7 else "marigold_yellow" if tone > 0 else "petunia_violet" if tone > -.8 else "petunia_white", x, z, 1.08, .36)
hedge = []
way = line((372, 300), (735, 168))
for i in range(int(way.length / .62) + 1):  # сплошная стриженая изгородь из фото
    q = way.interpolate(min(i * .62, way.length))
    hedge.append([round(q.x + rnd.uniform(-.06, .06), 3), round(q.y + rnd.uniform(-.06, .06), 3), round(rnd.uniform(0, 6.28), 2), round(rnd.uniform(1.0, 1.14), 2)])


def far_point(px, py):
    """Точка с более широкого снимка: 5,85 точки на метр вокруг памятника."""
    a, b = (px - 605.5) / 5.85, (py - 454.0) / 5.85
    return round(145.73 + 5.6 + a - TILT * b, 2), round(-142.54 - .5 + TILT * a + b, 2)


trees = [["tree_apricot", *P(285, 290), 1.0], ["tree_cherry", *P(452, 108), 1.0], ["tree_walnut", *P(240, 352), .72], ["tree_cherry", *P(560, 118), .9]]
for kind, px, py, s in (("tree_walnut", 850, 285, .95), ("tree_acacia", 872, 330, 1.0), ("tree_walnut", 925, 300, .85), ("tree_acacia", 942, 262, .9), ("tree_acacia", 905, 405, .95),
                        ("tree_spruce", 905, 478, .95), ("tree_spruce", 1020, 560, 1.05), ("tree_spruce", 1100, 378, .9), ("tree_spruce", 1096, 448, 1.0), ("tree_acacia", 940, 430, 1.05),
                        ("tree_walnut", 1030, 420, .9), ("tree_acacia", 1000, 490, .85), ("tree_acacia", 1010, 690, 1.05), ("tree_walnut", 1045, 640, .9), ("tree_acacia", 1030, 740, 1.0),
                        ("tree_walnut", 1075, 800, .95), ("tree_spruce", 950, 600, .8), ("tree_spruce", 1170, 110, 1.05), ("tree_acacia", 1120, 190, .9), ("tree_acacia", 1010, 222, .85),
                        ("tree_walnut", 655, 262, .7), ("tree_apricot", 560, 300, .9), ("tree_walnut", 215, 170, .8), ("tree_cherry", 410, 200, .9), ("tree_apricot", 330, 560, .9), ("tree_cherry", 298, 690, 1.0),
                        ("tree_apricot", 760, 560, .85), ("tree_cherry", 845, 760, .9)):
    x, z = far_point(px, py)
    if unary_union([asphalt, walk, gravel]).distance(Point(x, z)) > .9:
        trees.append([kind, x, z, s])

trees = [t for t in trees if homes.distance(Point(t[1], t[2])) > 1.8]

# ---------- заборы, столбы ----------
fences = []


def fence(model, path, tall, hole=None):
    """hole: метры вдоль забора, где стоят ворота с калиткой."""
    if hole is None:
        fences.append([model, [[round(c, 3) for c in p] for p in path.coords], tall, None])
        return
    color = {"fence_profsheet_green": "green", "fence_picket_green": "green", "fence_picket_blue": "blue"}.get(model, "brown")
    a, b = path.interpolate(hole), path.interpolate(hole + 4.5)
    fences.append([model, [[round(c, 3) for c in p] for p in path.coords], tall, [round(hole, 2), color, round(a.x, 3), round(a.y, 3), round(b.x, 3), round(b.y, 3)]])


fence("fence_profsheet_brown", line((617, 573), (790, 524)), 1.9)
fence("fence_profsheet_brown", line((790, 524), (960, 478)), 1.9, 1.0)
fence("fence_profsheet_brown", line((960, 478), (1045, 715), (1068, 780)), 1.9)
fence("fence_picket_blue", line((262, 690), (545, 608), (617, 573)), 1.25, 6.0)
fence("fence_mesh", line((735, 168), (712, 96), (640, -40)), 1.6)
fence("fence_slate", line((372, 300), (338, 212)), 1.8)
n_side, s_side = WEST.offset_curve(8.3), WEST.offset_curve(-8.3)
if n_side.centroid.y > s_side.centroid.y:
    n_side, s_side = s_side, n_side
cut = lambda l, a, b: LineString([l.interpolate(a), *[Point(c) for c in l.coords if a < l.project(Point(c)) < b], l.interpolate(b)])
fence("fence_picket_green", cut(n_side, 12, 34), 1.25, 9)
fence("fence_profsheet_green", cut(n_side, 34, 56), 1.9, 8)
fence("fence_slate", cut(n_side, 56, 84), 1.8, 10)
fence("fence_picket_blue", cut(s_side, 14, 38), 1.25, 10)
fence("fence_profsheet_green", cut(s_side, 38, 60), 1.9, 7)
fence("fence_picket_blue", cut(s_side, 60, 84), 1.25, 9)
# вдоль Куркчі к школе, западная сторона
k_west = KURKCHI.offset_curve(-8.6)
if k_west.distance(Point(150, -100)) > KURKCHI.distance(Point(150, -100)):
    k_west = KURKCHI.offset_curve(8.6)
s0 = k_west.project(Point(P(1068, 780)))
if k_west.coords[0][1] < k_west.coords[-1][1]:
    k_west, s0 = k_west.reverse(), k_west.length - s0
fence("fence_slate", cut(k_west, s0 - 19, s0 - 1), 1.8, 6)
fence("fence_picket_green", cut(k_west, s0 - 42, s0 - 19), 1.25, 9)
fence("fence_profsheet_brown", cut(k_west, s0 - 62, s0 - 42), 1.9, 8)
# за дорогой на север
n0 = k_west.project(Point(150.5, -205.0))
fence("fence_picket_blue", cut(k_west, n0, n0 + 24), 1.25, 9)
fence("fence_slate", cut(k_west, n0 + 30, n0 + 52), 1.8, 8)

poles = []  # модель, место, куда смотрит фонарь


def pole(model, p, to):
    poles.append([model, p[0], p[1], round(math.atan2(to[0] - p[0], to[1] - p[1]), 3)])


chain_s = [P(187, 592), P(462, 610), P(625, 527)]
pole("pole_concrete", chain_s[0], P(187, 500))
pole("pole_concrete", chain_s[1], P(462, 500))
pole("pole_lamp", chain_s[2], P(600, 450))
pole("pole_lamp", P(551, 296), P(575, 380))
street = []
for d in (18, 54, 90, 156, 192, 226):
    q = KURKCHI.interpolate(d)
    r = KURKCHI.interpolate(d + 1)
    dx, dz = r.x - q.x, r.y - q.y
    p = (round(q.x + dz * 5.3, 2), round(q.y - dx * 5.3, 2))
    if p[0] > q.x:  # западная обочина
        p = (round(q.x - dz * 5.3, 2), round(q.y + dx * 5.3, 2))
    street.append(p)
    pole("pole_lamp" if d in (90, 156) else "pole_concrete", p, (q.x, q.y))
far_w = [(round(WEST.interpolate(d).x - .9, 2), round(WEST.interpolate(d).y + 4.6, 2)) for d in (42, 78)]
for p in far_w:
    pole("pole_concrete", p, (p[0], p[1] - 5))
wires = [[*reversed(far_w), *chain_s, P(551, 296), street[3]], street]

# ---------- трава ----------
hard = unary_union([asphalt, gravel, walk, ISLAND, verge.buffer(.2), dirt.buffer(-1.5)])
busy = unary_union([hard.buffer(.15), homes.buffer(.3)])
near_road = unary_union([KURKCHI.buffer(15), WEST.buffer(10), ISLAND.buffer(26), EAST.buffer(9)])
grass, dry = [], []
x0, z0, x1, z1 = near_road.bounds
while len(grass) < 2300:
    x, z = rnd.uniform(max(x0, 60), x1), rnd.uniform(max(z0, -235), z1)
    q = Point(x, z)
    lush = math.sin(x * .31) + math.sin(z * .37 + x * .11) + rnd.uniform(-1.2, 1.2)
    if lush < -.2 or not near_road.contains(q) or busy.contains(q):
        continue
    grass.append([round(x, 2), round(z, 2), round(rnd.uniform(.55, 1.15), 2)])
    if rnd.random() < .22:
        dry.append([round(x + rnd.uniform(-.5, .5), 2), round(z + rnd.uniform(-.5, .5), 2), round(rnd.uniform(.5, 1.0), 2)])
for _ in range(900):  # реденькая трава в клумбе островка
    a = bed.bounds
    q = Point(rnd.uniform(a[0], a[2]), rnd.uniform(a[1], a[3]))
    if rnd.random() < .16 and bed.buffer(-.15).contains(q):
        dry.append([round(q.x, 2), round(q.y, 2), round(rnd.uniform(.3, .55), 2)])


# ---------- запись ----------
def polys(g):
    return [p for p in (g.geoms if hasattr(g, "geoms") else [g]) if p.geom_type == "Polygon" and p.area > .01]


def mesh(geom, cell=1.0):
    """Треугольники фигуры, разрезанной по метровой сетке рельефа, плюс линия края."""
    tri = []
    for p in polys(geom):
        a, b, c, d = p.bounds
        for i in range(math.floor(a / cell), math.ceil(c / cell)):
            for j in range(math.floor(b / cell), math.ceil(d / cell)):
                for half in (Polygon([(i, j), (i + 1, j), (i + 1, j + 1)]), Polygon([(i, j), (i + 1, j + 1), (i, j + 1)])) if cell == 1 else (box(i * cell, j * cell, (i + 1) * cell, (j + 1) * cell),):
                    for q in polys(p.intersection(half)):
                        for t in polys(constrained_delaunay_triangles(q)):
                            tri += [round(v, 3) for c_ in list(t.exterior.coords)[:3] for v in c_]
    return tri


def rim(geom):
    return [[[round(v, 3) for v in c] for c in ring.segmentize(1.0).coords] for p in polys(geom) for ring in [p.exterior, *p.interiors]]


surfaces = {"asphalt": asphalt, "gravel": gravel, "walk": walk, "dirt": dirt, "bed": bed, "slab": slab, "tile": tile, "patches": patches}
data = {
    "centre": CENTRE, "face": round(FACE, 4), "surfaces": {k: {"tri": mesh(g, 2.0 if k in ("asphalt", "gravel", "walk") else 1.0), "rim": rim(g)} for k, g in surfaces.items()},
    "kerbs": [[[round(v, 3) for v in c] for c in k.coords] for k in kerbs],
    "yucca": yucca, "flowers": flowers, "hedge": hedge, "trees": trees, "fences": fences, "poles": poles, "wires": wires, "grass": grass, "dry": dry,
    "car": [*P(742, 322), round(math.atan2(-1, -.35), 3)],
    "near": [[b["id"], b["x"], b["z"], b["yaw"], [list(c) for c in foot(b).exterior.coords]] for b in B["near"]],
    "far": [[b["id"], b["x"], b["z"], [list(c) for c in foot(b).exterior.coords]] for b in B["far"]],
}
json.dump(data, open("tools/memorial_layout.json", "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
print({k: len(v["tri"]) // 6 for k, v in data["surfaces"].items()}, "юкка", len(yucca), "цветы", {k: len(v) for k, v in flowers.items()}, "изгородь", len(hedge), "деревья", len(trees), "трава", len(grass), len(dry))
