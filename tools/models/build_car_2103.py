"""Готовит модель ВАЗ-2103 для игры из бесплатной модели assg709 (CC BY 4.0).

Запуск из корня проекта (pip install numpy scipy pillow bpy):
    python tools/models/build_car_2103.py raw_data/vaz2103.glb
Исходник: https://sketchfab.com/3d-models/0afaec0b8352486b836e921c77381859, формат glTF (.glb).
Что меняется: настоящий размер, общие материалы вместо 78 исходных, колёса и руль отдельными узлами,
цвет фонарей, без шторок сзади, украинский номер.
Результат: assets/models/car_2103/car_2103.glb и assets/textures/car_plate.png.
В файле нос машины смотрит по +Z, левый борт по +X, начало координат на земле между осями.
"""
import json
import struct
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

from car_plate import draw_plate
from fix_wheel_caps import fix

OUT = Path("assets/models/car_2103/car_2103.glb")
PLATE = Path("assets/textures/car_plate.png")
PLATE_TEXT = "АН 2103 СТ"  # вымышленный номер; АН это код Донецкой области

# Исходник в миллиметрах с завышенным размером: нос по +Y, верх по +Z.
WHEELBASE = 2.424  # паспортная колёсная база ВАЗ-2103, м
AXLES = (1682.0, -1013.7)
HUB_Z, GROUND_Z, MIDDLE_X = 1101.9, 758.1, 19.0
K = WHEELBASE / (AXLES[0] - AXLES[1])
MIDDLE_Y = sum(AXLES) / 2

# Номер исходного объекта -> материал игры. Остальное получает car_metal.
MATERIALS = {
    "car_paint": [79],
    "car_chrome": [4, 5, 8, 21, 22, 30, 50, 60, 65, 66, 69, 70, 71],
    "car_rim": [57, 58, 61],
    "car_tire": [52, 53, 54, 55, 56],
    "car_black": [2, 6, 7, 11, 13, 14, 15, 17, 18, 28, 29, 48, 62, 63, 64, 67, 68, 74, 78],
    "car_seat": [31],
    "car_trim": [72],
    "car_headliner": [24, 25, 26, 27],
    "car_carpet": [32, 75],
    "car_gauge": [12, 19, 20],
    "car_lens": [73],
    "car_amber": [9],
    "car_tail": [10],
    "car_glass": [51],
}
MATERIAL_OF = {number: name for name, numbers in MATERIALS.items() for number in numbers}
SKIP = {16, 49}  # лишние стёкла приборов и шторки на заднем стекле
STEERING = {2, 50}
ROUND = {52, 53, 54, 55, 57, 58, 60, 61}  # всё, что в колесе крутится


def read_source(path):
    """Отдаёт части исходника: номер объекта, вершины, нормали, треугольники, номер куска у каждого."""
    data = Path(path).read_bytes()
    size = struct.unpack("<I", data[12:16])[0]
    gltf, blob = json.loads(data[20:20 + size]), data[28 + size:]

    def accessor(index):
        a = gltf["accessors"][index]
        view = gltf["bufferViews"][a["bufferView"]]
        kind = {5126: "<f4", 5125: "<u4", 5123: "<u2"}[a["componentType"]]
        width, item = {"SCALAR": 1, "VEC3": 3}[a["type"]], int(kind[2])
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        stride = view.get("byteStride", width * item)
        return np.ndarray((a["count"], width), kind, blob, start, (stride, item)).copy()

    def walk(index, parent):
        node = gltf["nodes"][index]
        world = parent @ (np.array(node["matrix"]).reshape(4, 4).T if "matrix" in node else np.eye(4))
        if "mesh" in node:
            part = gltf["meshes"][node["mesh"]]["primitives"][0]
            verts = accessor(part["attributes"]["POSITION"]) @ world[:3, :3].T + world[:3, 3]
            normals = accessor(part["attributes"]["NORMAL"]) @ np.linalg.inv(world[:3, :3])
            verts, normals = (v[:, [0, 2, 1]] * (1, -1, 1) for v in (verts, normals))  # верх из Y в Z
            normals /= np.linalg.norm(normals, axis=1, keepdims=True) + 1e-12
            tris = accessor(part["indices"]).reshape(-1, 3).astype(int)
            key = np.unique(np.round(verts, 2), axis=0, return_inverse=True)[1].ravel()
            k = key[tris]
            links = coo_matrix((np.ones(len(k) * 2), (np.r_[k[:, 0], k[:, 1]], np.r_[k[:, 1], k[:, 2]])),
                               (key.max() + 1,) * 2)
            yield int(node["name"].split("_")[1]), verts, normals, tris, connected_components(links, False)[1][k[:, 0]]
        for child in node.get("children", []):
            yield from walk(child, world)

    for root in gltf["scenes"][0]["nodes"]:
        yield from walk(root, np.eye(4))


