"""Делает модель ВАЗ-2114 для игры из бесплатной модели ВАЗ-2108 автора CristianMFQ (CC BY 4.0).

Запуск из корня проекта (pip install numpy scipy pillow bpy):
    python tools/models/build_car_2114.py raw_data/vaz2108.glb
Исходник: https://sketchfab.com/3d-models/8fea11575f0845fa99e7db14ecb23fe2, формат glTF (.glb).
Что меняется: пять дверей, передок 2114 с узкими фарами, бамперы в цвет кузова, молдинги, спойлер со
стоп-сигналом, номера, общие материалы, колёса и руль отдельными узлами, треугольников в 12 раз меньше.
Результат: assets/models/car_2114/car_2114.glb и assets/textures/car_plate_2114.png.
В файле нос машины смотрит по +Z, левый борт по +X, начало координат на земле между осями.
"""
import sys
from pathlib import Path

import bpy
import bmesh  # есть только после bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

from car_plate import draw_plate

OUT = Path("assets/models/car_2114/car_2114.glb")
PLATE = Path("assets/textures/car_plate_2114.png")
PLATE_TEXT = "АН 2114 ЯБ"  # вымышленный номер: буквы Я и Б на украинских номерах не бывает

# Исходник: нос по -Y, верх по +Z, метры. Оси колёс и земля измерены по шинам.
FRONT, REAR, HUB, GROUND = -1.334, 1.163, -0.42, -0.713
K = 2.46 / (REAR - FRONT)  # паспортная колёсная база, м

# Номер объекта исходника -> материал игры и доля треугольников, которая остаётся
PARTS = {
    35: ("car_seat", .5), 37: ("car_trim", .35), 39: ("car_paint_2114", .6), 41: ("car_black", .4),
    43: ("car_paint_2114", .3), 45: ("car_black", .25), 47: ("car_metal", .4), 51: ("car_black", .35),
    53: ("car_black", .4), 55: ("car_seat", .8), 57: ("car_black", 1), 64: ("car_black", 1),
    66: ("car_headliner", .5), 68: ("car_trim", .35), 70: ("car_paint_2114", .7), 71: ("car_black", 1),
    73: ("car_paint_2114", 1), 75: ("car_amber", .4), 76: ("car_tail", 1), 77: ("car_lens", 1),
    82: ("car_black", .7), 83: ("car_chrome", 1), 85: ("car_paint_2114", .6), 87: ("car_amber", .3),
    90: ("car_glass", .25), 92: ("car_black", .3), 94: ("car_black", 1),
}
WHEEL = {14: ("car_tire", .05), 9: ("car_rim", .4), 11: ("car_metal", 1)}  # берём одно переднее левое колесо
WARPED = {39, 41, 43, 45, 51, 53, 68, 90, 92}
PAINT = "car_paint_2114"

groups = {}  # узел -> материал -> список (вершины, треугольники)


def put(node, name, verts, tris):
    groups.setdefault(node, {}).setdefault(name, []).append((np.asarray(verts, float), np.asarray(tris, int)))


