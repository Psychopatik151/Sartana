#!/usr/bin/env python3
"""Въездной знак «Сартана 1780» -> assets/models/props/entrance_sign.glb и материалы sign_*.tres.

Запуск из корня проекта: python3 tools/models/build_entrance_sign.py   (нужны bpy, shapely)
Форма и цвета сняты с фото. Высота 7 м оценена на глаз, оборотная сторона условная.
Эмблема описана в пикселях увеличенного фото: центр круга (0, 0), Y вниз; переводит функция px().
"""
import math
import sys
from pathlib import Path

import bpy
import shapely
from shapely.affinity import affine_transform
from shapely.geometry import LineString, Point, Polygon, box

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_props as bp  # noqa: E402

ASSETS = bp.ROOT.parent
COLORS = {  # sRGB
    "sign_cream": (.77, .61, .40), "sign_groove": (.42, .30, .16), "sign_blue": (.03, .40, .68),
    "sign_blue_dark": (.02, .26, .52), "sign_teal": (.0, .54, .49), "sign_red": (.55, .18, .20),
}
CENTER, K = 3.95, .00151     # высота центра круга, метров в пикселе
HALF, TOP = .31, 7.0         # половина ширины стелы, высота
SERIF = "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"


def write_materials():
    for name, c in COLORS.items():
        bp.COLORS[name] = tuple(v ** 2.2 for v in c)
        (ASSETS / f"materials/{name}.tres").write_text(
            '[gd_resource type="StandardMaterial3D" format=3]\n\n'
            '[ext_resource type="Texture2D" path="res://assets/textures/plain.png" id="1"]\n\n[resource]\n'
            'albedo_texture = ExtResource("1")\n'
            f'albedo_color = Color({c[0]}, {c[1]}, {c[2]}, 1)\nroughness = 0.6\n'
            'uv1_scale = Vector3(0.5, 0.5, 0.5)\ntexture_filter = 5\n')


def solid(b, shape, z0, z1, front, side=None, back=None):
    """Выдавливает фигуру shapely (метры, Y вверх) от z0 до z1, лицом к +Z."""
    for p in getattr(shape, "geoms", [shape]):
        p = shapely.orient_polygons(p)
        for t in shapely.constrained_delaunay_triangles(p).geoms:
            q = list(shapely.orient_polygons(t).exterior.coords)[:3]
            b.face([(x, y, z1) for x, y in q], q, front)
            if back:
                b.face([(x, y, z0) for x, y in q[::-1]], q[::-1], back)
        for ring in (p.exterior, *p.interiors):
            c = list(ring.coords)
            for (ax, ay), (bx, by) in zip(c, c[1:]):
                ln = math.hypot(bx - ax, by - ay)
                b.face([(ax, ay, z1), (ax, ay, z0), (bx, by, z0), (bx, by, z1)],
                       [(0, z1), (0, z0), (ln, z0), (ln, z1)], side or front)


def px(shape):
    return affine_transform(shape, [K, 0, 0, -K, 0, CENTER])


def photo(pts):
    """Точки с фото: сдвиг к центру круга и поправка на наклон из-за ракурса."""
    return Polygon([(x - 785, y + .11 * (x - 785) - 982) for x, y in pts]).buffer(0)


def sector(r0, r1, a0, a1, n=48):
    arc = [math.radians(a0 + (a1 - a0) * i / n) for i in range(n + 1)]
    return Polygon([(r1 * math.cos(a), r1 * math.sin(a)) for a in arc]
                   + [(r0 * math.cos(a), r0 * math.sin(a)) for a in reversed(arc)])


