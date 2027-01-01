#!/usr/bin/env python3
"""Волейбольная сетка и длинный рукоход для спортзоны у стадиона школы №8 -> assets/models/playground/*.glb.

Запуск из корня проекта: python tools/models/build_sport.py   (нужен модуль bpy)
Расставляет их tools/build_school_sport.gd вместе с готовыми снарядами из build_playground.py. Размеры в метрах.
"""
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_playground import pipe, post  # noqa: E402
from build_props import COLORS, ROOT, Mesh  # noqa: E402

COLORS.update(goal_net=(.8, .8, .78))


def volleyball_net(b):
    """Сетка 9.5 x 1 м, верх на 2.43 м, столбы через 10 м. Тянется вдоль X, посередине чуть провисает."""
    half, top, n = 4.75, 2.43, 10
    for s in (-1, 1):
        x = s * 5
        post(b, x, 0, 2.6, .05, "paint_blue", "paint_yellow", 1.3)
        b.tube([(x, -.2, 0), (x, 0, 0), (x, .05, 0)], [.27, .22, .12], "concrete", 9, cap=True)
        for y in (top, top - 1):
            pipe(b, [(x, y, 0), (s * half, y, 0)], .006, "metal_dark", 5, solid=False)
        b.tube([(s * half, top - 1, 0), (s * half, top, 0)], .012, "paint_white", 6, cap=True)
    line = []
    for k in range(n + 1):
        t = 2 * k / n - 1
        line.append((t * half, -.05 * (1 - t * t)))
    for (x0, d0), (x1, d1) in zip(line, line[1:]):
        y0, y1 = top + d0, top + d1
        b.face([(x0, y0 - 1, 0), (x1, y1 - 1, 0), (x1, y1, 0), (x0, y0, 0)], [(x0, -1), (x1, -1), (x1, 0), (x0, 0)], "goal_net")
        for lo, hi in ((-.07, 0), (-1, -.96)):  # белая лента сверху и тонкая снизу
            for z in (.006, -.006):
                q = [(x0, y0 + lo, z), (x1, y1 + lo, z), (x1, y1 + hi, z), (x0, y0 + hi, z)]
                b.face(q if z > 0 else q[::-1], [(x, y) for x, y, _ in (q if z > 0 else q[::-1])], "paint_white")
    b.solid(-half, half, top - 1.03, top - .02, -.02, .02)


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