def read(number, keep, choose=None):
    """Часть исходника: вершины в координатах исходника и треугольники, лишние убраны."""
    thing = bpy.data.objects[f"Object_{number}"]
    mesh = bmesh.new()
    mesh.from_mesh(thing.data)
    mesh.transform(thing.matrix_world)
    bmesh.ops.remove_doubles(mesh, verts=mesh.verts, dist=1e-5)
    if choose:
        bad = [v for v in mesh.verts if not choose(v.co)]
        bmesh.ops.delete(mesh, geom=bad, context="VERTS")
    bmesh.ops.triangulate(mesh, faces=mesh.faces)
    data = bpy.data.meshes.new("part")
    mesh.to_mesh(data)
    mesh.free()
    if keep < 1:
        part = bpy.data.objects.new("part", data)
        bpy.context.scene.collection.objects.link(part)
        change = part.modifiers.new("less", "DECIMATE")
        change.ratio = keep
        data = bpy.data.meshes.new_from_object(part.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bpy.data.objects.remove(part)
    verts = np.array([v.co[:] for v in data.vertices]).reshape(-1, 3)
    tris = np.array([f.vertices[:] for f in data.polygons]).reshape(-1, 3)
    return verts, tris


def to_five_doors(verts):
    """У 2108 одна длинная дверь. Сдвигаем её край и стойку вперёд: за ними встаёт задняя дверь."""
    moved = np.interp(verts[:, 1], [-5, -.5, .36, .58, .86, 5], [-5, -.5, .03, .21, .86, 5])
    out = verts.copy()
    side = np.abs(verts[:, 0]) > .5
    out[side, 1] = moved[side]
    return out


def strip(rows):
    """Полоса из рядов точек одинаковой длины."""
    rows = np.asarray(rows, float)
    n, m = rows.shape[:2]
    at = np.arange(n * m).reshape(n, m)
    a, b, c, d = at[:-1, :-1].ravel(), at[:-1, 1:].ravel(), at[1:, 1:].ravel(), at[1:, :-1].ravel()
    return rows.reshape(-1, 3), np.concatenate([np.c_[a, b, c], np.c_[a, c, d]])


def facing(verts, tris, way):
    """Разворачивает треугольники лицом в сторону way."""
    normal = np.cross(verts[tris[:, 1]] - verts[tris[:, 0]], verts[tris[:, 2]] - verts[tris[:, 0]]).sum(0)
    return tris if normal @ np.asarray(way, float) > 0 else tris[:, ::-1]


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=sys.argv[1])
skin = []  # кузов и стёкла, по ним ложатся молдинги и щели дверей
for number, (name, keep) in PARTS.items():
    verts, tris = read(number, keep)
    if number in WARPED:
        verts = to_five_doors(verts)
    if number in (39, 43, 70, 90, 92):
        skin.append((verts, tris))
    if number == 85:  # бамперы в цвет кузова, а подкрылки рядом с ними чёрные
        links = coo_matrix((np.ones(len(tris) * 2), (np.r_[tris[:, 0], tris[:, 1]], np.r_[tris[:, 1], tris[:, 2]])), (len(verts),) * 2)
        piece = connected_components(links, False)[1]
        outer = [p for p in range(piece.max() + 1) if np.abs(verts[piece == p, 0]).min() > .5]
        arch = np.isin(piece[tris[:, 0]], outer)
        put("Body", "car_black", verts, tris[arch])
        tris = tris[~arch]
    put("SteeringWheel" if number == 64 else "Glass" if name == "car_glass" else "Body", name, verts, tris)

near = lambda p: p.x > .58 and abs(p.y - FRONT) < .31 and abs(p.z - HUB) < .31
for number, (name, keep) in WHEEL.items():
    put("WheelFL", name, *read(number, keep, near))

count, verts, tris = 0, [], []
for v, t in skin:
    verts.append(v)
    tris.append(t + count)
    count += len(v)
tree = BVHTree.FromPolygons(np.vstack(verts).tolist(), np.vstack(tris).tolist())
source = [read(n, 1) for n in (59, 60)]  # старые фары задают форму передка
lamps = BVHTree.FromPolygons(np.vstack([source[0][0], source[1][0]]).tolist(),
                             np.vstack([source[0][1], source[1][1] + len(source[0][0])]).tolist())


def side_x(y, z):
    hit = tree.ray_cast(Vector((1.5, y, z)), Vector((-1, 0, 0)))[0]
    return hit.x if hit else None


def ribbon(name, line, profile, node="Body"):
    """Полоса по боку машины вдоль line (y, z). profile: сдвиг поперёк и высота над кузовом."""
    line = np.asarray(line, float)
    path = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
    at = np.linspace(0, path[-1], max(int(path[-1] / .03), 2))
    points = np.c_[np.interp(at, path, line[:, 0]), np.interp(at, path, line[:, 1])]
    along = np.gradient(points, axis=0)
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    rows = []
    for p, t in zip(points, along):
        row = []
        for across, up in profile:
            y, z = p + np.array([-t[1], t[0]]) * across
            x = side_x(y, z)
            if x is None:
                break
            row.append((x + up, y, z))
        if len(row) == len(profile):
            rows.append(row)
    verts, tris = strip(rows)
    for side in (1, -1):
        v = verts * (side, 1, 1)
        put(node, name, v, facing(v, tris, (side, 0, 0)))


SEAM = [(-.004, .0015), (.004, .0015)]
# задняя дверь: щель от окна вниз вокруг арки, стойка за ней, ручка
ribbon("car_black", [(1.02, .19), (.99, .02), (.86, -.14), (.80, -.28), (.80, -.395)], SEAM)
ribbon("car_black", [(.98, .19), (.87, .53)], [(-.028, .004), (.028, .004)])
handle = next(v for v, t in groups["Body"]["car_black"] if 1000 > len(v) and abs(np.ptp(v[:, 0]) - 1.64) < .05 and np.ptp(v[:, 2]) < .05)
index = next(i for i, (v, t) in enumerate(groups["Body"]["car_black"]) if v is handle)
copy = handle.copy()
copy[:, 1] += .80 - handle[:, 1].mean()
shift = side_x(.80, .085) - side_x(float(handle[:, 1].mean()), .085)
copy[:, 0] += np.sign(copy[:, 0]) * shift
put("Body", "car_black", copy, groups["Body"]["car_black"][index][1])
# широкий молдинг в цвет кузова и накладка на порог
for start, end in ((-.98, .09), (.115, .77)):
    ribbon(PAINT, [(start, -.215), (end, -.215)], [(-.046, -.002), (-.036, .013), (.036, .013), (.046, -.002)])
    ribbon("car_black", [(start, -.174), (end, -.174)], [(-.004, .002), (.004, .002)])
