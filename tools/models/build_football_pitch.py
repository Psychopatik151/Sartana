#!/usr/bin/env python3
"""Забор, калитка, ворота и фонарь футбольной площадки у школы №8 -> assets/models/pitch/*.glb.

Запуск из корня проекта: python tools/models/build_football_pitch.py [имя ...]   (нужен модуль bpy)
Сетчатый забор и фонарь по фото площадки, ворота типовые 3 x 2 м. Размеры в метрах.
Расставляет их tools/build_football_pitch.gd. Новой модели нужен тот же .import, что у остальных.
"""
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_playground import DEEP, pipe  # noqa: E402
from build_props import COLORS, ROOT, Mesh  # noqa: E402

COLORS.update(pitch_green=(.02, .05, .035), mesh_welded=(.02, .05, .035), goal_net=(.8, .8, .78))
BAY, LOW, HIGH = 2.5, 3.0, 5.0  # шаг столбов, забор вдоль поля, забор за воротами
DOOR = 1.25  # проём калитки вместе со столбом
ITEMS = {}


def item(fn):
    ITEMS[fn.__name__] = fn
    return fn


def post(b, x, h, r=.03):
    b.box(x - r, x + r, DEEP, h, -r, r, "pitch_green", skip="y")
    b.box(x - r - .004, x + r + .004, h, h + .012, -r - .004, r + .004, "metal_dark")


def mesh(b, x0, x1, y0, y1, mat="mesh_welded", z=.034):
    b.face([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], mat)


def panel(b, h):
    post(b, 0, h)
    for y in range(0, int(h), 1):  # секции сетки с рёбрами жёсткости
        mesh(b, 0, BAY, y + .06, min(y + 1.06, h))
    for y in (.06, 1.06, 2.06, h - .03):
        b.box(0, BAY, y - .006, y + .006, .03, .046, "pitch_green", skip="xX")
    b.solid(-.03, BAY + .03, -.5, h, -.03, .045)


@item
def fence_panel(b):
    """Секция вдоль поля со столбом в начале."""
    panel(b, LOW)


@item
def fence_panel_high(b):
    """Высокая секция за воротами."""
    panel(b, HIGH)


@item
def fence_corner(b):
    """Угловой столб с подкосами вдоль +X и +Z."""
    post(b, 0, HIGH, .045)
    b.solid(-.045, .045, -.5, HIGH, -.045, .045)
    pipe(b, [(0, 2.7, 0), (1.3, 0, 0), (1.45, -.3, 0)], .024, "pitch_green", solid=False)
    pipe(b, [(0, 2.7, 0), (0, 0, 1.3), (0, -.3, 1.45)], .024, "pitch_green", solid=False)


@item
def fence_wicket(b):
    """Секция с проёмом для калитки: петли у столба x=0, проём до DOOR."""
    post(b, 0, LOW)
    post(b, DOOR, LOW)
    b.box(.03, DOOR - .03, 2.1, 2.15, -.025, .025, "pitch_green", skip="xX")
    mesh(b, 0, DOOR, 2.15, LOW)
    mesh(b, DOOR, BAY, .06, LOW)
    b.box(0, BAY, LOW - .036, LOW - .024, .03, .046, "pitch_green", skip="xX")
    for y in (.06, 1.06, 2.06):
        b.box(DOOR, BAY, y - .006, y + .006, .03, .046, "pitch_green", skip="xX")
    b.solid(-.03, .03, -.5, LOW, -.03, .03)
    b.solid(.03, DOOR, 2.1, LOW, -.03, .045)
    b.solid(DOOR - .03, BAY + .03, -.5, LOW, -.03, .045)


@item
def wicket_leaf(b):
    """Створка калитки, ось петель x=0."""
    w, r = DOOR - .09, .02
    for x in (.04, w - .02):
        b.box(x - r, x + r, .08, 2.06, -r, r, "pitch_green")
    for y in (.1, 1.05, 2.04):
        b.box(.06, w - .04, y - r, y + r, -r, r, "pitch_green", skip="xX")
    mesh(b, .04, w - .02, .1, 2.04, z=.0)
    b.box(w - .1, w + .03, .98, 1.12, -.03, .03, "metal_dark")
    b.solid(0, w, .08, 2.06, -.025, .025)


@item
def goal_mini(b):
    """Ворота 3 x 2 м, створ смотрит в сторону +Z, белые штанги с сеткой."""
    w, h, r, top, deep = 1.54, 2.04, .04, -.45, -1.0
    for s in (-1, 1):
        x = s * w
        b.box(x - r, x + r, -.4, h + r, -r, r, "paint_white", skip="y", solid=True)
        pipe(b, [(x, h, 0), (x, h, top), (x, .03, deep), (x, .03, 0)], .022, "paint_white", solid=False)
        side = [(x, .03, 0), (x, .03, deep), (x, h, top), (x, h, 0)]
        b.face(side, [(z, y) for _, y, z in side], "goal_net")
        with b.at(x, h, top, rx=15.3):
            b.solid(-.02, .02, -2.07, 0, -.02, .02)
        b.solid(x - .01, x + .01, 0, h, top, 0)
    b.box(-w + r, w - r, h - r, h + r, -r, r, "paint_white", skip="xX", solid=True)
    pipe(b, [(-w, h, top), (w, h, top)], .022, "paint_white")
    pipe(b, [(-w, .03, deep), (w, .03, deep)], .022, "paint_white")
    b.face([(-w, h, top), (w, h, top), (w, h, 0), (-w, h, 0)], [(-w, 0), (w, 0), (w, -top), (-w, -top)], "goal_net")
    b.face([(-w, .03, deep), (w, .03, deep), (w, h, top), (-w, h, top)], [(-w, 0), (w, 0), (w, 2.08), (-w, 2.08)], "goal_net")
    with b.at(0, h, top, rx=15.3):
        b.solid(-w, w, -2.07, 0, -.01, .01)


@item
def lamp_mast(b):
    """Тонкий серый столб с изогнутым кронштейном, светильник в сторону +Z."""
    b.tube([(0, DEEP, 0), (0, 3.2, 0), (0, 3.25, 0), (0, 7.2, 0)], [.085, .08, .06, .05], "metal_grey", 10, cap=True)
    b.tube([(0, 7.1, 0), (0, 7.55, .1), (0, 7.95, .45), (0, 8.2, 1.0), (0, 8.3, 1.5)], .03, "metal_grey", 8, cap=True)
    with b.at(0, 8.32, 1.45, rx=-10):
        b.box(-.13, .13, -.02, .07, 0, .62, "metal_dark")
        b.box(-.1, .1, -.032, -.02, .06, .57, "paint_white", skip="Y")
    b.box(-.07, .07, .9, 1.25, -.11, -.07, "metal_grey")  # дверца
    b.solid(-.085, .085, -.5, 7.2, -.085, .085)


def main():
    out = ROOT / "pitch"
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
