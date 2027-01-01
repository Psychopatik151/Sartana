#!/usr/bin/env python3
"""Забор, калитка, ворота и фонарь футбольной площадки у школы №8, рваные сетки для ворот стадиона -> assets/models/pitch/*.glb.

Запуск из корня проекта: python tools/models/build_football_pitch.py [имя ...]   (нужен модуль bpy)
Сетчатый забор и фонарь по фото площадки, ворота типовые 3 x 2 м. Размеры в метрах.
Расставляют их tools/build_football_pitch.gd и tools/build_stadium.gd. Новой модели нужен тот же .import, что у остальных.
"""
import math
import random
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_playground import DEEP, pipe  # noqa: E402
from build_props import COLORS, ROOT, Mesh  # noqa: E402

COLORS.update(pitch_green=(.02, .05, .035), mesh_welded=(.02, .05, .035), goal_net=(.8, .8, .78), goal_net_old=(.6, .57, .48))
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


def torn_net(b, seed, holes, loose):
    """Старая сетка на большие ворота (модель props/football_goal): обвисла, в дырах, снизу местами оторвана.

    holes: сторона ("back", "left", "right"), место по ширине и вниз от перекладины, полуоси. loose: куски оторванного низа, от и до.
    """
    rng = random.Random(seed)
    step, w, drop = .125, 3.7, 2.62
    frame = [(0, 2.44, 0), (.71, 2.34, -.7), (drop + .71, .03, -1.58)]  # длина по сетке, высота, глубина
    phase = [rng.uniform(0, math.tau) for _ in range(6)]

    def wave(u, v):
        return sum(math.sin(u * f + p) * math.sin(v * f * .8 + p * 2) for f, p in zip((1.3, 2.9, 5.3), phase)) / 3

    def torn(side, u, v, grow=0.0):
        for s, hu, hv, ru, rv in holes:
            if s == side and math.hypot((u - hu) / ru, (v - hv) / rv) + .28 * wave(u * 4 + 1, v * 4) < 1 + grow:
                return True
        return False

    def back(u, v):
        for (l0, y0, z0), (l1, y1, z1) in zip(frame, frame[1:]):
            if v <= l1 + 1e-6:
                t = (v - l0) / (l1 - l0)
                break
        y, z = y0 + (y1 - y0) * t, z0 + (z1 - z0) * t
        k = v / frame[2][0]
        side = 1 - abs(u / w) ** 4  # у стоек держится
        y -= side * (.26 * math.sin(min(k * 4.2, 1) * math.pi) + .05 * abs(wave(u, v)))  # провис между перекладиной и задней трубой
        z += side * .3 * math.sin(k * math.pi) + .06 * wave(u * 1.5, v) * side
        for a, c in loose:  # низ оторван и болтается
            if a < u < c:
                free = math.sin((u - a) / (c - a) * math.pi) ** .6 * max(0, (k - .45) / .55)
                y += free * .42
                z += free * (.45 + .12 * wave(u * 3, 1))
        return u, max(y, .03), z

    def flank(s):
        def at(u, v):  # u вглубь 0..1, v сверху вниз 0..1
            zt, zb = -.7 * u, -1.58 * u
            y = (2.44 - .1 * u) * (1 - v) + .03 * v
            x = s * (w - .18 * math.sin(v * math.pi) * math.sin(u * math.pi) - .03 * wave(u * 4, v * 5))
            return x, y, zt + (zb - zt) * v
        return at

    def cloth(side, at, nu, nv, su, sv, u0=0.0):
        for i in range(nu):
            for j in range(nv):
                cs = [(i, j + 1), (i + 1, j + 1), (i + 1, j), (i, j)]
                mid = (u0 + (i + .5) * su, (j + .5) * sv)
                if torn(side, *mid):
                    continue
                b.face([at(u0 + p * su, q * sv) for p, q in cs],
                       [((u0 + p * su) * (1 if side == "back" else 1.5), -q * sv * (1 if side == "back" else 2.4)) for p, q in cs], "goal_net_old")

    nu = round(2 * w / step)
    nv = round(frame[2][0] / step)
    cloth("back", back, nu, nv, 2 * w / nu, frame[2][0] / nv, -w)
    for name, s in (("left", -1), ("right", 1)):
        cloth(name, flank(s), 10, 18, .1, 1 / 18)
    for s, hu, hv, ru, rv in holes:  # лоскуты свисают с верхнего края дыр
        if s != "back":
            continue
        for _ in range(3):
            u, wide, long = hu + rng.uniform(-.7, .7) * ru, rng.uniform(.1, .2), rng.uniform(.3, .75)
            x, y, z = back(u, max(hv - rv * .85, 0))
            y = min(y, 2.4)
            twist = rng.uniform(-.1, .1)
            rows = [(x + twist * t * t, max(y - long * t, .04), z + .05 * math.sin(t * 5 + u)) for t in (0, .33, .66, 1)]
            for k, (p, q) in enumerate(zip(rows, rows[1:])):
                a, c = wide * (1 - .2 * k), wide * (1 - .2 * (k + 1))
                b.face([(q[0] - c, q[1], q[2]), (q[0] + c, q[1], q[2]), (p[0] + a, p[1], p[2]), (p[0] - a, p[1], p[2])],
                       [(u - c, -(k + 1) * long / 3), (u + c, -(k + 1) * long / 3), (u + a, -k * long / 3), (u - a, -k * long / 3)], "goal_net_old")


@item
def net_torn_a(b):
    torn_net(b, 4, [("back", -1.5, 1.7, .95, .7), ("back", 1.9, 1.35, .55, .6), ("back", .6, 2.8, .5, .35), ("left", .5, .45, .22, .2),
                    ("back", 3.0, .2, .6, .35)], [(-3.1, -.4)])


@item
def net_torn_b(b):
    torn_net(b, 9, [("back", .9, 1.6, 1.25, .8), ("back", -2.6, 2.4, .5, .6), ("back", -1.2, .9, .25, .3), ("right", .6, .6, .3, .25),
                    ("left", .4, .2, .2, .12)], [(.2, 3.2)])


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
