#!/usr/bin/env python3
"""«Карпаты», «Дельта» и «Урал» с коляской -> assets/models/mopeds/{karpaty,delta,ural}.glb.

Запуск из корня проекта: python3 tools/models/build_soviet_motos.py [имя ...]   (нужны bpy, numpy и pillow)
Модели свои, по типу советской техники, без надписей и эмблем. Размеры в метрах, начало координат на земле между
осями, переднее колесо смотрит по +Z, левая сторона +X, коляска справа (-X). Колёса и руль отдельными узлами,
пустые узлы GripL/R, PegL/R, Seat, Exhaust и Lamp показывают, где сидит седок, где дым и свет.
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector as V

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_props as bp  # noqa: E402
from build_bikes import across  # noqa: E402
from build_moped import loft as raw_loft  # noqa: E402

bp.COLORS.update(moto_paint=(.35, .03, .03), moto_second=(.75, .72, .62), car_chrome=(.7, .7, .7), car_black=(.03, .03, .03),
                 car_tire=(.03, .03, .03), car_rim=(.55, .55, .56), car_lens=(.8, .8, .8), car_tail=(.5, .02, .02),
                 car_amber=(.8, .35, .03), car_seat=(.06, .05, .05))
P, P2, CH, BK, MG, MD, ST = "moto_paint", "moto_second", "car_chrome", "car_black", "metal_grey", "metal_dark", "car_seat"
SIDES = (-1, 1)


# ---------------------------------------------------------------- общие детали

def loft(b, sections, mat, n=12, power=2.6):
    raw_loft(b, sorted(sections), mat, n, power)  # назад-вперёд, иначе грани вывернуты


def ring(b, r, tube, mat, n=26, m=7):
    """Кольцо вокруг оси X, гранями наружу."""
    for i in range(n):
        for k in range(m):
            pts, nrm = [], []
            for di, dk in ((0, 0), (0, 1), (1, 1), (1, 0)):
                a, c = math.tau * (i + di) / n, math.tau * (k + dk) / m
                d = V((math.sin(c), math.cos(c) * math.sin(a), math.cos(c) * math.cos(a)))
                pts.append(V((0, r * math.sin(a), r * math.cos(a))) + d * tube)
                nrm.append(d)
            b.face(pts, [(0, 0)] * 4, mat, nrm)


def fender(b, c, r, a0, a1, wide, mat, n=12, deep=.035):
    """Гладкое крыло вокруг колеса, углы от направления вперёд вверх."""
    prof = [(-wide, -deep), (-wide * .85, -deep * .25), (-wide * .4, .010), (wide * .4, .010), (wide * .85, -deep * .25), (wide, -deep)]
    lean = [-85, -50, -12, 12, 50, 85]
    rows = []
    for k in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * k / n)
        d = V((0, math.sin(a), math.cos(a)))
        rows.append([(c + d * (r + h) + V((x, 0, 0)), d * math.cos(math.radians(t)) + V((math.sin(math.radians(t)), 0, 0)))
                     for (x, h), t in zip(prof, lean)])
    for p, q in zip(rows, rows[1:]):
        for i in range(len(prof) - 1):
            f = [p[i], p[i + 1], q[i + 1], q[i]]
            uv = [(v.z, v.x + v.y) for v, _ in f]
            b.face([v for v, _ in f], uv, mat, [m for _, m in f])
            b.face([v - m * .003 for v, m in f][::-1], uv[::-1], mat, [-m for _, m in f][::-1])


def spoked(b, r, tube, hub, spokes, n=26):
    """Колесо со спицами, ось вдоль X."""
    ring(b, r - tube, tube, "car_tire", n, 7)
    ring(b, r - 2 * tube - .003, .012, CH, n, 4)
    across(b, -.042, .042, 0, 0, hub, MG, 12)
    across(b, -.08, .08, 0, 0, .010, MD, 6)
    far = r - 2 * tube - .004
    for k in range(spokes):
        a, side = math.tau * k / spokes, .034 * (1 if k % 2 else -1)
        h = a + (.6 if k % 4 < 2 else -.6)
        b.tube([(side, hub * .95 * math.sin(h), hub * .95 * math.cos(h)), (0, far * math.sin(a), far * math.cos(a))], .0019, CH, 3)


def star(b, r, tube):
    """Литое колесо-звезда."""
    ring(b, r - tube, tube, "car_tire", 26, 7)
    ring(b, r - 2 * tube - .006, .018, "car_rim", 26, 5)
    across(b, -.045, .045, 0, 0, .058, "car_rim", 12)
    across(b, -.08, .08, 0, 0, .010, MD, 6)
    far = r - 2 * tube - .012
    for k in range(5):
        a = math.tau * k / 5
        d, e = V((0, math.sin(a), math.cos(a))), V((0, math.cos(a), -math.sin(a)))
        for s in SIDES:
            b.tube([d * .045 + e * .022 * s, d * far + e * .034 * s], [.015, .011], "car_rim", 6)


def motor(b, pipe, angle, fins=7):
    """Мотор мокика: картер, цилиндр с рёбрами, карбюратор, выхлоп справа, цепь слева."""
    loft(b, [(-.15, .30, .05, .06), (-.10, .30, .075, .085), (.02, .31, .08, .09), (.10, .33, .055, .065)], MG, 12, 3)
    for s in SIDES:
        across(b, *sorted((s * .07, s * .098)), .30, -.06, .066, MG, 14)
    with b.at(0, .345, .07, rx=angle):
        b.tube([(0, 0, 0), (0, .17, 0)], .038, MG, 10, cap=True)
        for k in range(fins):
            w = .058 if k < fins - 2 else .066
            b.box(-w, w, .03 + k * .021, .036 + k * .021, -w, w, MG)
        b.tube([(0, .17, 0), (0, .205, 0)], .009, BK, 6, cap=True)
    b.tube([(0, .38, .04), (0, .445, .03), (0, .455, -.03)], [.018, .026, .026], MG, 8, cap=True)
    b.tube([(0, .455, -.03), (0, .46, -.12)], .038, BK, 8, cap=True)
    b.tube([(-.02, .375, .17), (-.05, .30, .21), (-.095, .20, .15), (-.105, .175, -.02)], .015, pipe, 8)
    b.tube([(-.105, .175, -.02), (-.106, .177, -.09), (-.12, .215, -.56), (-.12, .22, -.62)], [.015, .032, .034, .017], pipe, 10, cap=True)
    b.tube([(-.12, .219, -.60), (-.12, .223, -.66)], .011, MD, 6, cap=True)
    across(b, -.17, .17, .215, -.06, .010, MD, 6)
    b.tube([(-.10, .25, -.02), (-.125, .24, -.09), (-.13, .33, -.16), (-.16, .335, -.16)], .007, CH, 5, cap=True)   # кикстартер
    b.tube([(.10, .25, -.02), (.125, .225, .08), (.15, .225, .12)], .007, CH, 5, cap=True)   # переключение передач
    for s in SIDES:
        across(b, *sorted((s * .13, s * .215)), .215, -.06, .017, BK, 8)
    b.box(.052, .066, .325, .345, -.60, -.10, MD)
    b.box(.055, .062, .235, .242, -.60, -.10, MD)
    across(b, .050, .060, .28, -.60, .075, MD, 14)


def mirror(b, x, y, z):
    b.tube([(x, y, z), (x + .04, y + .11, z + .01), (x + .055, y + .135, z)], .005, CH, 5)
    b.tube([(x + .062, y + .145, z), (x + .062, y + .145, z - .012)], [.044, .050], BK, 12, cap=True)
    b.tube([(x + .062, y + .145, z - .0125), (x + .062, y + .145, z - .014)], .044, CH, 12, cap=True)


def forks(b, clamp_low, clamp_top, axle, x, top, slide, r=.017):
    """Телескопическая вилка: две траверсы, хромированные трубы и нижние стаканы."""
    d = (axle - clamp_top)
    for c in (clamp_low, clamp_top):
        b.box(-x - .018, x + .018, c.y - .012, c.y + .012, c.z - .075, c.z + .02, P if c is clamp_top else MD)
    for s in SIDES:
        a, e = V((s * x, clamp_top.y + .015, clamp_top.z - .004)), V((s * x, axle.y - .02, axle.z))
        mid = a + (e - a) * slide
        b.tube([a, mid + (e - a) * .03], r, CH, 8, cap=True)
        b.tube([mid, e], r * 1.38, top, 8, cap=True)
    return d


def bars(b, pts, r, grip0, grip1):
    """Руль по точкам левой половины, правая зеркальная. Ручки между grip0 и grip1."""
    for s in SIDES:
        b.tube([(s * x, y, z) for x, y, z in pts], r, CH, 8)
        g0, g1 = V((s * grip0[0], *grip0[1:])), V((s * grip1[0], *grip1[1:]))
        b.tube([g0, g1], .017, BK, 8, cap=True)
        fwd = V((0, -.004, .045))
        b.tube([g0 + fwd * .7 - (g1 - g0) * .3, g1 + fwd], .0045, CH, 5, cap=True)


# ---------------------------------------------------------------- мокики

R, TUBE = .28, .033
REAR, FRONT = V((0, R, -.60)), V((0, R, .60))
LOW, TOP = V((0, .60, .395)), V((0, .80, .31))


def backbone(b, second):
    """Хребтовая рама, маятник и амортизаторы, общие для двух мокиков."""
    b.tube([LOW + V((0, -.02, .008)), TOP + V((0, .02, -.008))], .026, P, 10, cap=True)
    b.tube([TOP + V((0, -.05, 0)), (0, .66, .10), (0, .60, -.18), (0, .61, -.32), (0, .66, -.45)], .019, P, 8, cap=True)
    b.tube([LOW, (0, .46, .29), (0, .30, .14), (0, .24, .08)], .019, P, 8, cap=True)
    across(b, -.07, .07, .663, -.45, .011, P, 6)
    for s in SIDES:
        x = s * .065
        b.tube([(s * .02, .62, -.10), (x, .655, -.24), (x, .665, -.62), (x, .66, -.76)], .011, P, 7, cap=True)
        b.tube([(s * .03, .60, -.20), (s * .05, .34, -.14)], .013, P, 7)
        b.tube([(s * .05, .30, -.14), (s * .075, R, -.63)], .013, P, 7, cap=True)
        b.tube([(s * .09, R + .01, -.59), (s * .09, .46, -.54)], .017, BK, 8, cap=True)
        b.tube([(s * .09, .45, -.542), (s * .085, .66, -.48)], .023, second, 8, cap=True)


def karpaty_frame(b):
    backbone(b, CH)
    motor(b, CH, 62)
    b.box(-.06, .06, .44, .565, -.285, -.135, BK)
    # бак: длинный, круглый, с выемкой под колени сзади
    loft(b, [(.315, .725, .03, .035), (.29, .735, .085, .075), (.20, .745, .122, .100), (.11, .742, .124, .100), (.04, .735, .100, .092),
             (-.05, .722, .084, .082), (-.13, .705, .07, .06), (-.16, .70, .04, .035)], P, 16, 2.4)
    for s in SIDES:   # светлая полоса на боку
        b.tube([(s * .118, .775, .235), (s * .1245, .762, .15), (s * .109, .745, .06), (s * .0855, .725, -.045)], .006, P2, 5, cap=True)
    b.tube([(0, .835, .16), (0, .856, .157)], .028, CH, 10, cap=True)
    # плоское длинное седло с хромированным кантом
    loft(b, [(-.10, .745, .055, .025), (-.14, .745, .095, .040), (-.30, .745, .118, .042), (-.56, .752, .120, .042), (-.68, .757, .112, .038),
             (-.715, .758, .07, .022)], ST, 12, 3.4)
    for s in SIDES:
        b.tube([(s * .096, .718, -.15), (s * .119, .718, -.30), (s * .121, .725, -.56), (s * .108, .732, -.69)], .005, CH, 5, cap=True)
        with b.at(s * .060, .50, -.21, ry=90 * s):    # овальная крышка
            b.plate([(.105 * math.cos(t), .08 * math.sin(t)) for t in (math.tau * k / 14 for k in range(14))], 0, .022, P, P)
    fender(b, REAR, R + .025, 18, 172, .052, CH)
    for s in SIDES:
        b.tube([(s * .049, R + .29, -.60), (s * .065, .665, -.60)], .006, CH, 5)
    # багажник
    for s in SIDES:
        b.tube([(s * .075, .70, -.62), (s * .082, .775, -.73), (s * .082, .78, -.90)], .006, CH, 5, cap=True)
        b.tube([(s * .082, .78, -.86), (s * .088, .45, -.545)], .005, CH, 5)
    for z in (-.75, -.825, -.90):
        across(b, -.082, .082, .78, z, .005, CH, 5)
    tail(b, .580, -.795)


def tail(b, y, z, square=False):
    """Кронштейн, фонарь и поворотники."""
    b.tube([(0, y + .02, z + .09), (0, y, z)], .012, BK, 6, cap=True)
    if square:
        b.box(-.06, .06, y - .03, y + .03, z - .03, z + .01, BK)
        b.box(-.055, .055, y - .025, y + .025, z - .045, z - .03, "car_tail", skip="Z")
    else:
        b.tube([(0, y, z + .01), (0, y, z - .03)], [.030, .042], BK, 12, cap=True)
        b.tube([(0, y, z - .03), (0, y, z - .05)], [.038, .030], "car_tail", 12, cap=True)
    across(b, -.10, .10, y + .012, z + .03, .005, CH, 5)
    for s in SIDES:
        b.tube([(s * .115, y + .012, z + .05), (s * .115, y + .012, z + .01)], [.014, .026], BK, 8, cap=True)
        b.tube([(s * .115, y + .012, z + .01), (s * .115, y + .012, z - .008)], [.025, .018], "car_amber", 8, cap=True)


def karpaty_steer(b):
    forks(b, LOW + V((0, -.02, .05)), TOP + V((0, .03, .045)), FRONT, .078, P, .42)
    fender(b, FRONT, R + .025, 12, 158, .048, CH, 11)
    for s in SIDES:
        b.tube([(s * .045, R + .29, .60), (s * .078, R + .11, .585)], .005, CH, 4)
    with b.at(0, .755, .46):
        b.tube([(0, 0, -.07), (0, 0, -.03), (0, 0, .04), (0, 0, .055)], [.035, .075, .088, .090], BK, 16, cap=True)
        b.tube([(0, 0, .0555), (0, 0, .066)], [.090, .080], CH, 16, cap=True)
        b.tube([(0, 0, .0665), (0, 0, .078)], [.075, .045], "car_lens", 16, cap=True)
    for s in SIDES:
        b.tube([(s * .078, .755, .415), (s * .10, .755, .44)], .008, CH, 5, cap=True)
    b.tube([(0, .845, .385), (0, .905, .365)], [.036, .040], BK, 12, cap=True)
    b.tube([(0, .9055, .365), (0, .908, .364)], .032, "car_lens", 12, cap=True)
    bars(b, [(0, .855, .33), (.07, .865, .33), (.15, .96, .30), (.24, .975, .25), (.34, .962, .17)], .011, (.255, .9735, .239), (.35, .96, .162))
    for s in SIDES:
        b.tube([(s * .22, .965, .27), (s * .10, .90, .41), (s * .03, .70, .42)], .0035, BK, 4)
    mirror(b, .21, .975, .27)


def prism(b, rows, mat):
    """Гранёное тело: rows это сечения вдоль Z (z, полуширина низа, середины и верха, высоты этих уровней)."""
    rows = sorted(rows)
    out = []
    for z, (x0, y0), (x1, y1), (x2, y2) in rows:
        out.append([V((x0, y0, z)), V((x1, y1, z)), V((x2, y2, z)), V((-x2, y2, z)), V((-x1, y1, z)), V((-x0, y0, z))])
    for p, q in zip(out, out[1:]):
        for i in range(6):
            j = (i + 1) % 6
            f = [p[i], p[j], q[j], q[i]]
            b.face(f, [(v.z, v.y + v.x) for v in f], mat)
    b.face(out[0][::-1], [(v.x, v.y) for v in out[0][::-1]], mat)
    b.face(out[-1], [(v.x, v.y) for v in out[-1]], mat)


def delta_frame(b):
    backbone(b, P2)
    motor(b, MD, 48, 8)
    # гранёный бак с плоским верхом и светлой накладкой
    prism(b, [(.31, (.05, .69), (.075, .75), (.05, .80)), (.25, (.085, .665), (.118, .755), (.085, .835)),
              (.05, (.09, .655), (.122, .745), (.088, .832)), (-.10, (.07, .655), (.095, .72), (.07, .785)),
              (-.155, (.05, .665), (.07, .71), (.05, .745))], P)
    for s in SIDES:
        f = [V((s * .1165, .760, .24)), V((s * .0955, .813, .235)), V((s * .099, .806, .06)), V((s * .1115, .745, -.01))]
        o = V((s * .004, .002, 0))
        pts = [q + o for q in (f if s < 0 else f[::-1])]
        b.face(pts, [(q.z, q.y) for q in pts], P2)
    b.tube([(0, .828, .15), (0, .85, .15)], .030, BK, 10, cap=True)
    # боковые панели тянутся под седлом к хвосту
    for s in SIDES:
        with b.at(s * .070, 0, 0, ry=90 * s):
            out = [(.05, .635), (.13, .44), (.29, .42), (.40, .58), (.74, .655), (.74, .70), (.12, .70)]
            out = out if s > 0 else [(-x, y) for x, y in out][::-1]
            b.plate(out, 0, .030, P, P)
        with b.at(s * .1005, 0, 0, ry=90 * s):
            out = [(.155, .47), (.275, .455), (.35, .57), (.125, .59)]
            out = out if s > 0 else [(-x, y) for x, y in out][::-1]
            b.plate(out, 0, .004, P2, P2)
    # седло со ступенькой под пассажира и горбик за ним
    loft(b, [(-.11, .735, .06, .025), (-.15, .742, .10, .040), (-.30, .742, .122, .040), (-.395, .745, .125, .043), (-.43, .775, .122, .060),
             (-.52, .790, .118, .056), (-.68, .800, .108, .052), (-.71, .80, .08, .035)], ST, 12, 4)
    prism(b, [(-.69, (.09, .70), (.10, .76), (.085, .855)), (-.78, (.08, .705), (.088, .765), (.07, .85)),
              (-.86, (.06, .72), (.065, .765), (.05, .815))], P)
    fender(b, REAR, R + .025, 25, 175, .055, BK)
    b.box(-.03, .03, .575, .70, -.79, -.74, BK)
    for s in SIDES:     # поручень
        b.tube([(s * .125, .735, -.50), (s * .135, .80, -.62), (s * .11, .875, -.84), (0, .88, -.875)], .008, CH, 6)
        b.tube([(s * .10, .70, -.50), (s * .125, .735, -.50)], .008, CH, 6, cap=True)
    tail(b, .755, -.875, True)


def delta_steer(b):
    forks(b, LOW + V((0, -.02, .05)), TOP + V((0, .03, .045)), FRONT, .078, MD, .45)
    fender(b, FRONT, R + .028, 30, 150, .052, P, 10, .045)
    for s in SIDES:
        b.tube([(s * .05, R + .28, .59), (s * .078, R + .14, .575)], .007, MD, 5)
    # прямоугольная фара в щитке с козырьком
    prism(b, [(.43, (.07, .675), (.085, .76), (.06, .84)), (.50, (.085, .67), (.105, .755), (.085, .845))], P)
    b.box(-.072, .072, .695, .80, .50, .506, CH, skip="z")
    b.box(-.064, .064, .702, .793, .506, .512, "car_lens", skip="z")
    top = [V((-.085, .845, .50)), V((.085, .845, .50)), V((.055, .93, .44)), V((-.055, .93, .44))]
    b.face(top, [(q.x, q.y) for q in top], BK)
    b.face(top[::-1], [(q.x, q.y) for q in top[::-1]], BK)
    b.box(-.065, .065, .84, .90, .375, .435, BK)
    b.box(-.055, .055, .9005, .902, .38, .43, "car_lens", skip="y")
    bars(b, [(0, .855, .33), (.06, .865, .33), (.14, .985, .30), (.25, 1.0, .25), (.35, .985, .17)], .011, (.265, .998, .238), (.36, .983, .162))
    across(b, -.145, .145, .965, .305, .007, CH, 6)
    for s in SIDES:
        b.tube([(s * .23, .99, .265), (s * .10, .92, .41), (s * .03, .70, .42)], .0035, BK, 4)
        across(b, *sorted((s * .085, s * .14)), .70, .46, .005, BK, 5)
        b.tube([(s * .15, .70, .445), (s * .15, .70, .475)], [.014, .026], BK, 8, cap=True)
        b.tube([(s * .15, .70, .475), (s * .15, .70, .493)], [.025, .018], "car_amber", 8, cap=True)


def moped_stand(b):
    b.tube([(.06, .225, -.10), (.235, .038, -.17)], .009, MD, 6, cap=True)
    b.tube([(.235, .038, -.17), (.262, .040, -.20)], .010, MD, 6, cap=True)


# ---------------------------------------------------------------- «Урал»

UR, UT = .35, .048
U_REAR, U_FRONT, U_SIDE = V((0, UR, -.75)), V((0, UR, .75)), V((-1.14, UR, -.52))
U_LOW, U_TOP = V((0, .66, .50)), V((0, .86, .40))
CAR = -.67  # середина кузова коляски


def ural_engine(b):
    """Оппозит: цилиндры в стороны, коробка за ним, карданный вал справа, два глушителя."""
    loft(b, [(-.24, .42, .06, .08), (-.18, .42, .10, .12), (-.02, .42, .105, .13), (.02, .42, .125, .155), (.24, .42, .125, .155), (.29, .42, .09, .12)], MG, 14, 4)
    b.tube([(0, .46, .285), (0, .46, .325)], [.085, .07], MG, 14, cap=True)
    b.box(-.09, .09, .255, .275, .0, .26, MD)
    for s in SIDES:
        c = V((0, .44, .13 + s * .012))
        across(b, *sorted((s * .11, s * .36)), c.y, c.z, .050, MG, 12)
        for k in range(7):
            x = s * (.155 + k * .024)
            across(b, *sorted((x, x + s * .008)), c.y, c.z, .082 if k < 5 else .088, MG, 14)
        # головка с крышкой клапанов
        with b.at(s * .345, c.y, c.z, ry=90 * s):
            loft(b, [(-.02, 0, .082, .078), (.02, 0, .084, .080), (.045, 0, .070, .066), (.055, 0, .04, .04)], MG, 12, 3)
        # карбюратор и патрубок к воздушному фильтру
        b.tube([(s * .29, c.y + .05, c.z - .07), (s * .27, .50, .0), (s * .25, .505, -.05)], .024, MG, 8, cap=True)
        b.tube([(s * .25, .505, -.05), (s * .17, .53, -.13), (s * .06, .55, -.16)], .020, BK, 8, cap=True)
        # выхлоп
        b.tube([(s * .30, c.y - .03, c.z + .06), (s * .30, .36, .25), (s * .24, .25, .23), (s * .19, .215, .10), (s * .19, .215, -.25)], .019, CH, 8)
        b.tube([(s * .19, .215, -.22), (s * .195, .22, -.32), (s * .20, .245, -.85), (s * .20, .25, -.93)], [.019, .042, .044, .022], CH, 12, cap=True)
        b.tube([(s * .20, .25, -.92), (s * .20, .252, -.96)], .015, MD, 6, cap=True)
        across(b, *sorted((s * .08, s * .30)), .285, -.10, .011, MD, 6)
        across(b, *sorted((s * .20, s * .31)), .285, -.10, .018, BK, 8)
    b.tube([(0, .55, -.11), (0, .55, -.19)], .07, MD, 12, cap=True)
    b.tube([(-.085, .36, -.20), (-.10, UR, -.72)], .016, MD, 8)
    b.tube([(-.055, UR, -.75), (-.125, UR, -.75)], [.085, .065], MG, 14, cap=True)
    b.tube([(.11, .36, -.18), (.14, .36, -.20), (.15, .47, -.24), (.21, .475, -.24)], .008, CH, 6, cap=True)


def ural_frame(b):
    b.tube([U_LOW + V((0, -.03, .015)), U_TOP + V((0, .02, -.01))], .031, P, 10, cap=True)
    b.tube([U_TOP + V((0, -.03, 0)), (0, .80, .10), (0, .73, -.20)], .021, P, 8)
    for s in SIDES:
        x = s * .13
        b.tube([(s * .015, .66, .49), (s * .09, .50, .385), (x, .29, .32), (x, .245, .24), (x, .245, -.20), (x, .30, -.30), (x * .9, .71, -.36)], .016, P, 8)
        b.tube([(0, .73, -.20), (s * .10, .715, -.36), (s * .12, .72, -.80)], .014, P, 7, cap=True)
        b.tube([(x, .33, -.27), (s * .10, UR, -.80)], .017, P, 8, cap=True)
        b.tube([(s * .135, UR, -.73), (s * .135, .50, -.68)], .020, BK, 8, cap=True)
        b.tube([(s * .135, .48, -.685), (s * .135, .72, -.61)], .030, P, 10, cap=True)
    across(b, -.14, .14, .71, -.62, .012, P, 6)
    ural_engine(b)
    # каплевидный бак, колени по бокам
    loft(b, [(.40, .80, .035, .04), (.37, .81, .09, .075), (.28, .825, .145, .108), (.16, .825, .157, .112), (.02, .81, .135, .100),
             (-.10, .795, .10, .078), (-.18, .782, .065, .05), (-.205, .778, .03, .02)], P, 18, 2.3)
    for s in SIDES:
        b.tube([(s * .151, .80, .10), (s * .162, .80, .10)], [.055, .045], BK, 12, cap=True)
        b.tube([(s * .095, .872, .355), (s * .137, .875, .28), (s * .148, .88, .16), (s * .120, .865, .02), (s * .078, .838, -.11)], .0055, P2, 5, cap=True)
    b.tube([(0, .925, .20), (0, .95, .20)], .034, CH, 12, cap=True)
    # двойное седло
    loft(b, [(-.16, .79, .07, .03), (-.20, .795, .12, .05), (-.36, .785, .145, .055), (-.50, .80, .148, .058), (-.80, .815, .135, .055), (-.86, .815, .09, .035)], ST, 14, 3.2)
    b.tube([(-.05, .87, -.49), (.05, .87, -.49)], .010, CH, 6, cap=True)
    for s in SIDES:
        b.tube([(s * .05, .87, -.49), (s * .145, .835, -.49), (s * .15, .80, -.49)], .007, BK, 5, cap=True)
    fender(b, U_REAR, UR + .035, 15, 190, .085, P, 14, .07)
    for s in SIDES:
        b.tube([(s * .086, .66, -.95), (s * .125, .715, -.79)], .010, P, 6)
    b.tube([(0, .60, -1.05), (0, .60, -1.11)], [.05, .045], BK, 12, cap=True)
    b.tube([(0, .60, -1.11), (0, .60, -1.13)], [.040, .030], "car_tail", 12, cap=True)


def ural_steer(b):
    forks(b, U_LOW + V((0, -.01, .065)), U_TOP + V((0, .035, .05)), U_FRONT, .105, P, .40, .023)
    for s in SIDES:   # кожухи перьев
        b.tube([(s * .105, .86, .458), (s * .105, .655, .558)], .031, P, 10, cap=True)
    fender(b, U_FRONT, UR + .035, -5, 165, .080, P, 14, .07)
    for s in SIDES:
        b.tube([(s * .082, UR + .33, .74), (s * .105, UR + .16, .695)], .007, P, 5)
        b.tube([(s * .083, UR + .10, 1.055), (s * .10, UR, .76)], .006, P, 5)
    with b.at(0, .815, .60):
        b.tube([(0, 0, -.11), (0, 0, -.08), (0, 0, -.01), (0, 0, .05), (0, 0, .065)], [.03, .07, .103, .112, .112], P, 18, cap=True)
        b.tube([(0, 0, .0655), (0, 0, .08)], [.116, .104], CH, 18, cap=True)
        b.tube([(0, 0, .0805), (0, 0, .098)], [.098, .060], "car_lens", 18, cap=True)
    for s in SIDES:
        across(b, *sorted((s * .08, s * .115)), .815, .55, .012, CH, 6)
        b.tube([(s * .115, .76, .53), (s * .165, .76, .53)], .006, BK, 5)
        b.tube([(s * .17, .76, .51), (s * .17, .76, .55)], [.018, .032], BK, 8, cap=True)
        b.tube([(s * .17, .76, .55), (s * .17, .76, .57)], [.031, .022], "car_amber", 8, cap=True)
    b.tube([(0, .895, .47), (0, .945, .445)], [.045, .048], BK, 14, cap=True)
    b.tube([(0, .9455, .445), (0, .948, .444)], .040, "car_lens", 14, cap=True)
    bars(b, [(0, .915, .39), (.08, .92, .39), (.17, 1.0, .35), (.27, 1.02, .28), (.39, 1.0, .12)], .012, (.305, 1.014, .233), (.40, .998, .107))
    for s in SIDES:
        b.tube([(s * .27, 1.01, .30), (s * .14, .95, .47), (s * .04, .76, .52)], .004, BK, 4)
    mirror(b, .25, 1.02, .30)


def sidecar(b):
    """Коляска-лодка: закрытые нос и багажник, открытый кокпит с подушкой."""
    rows = [(-.90, .575, .15, .11), (-.87, .57, .215, .165), (-.76, .56, .262, .205), (-.42, .55, .275, .22), (-.14, .55, .278, .22), (.16, .55, .275, .22),
            (.40, .55, .262, .212), (.62, .565, .225, .178), (.80, .59, .165, .125), (.90, .61, .10, .075), (.925, .615, .05, .035)]
    hull = [r for r in rows]
    n, back, front = 20, 3, 6   # кокпит от ряда back до ряда front

    def pt(r, k, d=0.0):
        z, y, rx, ry = r
        c, s = math.cos(math.tau * k / n), math.sin(math.tau * k / n)
        e = 2 / 3.0
        return V((math.copysign(abs(c) ** e, c) * (rx - d), y + math.copysign(abs(s) ** e, s) * (ry - d), z))

    def quad(a, c, e, f, mat, flip=False, normal=None):
        pts = [a, c, e, f]
        ns = normal
        if flip:
            pts, ns = pts[::-1], ns and [-m for m in ns[::-1]]
        b.face(pts, [(p.z, p.x + p.y) for p in pts], mat, ns)

    def nrm(i, k, d=0.0):
        p0, p1 = hull[max(i - 1, 0)], hull[min(i + 1, len(hull) - 1)]
        return (pt(hull[i], k + 1) - pt(hull[i], k - 1)).cross(pt(p1, k) - pt(p0, k)).normalized()

    with b.at(CAR):
        lo, hi = 3, n // 2 - 3      # открытый верх между этими точками
        for i in range(len(hull) - 1):
            inside = back <= i < front
            for k in range(n):
                if inside and lo <= k < hi:
                    continue
                ns = [nrm(i, k), nrm(i, k + 1), nrm(i + 1, k + 1), nrm(i + 1, k)]
                quad(pt(hull[i], k), pt(hull[i], k + 1), pt(hull[i + 1], k + 1), pt(hull[i + 1], k), P, normal=ns)
                if inside:
                    quad(pt(hull[i], k, .018), pt(hull[i], k + 1, .018), pt(hull[i + 1], k + 1, .018), pt(hull[i + 1], k, .018), BK, True)
        for r, rev in ((hull[0], True), (hull[-1], False), (hull[back], False), (hull[front], True)):
            f = [pt(r, k) for k in range(n)]
            f = f[::-1] if rev else f
            b.face(f, [(p.x, p.y) for p in f], P if r in (hull[0], hull[-1]) else BK)
        # мягкий борт кокпита
        edge = [pt(hull[i], lo) for i in range(back, front + 1)]
        loop = edge + [pt(hull[front], k) for k in range(lo + 1, hi + 1)] + [pt(hull[i], hi) for i in range(front - 1, back - 1, -1)] \
            + [pt(hull[back], k) for k in range(hi - 1, lo - 1, -1)]
        b.tube([(p.x * .97, p.y, p.z) for p in loop], .024, ST, 7)
        # подушка и спинка
        loft(b, [(-.40, .50, .22, .05), (-.36, .50, .235, .065), (.0, .51, .235, .065), (.05, .50, .22, .04)], ST, 12, 4)
        with b.at(0, .66, -.375, rx=-8):
            loft(b, [(-.035, .03, .21, .13), (-.01, .03, .225, .15), (.025, .03, .225, .15), (.05, .03, .19, .12)], ST, 12, 4)
        # поручень на носу, светлый кант
        y = .765
        b.tube([(-.17, y - .03, .47), (-.17, y + .055, .44), (-.13, y + .075, .43), (.13, y + .075, .43), (.17, y + .055, .44), (.17, y - .03, .47)], .010, CH, 8, cap=True)
        for s in SIDES:
            b.tube([(s * (r[2] + .002), r[1], r[0]) for r in hull[1:-1]], .006, P2, 5, cap=True)
        # крышка багажника, запаска на хвосте
        b.box(-.17, .17, .766, .778, -.74, -.48, P)
        across(b, -.03, .03, .785, -.72, .008, CH, 6)
        b.tube([(0, .60, -.88), (0, .60, -.99)], .03, MD, 8, cap=True)
        with b.at(0, .62, -.965, ry=90):
            spoked(b, .335, UT, .05, 16, 22)
    # рама коляски и тяги к мотоциклу
    for x in (-.45, -.90):
        b.tube([(x, .46, .70), (x, .31, .52), (x, .29, .30), (x, .29, -.72), (x, .40, -.86)], .018, MD, 8, cap=True)
    for z in (.34, -.60):
        b.tube([(-.12, .27, z * .8), (-.45, .29, z), (-.90, .29, z)], .017, MD, 8, cap=True)
    b.tube([(-.90, .29, -.52), (-1.02, UR, -.52), (-1.10, UR, -.52)], .020, MD, 8, cap=True)
    b.tube([(-.07, .60, .44), (-.45, .30, .36)], .012, MD, 7, cap=True)
    b.tube([(-.11, .70, -.38), (-.45, .30, -.40)], .012, MD, 7, cap=True)
    fender(b, U_SIDE, UR + .035, 5, 180, .085, P, 14, .08)
    for z in (-.25, -.80):
        b.tube([(-.94, .54, z), (-1.06, .62, z)], .010, MD, 6, cap=True)
    # габаритный фонарь на крыле
    b.tube([(-1.14, .755, -.44), (-1.14, .755, -.40)], [.025, .030], BK, 10, cap=True)
    b.tube([(-1.14, .755, -.40), (-1.14, .755, -.38)], [.028, .018], "car_lens", 10, cap=True)
    b.tube([(-1.14, .60, -.866), (-1.14, .60, -.905)], [.032, .036], BK, 10, cap=True)
    b.tube([(-1.14, .60, -.905), (-1.14, .60, -.92)], [.033, .022], "car_tail", 10, cap=True)


# ---------------------------------------------------------------- сборка

def place(o, at, parent):
    o.location = (at.x, -at.z, at.y)
    if parent:
        o.parent = bpy.data.objects[parent]


def part(name, fill, origin=V((0, 0, 0)), parent=None):
    """Узел с мешем. Меш рисуют относительно origin, у вложенного origin задан относительно родителя."""
    b = bp.Mesh()
    fill(b)
    b.build(name)
    place(bpy.data.objects[name], origin, parent)


def point(name, at, parent=None):
    o = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(o)
    place(o, V(at), parent)


def about(fill, origin):
    """Деталь нарисована в общих координатах, а узел стоит в origin."""
    def go(b):
        b.M = Matrix.Translation(-origin)
        fill(b)
    return go


def points(low, grip, peg, seat, exhaust, lamp):
    for s, t in ((1, "L"), (-1, "R")):
        point("Grip" + t, V((s * grip[0], *grip[1:])) - low, "Steer")
        point("Peg" + t, (s * peg[0], *peg[1:]))
    point("Seat", seat)
    point("Exhaust", exhaust)
    point("Lamp", V(lamp) - low, "Steer")


def moped(frame, steer, wheel, grip, seat, lamp):
    part("Frame", frame)
    part("Steer", about(steer, LOW), LOW)
    part("WheelF", wheel, FRONT - LOW, "Steer")
    part("WheelR", wheel, REAR)
    part("Kickstand", moped_stand)
    points(LOW, grip, (.17, .232, -.06), seat, (-.12, .223, -.67), lamp)


def karpaty():
    moped(karpaty_frame, karpaty_steer, lambda b: spoked(b, R, TUBE, .055, 24), (.302, .967, .20), (0, .787, -.23), (0, .755, .538))


def delta():
    moped(delta_frame, delta_steer, lambda b: star(b, R, TUBE), (.312, .99, .20), (0, .782, -.23), (0, .748, .512))


def ural():
    part("Frame", lambda b: (ural_frame(b), sidecar(b)))
    part("Steer", about(ural_steer, U_LOW), U_LOW)
    part("WheelF", lambda b: spoked(b, UR, UT, .075, 24, 28), U_FRONT - U_LOW, "Steer")
    part("WheelR", lambda b: spoked(b, UR, UT, .075, 24, 28), U_REAR)
    part("WheelS", lambda b: spoked(b, UR, UT, .075, 24, 28), U_SIDE)
    points(U_LOW, (.352, 1.006, .17), (.25, .303, -.10), (0, .84, -.28), (.20, .252, -.97), (0, .815, .698))


ITEMS = {"karpaty": karpaty, "delta": delta, "ural": ural}


def save(name):
    tris = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.data.polygons)
    print(f"== {name}: {tris} треугольников")
    out = bp.ROOT / "mopeds"
    out.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(out / f"{name}.glb"), export_format="GLB", export_yup=True, export_apply=True,
                              export_cameras=False, export_lights=False, export_animations=False, export_image_format="NONE")


def main():
    for name in sys.argv[1:] or ITEMS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        ITEMS[name]()
        save(name)


if __name__ == "__main__":
    main()
