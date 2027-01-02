"""Дома вокруг братской могилы: ближние с окнами, крыльцом и опорой, дальние простыми объёмами.

Запуск из корня проекта: python3 tools/models/build_memorial_houses.py   (нужны bpy, numpy, shapely)
Контуры и места из Overture Maps / OpenStreetMap (tools/models/memorial_buildings.json), облик УСЛОВНЫЙ, как у остальных домов.
Результат: assets/models/houses/m_*.glb и assets/models/memorial/houses_far.glb, где у каждого дома свой узел.
Заодно убирает из background.glb простые копии ближних домов и ложный дом, который стоял на проезде у памятника.
"""
import json
import math
import os
import struct
import sys
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_houses as H
import bpy
from shapely.geometry import Point, Polygon

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "tools/models/memorial_buildings.json"


def fix(b):
    """Контур, который не сводится к прямым углам, заменяем прямоугольником."""
    try:
        H.rectify(b["footprint_local"])
    except AssertionError:
        l, w = b["L"] / 2, b["W"] / 2
        b["footprint_local"] = [[-l, -w], [-l, w], [l, w], [l, -w]]
    return b


def trim(path, polygons):
    """Вырождает треугольники домов из polygons прямо в файле: остальные дома не меняются."""
    raw = bytearray(path.read_bytes())
    size = struct.unpack("<I", raw[12:16])[0]
    j = json.loads(raw[20:20 + size])
    start = 20 + size + 8
    view = lambda a: start + j["bufferViews"][a["bufferView"]].get("byteOffset", 0) + a.get("byteOffset", 0)
    zones = [(p.buffer(1.0), p.centroid.x, p.centroid.y, max(p.bounds[2] - p.bounds[0], p.bounds[3] - p.bounds[1]) + 2) for p in polygons]
    cut = 0
    for node in j["nodes"]:
        if "mesh" not in node:
            continue
        ox, _, oz = node.get("translation", (0, 0, 0))
        for prim in j["meshes"][node["mesh"]]["primitives"]:
            pa, ia = j["accessors"][prim["attributes"]["POSITION"]], j["accessors"][prim["indices"]]
            pos = struct.unpack_from("<%df" % (pa["count"] * 3), raw, view(pa))
            code = {5121: "B", 5123: "H", 5125: "I"}[ia["componentType"]]
            at = view(ia)
            idx = list(struct.unpack_from("<%d%s" % (ia["count"], code), raw, at))
            for t in range(0, len(idx), 3):
                if idx[t] == idx[t + 1]:
                    continue
                pts = [(pos[i * 3] + ox + H.FAR_ORIGIN[0], pos[i * 3 + 2] + oz + H.FAR_ORIGIN[1]) for i in idx[t:t + 3]]
                if any(abs(pts[0][0] - x) < r and abs(pts[0][1] - z) < r and all(p.covers(Point(q)) for q in pts) for p, x, z, r in zones):
                    idx[t + 1] = idx[t + 2] = idx[t]
                    cut += 1
            struct.pack_into("<%d%s" % (ia["count"], code), raw, at, *idx)
    path.write_bytes(raw)
    print("из background.glb убрано треугольников:", cut)


def main():
    d = H.load(SRC)
    near, far = [fix(b) for b in d["near"]], [fix(b) for b in d["far"]]
    both = near + far
    bpy.ops.wm.read_factory_settings(use_empty=True)
    plain_look = H.look
    white = {"w775763262", "w775763261", "w775763263", "233d2be9-a57a-4f"}  # на фото 2021 года за памятником белёные дома под шифером

    def look(s):
        walls, roof = plain_look(s)
        if s.b["id"].startswith("3f330951"):
            roof = "roof_metal_green"
        return ("plaster_white", "slate") if s.b["id"] in white else (walls, roof)

    H.look = look
    for b in near:
        s, m, c = H.Site(b, both), H.M(), H.M()
        (H.dwelling if H.is_dwelling(b) else H.outbuilding)(s, m, c)
        H.reset()
        name = "m_" + H.fname(b["id"])
        m.obj(name)
        c.obj(name + "-colonly", False)
        H.export(str(ROOT / "assets/models/houses" / (name + ".glb")))
        print(name, m.tris())
    H.reset()
    for b in far:
        m = H.M()
        at = {**b, "x": H.FAR_ORIGIN[0], "z": H.FAR_ORIGIN[1]}  # начало координат в середине дома
        H.far_building(H.Site(at, []), m, 0.0, H.is_dwelling(b))
        m.obj("f_" + H.fname(b["id"]))
    H.export(str(ROOT / "assets/models/memorial/houses_far.glb"))
    main_list = ROOT / "tools/models/street_buildings.json"
    old = json.loads(main_list.read_text())
    gone = [b for b in old["far"] if b["id"] in d["drop"]]
    if gone:
        flat = lambda b: Polygon([(b["x"] + x * math.cos(b["yaw"]) + z * math.sin(b["yaw"]), b["z"] - x * math.sin(b["yaw"]) + z * math.cos(b["yaw"])) for x, z in b["footprint_local"]])
        trim(ROOT / "assets/models/houses/background.glb", [flat(b) for b in gone])
        old["far"] = [b for b in old["far"] if b["id"] not in d["drop"]]
        main_list.write_text(json.dumps(old, separators=(",", ":")))


main()
