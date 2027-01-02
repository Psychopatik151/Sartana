"""Шаг 3 рельефа: сдвигает по высоте предметы в сценах world/*.tscn, дома на фоне и покрытия улицы.

Меняются только числа высоты, ручные правки мест и поворотов остаются. Меши и наборы копий в .res правит apply_terrain.gd.
Запуск из корня проекта: python tools/relief/apply_scenes.py
"""
import json
import re
import struct
from pathlib import Path

import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

HALF = 2048
DELTA = np.fromfile("raw_data/relief/delta.f32", "<f4").reshape(4096, 4096)
CALM = gaussian_filter(DELTA, 6)  # для газовой трубы: она не повторяет каждый бугор
MAIN = Path("world/main.tscn")
SKIP = {"Sun", "FlyCamera", "ДомаНаФоне"}
EXTRA = ["world/npc_night.tscn", "world/village_lamps.tscn"]  # эти сцены ставит на карту scripts/main.gd
KEY = re.compile(r'(\w+)=("[^"]*"|\w+\("[^"]*"\)|[^\s\]]+)')


def lift(x, z, field=DELTA):
    return map_coordinates(field, [np.atleast_1d(z) + HALF, np.atleast_1d(x) + HALF], order=1, mode="nearest")


def fmt(v):
    return re.sub(r"\.?0+$", "", f"{v:.4f}") or "0"


def shift_scene(path, placed):
    """placed: эта сцена уже сдвинута целиком из main.tscn."""
    lines = path.read_text(encoding="utf-8").split("\n")
    nested, moved, node = set(), 0, None  # nested: внутренности сдвинутых и вложенных сцен
    resources = dict(re.findall(r'^\[ext_resource [^\]]*path="([^"]+)" id="([^"]+)"', "\n".join(lines), re.M))
    resources = {v: k for k, v in resources.items()}
    used = []
    for i, line in enumerate(lines):
        if line.startswith("["):
            node = None
            if line.startswith("[node "):
                keys = {k: v.strip('"') for k, v in KEY.findall(line)}
                parent = keys.get("parent")
                full = keys["name"] if parent in (None, ".") else parent + "/" + keys["name"]
                if parent is None:
                    full = "."
                up = [] if parent is None else ["."] + ["/".join(parent.split("/")[:k + 1]) for k in range(len(parent.split("/")))]
                if any(u in nested for u in up) or (placed and True):
                    nested.add(full)
                    continue
                node = [full, keys]
                if "instance" in keys:
                    source = resources.get(re.search(r'"(.+)"', keys["instance"]).group(1), "")
                    used.append([source, False])
                    if not (source.startswith("res://world/") and path == MAIN):
                        nested.add(full)
            continue
        if not node or node[1]["name"] in SKIP:
            continue
        found = re.match(r"(transform = Transform3D\(|position = Vector3\()(.*)\)$", line)
        if not found:
            continue
        v = [t.strip() for t in found.group(2).split(",")]
        x, y, z = (float(t) for t in v[-3:])
        if node[1].get("type") == "MultiMeshInstance3D":
            continue  # копии сдвигает apply_terrain.gd, каждую отдельно
        nested.add(node[0])
        if "instance" in node[1]:
            used[-1][1] = True
        d = float(lift(x, z)[0])
        if abs(d) >= .002:
            v[-2] = fmt(y + d)
            lines[i] = found.group(1) + ", ".join(v) + ")"
            moved += 1
    path.write_text("\n".join(lines), encoding="utf-8", newline="\n")
    return moved, used


def components(faces, count, points):
    """Номера отдельных кусков сетки; совпадающие вершины считаются одной."""
    _, same = np.unique(np.round(points, 3), axis=0, return_inverse=True)
    same = same.ravel()
    f = same[faces]
    a, b = np.r_[f[:, 0], f[:, 1]], np.r_[f[:, 1], f[:, 2]]
    _, part = connected_components(coo_matrix((np.ones(len(a)), (a, b)), shape=(same.max() + 1,) * 2), directed=False)
    return part[same]


def lift_houses(parts):
    """Дом на фоне собран из стен, крыши и окон в разных сетках. Всё, что стоит рядом, поднимается вместе,
    цоколь уходит в землю на 0,95 м, как у самой модели."""
    boxes, owner = [], []
    for p, x, z, piece, _ in parts:
        for k in range(piece.max() + 1):
            at = piece == k
            boxes.append((x[at].min(), z[at].min(), x[at].max(), z[at].max()))
            owner.append(len(boxes) - 1)
    b = np.array(boxes)
    touch = (b[:, None, 0] < b[None, :, 2] + .05) & (b[None, :, 0] < b[:, None, 2] + .05) \
        & (b[:, None, 1] < b[None, :, 3] + .05) & (b[None, :, 1] < b[:, None, 3] + .05)
    count, house = connected_components(coo_matrix(touch), directed=False)
    at = 0
    vertex = []
    for p, x, z, piece, _ in parts:
        vertex.append(house[at + piece])
        at += piece.max() + 1
    px, py, pz = (np.concatenate(v) for v in zip(*[(x, p[:, 1], z) for p, x, z, _, _ in parts]))
    every = np.concatenate(vertex)
    rise = np.zeros(count)
    for k in range(count):
        mine = np.flatnonzero(every == k)
        low = mine[py[mine] < py[mine].min() + .6]
        rise[k] = (lift(px[low], pz[low], AFTER) - py[low]).min() - .95
    for (p, _, _, _, info), v in zip(parts, vertex):
        p[:, 1] += rise[v].astype("f4")
        info["min"], info["max"] = p.min(0).tolist(), p.max(0).tolist()
    print(f"домов на фоне {count}, сдвиг {rise.min():.2f}..{rise.max():.2f}")


