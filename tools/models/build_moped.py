#!/usr/bin/env python3
"""Старый мопед трудовика -> assets/models/props/moped_old.glb, краска к нему в assets/materials/moped_paint.tres.

Запуск из корня проекта: python3 tools/models/build_moped.py   (нужны bpy, numpy и pillow)
Модель своя, по типу советских «Карпат». Размеры в метрах, переднее колесо смотрит по +Z, стоит на подножке слева (+X).
На багажнике ящик с инструментом, рядом канистра. Ставит его сцена world/school_moped.tscn.
"""
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector as V
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_props as bp  # noqa: E402
from build_bikes import across, arc, ring  # noqa: E402
from make_school_wear import noise, smooth  # noqa: E402

bp.COLORS.update(moped_paint=(.3, .04, .04), car_chrome=(.7, .7, .7), car_black=(.03, .03, .03), worn_metal=(.08, .07, .06),
                 worn_tire=(.03, .03, .03), car_lens=(.7, .7, .7), car_tail=(.5, .02, .02), worn_green=(.12, .25, .14))
R = .28
REAR, FRONT = V((0, R, -.60)), V((0, R, .60))
LOW, TOP = V((0, .60, .395)), V((0, .80, .31))  # рулевая колонка
P, CH, WM, BK = "moped_paint", "car_chrome", "worn_metal", "car_black"
LEAN = 8  # наклон на подножку, градусы


def write_paint():
    """Вишнёвая краска: выгорела, местами сколы до ржавчины."""
    rng = np.random.default_rng(12)
    k = smooth(noise(rng, 256, 256, 3, 90, 1.1), 1.75, 1.95)[..., None]
    fade = noise(rng, 256, 256, 1, 10)[..., None]
    rgb = np.array([.42, .10, .09]) * (1 + .07 * fade) + .012 * noise(rng, 256, 256, 30, 200, .3)[..., None]
    rgb = rgb * (1 - k) + np.array([.27, .15, .09]) * k
    assets = bp.ROOT.parent
    Image.fromarray((np.clip(rgb, 0, 1) * 255).astype("uint8")).save(assets / "textures/moped_paint.png", optimize=True)
    (assets / "materials/moped_paint.tres").write_text(
        '[gd_resource type="StandardMaterial3D" format=3]\n\n[ext_resource type="Texture2D" path="res://assets/textures/moped_paint.png" id="1"]\n\n'
        '[resource]\nalbedo_texture = ExtResource("1")\nroughness = 0.5\nmetallic = 0.1\nuv1_scale = Vector3(1.6, 1.6, 1.6)\ntexture_filter = 5\n',
        encoding="utf-8")


def loft(b, sections, mat, n=12, power=2.6):
    """Гладкое тело вдоль Z. sections: (z, центр y, полуширина, полувысота), сечение скруглённый прямоугольник."""
    def ringpts(s):
        z, y, rx, ry = s
        out = []
        for k in range(n):
            c, d = math.cos(math.tau * k / n), math.sin(math.tau * k / n)
            out.append(V((math.copysign(abs(c) ** (2 / power), c) * rx, y + math.copysign(abs(d) ** (2 / power), d) * ry, z)))
        return out
    rings = [ringpts(s) for s in sections]
    nr = []
    for i, r in enumerate(rings):
        a, c = rings[max(i - 1, 0)], rings[min(i + 1, len(rings) - 1)]
        nr.append([(r[(k + 1) % n] - r[k - 1]).cross(c[k] - a[k]).normalized() for k in range(n)])
    for i in range(len(rings) - 1):
        for k in range(n):
            j = (k + 1) % n
            pts = [rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]]
            b.face(pts, [(p.z, p.y + p.x) for p in pts], mat, [nr[i][k], nr[i][j], nr[i + 1][j], nr[i + 1][k]])
    for r, rev in ((rings[0], True), (rings[-1], False)):
        r = r[::-1] if rev else r
        b.face(r, [(p.x, p.y) for p in r], mat)


