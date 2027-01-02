"""Делает копейку, ВАЗ-2101, из готовой модели ВАЗ-2103: кузов у них общий, разные перед, фонари и отделка.

Запуск из корня проекта (pip install numpy scipy pillow bpy):
    python tools/models/build_car_2101.py
Берёт assets/models/car_2103/car_2103.glb, поэтому после build_car_2103.py запустите и этот файл.
Что меняется: круглые фары по одной, решётка в хромовой рамке, подфарники, вертикальные задние фонари,
без молдингов и хрома на арках, оранжевый цвет, коричневый салон, наклейка на заднем стекле.
Результат: assets/models/car_2101/car_2101.glb и assets/textures/car_plate_2101.png.
Координаты как в игре: X влево, Y вверх, Z вперёд, метры, начало на земле между осями.
"""
import json
import struct
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import delaunay_2d_cdt
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

from car_plate import draw_plate
from fix_wheel_caps import fix

SOURCE = Path("assets/models/car_2103/car_2103.glb")
OUT = Path("assets/models/car_2101/car_2101.glb")
PLATE = Path("assets/textures/car_plate_2101.png")
PLATE_TEXT = "АН 2101 СТ"  # вымышленный номер; АН это код Донецкой области
STICKER_WIDTH = 0.72  # м, наклейка на заднем стекле
STICKER_ASPECT = 1024 / 576

HEADLIGHT = (0.602, 0.615)  # середина фары
HEADLIGHT_SCALE = 1.1
GRILLE = (0.478, 0.528, 0.704)  # половина ширины, низ, верх
HINGED = ("Hood", "Trunk")  # капот и багажник отваливаются в аварии, scripts/car_damage.gd
RENAME = {"car_paint": "car_paint_orange", "car_seat": "car_seat_brown", "car_trim": "car_trim_brown",
          "car_plate": "car_plate_2101"}


def read_parts(path):
    """Отдаёт связные куски модели: узел, материал, вершины, нормали, UV, треугольники; и места узлов."""
    data = path.read_bytes()
    size = struct.unpack("<I", data[12:16])[0]
    gltf, blob = json.loads(data[20:20 + size]), data[28 + size:]

    def accessor(index):
        a = gltf["accessors"][index]
        view = gltf["bufferViews"][a["bufferView"]]
        kind = {5126: "<f4", 5125: "<u4", 5123: "<u2"}[a["componentType"]]
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(blob, kind, a["count"] * width, start).reshape(-1, width).copy()

    parts, places = [], {}
    for node in gltf["nodes"]:
        places[node["name"]] = (node.get("translation", [0, 0, 0]), node.get("rotation", [0, 0, 0, 1]))
        for prim in gltf["meshes"][node["mesh"]]["primitives"]:
            at = prim["attributes"]
            verts, normals = accessor(at["POSITION"]), accessor(at["NORMAL"])
            title = node["name"]
            if title in HINGED or title.startswith("Bumper"):  # у этих узлов своё начало координат
                verts = verts + np.float32(places[title][0])
            uv = accessor(at["TEXCOORD_0"]) if "TEXCOORD_0" in at else np.zeros((len(verts), 2))
            tris = accessor(prim["indices"]).reshape(-1, 3).astype(int)
            key = np.unique(np.round(verts, 4), axis=0, return_inverse=True)[1].ravel()[tris]
            links = coo_matrix((np.ones(len(key) * 2), (np.r_[key[:, 0], key[:, 1]], np.r_[key[:, 1], key[:, 2]])),
                               (key.max() + 1,) * 2)
            island = connected_components(links, False)[1][key[:, 0]]
            name = gltf["materials"][prim["material"]]["name"]
            for i in np.unique(island):
                used, index = np.unique(tris[island == i], return_inverse=True)
                parts.append(["Body" if title.startswith("Bumper") else title, name, verts[used], normals[used], uv[used], index.reshape(-1, 3)])
    return parts, places