def warp_glb(path, offset=(0, 0)):
    data = bytearray(Path(path).read_bytes())
    size = struct.unpack("<I", data[12:16])[0]
    head = json.loads(data[20:20 + size])
    start = 20 + size + 8

    def view(index, kind, width):
        a = head["accessors"][index]
        b = head["bufferViews"][a["bufferView"]]
        assert "byteStride" not in b or b["byteStride"] == width * np.dtype(kind).itemsize
        at = start + b.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(data, kind, a["count"] * width, at).reshape(-1, width), a

    for mesh, name in [(head["meshes"][n["mesh"]], n["name"]) for n in head["nodes"] if "mesh" in n]:
        houses = []
        for part in mesh["primitives"]:
            p, info = view(part["attributes"]["POSITION"], "<f4", 3)
            x, z = p[:, 0] + offset[0], p[:, 2] + offset[1]
            kind = {5123: "<u2", 5125: "<u4"}[head["accessors"][part["indices"]]["componentType"]]
            faces = view(part["indices"], kind, 1)[0].reshape(-1, 3).astype(int)
            if name.startswith("bg_"):
                houses.append((p, x, z, components(faces, len(p), p), info))
                continue
            if name == "wires":  # провод висит между столбами: сдвигаем концы, середину по прямой
                piece = components(faces, len(p), p)
                d = np.zeros(len(p))
                for k in np.unique(piece):
                    at = np.flatnonzero(piece == k)
                    xz = np.c_[x[at], z[at]]
                    middle = xz.mean(0)
                    along = (xz - middle) @ np.linalg.svd(xz - middle, full_matrices=False)[2][0]
                    a, b = along.argmin(), along.argmax()
                    ends = lift(xz[[a, b], 0], xz[[a, b], 1])
                    d[at] = np.interp(along, [along[a], along[b]], ends)
            elif name == "gas_pipe":  # низ опор в земле, труба идёт плавно
                ground = map_coordinates(BEFORE, [z + HALF, x + HALF], order=1)
                d = np.where(p[:, 1] - ground > .5, lift(x, z, CALM), lift(x, z))
            else:
                d = lift(x, z)
                if "NORMAL" in part["attributes"]:
                    nrm, _ = view(part["attributes"]["NORMAL"], "<f4", 3)
                    nx, ny, nz = nrm.T.copy()
                    nx -= (lift(x + .5, z) - lift(x - .5, z)) * ny
                    nz -= (lift(x, z + .5) - lift(x, z - .5)) * ny
                    nrm[:] = np.c_[nx, ny, nz] / np.maximum(np.sqrt(nx ** 2 + ny ** 2 + nz ** 2), 1e-9)[:, None]
            p[:, 1] += d.astype("f4")
            info["min"], info["max"] = p.min(0).tolist(), p.max(0).tolist()
        if houses:
            lift_houses(houses)
    text = json.dumps(head, separators=(",", ":"), ensure_ascii=False).encode()
    text += b" " * (-len(text) % 4)
    body = bytes(data[20 + size:])
    Path(path).write_bytes(b"glTF" + struct.pack("<III", 2, 20 + len(text) + len(body), len(text)) + b"JSON" + text + body)


def shift_layout():
    """Список предметов улицы, чтобы tools/build_street.gd собирал её на той же земле."""
    path = Path("tools/street_layout.json")
    source = path.read_text(encoding="utf-8")
    layout = json.loads(source)
    for t in layout["items"]:
        t[3] = round(t[3] + float(lift(t[2], t[4])[0]), 3)
    for model, rows in layout["multi"].items():
        for t in rows:
            d = float(lift(t[0], t[2])[0])
            if "/fence_" in model:
                end = float(lift(t[0] + 2 * t[4] * np.cos(t[3]), t[2] - 2 * t[4] * np.sin(t[3]))[0])
                t[6] = round(t[6] + (end - d) / 2, 3)
            t[1] = round(t[1] + d, 3)
    for t in layout["walls"]:
        t[1] = round(t[1] + float(lift(t[0], t[2])[0]), 3)
    dense = source.count(": ") < 5
    path.write_text(json.dumps(layout, ensure_ascii=False, separators=(",", ":") if dense else None), encoding="utf-8")


if __name__ == "__main__":
    BEFORE = np.fromfile("raw_data/relief/before.f32", "<f4").reshape(4096, 4096)
    AFTER = np.fromfile("raw_data/relief/after.f32", "<f4").reshape(4096, 4096)
    moved, used = shift_scene(MAIN, False)
    print("main.tscn", moved)
    for source, whole in used:
        if source.startswith("res://world/") and not whole and not source.endswith(("water.tscn", "memorial.tscn")):
            file = Path(source.removeprefix("res://"))
            print(file.name, shift_scene(file, False)[0])
    for file in EXTRA:
        print(file, shift_scene(Path(file), False)[0])
    warp_glb("assets/models/roads/street_surface.glb")
    warp_glb("assets/models/houses/background.glb", (350, 250))
    shift_layout()
