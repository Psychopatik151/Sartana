"""Переносит насечки хромовых колпаков из узла Body в узлы колёс: в кузове они не крутятся и висят перед чужими дисками.

Запуск из корня проекта (нужен numpy): python tools/models/fix_wheel_caps.py assets/models/car_2103/car_2103.glb [ещё.glb ...]
build_car_2103.py и build_car_2101.py вызывают fix() сами. Исправленный файл второй запуск не меняет.
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np

KINDS = {5126: "<f4", 5125: "<u4", 5123: "<u2"}
WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
WHEELS = ("WheelFL", "WheelFR", "WheelRL", "WheelRR")
SIDE, RADIUS = (.08, .093), .115  # насечки относительно середины колеса: смещение наружу и расстояние от оси, м


def fix(path):
    """Правит .glb на месте, отдаёт число перенесённых треугольников."""
    path = Path(path)
    data = path.read_bytes()
    size = struct.unpack("<I", data[12:16])[0]
    gltf, blob = json.loads(data[20:20 + size]), data[28 + size:]
    arrays = []
    for a in gltf["accessors"]:
        view = gltf["bufferViews"][a["bufferView"]]
        assert "byteStride" not in view
        width = WIDTHS[a["type"]]
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        arrays.append(np.frombuffer(blob, KINDS[a["componentType"]], a["count"] * width, start).reshape(-1, width))

    def chrome(node):
        return next(p for p in gltf["meshes"][node["mesh"]]["primitives"]
                    if gltf["materials"][p["material"]]["name"] == "car_chrome")

    def write(prim, attributes, tris):
        """Кладёт в примитив вершины, которые нужны треугольникам tris."""
        used, index = np.unique(tris, return_inverse=True)
        for name, values in attributes.items():
            arrays[prim["attributes"][name]] = values[used]
        arrays[prim["indices"]] = index.reshape(-1, 1)

    nodes = {n["name"]: n for n in gltf["nodes"]}
    body = chrome(nodes["Body"])
    skin = {name: arrays[i] for name, i in body["attributes"].items()}
    tris = arrays[body["indices"]].reshape(-1, 3)
    total = len(tris)
    for name in WHEELS:
        middle = np.array(nodes[name]["translation"])
        away = skin["POSITION"][tris] - middle
        side = np.abs(away[..., 0])
        caps = ((side > SIDE[0]) & (side < SIDE[1]) & (np.hypot(away[..., 1], away[..., 2]) < RADIUS)).all(1)
        if not caps.any():
            continue
        prim = chrome(nodes[name])
        mine = {k: arrays[i] for k, i in prim["attributes"].items()}
        moved = {k: np.vstack([v, skin[k] - middle if k == "POSITION" else skin[k]]) for k, v in mine.items()}
        write(prim, moved, np.vstack([arrays[prim["indices"]].reshape(-1, 3), tris[caps] + len(mine["POSITION"])]))
        tris = tris[~caps]
    if len(tris) == total:
        return 0
    write(body, skin, tris)

    blob, views = bytearray(), []
    indices = {p["indices"] for m in gltf["meshes"] for p in m["primitives"]}
    for i, (a, values) in enumerate(zip(gltf["accessors"], arrays)):
        kind = 5126 if i not in indices else 5123 if values.max() < 65535 else 5125
        values = values.astype(KINDS[kind])
        views.append({"buffer": 0, "byteLength": values.nbytes, "byteOffset": len(blob), "target": 34963 if i in indices else 34962})
        a.update(bufferView=i, componentType=kind, count=len(values))
        a.pop("byteOffset", None)
        if "min" in a:
            a.update(min=values.min(0).tolist(), max=values.max(0).tolist())
        blob += values.tobytes()
        blob += bytes(-len(blob) % 4)
    gltf["bufferViews"], gltf["buffers"] = views, [{"byteLength": len(blob)}]
    text = json.dumps(gltf, separators=(",", ":"), ensure_ascii=False).encode()
    text += b" " * (-len(text) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON") + text
                     + struct.pack("<I4s", len(blob), b"BIN\0") + blob)
    return total - len(tris)


if __name__ == "__main__":
    for name in sys.argv[1:]:
        print(name, "перенесено треугольников:", fix(name))