ribbon(PAINT, [(-.98, -.395), (.80, -.395)], [(-.045, .016), (.02, .016), (.035, -.002)])


# передок: общая кривая поверхность y(x, z), на ней фары, решётка и кузов
def front_y(x, z):
    hit = None
    for _ in range(12):
        hit = lamps.ray_cast(Vector((abs(x), -3, min(max(z, -.08), .055))), Vector((0, 1, 0)))[0]
        if hit or abs(x) < .1:
            break
        x = abs(x) + .012 if abs(x) < .5 else abs(x) - .012
    return hit.y if hit else None


knots = np.array([(x, front_y(x, 0)) for x in np.linspace(.36, .72, 19) if front_y(x, 0)])
curve = np.polyfit(np.r_[knots[:, 0], -knots[:, 0], [0] * 6], np.r_[knots[:, 1], knots[:, 1], [-2.005] * 6], 4)
lean = np.mean([(front_y(x, .05) - front_y(x, -.07)) / .12 for x in (.4, .5, .6)])


def patch(name, left, right, low, high, depth, steps=14, node="Body"):
    """Кусок передка между кривыми low(x) и high(x), depth вперёд в метрах."""
    for side in (1, -1):
        rows = [[(side * x, np.polyval(curve, x) + lean * z - depth, z)
                 for z in np.linspace(low(x), high(x), 4)] for x in np.linspace(left, right, steps)]
        verts, tris = strip(rows)
        put(node, name, verts, facing(verts, tris, (0, -1, 0)))


BOTTOM, TOP = -.10, .078
bend = lambda *p: (lambda x: float(np.interp(x, [a for a, _ in p], [b for _, b in p])))
flat = lambda z: (lambda x: z)
lamp_low = bend((.29, .012), (.34, -.022), (.42, -.050), (.52, -.066), (.735, -.072))
lamp_high = bend((.29, .046), (.50, .056), (.735, .050))
patch(PAINT, .29, .742, flat(BOTTOM), lamp_low, 0)
patch(PAINT, .29, .742, lamp_high, flat(TOP), 0)
patch("car_black", .288, .738, lambda x: lamp_low(x) - .004, lambda x: lamp_high(x) + .004, -.022)
patch("car_chrome", .33, .655, lambda x: lamp_low(x) + .008, lambda x: lamp_high(x) - .008, -.016)
patch("car_amber", .665, .735, lambda x: lamp_low(x) + .004, lambda x: lamp_high(x) - .004, -.010, 4)
patch("car_lens", .29, .742, lamp_low, lamp_high, .003)
grille = lambda x: -.022 + .010 * x
patch(PAINT, 0, .29, flat(BOTTOM), grille, 0)
patch(PAINT, 0, .29, flat(.040), flat(TOP), .002)
patch("car_black", 0, .29, lambda x: grille(x) - .004, flat(.044), -.030)
patch(PAINT, 0, .285, flat(.004), flat(.014), -.004)
# эмблема-овал
t = np.linspace(0, 2 * np.pi, 24, endpoint=False)
oval = [(.045 * np.cos(a), np.polyval(curve, 0) + lean * .009 - .006, .009 + .022 * np.sin(a)) for a in t]
put("Body", "car_chrome", oval, [(0, i, i + 1) if i < 23 else (0, 1, 2) for i in range(1, 24)])


def box(name, low, high):
    corners = np.array([(x, y, z) for x in (low[0], high[0]) for y in (low[1], high[1]) for z in (low[2], high[2])])
    quads = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    for quad in quads:  # у каждой грани свои вершины, чтобы рёбра были острыми
        tris = np.array([(0, 1, 2), (0, 2, 3)])
        verts = corners[list(quad)]
        put("Body", name, verts, facing(verts, tris, verts.mean(0) - corners.mean(0)))


box("car_black", (-.52, -1.93, -.36), (.52, -1.90, -.17))  # темнота за решёткой бампера
# спойлер над задним стеклом и третий стоп-сигнал
back = [(1.10, .600), (1.27, .600), (1.285, .588), (1.27, .574), (1.14, .560)]
for side in (1, -1):
    rows = [[(side * x, y - .05 * (x / .55) ** 2, z - .030 * (x / .55) ** 2) for y, z in back] for x in np.linspace(0, .55, 9)]
    verts, tris = strip(rows)
    put("Body", PAINT, verts, facing(verts, tris, (0, 0, 1)))
