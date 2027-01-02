#!/usr/bin/env python3
"""Турники, детская площадка и скамейки у школы №8 -> assets/models/playground/*.glb.

Запуск из корня проекта: python tools/models/build_playground.py [имя ...]   (нужен модуль bpy)
Турники сделаны по фото типичных дворовых площадок, детские снаряды типовые. Размеры в метрах.
Расставляет их tools/build_playground.gd. Новой модели нужен тот же .import, что у остальных: в нём скрипт общих материалов.
"""
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector as V

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_props import COLORS, ROOT, Mesh  # noqa: E402

COLORS.update(paint_teal=(.03, .33, .3), sand=(.6, .45, .22), wood_worn_green=(.12, .25, .14), metal_worn=(.08, .07, .06))
ITEMS = {}
DEEP = -.6  # насколько стойки уходят в землю, чтобы не висеть на уклоне


def item(fn):
    ITEMS[fn.__name__] = fn
    return fn


def pipe(b, pts, r, mat, n=8, solid=True):
    """Труба по точкам с закрытыми концами и коллизией по каждому отрезку."""
    b.tube(pts, r, mat, n, cap=True)
    for p, q in zip(pts, pts[1:]) if solid else ():
        p, q = V(p), V(q)
        turn = V((0, 1, 0)).rotation_difference(q - p).to_matrix().to_4x4()
        old, b.M = b.M, b.M @ Matrix.Translation(p) @ turn
        b.solid(-r, r, 0, (q - p).length, -r, r)
        b.M = old


def post(b, x, z, h, r, low, high=None, split=0.0, foot=None):
    """Стойка из земли до высоты h. foot задаёт наклон: смещение низа (dx, dz)."""
    dx, dz = foot or (0, 0)
    at = lambda y: (x + dx * (1 - y / h), y, z + dz * (1 - y / h))
    if high:
        pipe(b, [at(DEEP), at(split)], r, low)
        pipe(b, [at(split), at(h)], r, high)
    else:
        pipe(b, [at(DEEP), at(h)], r, low)


# ---------------------------------------------------------------- турники

@item
def bars_aframe(b):
    """Три турника в ряд, стойки из двух наклонных труб, зелёно-жёлтые."""
    xs, hs = (-2.85, -.95, .95, 2.85), (2.15, 2.45, 2.25)
    for i, x in enumerate(xs):
        h = max(hs[max(i - 1, 0)], hs[min(i, 2)]) + .08
        if i == 3:
            post(b, x, 0, h, .045, "paint_yellow", "paint_teal", .35)
            continue
        for s in (-1, 1):
            post(b, x, s * .05, h, .04, "paint_yellow", "paint_yellow" if i == 0 else "paint_teal", .8, foot=(0, s * .3))
        pipe(b, [(x, h - .1, -.1), (x, h - .1, .1)], .03, "paint_yellow")
    for i, h in enumerate(hs):
        pipe(b, [(xs[i], h, 0), (xs[i + 1], h, 0)], .017, "metal_dark")


@item
def wall_bars(b):
    """Шведская стенка с навесным турником, низ зелёный, верх красный."""
    xs = (-1.8, -.6, .6, 1.8)
    for x in xs:
        post(b, x, 0, 3.1, .045, "paint_green", "paint_red", 2.25)
        arc = [(x, 2.35 + .75 * math.cos(a), .95 * math.sin(a)) for a in (k * math.pi / 12 for k in range(7))]
        pipe(b, arc, .022, "paint_red")
        pipe(b, [(x, 2.35, .95), (x, 2.75, 0)], .016, "paint_red")
    pipe(b, [(-1.8, 2.35, .95), (1.8, 2.35, .95)], .019, "metal_brown")
    for k in range(10):
        y = .55 + k * .28
        pipe(b, [(-1.8, y, 0), (1.8, y, 0)], .015, "metal_brown")