def is_2103_only(material, low, high):
    """Детали, которых у копейки нет или которые ниже делаются заново."""
    kind = material[4:]
    side = max(abs(low[0]), abs(high[0]))
    shiny = kind in ("chrome", "black")
    if low[2] > 1.58 and high[1] < 0.746:  # фары, решётка, подфарники
        if high[0] - low[0] < 0.06 and side < 0.03 and low[1] > 0.58:
            return False  # значок
        return kind in ("chrome", "black", "lens", "amber", "rim", "metal") and low[1] > 0.44
    if high[2] < -2.05 and low[1] > 0.47 and high[1] < 0.72:  # задние фонари и рамка вокруг них
        return kind in ("chrome", "black", "lens", "amber", "tail", "paint")
    if side > 0.74 and low[1] > 0.64 and high[1] < 0.715:  # молдинг на боку и повторитель
        return kind == "amber" or shiny and high[1] - low[1] < 0.06
    if kind == "chrome" and side > 0.68 and high[1] - low[1] > 0.35 and high[1] < 0.7:
        return True  # хром на арках
    # решётка на задней стойке
    return shiny and 0.65 < side < 0.71 and low[1] > 0.91 and high[1] < 0.995 and -1.33 < low[2] and high[2] < -1.11


def is_bumper(low, high, material):
    """Передний или задний бампер с клыками, подсветкой номера и болтами."""
    if material not in ("car_chrome", "car_black"):
        return None
    if low[2] > 1.59 and low[1] > 0.26 and high[1] < 0.475:
        return "BumperFront"
    if high[2] < -1.82 and low[1] > 0.29 and high[1] < 0.506 and high[2] - low[2] < 0.4:
        return "BumperRear"
    return None


def shade(verts, tris, angle=40.0):
    """Нормали для своих деталей: рёбра круче angle остаются острыми."""
    verts, tris = np.asarray(verts, float), np.asarray(tris, int)
    corners = verts[tris]
    flat = np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])
    keep = np.linalg.norm(flat, axis=1) > 1e-10
    corners, flat = corners[keep], flat[keep]
    unit = flat / np.linalg.norm(flat, axis=1, keepdims=True)
    points = corners.reshape(-1, 3)
    key = np.unique(np.round(points, 5), axis=0, return_inverse=True)[1].ravel()
    face = np.repeat(np.arange(len(flat)), 3)
    around = [[] for _ in range(key.max() + 1)]
    for k, f in zip(key, face):
        around[k].append(f)
    normals = np.zeros_like(points)
    for i, (k, f) in enumerate(zip(key, face)):
        near = [g for g in around[k] if unit[g] @ unit[f] > np.cos(np.radians(angle))]
        normals[i] = flat[near].sum(0)
    return points, normals / np.linalg.norm(normals, axis=1, keepdims=True), np.arange(len(points)).reshape(-1, 3)


def add(node, material, verts, tris, uv=None, angle=40.0):
    points, normals, index = shade(verts, tris, angle)
    coords = np.zeros((len(points), 2)) if uv is None else np.asarray(uv)[np.asarray(tris)].reshape(-1, 2)
    parts.append([node, material, points, normals, coords, index])


def front(x, y):
    """Z передка: снят с рамки решётки ВАЗ-2103, она лежит по всей ширине."""
    return np.interp(abs(x), (0, .25, .5, .6, .71, .76), (1.763, 1.757, 1.731, 1.714, 1.689, 1.672)) + .222 * (y - .51)


def loft(rings, close=True):
    """Сетка через кольца точек одинаковой длины; close закрывает последнее кольцо."""
    n, tris = len(rings[0]), []
    for r in range(len(rings) - 1):
        for i in range(n):
            a, b = r * n + i, r * n + (i + 1) % n
            tris += [(a, b, b + n), (a, b + n, a + n)]
    verts = [p for ring in rings for p in ring]
    if close:
        verts.append(np.mean(rings[-1], axis=0))
        last = (len(rings) - 1) * n
        tris += [(last + i, last + (i + 1) % n, len(verts) - 1) for i in range(n)]
    return verts, tris


