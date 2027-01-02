#!/usr/bin/env python3
"""Волейбольная сетка и длинный рукоход для спортзоны у стадиона школы №8 -> assets/models/playground/*.glb.

Запуск из корня проекта: python tools/models/build_sport.py   (нужен модуль bpy)
Расставляет их tools/build_school_sport.gd вместе с готовыми снарядами из build_playground.py. Размеры в метрах.
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector as V

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_playground import pipe, post  # noqa: E402
from build_props import COLORS, ROOT, Mesh  # noqa: E402

COLORS.update(goal_net=(.8, .8, .78))


def volleyball_net(b):
    """Старая сетка 9.5 x 1 м: столбы покосились, верх провис, в полотне дыры, нижний угол отвязался. Тянется вдоль X."""
    half, n, rows = 4.75, 20, 5
    tops = {}
    for s, h, dx, dz in ((-1, 2.6, .17, .1), (1, 2.5, .07, -.16)):  # dx, dz: насколько верх ушёл внутрь и вбок
        x = s * 5
        post(b, x - s * dx, dz, h, .05, "paint_blue", "paint_yellow", 1.3, foot=(s * dx, -dz))
        b.tube([(x, -.2, 0), (x, .08, 0), (x, .13, 0)], [.3, .24, .12], "concrete", 9, cap=True)
        tops[s] = lambda y, s=s, x=x, h=h, dx=dx, dz=dz: V((x - s * dx * y / h, y, dz * y / h))
    high, low = {-1: 2.43, 1: 2.3}, {-1: 1.4, 1: 1.12}  # где привязаны углы

    def at(u, v):
        """Точка полотна: u 0..1 вдоль, v 0..1 сверху вниз."""
        side = V((-half + .12, 0, 0)).lerp(V((half - .1, 0, 0)), u)
        top = high[-1] + (high[1] - high[-1]) * u - .26 * (4 * u * (1 - u)) ** .9 - .02 * math.sin(u * 23)
        tall = .98 - .1 * math.sin(u * 7 + 1) ** 2 + .16 * u ** 6  # справа низ отвязан и висит
        z = .1 + (-.14 - .1) * u + v * (.07 * math.sin(u * 11) + .12 * u ** 3)
        return V((side.x + .05 * v * math.sin(u * 9), top - v * tall, z))

    for s, u in ((-1, 0), (1, 1)):
        rope = [(at(u, 0), high[s] + .02)] + ([(at(u, 1), low[s])] if s < 0 else [])
        for p, y in rope:
            q = tops[s](y)
            b.tube([tuple(p), tuple((p + q) / 2 - V((0, .02, 0))), tuple(q)], .007, "metal_dark", 5)
            b.tube([tuple(tops[s](y - .03)), tuple(tops[s](y + .03))], .058, "metal_dark", 8)  # намотано на столб
    end = at(1, 1)
    b.tube([tuple(end), (end.x + .05, end.y - .25, end.z + .03), (end.x + .02, end.y - .5, end.z)], .007, "metal_dark", 5)  # обрывок верёвки

    holes = {(5, 2), (5, 3), (6, 3), (13, 1), (14, 1), (14, 2), (17, 4), (18, 4), (18, 3)}
    for i in range(n):
        for j in range(rows):
            if (i, j) in holes:
                continue
            uv = [(i, j + 1), (i + 1, j + 1), (i + 1, j), (i, j)]
            b.face([at(u / n, v / rows) for u, v in uv], [(u / n * 2 * half, -v / rows) for u, v in uv], "goal_net")
        for v0, v1 in ((-.005, .065), (.965, 1.0)):  # белая лента сверху и тонкая снизу, снизу местами оторвана
            if v0 > .5 and i in (8, 9, 17, 18, 19):
                continue
            for z in (.006, -.006):
                q = [at(i / n, v1), at((i + 1) / n, v1), at((i + 1) / n, v0), at(i / n, v0)]
                q = [p + V((0, 0, z)) for p in (q if z > 0 else q[::-1])]
                b.face(q, [(p.x, p.y) for p in q], "paint_white")
    b.solid(-half, half, 1.15, 2.25, -.06, .06)


def monkey_bars_long(b):
    """Турничная лесенка: рукоход на 6 м, с обоих концов лесенки, посередине опора."""
    end, h, w = 3.0, 2.35, .45
    for s in (-1, 1):
        for z in (-w, w):
            post(b, s * end, z, h, .04, "paint_blue", "paint_yellow", 1.25, foot=(s * .3, 0))
        for k in range(5):
            y = .4 + k * .4
            x = s * (end + .3 * (1 - y / h))
            pipe(b, [(x, y, -w), (x, y, w)], .017, "metal_dark")
    for z in (-w, w):
        post(b, 0, z, h, .04, "paint_blue", "paint_yellow", 1.25)
        pipe(b, [(-end - .05, h, z), (end + .05, h, z)], .035, "paint_yellow")
    for k in range(17):
        x = -2.72 + k * .34
        pipe(b, [(x, h, -w), (x, h, w)], .017, "metal_dark")


def main():
    for fn in (volleyball_net, monkey_bars_long):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        b = Mesh()
        fn(b)
        b.build(fn.__name__)
        bpy.ops.export_scene.gltf(filepath=str(ROOT / "playground" / f"{fn.__name__}.glb"), export_format="GLB", export_yup=True,
                                  export_apply=True, export_cameras=False, export_lights=False, export_animations=False,
                                  export_image_format="NONE")


if __name__ == "__main__":
    main()