@item
def bars_steps(b):
    """Синие турники трёх высот, стойки залиты бетоном."""
    xs, hs = (-2.2, -.8, .7, 2.2), (1.6, 2.5, 2.2)
    for i, x in enumerate(xs):
        post(b, x, 0, max(hs[max(i - 1, 0)], hs[min(i, 2)]) + .05, .05, "paint_blue")
        b.tube([(x, -.2, 0), (x, .0, 0), (x, .05, 0)], [.27, .22, .12], "concrete", 9, cap=True)
    for i, h in enumerate(hs):
        pipe(b, [(xs[i], h, 0), (xs[i + 1], h, 0)], .021, "paint_blue")


@item
def bars_cluster(b):
    """Два ряда турников разной высоты с перемычками, низ синий, верх жёлтый."""
    xs = (-3, -1.5, 0, 1.5, 3)
    for z, hs in ((-.95, (1.9, 2.45, 1.6, 2.2)), (.95, (1.5, 2.1, 2.5, 1.8))):
        for i, x in enumerate(xs):
            h = max(hs[max(i - 1, 0)], hs[min(i, 3)]) + .07
            post(b, x, z, h, .04, "paint_blue", "paint_yellow", 1.25)
        for i, h in enumerate(hs):
            pipe(b, [(xs[i], h, z), (xs[i + 1], h, z)], .017, "metal_dark")
    for x, h in ((-3, 1.5), (0, 2.1), (3, 1.8)):
        pipe(b, [(x, h, -.95), (x, h, .95)], .017, "metal_dark")


@item
def parallel_bars(b):
    """Жёлтые брусья."""
    for z in (-.28, .28):
        for x in (-1.05, 1.05):
            post(b, x, z, 1.27, .035, "paint_yellow")
        pipe(b, [(-1.6, 1.3, z), (1.6, 1.3, z)], .042, "paint_yellow", 10)


@item
def monkey_bars(b):
    """Рукоход: две лесенки и перекладины между ними."""
    for s in (-1, 1):
        for z in (-.42, .42):
            post(b, s * 1.9, z, 2.3, .04, "paint_blue", "paint_yellow", 1.25, foot=(s * .25, 0))
        for k in range(5):
            y = .4 + k * .4
            x = s * (1.9 + .25 * (1 - y / 2.3))
            pipe(b, [(x, y, -.42), (x, y, .42)], .017, "metal_dark")
    for z in (-.42, .42):
        pipe(b, [(-1.95, 2.3, z), (1.95, 2.3, z)], .035, "paint_yellow")
    for k in range(10):
        x = -1.62 + k * .36
        pipe(b, [(x, 2.3, -.42), (x, 2.3, .42)], .017, "metal_dark")


@item
def press_bench(b):
    """Низкая лавка из двух труб."""
    for x in (-1, 1):
        post(b, x, 0, .42, .045, "paint_blue")
        b.box(x - .03, x + .03, .38, .43, -.17, .17, "paint_blue")
    for z in (-.12, .12):
        pipe(b, [(-1.35, .47, z), (1.35, .47, z)], .045, "paint_blue", 10)


# ---------------------------------------------------------------- детская площадка

@item
def slide(b):
    """Железная горка, съезд в сторону +X."""
    top, w = 1.55, .32
    for x in (-.4, .4):
        for z in (-w - .04, w + .04):
            post(b, x, z, top + .8, .03, "paint_blue")
    b.box(-.42, .42, top - .05, top, -w - .04, w + .04, "metal_grey", solid=True)
    for z in (-w - .04, w + .04):
        for y in (.4, .8):
            pipe(b, [(-.4, top + y, z), (.4, top + y, z)], .022, "paint_yellow")
        pipe(b, [(-1.25, DEEP, z), (-1.2, 0, z), (-.4, top, z)], .028, "paint_red")
    for k in range(1, 6):
        y = top * k / 6
        x = -1.2 + .8 * k / 6
        b.box(x - .09, x + .09, y - .015, y + .015, -w - .03, w + .03, "metal_grey", solid=True)
    run = [(.4, top), (.62, top - .07), (2.55, .42), (2.85, .3), (3.3, .27)]
    for (x0, y0), (x1, y1) in zip(run, run[1:]):
        ln = math.hypot(x1 - x0, y1 - y0)
        with b.at(x0, y0, 0, rz=math.degrees(math.atan2(y1 - y0, x1 - x0))):
            b.box(0, ln, -.02, 0, -w, w, "metal_grey", solid=True)
            for s in (-1, 1):
                z = s * (w + .02)
                b.box(-.01, ln + .01, -.06, .14, z - .02, z + .02, "paint_red", solid=True)
    for x, y in ((1.75, .82), (3.1, .22)):
        for z in (-w - .02, w + .02):
            post(b, x, z, y, .025, "paint_blue")