def rounded(x0, x1, y0, y1, r, steps=4):
    """Прямоугольник со скруглёнными углами, против часовой стрелки."""
    ring = []
    for cx, cy, start in ((x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180), (x1 - r, y0 + r, 270)):
        for a in np.radians(np.linspace(start, start + 90, steps)):
            ring.append((cx + r * np.cos(a), cy + r * np.sin(a)))
    return ring


def button(node, material, outline, surface, profile, out):
    """Выпуклая деталь на панели: profile это (отступ внутрь, высота над панелью), out это направление наружу по Z."""
    middle = np.mean(outline, axis=0)
    half = np.ptp(outline, axis=0) / 2
    rings = []
    for inset, height in profile:
        k = 1 - inset / half
        ring = [(p - middle) * k + middle for p in np.asarray(outline)]
        rings.append([(x, y, surface(x, y) + height * out) for x, y in ring])
    verts, tris = loft(rings)
    add(node, material, verts, tris if out > 0 else [t[::-1] for t in tris], angle=50)


def bar(material, xs, y0, y1, back, face):
    """Планка поперёк передка от y0 до y1: back и face это глубина задней и лицевой стороны."""
    rings = [[(x, y0, front(x, y0) + back), (x, y1, front(x, y1) + back),
              (x, y1, front(x, y1) + face), (x, y0, front(x, y0) + face)] for x in xs]
    verts, tris = loft(rings, close=False)
    last = len(verts) - 4
    add("Body", material, verts, tris + [(0, 1, 2), (0, 2, 3), (last, last + 2, last + 1), (last, last + 3, last + 2)])


def mirror(x):
    return ((x, 1), (-x, -1))


source, places = read_parts(SOURCE)
parts = []
lamps = []
for part in source:
    node, material, verts, normals, uv, tris = part
    low, high = verts.min(0), verts.max(0)
    if node == "Body":
        inner = min(abs(low[0]), abs(high[0]))
        if low[2] > 1.62 and low[1] > 0.51 and high[1] < 0.71 and inner > 0.5 and high[0] - low[0] > 0.1 and material in (
                "car_chrome", "car_black", "car_lens"):
            lamps.append(part)  # наружная фара пригодится
            continue
        if is_2103_only(material, low, high):
            continue
        if material == "car_chrome" and 0.76 < inner and high[1] < 0.24:
            part[1] = "car_black"  # порог
        part[0] = is_bumper(low, high, material) or node
    parts.append(part)

paint = [p for p in parts if p[1] == "car_paint"]
count = np.cumsum([0] + [len(p[2]) for p in paint])
shell = BVHTree.FromPolygons(np.vstack([p[2] for p in paint]).tolist(),
                             np.vstack([p[5] + c for p, c in zip(paint, count)]).tolist())


def hit(start, direction):
    place = shell.ray_cast(Vector(start), Vector(direction))[0]
    assert place, f"луч из {start} прошёл мимо кузова"
    return place


# прорези под решёткой ВАЗ-2103 закрываем
main = max(paint, key=lambda p: len(p[5]))
points, key = np.unique(np.round(main[2], 4), axis=0, return_inverse=True)
faces = key.ravel()[main[5]]
edges, times = np.unique(np.sort(np.vstack([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]]), axis=1),
                         axis=0, return_counts=True)
rim = points[np.unique(edges[times == 1])]
for sign in (1, -1):
    slot = rim[(rim[:, 2] > 1.7) & (rim[:, 1] > .45) & (rim[:, 1] < .483) & (rim[:, 0] * sign > .004) & (abs(rim[:, 0]) < .32)]
    center = slot.mean(0)
    slot = slot[np.argsort(np.arctan2(slot[:, 1] - center[1], slot[:, 0] - center[0]))]
    fan = [(len(slot), i, (i + 1) % len(slot)) for i in range(len(slot))]
    normal = np.cross((1, 0, 0), (0, 1, .222))
    parts.append(["Body", "car_paint", np.vstack([slot, center]), np.tile(normal / np.linalg.norm(normal), (len(slot) + 1, 1)),
                  np.zeros((len(slot) + 1, 2)), np.array(fan)])

