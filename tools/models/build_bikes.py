#!/usr/bin/env python3
"""Велосипеды и стойка для них -> assets/models/bikes/*.glb.

Запуск из корня проекта: python tools/models/build_bikes.py [имя ...]   (нужен модуль bpy)
Модели свои, типовые советские дорожные велосипеды. Размеры в метрах, переднее колесо смотрит по +Z.
Руль, колёса, шатуны и педали отдельными узлами: их крутит scripts/bike.gd. Новой модели нужен тот же
.import, что у остальных: в нём скрипт общих материалов.
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector as V

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_props import COLORS, ROOT, Mesh  # noqa: E402

COLORS.update(bike_paint=(.5, .05, .04), bike_saddle=(.1, .05, .03), car_chrome=(.7, .7, .7), car_tire=(.03, .03, .03),
              car_tail=(.5, .02, .02), car_black=(.03, .03, .03), wood_light=(.5, .35, .2))
WHEEL = .34
REAR, FRONT = V((0, WHEEL, -.53)), V((0, WHEEL, .53))
CRANK = V((0, .285, -.08))  # каретка
SEAT = V((0, .70, -.235))  # верх подседельной трубы
HEAD_LOW, HEAD_TOP = V((0, .62, .36)), V((0, .80, .31))  # рулевая колонка, руль крутится вокруг неё
ARM = .17  # длина шатуна


def arc(center, r, a0, a1, n, x=0.0):
    """Дуга в плоскости колеса, угол от направления вперёд вверх, градусы."""
    for k in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * k / n)
        yield V((x, center.y + r * math.sin(a), center.z + r * math.cos(a)))


def ring(b, r, tube, mat, n=28, m=6, x=0.0):
    """Кольцо вокруг оси X."""
    for i in range(n):
        for k in range(m):
            pts, nrm = [], []
            for di, dk in ((0, 0), (0, 1), (1, 1), (1, 0)):
                a, c = math.tau * (i + di) / n, math.tau * (k + dk) / m
                d = V((math.sin(c), math.cos(c) * math.sin(a), math.cos(c) * math.cos(a)))
                pts.append(V((x, r * math.sin(a), r * math.cos(a))) + d * tube)
                nrm.append(d)
            b.face(pts[::-1], [(0, 0)] * 4, mat, nrm[::-1])


def across(b, x0, x1, y, z, r, mat, n=8):
    b.tube([(x0, y, z), (x1, y, z)], r, mat, n, cap=True)


def wheel(b, rear):
    ring(b, WHEEL - .018, .018, "car_tire")
    ring(b, WHEEL - .042, .010, "car_chrome", m=4)
    wide = .032
    across(b, -wide, wide, 0, 0, .024 if rear else .017, "car_chrome")
    across(b, -.055, .055, 0, 0, .006, "car_chrome", 6)
    for k in range(24):  # спицы идут к ободу немного наискось, как настоящие
        a, side = math.tau * k / 24, wide * (1 if k % 2 else -1)
        h = a + (.5 if k % 4 < 2 else -.5)
        b.tube([(side, .02 * math.sin(h), .02 * math.cos(h)),
                (0, (WHEEL - .045) * math.sin(a), (WHEEL - .045) * math.cos(a))], .0014, "car_chrome", 3)


def frame(b, step_through):
    """Рама с седлом, крылом, багажником, защитой цепи и подножкой."""
    p = "bike_paint"
    low, top = HEAD_LOW + V((0, .02, -.005)), HEAD_TOP + V((0, -.02, .005))
    b.tube([CRANK, SEAT], .0155, p)
    b.tube([HEAD_LOW, HEAD_TOP], .019, p, cap=True)
    across(b, -.036, .036, CRANK.y, CRANK.z, .022, p)
    if step_through:
        b.tube([low, V((0, .42, .13)), CRANK + V((0, .03, .02))], .0165, p)
        b.tube([top, V((0, .60, .12)), CRANK.lerp(SEAT, .45)], .0135, p)
    else:
        b.tube([low, CRANK], .0165, p)
        b.tube([top, SEAT + V((0, -.02, 0))], .0145, p)
    for s in (-1, 1):
        hub = REAR + V((s * .05, 0, 0))
        b.tube([CRANK + V((s * .025, 0, -.02)), hub], .008, p, 6)
        b.tube([SEAT + V((s * .012, -.02, 0)), hub], .007, p, 6)
        # багажник
        b.tube([hub, (s * .06, .735, -.60)], .004, "car_chrome", 5)
        b.tube([(s * .02, .72, -.26), (s * .06, .74, -.34), (s * .06, .74, -.74)], .005, "car_chrome", 5)
    for z in (-.38, -.50, -.62, -.74):
        across(b, -.06, .06, .74, z, .004, "car_chrome", 5)
    b.tube(list(arc(REAR, WHEEL + .028, 20, 200, 12)), .020, p, 6, cap=True)
    b.box(-.022, .022, .60, .645, -.895, -.885, "car_tail")
    # седло
    b.tube([SEAT, (0, .87, -.295)], .012, "car_chrome")
    b.tube([(0, .895, -.045), (0, .902, -.12), (0, .905, -.20), (0, .905, -.29), (0, .90, -.35)],
           [.014, .022, .040, .075, .060], "bike_saddle", 10, cap=True)
    for s in (-1, 1):
        for z in (-.33,):
            b.tube([(s * .045, .865, z), (s * .045, .825, z)], .016, "car_chrome", 6, cap=True)
    b.box(-.045, .045, .835, .85, -.34, -.27, "bike_saddle")
    # цепь под щитком слева-справа не видна, хватает щитка
    x = -.052
    for z0, y0, z1, y1 in ((CRANK.z + .10, CRANK.y + .085, REAR.z, REAR.y + .045),):
        b.face([(x, y0, z0), (x, y0 - .035, z0), (x, y1 - .035, z1), (x, y1, z1)], [(0, 0)] * 4, p)
        b.face([(x, y1, z1), (x, y1 - .035, z1), (x, y0 - .035, z0), (x, y0, z0)], [(0, 0)] * 4, p)
    b.tube([(x, CRANK.y - .08, CRANK.z), (x, REAR.y - .03, REAR.z)], .004, "car_chrome", 4)


def steer(b, step_through):
    """Вилка, крыло, руль, фара. Начало координат в низу рулевой колонки."""
    b.M = Matrix.Translation(-HEAD_LOW)
    p = "bike_paint"
    across(b, -.045, .045, HEAD_LOW.y - .012, HEAD_LOW.z + .004, .014, p)
    for s in (-1, 1):
        b.tube([(s * .045, HEAD_LOW.y - .01, HEAD_LOW.z + .004), (s * .047, .46, .415), (s * .05, WHEEL, FRONT.z)], [.012, .010, .007], p, 7)
    b.tube(list(arc(FRONT, WHEEL + .028, 15, 165, 11)), .020, p, 6, cap=True)
    b.tube([HEAD_TOP, (0, .92, .278)], .011, "car_chrome", cap=True)
    b.tube([(0, .915, .28), (0, .925, .325)], .011, "car_chrome", cap=True)
    rise = .07 if step_through else .045
    for s in (-1, 1):
        b.tube([(0, .925, .325), (s * .10, .93, .33), (s * .20, .925 + rise, .27), (s * .26, .925 + rise, .17), (s * .275, .92 + rise, .05)],
               .0095, "car_chrome", 7)
        b.tube([(s * .262, .925 + rise, .155), (s * .276, .92 + rise, .035)], .016, "car_black", 8, cap=True)
        b.tube([(s * .20, .915 + rise, .285), (s * .235, .895 + rise, .16)], .004, "car_chrome", 4)
    b.tube([(.11, .935, .325), (.11, .965, .325)], [.024, .012], "car_chrome", 8, cap=True)  # звонок
    b.tube([(0, .80, .36), (0, .80, .40), (0, .80, .425)], [.022, .042, .044], "car_chrome", 10, cap=True)  # фара
    if step_through:
        # корзина из прутьев
        y0, y1, z0, z1, w = .70, .90, .46, .70, .15
        for y, k in ((y0, .85), (y0 + .1, .93), (y1, 1)):
            q = [(-w * k, y, z0), (w * k, y, z0), (w * k, y, z0 + (z1 - z0) * k), (-w * k, y, z0 + (z1 - z0) * k)]
            for i in range(4):
                b.tube([q[i], q[(i + 1) % 4]], .004, "car_chrome", 4)
        for i in range(7):
            x = -w + 2 * w * i / 6
            b.tube([(x, y1, z0), (x * .85, y0, z0), (x * .85, y0, z0 + (z1 - z0) * .85), (x, y1, z1)], .0025, "car_chrome", 3)
        for i in range(1, 6):
            z = (z1 - z0) * i / 6
            b.tube([(-w, y1, z0 + z), (-w * .85, y0, z0 + z * .85), (w * .85, y0, z0 + z * .85), (w, y1, z0 + z)], .0025, "car_chrome", 3)


def kickstand(b):
    """Подножка слева, стоящий велосипед на неё наклонён."""
    b.tube([(.035, .27, -.15), (.15, .022, -.20)], .006, "car_chrome", 6, cap=True)


def crank(b):
    ring(b, .088, .006, "car_chrome", 24, 4, x=-.045)
    for k in range(5):
        a = math.tau * k / 5
        b.tube([(-.045, 0, 0), (-.045, .088 * math.sin(a), .088 * math.cos(a))], .006, "car_chrome", 4)
    across(b, -.085, .085, 0, 0, .010, "car_chrome")
    for s in (-1, 1):
        b.tube([(s * .08, 0, 0), (s * .088, 0, s * ARM)], .010, "car_chrome", 6, cap=True)


def pedal(b, s):
    across(b, *sorted((0, s * .10)), 0, 0, .006, "car_black", 6)
    for z in (-.032, .032):
        b.box(*sorted((s * .02, s * .10)), -.013, .013, z - .011, z + .011, "car_black")


def stand(b):
    """Стойка для велосипедов на четыре места, вмурована в землю."""
    for s in (-1, 1):
        b.tube([(s * 1.25, -.4, 0), (s * 1.25, .0, 0), (s * 1.25, .06, 0)], .022, "metal_worn", 8)
        b.tube([(s * 1.25, .04, -.30), (s * 1.25, .04, .30)], .022, "metal_worn", 8, cap=True)
    for z in (-.28, .28):
        across(b, -1.25, 1.25, .05, z, .018, "metal_worn")
    for i in range(4):
        for x in (-.94 + i * .62, -.86 + i * .62):
            b.tube([(x, .05, -.28), (x, .42, -.22), (x, .50, -.05), (x, .44, .12), (x, .05, .28)], .010, "metal_worn", 6)
    b.solid(-1.25, 1.25, 0, .3, -.3, .3)  # ниже рамы велосипеда


def part(name, fill, origin=V((0, 0, 0)), parent=None):
    b = Mesh()
    fill(b)
    b.build(name)
    o = bpy.data.objects[name]
    o.location = (origin.x, -origin.z, origin.y)
    if parent:
        o.parent = bpy.data.objects[parent]


def bike(step_through):
    part("Frame", lambda b: frame(b, step_through))
    part("Steer", lambda b: steer(b, step_through), HEAD_LOW)
    part("WheelF", lambda b: wheel(b, False), FRONT - HEAD_LOW, "Steer")
    part("WheelR", lambda b: wheel(b, True), REAR)
    part("Kickstand", kickstand)
    part("Crank", crank, CRANK)
    for s, title in ((1, "PedalL"), (-1, "PedalR")):
        part(title, lambda b: pedal(b, s), V((s * .09, 0, s * ARM)), "Crank")


ITEMS = {"bike_road": lambda: bike(False), "bike_step": lambda: bike(True), "bike_stand": lambda: part("bike_stand", stand)}


def main():
    out = ROOT / "bikes"
    out.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[1:] or ITEMS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        ITEMS[name]()
        bpy.ops.export_scene.gltf(filepath=str(out / f"{name}.glb"), export_format="GLB", export_yup=True, export_apply=True,
                                  export_cameras=False, export_lights=False, export_animations=False, export_image_format="NONE")


if __name__ == "__main__":
    main()