box("car_tail", (-.14, 1.275, .577), (.14, 1.292, .594))

# --- запись ---

MIDDLE = (FRONT + REAR) / 2
to_game = lambda v: (v - (0, MIDDLE, GROUND)) * K


def material(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


for thing in list(bpy.data.objects):
    bpy.data.objects.remove(thing)


def build(node, parts):
    mesh = bmesh.new()
    data = bpy.data.meshes.new(node)
    for slot, name in enumerate(sorted(parts)):
        data.materials.append(material(name))
        for verts, tris in parts[name]:
            made = [mesh.verts.new(v) for v in to_game(verts).tolist()]
            for tri in tris.tolist():
                if len(set(tri)) == 3:
                    try:
                        face = mesh.faces.new([made[i] for i in tri])
                    except ValueError:
                        continue  # такой треугольник уже есть
                    face.material_index = slot
                    face.smooth = True
    frame = Matrix.Identity(4)
    if node.startswith("Wheel"):
        frame = Matrix.Translation(to_game(np.array([.687, FRONT, HUB])).tolist())
    elif node == "SteeringWheel":
        wheel = max((v for v, _ in parts["car_black"]), key=len)
        points = to_game(wheel)
        centre = points.mean(0)
        far = np.linalg.norm(points - centre, axis=1)
        points = points[far > .75 * far.max()]
        centre = (points.min(0) + points.max(0)) / 2
        axis = Vector(np.linalg.svd(points - points.mean(0), full_matrices=False)[2][2].tolist())
        axis = axis if axis.z > 0 else -axis  # ось смотрит вверх, на водителя
        side = Vector((1, 0, 0))
        up = axis.cross(side).normalized()
        frame = Matrix.Translation(centre.tolist()) @ Matrix((side, up, axis)).transposed().to_4x4()
        print("руль", centre, "радиус", np.ptp(points[:, 0]) / 2, "ось", axis)
    mesh.transform(frame.inverted())
    bmesh.ops.delete(mesh, geom=[v for v in mesh.verts if not v.link_faces], context="VERTS")
    mesh.to_mesh(data)
    data.set_sharp_from_angle(angle=np.radians(38))
    thing = bpy.data.objects.new(node, data)
    thing.matrix_world = frame
    bpy.context.scene.collection.objects.link(thing)
    print(node, len(data.polygons), sorted(parts))
    return thing


things = {node: build(node, parts) for node, parts in groups.items()}
right = things["WheelFL"].data.copy()  # справа то же колесо, но развёрнутое наружу
right.transform(Matrix.Rotation(np.pi, 4, "Z"))
for end, axle in (("F", FRONT), ("R", REAR)):
    for side, x, mesh in (("L", .687, things["WheelFL"].data), ("R", -.687, right)):
        if end + side != "FL":
            wheel = bpy.data.objects.new(f"Wheel{end}{side}", mesh)
            wheel.matrix_world = Matrix.Translation(to_game(np.array([x, axle, HUB])).tolist())
            bpy.context.scene.collection.objects.link(wheel)


def add_plate(name, y, z, front, tilt):
    """Тонкая пластина с номером: y и z в координатах игры, tilt наклон лица вверх, рад."""
    w, h, t = .26, .056, .002
    corners = [(-w, -t, -h), (w, -t, -h), (w, -t, h), (-w, -t, h), (-w, t, -h), (w, t, -h), (w, t, h), (-w, t, h)]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(corners, [], [(0, 1, 2, 3), (5, 4, 7, 6), (4, 0, 3, 7), (1, 5, 6, 2), (3, 2, 6, 7), (4, 5, 1, 0)])
    uv = mesh.uv_layers.new(name="UVMap")
    for loop, at in zip(range(4), ((0, 0), (1, 0), (1, 1), (0, 1))):
        uv.data[loop].uv = at
    for title in ("car_plate_2114", "car_metal"):
        mesh.materials.append(material(title))
    for face in list(mesh.polygons)[1:]:
        face.material_index = 1
    thing = bpy.data.objects.new(name, mesh)
    turn = Matrix.Identity(4) if front else Matrix.Rotation(np.pi, 4, "Z")
    thing.matrix_world = Matrix.Translation((0, y, z)) @ turn @ Matrix.Rotation(-tilt, 4, "X")
    bpy.context.scene.collection.objects.link(thing)


place = lambda y, z: to_game(np.array([0, y, z]))[1:]
draw_plate(PLATE, PLATE_TEXT)
add_plate("PlateFront", *place(-2.118, -.165), True, 0)
add_plate("PlateRear", *place(1.845, -.07), False, .12)
OUT.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_yup=True, export_apply=False, export_materials="EXPORT")