# Буквы как на знаке: ломаные в клетке 1 x 1, Y вверх
GLYPHS = {
    "С": [[(1, .74), (1, .86), (.84, 1), (.16, 1), (0, .86), (0, .14), (.16, 0), (.84, 0), (1, .14), (1, .26)]],
    "А": [[(0, 0), (.36, 1), (.64, 1), (1, 0)], [(.14, .3), (.86, .3)]],
    "Р": [[(0, 0), (0, 1), (.84, 1), (1, .88), (1, .54), (.84, .42), (0, .42)]],
    "Т": [[(0, 1), (1, 1)], [(.5, 0), (.5, 1)]],
    "Н": [[(0, 0), (0, 1)], [(1, 0), (1, 1)], [(0, .5), (1, .5)]],
    "Σ": [[(1, .78), (1, 1), (0, 1), (.55, .5), (0, 0), (1, 0), (1, .22)]],
    "Λ": [[(0, 0), (.4, 1), (1, 0)], [(0, 0), (.97, .5)]],
    "N": [[(0, 0), (0, 1), (1, 0), (1, 1)]],
}


def letters(text, r_base, step, w, h, pen, below=False):
    out = []
    for i, ch in enumerate(text):
        lines = [LineString([((x - .5) * (w - pen), y * (h - pen) + pen / 2) for x, y in s]) for s in GLYPHS[ch]]
        g = shapely.union_all([s.buffer(pen / 2, cap_style="flat" if ch != "Λ" else "square", join_style="mitre", mitre_limit=2)
                               for s in lines])
        k = i - (len(text) - 1) / 2
        a = math.radians(k * step if below else -k * step)
        y0 = -r_base if below else r_base
        ca, sa = math.cos(a), math.sin(a)
        out.append(affine_transform(g, [K * ca, -K * sa, K * sa, K * ca, -sa * y0 * K, ca * y0 * K + CENTER]))
    return out


def stele(b):
    b.box(-HALF + .02, HALF - .02, 2.2, TOP - .45, -.3, -.02, "paint_white")
    b.box(-HALF + .02, HALF - .02, -.6, 2.2, -.3, -.02, "sign_red")
    b.box(-.55, .55, -.6, .12, -.5, .2, "concrete", solid=True)
    b.solid(-HALF, HALF, 0, TOP, -.3, .06)
    roof = lambda x: TOP - .38 * abs(x) / HALF   # noqa: E731
    solid(b, Polygon([(-HALF, .1), (HALF, .1), (HALF, roof(HALF) - .03), (0, TOP - .03), (-HALF, roof(HALF) - .03)]),
          -.02, 0, "sign_groove", "sign_cream", "paint_white")
    n = 13
    for i in range(n):      # рейки: верхушка и низ колоса
        x = -HALF + (i + .5) * 2 * HALF / n
        for y0, y1 in ((5.95, roof(x)), (.1, 1.3)):
            b.box(x - .017, x + .017, y0, y1, 0, .035, "sign_cream")
    rows, y, h = [], 1.2, .33
    while y < 5.9:
        rows.append(y)
        y += h
    for y in rows:          # зёрна с нижним краем уголком
        for s in (-1, 1):
            lo, hi = sorted((s * .012, s * HALF))
            m, t = (lo + hi) / 2, y + h - .028
            solid(b, Polygon([(lo, y + .07), (m, y), (hi, y + .07), (hi, t + .07), (m, t), (lo, t + .07)]), 0, .055, "sign_cream")
    solid(b, Polygon([(-.13, y + .05), (0, y - .02), (.13, y + .05), (.13, y + .2), (0, y + .33), (-.13, y + .2)]), 0, .055, "sign_cream")