# панель передка с отверстиями под фары и решётку
half, bottom, top = GRILLE
outer = [(-.746, .506), (.746, .506), (.746, .731), (-.746, .731)]
holes = [[(x + .094 * np.cos(a), HEADLIGHT[1] + .094 * np.sin(a)) for a in np.linspace(0, 2 * np.pi, 32, endpoint=False)]
         for x, _ in mirror(HEADLIGHT[0])]
holes.append([(-half, bottom), (half, bottom), (half, top), (-half, top)])
flat, borders = [], []
for loop in [outer] + holes:
    borders.append(list(range(len(flat), len(flat) + len(loop))))
    flat += loop
inside = [(x, y) for x in np.linspace(-.72, .72, 37) for y in (.516, .717)]
flat += inside
verts, _, tris, _, _, _ = delaunay_2d_cdt([Vector(p) for p in flat], [], borders, 2, 1e-6)
add("Body", "car_paint", [(v.x, v.y, front(v.x, v.y) - .004) for v in verts], tris, angle=80)

# решётка: тёмная ниша, частые планки и рамка
xs = np.linspace(-half, half, 17)
bar("car_black", xs, bottom - .004, top + .004, -.04, -.03)
for y in np.linspace(bottom, top, 13)[1:-1]:
    bar("car_chrome", xs, y - .0015, y + .0015, -.02, -.004)
for x in np.linspace(-half, half, 34)[1:-1]:
    bar("car_metal", (x - .0011, x + .0011), bottom, top, -.022, -.011)
bar("car_chrome", xs, bottom - .009, bottom + .002, -.03, .008)
bar("car_chrome", xs, top - .002, top + .009, -.03, .008)
for x, sign in mirror(half):
    bar("car_chrome", sorted((x - .002 * sign, x + .008 * sign)), bottom - .009, top + .009, -.03, .008)

# фары: наружные от ВАЗ-2103, крупнее и ровно посередине передка
for node, material, verts, normals, uv, tris in lamps:
    sign = np.sign(verts[:, 0].mean())
    old = np.array((.602 * sign, .612, 1.69))
    new = np.array((HEADLIGHT[0] * sign, HEADLIGHT[1], 1.709))
    parts.append([node, material, (verts - old) * HEADLIGHT_SCALE + new, normals, uv, tris])

# подфарники под фарами
for x, sign in mirror(.6):
    outline = rounded(x - .058, x + .058, .446, .494, .012)
    button("Body", "car_chrome", outline, lambda a, b: front(a, b) - .008, [(0, -.004), (0, .012), (.005, .014)], 1)
    button("Body", "car_marker", rounded(x - .052, x + .052, .452, .488, .01), lambda a, b: front(a, b) - .008,
           [(0, .01), (0, .02), (.006, .026)], 1)

# задние фонари: сверху поворотник, снизу красный
back = lambda a, b: hit((a, b, -3), (0, 0, 1)).z
for x, sign in mirror(.648):
    steady = back(x, .6)
    plane = lambda a, b: steady
    button("Body", "car_chrome", rounded(x - .053, x + .053, .486, .7, .014), plane, [(0, -.02), (0, .016), (.005, .019)], -1)
    button("Body", "car_tail", rounded(x - .045, x + .045, .494, .616, .01), plane, [(0, .015), (0, .036), (.007, .044)], -1)
    button("Body", "car_amber", rounded(x - .045, x + .045, .624, .692, .01), plane, [(0, .015), (0, .036), (.007, .044)], -1)

# круглый повторитель поворота на крыле
for sign in (1, -1):
    spot = hit((sign * 2, .668, 1.56), (-sign, 0, 0))
    rings = [[(spot.x + sign * h, spot.y + r * np.sin(a), spot.z + r * np.cos(a))
              for a in np.linspace(0, 2 * np.pi, 16, endpoint=False)] for r, h in ((.021, -.01), (.021, .008), (.014, .014))]
    verts, tris = loft(rings)
    add("Body", "car_amber", verts, [t[::-1] for t in tris] if sign > 0 else tris, angle=50)