@item
def swing(b):
    """Качели на две доски."""
    h = 2.35
    for x in (-1.9, 1.9):
        for s in (-1, 1):
            post(b, x, s * .04, h, .04, "paint_blue", foot=(0, s * .8))
        pipe(b, [(x, .9, -.53), (x, .9, .53)], .025, "paint_yellow")
    pipe(b, [(-2, h, 0), (2, h, 0)], .045, "paint_yellow", 10)
    for c in (-.85, .85):
        for x in (c - .24, c + .24):
            pipe(b, [(x, h, 0), (x, .5, 0)], .01, "metal_dark", 5, solid=False)
        b.box(c - .3, c + .3, .47, .5, -.1, .1, "paint_red", solid=True)


@item
def climbing_arch(b):
    """Радуга: дуга с перекладинами."""
    R, H, n = 1.45, 2.2, 18
    arc = [(-R * math.cos(k * math.pi / n), H * math.sin(k * math.pi / n)) for k in range(n + 1)]
    for z, mat in ((-.5, "paint_red"), (0, "paint_yellow"), (.5, "paint_blue")):
        pipe(b, [(-R, DEEP, z), *[(x, y, z) for x, y in arc], (R, DEEP, z)], .032, mat)
    for x, y in arc[2:-2]:
        pipe(b, [(x, y, -.5), (x, y, .5)], .015, "paint_green")


@item
def sandbox(b):
    """Песочница с грибком."""
    r = 1.45
    for k in range(4):
        with b.at(ry=90 * k):
            b.box(-r, r, -.4, .26, r - .05, r, ("paint_blue", "paint_yellow")[k % 2], skip="y", solid=True)
            b.box(-r, r, .26, .3, r - .2, r + .05, ("paint_yellow", "paint_blue")[k % 2], solid=True)
    b.box(-r + .05, r - .05, -.1, .17, -r + .05, r - .05, "sand", skip="xXyzZ", solid=True)
    b.tube([(.15, .1, 0), (.15, .32, 0), (.15, .32, 0.0001)], [.62, .25, .02], "sand", 14)  # горка песка
    pipe(b, [(0, DEEP, 0), (0, 2.2, 0)], .05, "paint_white", 10)
    cap = [(1.25, 1.95), (1.2, 2.08), (.98, 2.28), (.66, 2.44), (.33, 2.53), (.02, 2.56)]
    b.tube([(0, y, 0) for _, y in cap], [q for q, _ in cap], "paint_red", 20)
    b.tube([(0, 2.14, 0), (0, 1.95, 0)], [.03, 1.25], "paint_white", 20, smooth=False)
    b.solid(-.85, .85, 1.97, 2.5, -.85, .85)
    for a, t in ((.3, .5), (1.5, .35), (2.6, .55), (3.8, .4), (5.1, .5), (4.5, .78), (.9, .8), (2.1, .82)):
        (r0, y0), (r1, y1) = cap[2], cap[3]
        if t > .6:
            (r0, y0), (r1, y1), t = cap[1], cap[2], t - .3
        q, y = r0 + (r1 - r0) * t, y0 + (y1 - y0) * t
        nr, ny = y1 - y0, r0 - r1
        k = math.hypot(nr, ny)
        c, s = math.cos(a), math.sin(a)
        b.tube([(q * c, y, q * s), ((q + nr / k * .015) * c, y + ny / k * .015, (q + nr / k * .015) * s)], .1, "paint_white", 12, cap=True)