def choose_material(number, low, high, center):
    """Материал куска. В исходнике хром, обивка и фонари часто слиты в один белый объект."""
    side = abs(center[0] - MIDDLE_X)
    if number == 12 and low[2] > 1900:
        return "car_chrome"  # зеркало в салоне
    if number == 70 and side < 15 and low[1] > 2290 and low[2] > 1400 and high[2] > 1500:
        return "car_badge"
    if number in (70, 71):
        if low[2] < 800 and high[1] < -1400:
            return "car_black"  # брызговики
        if 1000 < center[2] < 1130 and high[1] < -1400:
            return "car_black"
        if 715 < side < 790 and -950 < low[1] and high[1] < 1090 and high[2] < 1620 and high[2] - low[2] > 60:
            return "car_trim"  # верх дверной обивки
        if 715 < side < 790 and 1600 < low[2] and high[2] < 1745 and high[1] - low[1] > 600:
            return "car_black"  # верхняя накладка двери изнутри
        if side < 750 and 1030 < center[1] < 1070 and 1570 < center[2] < 1800:
            return "car_black"  # решётки и клавиши на панели
        if side > 820 and 2040 < low[1] < 2100 and 1490 < low[2] < 1525:
            return "car_amber"  # боковые повторители
        if high[1] < -2040 and low[2] > 1340 and high[2] < 1425 and 390 < side < 740:
            return "rear_lamp"
    if number == 30 and high[2] < 1320:
        return "car_amber"
    if number == 73 and center[1] < 0:
        return "car_tail"
    return MATERIAL_OF.get(number, "car_metal")


def wheel_of(number, low, high, center):
    for end, axle in zip("FR", AXLES):
        far = np.abs(np.array([low[1] - axle, high[1] - axle, low[2] - HUB_Z, high[2] - HUB_Z])).max()
        coaxial = np.hypot(center[1] - axle, center[2] - HUB_Z) < 6
        if far < 350 and abs(center[0] - MIDDLE_X) > 560 and (number in ROUND or coaxial):
            return f"Wheel{end}{'L' if center[0] < MIDDLE_X else 'R'}"
    return None


def panel_of(material, low, high):
    """Что отваливается при ударе: капот, багажник, бамперы. Границы куска в метрах: нос по +Z, верх по +Y."""
    wide = high[0] - low[0]
    if material == "car_paint" and wide > 1.2 and low[1] > .69:
        if low[2] > .85:
            return "Hood"
        if high[2] < -1.5:
            return "Trunk"
    if material == "car_chrome" and low[2] < -2.15 and low[1] > .71 and high[1] < .8 and abs(low[0]) < .68:
        return "Trunk"  # надпись на крышке
    bar = material == "car_chrome" and wide > .7  # половина самой балки, она загибается за угол
    if material in ("car_chrome", "car_black", "car_metal") and low[1] > .25 and high[1] < .505:
        if low[2] > (1.55 if bar else 1.66):
            return "BumperFront"
        if high[2] < (-1.8 if bar else -2.0):
            return "BumperRear"
    return None


def to_game(points):
    """Миллиметры исходника в метры. В Blender нос по -Y, после экспорта в glTF это +Z."""
    return (points - (MIDDLE_X, MIDDLE_Y, GROUND_Z)) * (-K, -K, K)


groups = {}  # узел -> материал -> список (вершины, нормали, треугольники)
for number, verts, normals, tris, island in read_source(sys.argv[1]):
    if number in SKIP:
        continue
    for i in range(island.max() + 1):
        part = tris[island == i]
        points = verts[part].reshape(-1, 3)
        low, high = points.min(0), points.max(0)
        center = (low + high) / 2
        if number == 74 and low[2] > 2130 and high[1] < -870 and high[0] - low[0] > 500:
            continue  # карниз шторок
        if low[2] > 2120 and center[1] < -850 and (high - low).max() < 70:
            continue  # кольца шторок
        material = choose_material(number, low, high, center)
        node = "SteeringWheel" if number in STEERING else wheel_of(number, low, high, center) or "Body"
        if material == "car_glass":
            node = "Glass"
        if node == "Body":
            box = to_game(points)[:, [0, 2, 1]] * (1, 1, -1)
            node = panel_of(material, box.min(0), box.max(0)) or node
        pieces = [(material, part)]
        if material == "rear_lamp":  # снаружи поворотник, внутри белый фонарь заднего хода
            outer = np.abs(verts[part].mean(1)[:, 0] - MIDDLE_X) > 565
            pieces = [("car_amber", part[outer]), ("car_lens", part[~outer])]
        for name, faces in pieces:
            if len(faces):
                used, index = np.unique(faces, return_inverse=True)
                groups.setdefault(node, {}).setdefault(name, []).append(
                    (to_game(verts[used]), normals[used] * (-1, -1, 1), index.reshape(-1, 3)))

bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


def build(node, parts):
    verts, normals, faces, slots, count = [], [], [], [], 0
    names = sorted(parts)
    for slot, name in enumerate(names):
        for v, n, f in parts[name]:
            verts.append(v)
            normals.append(n)
            faces.append(f + count)
            slots += [slot] * len(f)
            count += len(v)
    verts, normals, faces = np.vstack(verts), np.vstack(normals), np.vstack(faces)
    frame = Matrix.Identity(4)
    if node.startswith("Wheel"):
        tire = np.vstack([v for v, _, _ in parts["car_tire"]])
        frame = Matrix.Translation(Vector(((tire.min(0) + tire.max(0)) / 2).tolist()))
    elif node in ("Hood", "Trunk"):  # начало координат на петлях: у стекла
        sheet = max((v for v, _, _ in parts["car_paint"]), key=len)
        hinge = sheet[:, 1].max() if node == "Hood" else sheet[:, 1].min()
        frame = Matrix.Translation(Vector((0, float(hinge), float(sheet[:, 2].max()))))
    elif node == "SteeringWheel":
        rim = max((v for v, _, _ in parts["car_black"]), key=lambda v: np.ptp(v[:, 0]))
        middle = (rim.min(0) + rim.max(0)) / 2
        axis = Vector(np.linalg.svd(rim - rim.mean(0), full_matrices=False)[2][2].tolist())
        axis = axis if axis.z > 0 else -axis  # ось смотрит вверх, на водителя
        side = Vector((1, 0, 0))
        up = axis.cross(side).normalized()
        frame = Matrix.Translation(Vector(middle.tolist())) @ Matrix((side, up, axis)).transposed().to_4x4()
    turn = np.array(frame.to_3x3())
    verts = (verts - np.array(frame.translation)) @ turn
    normals = normals @ turn
    mesh = bpy.data.meshes.new(node)
    mesh.from_pydata(verts.tolist(), [], faces.tolist())
    for name in names:
        mesh.materials.append(material(name))
    mesh.polygons.foreach_set("material_index", slots)
    mesh.normals_split_custom_set_from_vertices(normals.tolist())
    thing = bpy.data.objects.new(node, mesh)
    thing.matrix_world = frame
    bpy.context.scene.collection.objects.link(thing)
    print(node, len(faces), names)


for node, parts in groups.items():
    build(node, parts)


def add_plate(name, y, z, front, tilt):
    """Тонкая пластина с номером: y вперёд от середины базы, z высота, tilt наклон лица вверх, рад."""
    w, h, t = .26, .056, .002
    corners = [(-w, -t, -h), (w, -t, -h), (w, -t, h), (-w, -t, h), (-w, t, -h), (w, t, -h), (w, t, h), (-w, t, h)]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(corners, [], [(0, 1, 2, 3), (5, 4, 7, 6), (4, 0, 3, 7), (1, 5, 6, 2), (3, 2, 6, 7), (4, 5, 1, 0)])
    uv = mesh.uv_layers.new(name="UVMap")
    for loop, at in zip(range(4), ((0, 0), (1, 0), (1, 1), (0, 1))):
        uv.data[loop].uv = at
    for title in ("car_plate", "car_metal"):
        mesh.materials.append(material(title))
    for face in list(mesh.polygons)[1:]:
        face.material_index = 1
    thing = bpy.data.objects.new(name, mesh)
    turn = Matrix.Identity(4) if front else Matrix.Rotation(np.pi, 4, "Z")
    thing.matrix_world = Matrix.Translation((0, -y, z)) @ turn @ Matrix.Rotation(-tilt, 4, "X")
    bpy.context.scene.collection.objects.link(thing)


draw_plate(PLATE, PLATE_TEXT)
add_plate("PlateFront", (2339 - MIDDLE_Y) * K + .008, (1174 - GROUND_Z) * K, True, 0)
add_plate("PlateRear", (-2080 - MIDDLE_Y) * K - .012, (1400 - GROUND_Z) * K, False, .1)
OUT.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_yup=True, export_apply=False, export_materials="EXPORT")
fix(OUT)