def guard(b, c, r, a0, a1, wide, mat, n=10):
    """Крыло: желобок по дуге вокруг колеса, видно с обеих сторон."""
    prof = [(-wide, -.035), (-wide * .8, 0), (0, .012), (wide * .8, 0), (wide, -.035)]
    rows = []
    for k in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * k / n)
        d = V((0, math.sin(a), math.cos(a)))
        rows.append([c + d * (r + h) + V((x, 0, 0)) for x, h in prof])
    for p, q in zip(rows, rows[1:]):
        for i in range(4):
            f = [p[i], p[i + 1], q[i + 1], q[i]]
            uv = [(v.z, v.x + v.y) for v in f]
            b.face(f, uv, mat)
            b.face(f[::-1], uv[::-1], mat)


def wheel(b, c):
    with b.at(0, c.y, c.z):
        ring(b, R - .032, .032, "worn_tire", 26, 7)
        ring(b, R - .068, .013, CH, 26, 4)
        across(b, -.045, .045, 0, 0, .058, "metal_grey", 12)
        across(b, -.075, .075, 0, 0, .010, WM, 6)
        for k in range(20):
            a, side = math.tau * k / 20, .036 * (1 if k % 2 else -1)
            h = a + (.6 if k % 4 < 2 else -.6)
            b.tube([(side, .055 * math.sin(h), .055 * math.cos(h)), (0, (R - .07) * math.sin(a), (R - .07) * math.cos(a))], .0018, CH, 3)


def engine(b):
    """Мотор: картер, цилиндр с рёбрами вперёд, карбюратор, глушитель справа (-X)."""
    loft(b, [(-.15, .30, .05, .06), (-.10, .30, .075, .085), (.02, .31, .08, .09), (.10, .33, .055, .065)], "metal_grey", 12, 3)
    for s in (-1, 1):
        across(b, *sorted((s * .07, s * .098)), .30, -.06, .066, "metal_grey", 14)
    with b.at(0, .345, .07, rx=62):
        b.tube([(0, 0, 0), (0, .17, 0)], .038, "metal_grey", 10, cap=True)
        for k in range(7):
            w = .058 if k < 5 else .064
            b.box(-w, w, .03 + k * .021, .036 + k * .021, -w, w, "metal_grey")
        b.tube([(0, .17, 0), (0, .205, 0)], .009, BK, 6, cap=True)
    b.tube([(0, .39, .06), (0, .445, .03), (0, .455, -.03)], [.018, .026, .026], "metal_grey", 8, cap=True)
    b.tube([(0, .455, -.03), (0, .46, -.12)], .038, BK, 8, cap=True)
    b.tube([(-.03, .36, .18), (-.06, .29, .20), (-.095, .20, .14), (-.105, .175, -.02)], .015, WM, 8)
    b.tube([(-.105, .175, -.04), (-.105, .175, .0), (-.108, .18, -.10), (-.12, .215, -.52), (-.12, .22, -.57)], [.015, .027, .034, .034, .016], WM, 10, cap=True)
    b.tube([(-.12, .22, -.56), (-.12, .222, -.61)], .011, WM, 6)
    across(b, -.17, .17, .215, -.06, .010, WM, 6)     # подножки и педали
    for s in (-1, 1):
        across(b, *sorted((s * .13, s * .215)), .215, -.06, .017, BK, 8)
    b.tube([(.10, .25, -.02), (.125, .225, .08), (.15, .225, .12)], .007, CH, 5, cap=True)
    # цепь в кожухе слева
    b.box(.052, .066, .325, .345, -.60, -.10, WM)
    b.box(.055, .062, .235, .242, -.60, -.10, WM)