def emblem(b):
    gear = Point(0, 0).buffer(645, 24)
    for a in range(0, 360, 24):
        t = Polygon([(600, -68), (732, -58), (732, 58), (600, 68)])
        gear = gear.union(shapely.affinity.rotate(t, a + 12, origin=(0, 0)))
    solid(b, px(gear.difference(Point(0, 0).buffer(515, 24))), .06, .11, "sign_blue", back="metal_grey")
    for a0, a1 in ((-147, -33), (32, 148)):     # Y вниз: первая дуга верхняя
        solid(b, px(sector(590, 917, a0, a1)), .11, .17, "sign_cream", back="metal_grey")
    for g in letters("САРТАНА", 635, 15.6, 158, 238, 46) + letters("ΣΛРТΛNΛ", 880, 15.6, 158, 232, 34, True):
        solid(b, g, .17, .205, "sign_blue", "sign_blue_dark")

    side = [(-385, -425), (-385, -392), (-362, -366), (-362, 395), (-345, 430), (-305, 450), (-110, 452), (-50, 475), (-18, 515), (0, 552)]
    shield = Polygon(side + [(-x, y) for x, y in side[::-1][1:]])
    inner = shield.buffer(-20, join_style="mitre")
    chief = Polygon([(-400, -425), (400, -425), (0, 20)])
    solid(b, px(shield), .17, .2, "sign_blue_dark", "sign_cream", "metal_grey")
    solid(b, px(shield.difference(inner)), .2, .225, "sign_cream")
    solid(b, px(inner.difference(chief)), .2, .204, "sign_teal")
    solid(b, px(Polygon([(-178, -285), (165, -285), (160, -250), (140, -235), (135, -205), (112, -190), (105, -150), (88, -135), (78, -95),
                         (40, -90), (30, -80), (10, -88), (-5, -78), (-30, -88), (-85, -84), (-98, -118), (-115, -130), (-125, -170),
                         (-150, -195), (-155, -235), (-178, -250)])), .2, .21, "paint_white")
    gold = [
        [(445, 900), (470, 945), (505, 938), (540, 945), (575, 938), (592, 910), (570, 860), (605, 872), (628, 890), (632, 930), (650, 945),
         (625, 980), (610, 1060), (565, 1135), (520, 1145), (495, 1110), (490, 1060), (470, 1010), (445, 965)],
        [(910, 885), (980, 862), (1085, 862), (1108, 900), (1108, 990), (1092, 1008), (1080, 975), (1060, 1010), (1050, 1070), (1030, 1088),
         (985, 1070), (925, 1025), (910, 970), (918, 930)],
        [(555, 1160), (640, 1085), (655, 1140), (780, 1295), (740, 1340), (700, 1310), (620, 1195), (600, 1165)],
        [(940, 1065), (1020, 1125), (985, 1145), (865, 1335), (800, 1340), (795, 1305), (905, 1130), (920, 1080)],
        [(655, 1400), (700, 1355), (725, 1355), (715, 1385), (770, 1410), (830, 1400), (870, 1350), (888, 1310), (885, 1360), (850, 1415),
         (790, 1440), (735, 1425), (690, 1395)],
    ]
    for g in gold:
        solid(b, px(photo(g)), .2, .222, "sign_cream", "sign_groove")
    marks = [[(515, 990), (535, 1000)], [(580, 985), (562, 1000)], [(530, 1110), (555, 1105)], [(545, 1010), (540, 1070)],
             [(975, 925), (1010, 915), (1035, 940), (1020, 975), (985, 975), (975, 950), (1000, 945)],
             [(935, 900), (945, 960), (965, 1020)], [(1075, 890), (1080, 950)], [(985, 1020), (1015, 1035)]]
    for m in marks:         # резьба на головах
        line = LineString([(x - 785, y + .11 * (x - 785) - 982) for x, y in m])
        solid(b, px(line.buffer(4, cap_style="flat")), .222, .2235, "sign_groove")
    for ch, x, y, a in (("1", -165, -335, 12), ("7", -62, -352, 4), ("8", 42, -352, -4), ("0", 145, -335, -12)):
        with b.at(x=x * K, y=CENTER - y * K, rz=a):
            b.text(ch, 0, 0, .211, .14, "paint_white")


def year(b):
    b.box(-.59, .59, 2.14, 2.54, .06, .12, "sign_blue")
    b.text("1780", 0, 2.34, .126, .42, "paint_white", 1.06)


def main():
    write_materials()
    bp.FONT = SERIF
    bpy.ops.wm.read_factory_settings(use_empty=True)
    b = bp.Mesh()
    stele(b)
    emblem(b)
    year(b)
    b.build("entrance_sign")
    bpy.ops.export_scene.gltf(filepath=str(bp.ROOT / "props/entrance_sign.glb"), export_format="GLB", export_yup=True)


if __name__ == "__main__":
    main()