@item
def carousel(b):
    """Круглая карусель с поручнями."""
    pipe(b, [(0, DEEP, 0), (0, .85, 0)], .06, "metal_dark", 10)
    b.tube([(0, .2, 0), (0, .25, 0)], .98, "paint_green", 24, cap=True)
    b.tube([(0, .17, 0), (0, .27, 0)], 1.0, "paint_yellow", 24)
    for turn in (0, 45):
        with b.at(ry=turn):
            b.solid(-.7, .7, .17, .25, -.7, .7)
    for k in range(6):
        with b.at(ry=60 * k):
            mat = ("paint_red", "paint_blue", "paint_yellow")[k % 3]
            pipe(b, [(.06, .8, 0), (.5, .88, 0), (.82, .84, 0), (.9, .72, 0), (.9, .25, 0)], .02, mat)


@item
def seesaw(b):
    """Качалка-балансир, один конец опущен."""
    for z in (-.2, .2):
        post(b, 0, z, .62, .04, "paint_blue", foot=(0, math.copysign(.12, z)))
    pipe(b, [(0, .6, -.24), (0, .6, .24)], .03, "metal_dark")
    with b.at(0, .64, 0, rz=13):
        b.box(-1.6, 1.6, 0, .05, -.11, .11, "paint_red", solid=True)
        for s in (-1, 1):
            b.box(*sorted((s * 1.25, s * 1.6)), .05, .08, -.16, .16, "paint_yellow", solid=True)
            pipe(b, [(s * 1.05, .03, -.15), (s * 1.05, .32, -.15), (s * 1.05, .32, .15), (s * 1.05, .03, .15)], .014, "metal_dark", 6)


# ---------------------------------------------------------------- скамейки

def bench_worn(b, seed, bare=(), half=1.0, legs=(-.68, .68)):
    """Лавка без спинки: четыре бруса на чёрной раме. Краска облезла, у каждого бруса свой рисунок потёртостей."""
    rng = random.Random(seed)
    for x in legs:
        b.box(x - .02, x + .02, -.08, .035, -.24, .24, "metal_worn", solid=True)
        b.box(x - .02, x + .02, .035, .39, -.02, .02, "metal_worn", skip="yY", solid=True)
        b.box(x - .02, x + .02, .39, .425, -.2, .2, "metal_worn")
    b.box(legs[0] + .02, legs[-1] - .02, .17, .2, -.015, .015, "metal_worn", skip="xX", solid=True)
    for k in range(4):
        z, start = -.165 + k * .11, len(b.uv)
        lift, end = rng.uniform(-.003, .004), rng.uniform(-.012, .012)
        with b.at(0, lift, z, rz=rng.uniform(-.25, .25) / half):
            b.box(-half + end, half + end, .425, .47, -.046, .046, "wood_dark" if k in bare else "wood_worn_green")
            for x in legs:
                b.tube([(x, .468, 0), (x, .474, 0)], .009, "metal_grey", 6, cap=True)
        du, dv = rng.random(), rng.random()
        b.uv[start:] = [(u + du, v + dv) for u, v in b.uv[start:]]
    b.solid(-half, half, .425, .47, -.215, .215)


@item
def bench_worn_a(b):
    bench_worn(b, 3)


@item
def bench_worn_b(b):
    bench_worn(b, 21, bare=(2,))


@item
def bench_long_a(b):
    """Длинные лавки, 4 м, на трёх опорах."""
    bench_worn(b, 5, half=2.0, legs=(-1.6, 0, 1.6))


@item
def bench_long_b(b):
    bench_worn(b, 34, half=2.0, legs=(-1.6, 0, 1.6))


def main():
    out = ROOT / "playground"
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