def frame(b):
    b.tube([LOW + V((0, -.02, .008)), TOP + V((0, .02, -.008))], .026, P, 10, cap=True)
    b.tube([TOP + V((0, -.05, 0)), (0, .66, .10), (0, .60, -.18), (0, .60, -.34)], .019, P, 8)
    b.tube([LOW, (0, .46, .29), (0, .30, .14), (0, .24, .08)], .019, P, 8)
    for s in (-1, 1):
        x = s * .06
        b.tube([(s * .02, .62, -.10), (x, .655, -.24), (x, .665, -.62), (x, .66, -.74)], .011, P, 7, cap=True)
        b.tube([(s * .03, .60, -.20), (s * .05, .34, -.14)], .013, P, 7)
        b.tube([(s * .05, .30, -.14), (s * .075, R, -.62)], .013, P, 7, cap=True)
        b.tube([(s * .085, R + .02, -.585), (s * .085, .44, -.535)], .019, BK, 8, cap=True)   # амортизатор
        b.tube([(s * .085, .44, -.535), (s * .08, .655, -.475)], .023, CH, 8, cap=True)
        # боковая крышка
        with b.at(s * .055, .50, -.20, ry=90 * s):
            b.plate([(-.11, -.07), (.10, -.085), (.12, .05), (-.07, .07)] if s > 0 else [(-.10, -.085), (.11, -.07), (.07, .07), (-.12, .05)], 0, .028, P, P)
    loft(b, [(.30, .735, .03, .035), (.27, .735, .075, .07), (.19, .735, .105, .09), (.07, .725, .11, .092), (-.05, .70, .09, .075),
             (-.12, .685, .05, .05)], P, 14, 2.5)
    b.tube([(0, .82, .13), (0, .845, .128)], .027, CH, 10, cap=True)
    for s in (-1, 1):
        b.box(*sorted((s * .1085, s * .113)), .70, .712, .0, .22, CH)
        with b.at(s * .1135, .745, .12, ry=90 * s):
            b.text("Карпаты", 0, 0, 0, .05, "car_lens")
    loft(b, [(-.09, .715, .07, .025), (-.13, .72, .10, .04), (-.30, .725, .115, .045), (-.50, .735, .11, .045), (-.57, .735, .08, .03)], BK, 12, 3.2)
    across(b, -.117, .117, .742, -.31, .006, CH, 5)
    guard(b, REAR, R + .035, 30, 190, .055, P)
    b.box(-.035, .035, .415, .465, -.935, -.89, BK)     # фонарь
    b.box(-.03, .03, .42, .46, -.952, -.935, "car_tail", skip="Z")


def steer(b):
    """Вилка, фара, руль. Руль немного повёрнут к подножке, как у стоящего мопеда."""
    mid = LOW.lerp(TOP, .5)
    ax = (TOP - LOW).normalized()
    from mathutils import Matrix
    old = b.M
    b.M = b.M @ Matrix.Translation(mid) @ Matrix.Rotation(math.radians(20), 4, ax) @ Matrix.Translation(-mid)
    wheel(b, FRONT)
    for y in (LOW + V((0, -.03, .012)), TOP + V((0, .03, -.012))):
        b.box(-.095, .095, y.y - .012, y.y + .012, y.z - .01, y.z + .06, P)
    for s in (-1, 1):
        x = s * .078
        b.tube([(x, TOP.y + .03, TOP.z + .03), (x, .50, .485)], .017, CH, 8, cap=True)
        b.tube([(x, .53, .472), (x, R - .02, .605)], .023, P, 8, cap=True)
    guard(b, FRONT, R + .035, 20, 150, .05, P, 9)
    for s in (-1, 1):
        b.tube([(s * .05, R + .30, .60), (s * .075, R + .12, .56)], .005, CH, 4)
    with b.at(0, .775, .43):
        b.tube([(0, 0, -.06), (0, 0, -.02), (0, 0, .05), (0, 0, .062)], [.03, .07, .082, .085], P, 14, cap=True)
        b.tube([(0, 0, .0625), (0, 0, .068)], [.085, .078], CH, 14, cap=True)
        b.tube([(0, 0, .0685), (0, 0, .078)], [.072, .05], "car_lens", 14, cap=True)
    b.tube([(0, .865, .36), (0, .90, .345)], [.035, .038], BK, 12, cap=True)   # спидометр
    b.tube([(0, .9005, .345), (0, .903, .3445)], .03, "car_lens", 12, cap=True)
    for s in (-1, 1):
        b.tube([(0, .86, .32), (s * .07, .87, .32), (s * .16, .955, .30), (s * .26, .965, .24), (s * .34, .955, .17)], .011, CH, 8)
        b.tube([(s * .255, .965, .243), (s * .35, .954, .163)], .017, BK, 8, cap=True)
        b.tube([(s * .22, .962, .285), (s * .33, .945, .215)], .0045, CH, 5, cap=True)
        b.tube([(s * .22, .96, .27), (s * .10, .90, .40), (s * .03, .70, .42)], .0035, BK, 4)
    b.tube([(.20, .965, .275), (.24, 1.08, .27), (.255, 1.10, .265)], .005, CH, 5)   # зеркало
    b.tube([(.262, 1.11, .262), (.262, 1.11, .25)], [.046, .05], BK, 12, cap=True)
    b.tube([(.262, 1.11, .2495), (.262, 1.11, .248)], .044, CH, 12, cap=True)
    b.M = old