# наклейка лежит на заднем стекле с зазором 3 мм
glass = [p for p in parts if p[0] == "Glass" and p[2][:, 2].max() < -1.1]
pane = BVHTree.FromPolygons(glass[0][2].tolist(), glass[0][5].tolist())
slope = [pane.ray_cast(Vector((.01, y, -3)), Vector((0, 0, 1)))[0] for y in np.linspace(.87, 1.28, 80)]
slope = [p for p in slope if p]
length = np.r_[0, np.cumsum([(b - a).length for a, b in zip(slope, slope[1:])])]
height = STICKER_WIDTH / STICKER_ASPECT
print(f"стекло по высоте {length[-1]:.3f} м, наклейка {height:.3f} м")
verts, uv, tris, columns, rows = [], [], [], 16, 12
for r in range(rows + 1):
    y = np.interp((length[-1] - height) / 2 + height * r / rows, length, [p.y for p in slope])
    for c in range(columns + 1):
        place, normal, _, _ = pane.ray_cast(Vector(((c / columns - .5) * STICKER_WIDTH, y, -3)), Vector((0, 0, 1)))
        normal = normal if normal.z < 0 else -normal
        verts.append(place + normal * .003)
        uv.append((1 - c / columns, 1 - r / rows))  # снаружи, сзади, левый борт слева
for r in range(rows):
    for c in range(columns):
        a, b = r * (columns + 1) + c, (r + 1) * (columns + 1) + c
        tris += [(a, b + 1, a + 1), (a, b, b + 1)]
add("Glass", "car_sticker", [tuple(v) for v in verts], tris, uv, angle=80)

bpy.ops.wm.read_factory_settings(use_empty=True)
draw_plate(PLATE, PLATE_TEXT)
for bumper in ("BumperFront", "BumperRear"):
    span = np.vstack([p[2] for p in parts if p[0] == bumper])
    middle = (span.min(0) + span.max(0)) / 2
    middle[0] = 0
    places[bumper] = (middle.tolist(), [0, 0, 0, 1])
    for part in parts:
        if part[0] == bumper:
            part[2] = part[2] - middle

for part in parts:
    if part[0] in HINGED:
        part[2] = part[2] - np.float32(places[part[0]][0])

TURN = np.array(((1, 0, 0), (0, 0, -1), (0, 1, 0)))  # из осей игры в оси Blender
for node in dict.fromkeys(p[0] for p in parts):
    mine = [p for p in parts if p[0] == node]
    names = sorted({RENAME.get(p[1], p[1]) for p in mine})
    start = np.cumsum([0] + [len(p[2]) for p in mine])
    mesh = bpy.data.meshes.new(node)
    tris = np.vstack([p[5] + s for p, s in zip(mine, start)])
    mesh.from_pydata((np.vstack([p[2] for p in mine]) @ TURN.T).tolist(), [], tris.tolist())
    for name in names:
        mesh.materials.append(bpy.data.materials.get(name) or bpy.data.materials.new(name))
    mesh.polygons.foreach_set("material_index", np.repeat([names.index(RENAME.get(p[1], p[1])) for p in mine],
                                                          [len(p[5]) for p in mine]))
    if node == "Glass" or node.startswith("Plate"):
        coords = np.vstack([p[4] for p in mine])[tris.ravel()] * (1, -1) + (0, 1)
        mesh.uv_layers.new(name="UVMap").data.foreach_set("uv", coords.ravel())
    mesh.normals_split_custom_set_from_vertices((np.vstack([p[3] for p in mine]) @ TURN.T).tolist())
    thing = bpy.data.objects.new(node, mesh)
    place, (x, y, z, w) = places[node]
    thing.matrix_world = Matrix.Translation(TURN @ place) @ Quaternion((w, x, -z, y)).to_matrix().to_4x4()
    bpy.context.scene.collection.objects.link(thing)
    print(node, len(tris), names)
OUT.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_yup=True, export_apply=False, export_materials="EXPORT")
fix(OUT)
