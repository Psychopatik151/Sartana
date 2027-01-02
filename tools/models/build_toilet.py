#!/usr/bin/env python3
"""Старый школьный туалет на замке, бетонный блок и рюкзаки -> assets/models/toilet/*.glb.

Запуск из корня проекта: python tools/models/build_toilet.py [имя ...]   (нужен модуль bpy)
Вид типовой, по описанию. Размеры в метрах, дверь туалета смотрит в +Z. Расставляет tools/build_school_toilet.gd.
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector as V

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_props import COLORS, ROOT, Mesh  # noqa: E402

COLORS.update(whitewash_old=(.8, .78, .7), concrete_old=(.5, .49, .45), wood_worn_green=(.12, .25, .14), metal_worn=(.08, .07, .06))
W, D, H = 11.0, 3.2, 2.5  # ширина, глубина, высота стен
ITEMS = {}


def item(fn):
    ITEMS[fn.__name__] = fn
    return fn


def wall(b, length, off, holes=(), deep=.14):
    """Стена по X с центром в нуле, лицом к +Z. Побелка ложится 4 x 4 м, грязь по низу. holes: (x0, x1, y0, y1)"""
    uv = lambda x, y: (x / 4 + off, y / 4)
    xs = sorted({-length / 2, length / 2, *(x for h in holes for x in h[:2])})
    ys = sorted({-.6, 0, H, *(y for h in holes for y in h[2:])})
    for x0, x1 in zip(xs, xs[1:]):
        for y0, y1 in zip(ys, ys[1:]):
            if any(h[0] <= x0 and x1 <= h[1] and h[2] <= y0 and y1 <= h[3] for h in holes):
                continue
            q = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
            b.face([(x, y, 0) for x, y in q], [uv(x, max(y, .01)) for x, y in q], "whitewash_old")
    for x0, x1, y0, y1 in holes:
        q = [(x0, y0), (x0, y1), (x1, y1), (x1, y0)]
        for (ax, ay), (bx, by) in zip(q, q[1:] + q[:1]):
            b.face([(ax, ay, 0), (ax, ay, -deep), (bx, by, -deep), (bx, by, 0)],
                   [uv(ax, ay), uv(ax + .03, ay + .03), uv(bx + .03, by + .03), uv(bx, by)], "whitewash_old")
        b.face([(x0, y0, -deep), (x1, y0, -deep), (x1, y1, -deep), (x0, y1, -deep)], [(0, 0)] * 4, "paint_black")


def vent(b, x0, x1, y0, y1):
    """Узкое окошко под крышей с прутьями"""
    for k in range(1, 5):
        x = x0 + (x1 - x0) * k / 5
        b.tube([(x, y0, -.05), (x, y1, -.05)], .009, "metal_worn", 6)
    b.box(x0 - .04, x1 + .04, y0 - .04, y0, -.1, .03, "concrete_old", skip="z")


@item
def toilet_old(b):
    """Побеленная кирпичная коробка с плоской крышей, М и Ж. Обе двери заперты на навесные замки."""
    d, top, low, bay = .43, 1.98, .06, W / 3  # пролёты делят пилястры: на них сходится рисунок побелки
    vy = (1.95, 2.2)
    with b.at(z=D / 2):
        for k, sign in ((-1, "М"), (1, "Ж")):
            with b.at(x=k * bay):
                wall(b, bay, .1 + .37 * k, [(-d, d, low, top)])
                door(b, -d, d, low, top)
                b.text(sign, 0, 2.2, .004, .24, "metal_blue")
            b.box(k * bay - .75, k * bay + .75, -.6, low, .05, .6, "concrete_old", skip="yz", solid=True)  # порог
        holes = [(-1.3, -.7, *vy), (.7, 1.3, *vy)]
        wall(b, bay, .62, holes)
        for h in holes:
            vent(b, *h)
        b.text("ТУАЛЕТ", 0, 1.55, .004, .26, "metal_blue")
    with b.at(z=-D / 2, ry=180):
        for k in (-1, 0, 1):
            with b.at(x=k * bay):
                wall(b, bay, .55 + .29 * k, holes)
                for h in holes:
                    vent(b, *h)
        for s, x, y, size, turn, mat in (("9-Б", -.95, 1.42, .2, 5, "metal_blue"), ("тут был Дэн", .75, 1.3, .1, -3, "metal_dark"), ("8 ШКОЛА", .1, 1.66, .13, 2, "metal_dark")):
            with b.at(x, y, 0, rz=turn):
                b.text(s, 0, 0, .004, size, mat)
    for z in (-D / 2, D / 2):
        for x in (-bay / 2, bay / 2):
            b.box(x - .16, x + .16, -.6, H, *sorted((z, z + math.copysign(.05, z))), "whitewash_old", skip="yY")
    for s in (-1, 1):
        with b.at(x=s * W / 2, ry=s * 90):
            wall(b, D, .3 + .4 * s, [(-.45, .45, *vy)])
            vent(b, -.45, .45, *vy)
    b.box(-W / 2 - .05, W / 2 + .05, -.6, .09, -D / 2 - .05, D / 2 + .05, "concrete_old", skip="y")  # цоколь
    x, z = W / 2 + .24, D / 2 + .26
    b.box(-x, x, H, H + .16, -z, z, "concrete_old", solid=True)  # плита крыши
    b.box(-x + .03, x - .03, H + .16, H + .18, -z + .03, z - .03, "roof_bitumen", skip="y")
    for x in (-bay, bay):
        b.tube([(x, H + .1, -.9), (x, H + .85, -.9)], .06, "metal_worn", 10)
        b.tube([(x, H + .8, -.9), (x, H + .92, -.9)], [.13, .01], "metal_worn", 10)
    b.solid(-W / 2, W / 2, -.5, H, -D / 2, D / 2)


def door(b, x0, x1, y0, y1):
    z = -.07
    for a, c in ((x0, x0 + .06), (x1 - .06, x1)):
        b.box(a, c, y0, y1, z - .05, z + .05, "wood_worn_green", skip="yYz")
    b.box(x0 + .06, x1 - .06, y1 - .06, y1, z - .05, z + .05, "wood_worn_green", skip="xXYz")
    n, a, w = 6, x0 + .07, (x1 - x0 - .14) / 6
    for k in range(n):
        low = y0 + .02 + (.05 if k == 4 else .012 * (k % 3))  # доски снизу подгнили
        b.box(a + k * w + .003, a + (k + 1) * w - .003, low, y1 - .07, z - .02, z + .005 + .003 * (k % 2), "wood_dark" if k == 4 else "wood_worn_green", skip="z")
    for y in (.38, 1.6):
        b.box(x0 + .09, x1 - .09, y, y + .1, z + .005, z + .03, "wood_worn_green", skip="z")
        b.box(x0 + .03, x0 + .42, y + .03, y + .07, z + .03, z + .037, "metal_worn", skip="z")  # петля
    # накладка, скоба и навесной замок
    lx, ly, f = x1 - .15, 1.07, z + .01
    b.box(lx - .17, x1 - .01, ly - .022, ly + .022, f, f + .012, "metal_worn", skip="z")
    b.tube([(lx, ly + .012, f), (lx, ly + .012, f + .035), (lx, ly - .012, f + .035), (lx, ly - .012, f)], .005, "metal_grey", 6)
    arc = [(lx + .026 * math.cos(t), ly + .004 + .03 * math.sin(t), f + .026) for t in (k * math.pi / 8 for k in range(9))]
    b.tube([(lx + .026, ly - .06, f + .026), *arc, (lx - .026, ly - .06, f + .026)], .0065, "metal_grey", 8)
    b.box(lx - .045, lx + .045, ly - .135, ly - .055, f + .008, f + .044, "metal_grey")
    b.box(lx - .038, lx + .038, ly - .128, ly - .062, f + .044, f + .047, "metal_worn", skip="z")
    b.tube([(lx, ly - .1, f + .047), (lx, ly - .1, f + .0485)], .009, "paint_black", 8, cap=True)


@item
def concrete_block(b):
    """Длинный бетонный блок 8,5 x 1,5 м, на нём сидят. Верх на 0,445 м, под него подогнана поза."""
    half, r, top, c = 4.25, .75, .445, .025
    b.box(-half, half, -.6, top - c, -r, r, "concrete_old", skip="yY")
    b.box(-half + c, half - c, top - .001, top, -r + c, r - c, "concrete_old", skip="xXyzZ")
    for k in range(4):  # стёсанные рёбра
        a, d = (half, r) if k % 2 == 0 else (r, half)
        with b.at(ry=90 * k):
            b.face([(-a, top - c, d), (a, top - c, d), (a - c, top, d - c), (-a + c, top, d - c)],
                   [(-a, 0), (a, 0), (a, .04), (-a, .04)], "concrete_old")
    b.solid(-half, half, -.5, top, -r, r)
    for x in (-.4, .4):  # монтажные петли
        b.tube([(x, top - .03, -.5), (x, top + .05, -.47), (x, top + .07, -.4), (x, top + .05, -.33), (x, top - .03, -.3)], .008, "metal_worn", 6)
    with b.at(x=-.02, y=top, z=.45):  # банка вместо пепельницы
        b.tube([(0, 0, 0), (0, .085, 0)], .036, "metal_worn", 14)
        b.tube([(0, .085, 0), (0, .03, 0)], .034, "metal_dark", 14, inside=True)
        b.tube([(0, .03, 0), (0, .031, 0)], .034, "metal_dark", 14, cap=True)
    for x, z, t in ((.12, .5, 20), (-.15, .36, 70), (.05, .3, -40), (.55, .1, 10)):  # окурки
        with b.at(x, top + .004, z, ry=t):
            b.tube([(0, 0, 0), (.018, 0, 0)], .004, "paint_white", 6, cap=True)
            b.tube([(.018, 0, 0), (.036, 0, 0)], .004, "wood_light", 6, cap=True)


def bag(b, main, trim):
    def lump(x, y, z, sx, sz, h, r, mat):
        old, b.M = b.M, b.M @ Matrix.Translation((x, y, z)) @ Matrix.Diagonal((sx, 1, sz, 1))
        first, back = len(b.v), b.M.inverted()
        b.tube([(0, v * h, 0) for v in (0, .04, .5, .8, .94, 1)], [r * q for q in (.8, 1, 1, .9, .62, .1)], mat, 16)
        for i in range(first, len(b.v)):  # круглое сечение делает почти прямоугольным
            p = back @ b.v[i]
            d = math.hypot(p.x, p.z)
            k = ((p.x / d) ** 6 + (p.z / d) ** 6) ** (-1 / 6)
            b.v[i] = b.M @ V((p.x * k, p.y, p.z * k))
        b.M = old
    lump(0, 0, 0, 1, .55, .45, .145, main)
    lump(0, .03, .06, .8, .5, .24, .13, trim)
    for s in (-1, 1):
        b.tube([(s * .07, .41, -.05), (s * .09, .34, -.12), (s * .095, .18, -.13), (s * .1, .05, -.07)], .012, trim, 6)
    b.tube([(-.03, .42, -.03), (-.02, .48, -.03), (.02, .48, -.03), (.03, .42, -.03)], .008, trim, 6)


@item
def school_bag_blue(b):
    bag(b, "metal_blue", "metal_dark")


@item
def school_bag_black(b):
    bag(b, "metal_dark", "paint_red")


def main():
    out = ROOT / "toilet"
    out.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[1:] or ITEMS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        b = Mesh()
        ITEMS[name](b)
        b.build(name)
        bpy.ops.export_scene.gltf(filepath=str(out / f"{name}.glb"), export_format="GLB", export_yup=True, export_apply=True,
                                  export_cameras=False, export_lights=False, export_animations=False, export_image_format="NONE")


if __name__ == "__main__":
    main()