def rack(b):
    """Багажник, на нём деревянный ящик трудовика с торчащими ручками."""
    for s in (-1, 1):
        b.tube([(s * .085, .775, -.54), (s * .085, .775, -.90)], .006, WM, 5, cap=True)
        b.tube([(s * .085, .775, -.84), (s * .08, .33, -.62)], .006, WM, 5)
    for z in (-.56, -.68, -.80, -.90):
        across(b, -.085, .085, .775, z, .005, WM, 5)
    x, y, z0, z1, h, w = .15, .785, -.94, -.56, .15, "wood_light"
    b.box(-x, x, y, y + .012, z0, z1, w)
    for s in (-1, 1):
        b.box(*sorted((s * (x - .013), s * x)), y, y + h, z0, z1, w)
    for z in (z0, z1 - .013):
        b.box(-x, x, y, y + h + .07, z, z + .013, w)
    b.tube([(0, y + h + .045, z0), (0, y + h + .045, z1)], .013, w, 8)
    b.tube([(.07, y + .05, -.80), (.09, y + .24, -.70)], .013, w, 7, cap=True)      # молоток
    with b.at(.095, y + .25, -.695, ry=40):
        b.box(-.05, .045, -.015, .015, -.014, .014, WM)
    b.tube([(-.08, y + .06, -.66), (-.075, y + .20, -.66)], .014, "car_tail", 7, cap=True)  # отвёртка
    b.tube([(-.05, y + .06, -.78), (-.06, y + .21, -.76)], .011, BK, 6, cap=True)
    for z in (-.66, -.84):                                   # резиновый жгут
        b.tube([(-.155, y - .01, z), (-.155, y + h + .004, z), (0, y + h + .062, z), (.155, y + h + .004, z), (.155, y - .01, z)], .006, BK, 5)


def can(b):
    """Канистра у стены."""
    with b.at(-.42, 0, -.55, ry=14):
        loft(b, [(-.065, .20, .13, .17), (-.05, .20, .15, .19), (.05, .20, .15, .19), (.065, .20, .13, .17)], "worn_green", 12, 7)
        b.tube([(-.10, .385, 0), (-.085, .435, 0), (.03, .435, 0), (.045, .385, 0)], .008, "worn_green", 6)
        b.tube([(.10, .375, 0), (.115, .43, 0)], .022, WM, 8, cap=True)
        b.solid(-.16, .16, 0, .42, -.08, .08)


def main():
    write_paint()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    b = bp.Mesh()
    with b.at(rz=-LEAN):  # влево, в сторону +X
        wheel(b, REAR)
        frame(b)
        engine(b)
        steer(b)
        rack(b)
        b.solid(-.13, .13, .05, .85, -.95, .55)
        b.solid(-.36, .36, .85, 1.02, .10, .42)
        b.solid(-.10, .10, .0, .75, .55, .90)
    t = math.radians(LEAN)
    b.tube([(.05 + .25 * math.sin(t), .22, -.12), (.235, .012, -.20)], .009, WM, 6, cap=True)
    b.box(.21, .265, 0, .012, -.225, -.175, WM)
    can(b)
    b.build("moped_old")
    out = bp.ROOT / "props/moped_old.glb"
    bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", export_yup=True, export_apply=True,
                              export_cameras=False, export_lights=False, export_animations=False, export_image_format="NONE")


if __name__ == "__main__":
    main()
