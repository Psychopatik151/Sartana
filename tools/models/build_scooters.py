#!/usr/bin/env python3
"""Японские скутеры пяти видов -> assets/models/mopeds/dio_*.glb.

Запуск из корня проекта: python3 tools/models/build_scooters.py [имя ...]   (нужны bpy, numpy и pillow)
Модели свои, по форме Honda Dio разных годов, без надписей и эмблем. Размеры в метрах, начало координат на земле
между осями, переднее колесо смотрит по +Z, левая сторона +X. Узлы те же, что у build_soviet_motos.py.
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector as V

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_props as bp  # noqa: E402
import build_soviet_motos as sm  # noqa: E402
from build_bikes import across  # noqa: E402

P, P2, CH, BK, MG, MD, ST = sm.P, sm.P2, sm.CH, sm.BK, sm.MG, sm.MD, sm.ST
SIDES = (-1, 1)
R, TUBE = .208, .046
REAR, FRONT = V((0, R, -.5725)), V((0, R, .5725))
LOW, TOP = V((0, .44, .455)), V((0, .85, .25))  # рулевая колонка

# Чем отличаются модели. kind: 1 угловатый первый, 2 второй (27 и 28), 3 округлый третий (34 и 35)
MODELS = {
    "dio_18": dict(kind=1, zx=False),
    "dio_27": dict(kind=2, zx=False),
    "dio_28_zx": dict(kind=2, zx=True),
    "dio_34": dict(kind=3, zx=False),
    "dio_35_zx": dict(kind=3, zx=True),
}


def spline(p, t):
    """Точка гладкой кривой через p, t от 0 до len(p) - 1."""
    i = min(int(t), len(p) - 2)
    f = t - i
    a, b, c, d = p[max(i - 1, 0)], p[i], p[i + 1], p[min(i + 2, len(p) - 1)]
    return b + (c - a) * (.5 * f) + (a - b * 2.5 + c * 2 - d * .5) * (f * f) + ((d - a) * .5 + (b - c) * 1.5) * (f ** 3)


def cut(poly, a, e, g):
    """Делит многоугольник из (точка, нормаль, (u, v)) линией a*u + e*v + g = 0: снаружи, внутри."""
    out, into = [], []
    for p, q in zip(poly, poly[1:] + poly[:1]):
        d0, d1 = (a * x[2][0] + e * x[2][1] + g for x in (p, q))
        (into if d0 > 0 else out).append(p)
        if (d0 > 0) != (d1 > 0):
            t = d0 / (d0 - d1)
            m = (p[0].lerp(q[0], t), p[1].lerp(q[1], t), tuple(x + (y - x) * t for x, y in zip(p[2], q[2])))
            out.append(m)
            into.append(m)
    return out, into


def skin(b, poly, mat):
    b.face([p for p, _, _ in poly], [(p.z, p.y + p.x) for p, _, _ in poly], mat, [n for _, n, _ in poly])


def slash(u, lean, wide, v0=.2, v1=.85):
    """Косая полоса: при v0 начинается в u и к v1 уходит на lean."""
    k = lean / (v1 - v0)
    return [(1, -k, -u + k * v0), (-1, k, u + wide - k * v0), (0, 1, -v0), (0, -1, v1)]


def hull(b, stations, mat, along=3, around=2, crease=40, caps=(True, True), straight=False, stripes=()):
    """Кожух: stations это половины сечений (x >= 0), вторая половина зеркальная. mat: имя или функция (u, v) -> имя,
    u идёт вдоль кожуха, v по половине сечения, обе от 0 до 1. Рёбра острее crease градусов остаются резкими.
    stripes: наклейки вторым цветом, каждая это список полуплоскостей (a, b, c), внутри a*u + b*v + c > 0."""
    st = [[V(p) for p in s] for s in stations]
    m, n = len(st[0]), len(st)
    nu, nv = (n - 1) * along, (m - 1) * around
    get = (lambda p, t: p[min(int(t), len(p) - 2)].lerp(p[min(int(t), len(p) - 2) + 1], t - min(int(t), len(p) - 2))) if straight else spline
    half = []
    for i in range(nu + 1):
        row = [spline([s[k] for s in st], i / along) for k in range(m)]
        half.append([get(row, j / around) for j in range(nv + 1)])
    rings = []
    for r in half:
        for p in (r[0], r[-1]):
            p.x = max(p.x, 0)
        back = [V((-p.x, p.y, p.z)) for p in r[::-1]]
        rings.append(r + back)
    c = len(rings[0])
    # наружу ли смотрят грани
    mid = nu // 2
    o = sum(rings[mid], V()) / c
    k0 = nv // 2
    test = (rings[mid][k0 + 1] - rings[mid][k0]).cross(rings[min(mid + 1, nu)][k0] - rings[mid][k0])
    flip = test.dot(rings[mid][k0] - o) < 0
    fn = {}
    for i in range(nu):
        for k in range(c):
            j = (k + 1) % c
            q = (rings[i + 1][j] - rings[i][k]).cross(rings[i + 1][k] - rings[i][j])
            if q.length > 1e-9:
                fn[i, k] = q.normalized()
    lim = math.cos(math.radians(crease))

    def normal(i, k, me):
        s = V()
        for a in (i - 1, i):
            for e in (k - 1, k):
                f = fn.get((a, e % c))
                if f and f.dot(me) > lim:
                    s += f
        return s.normalized() if s.length > 1e-6 else me
    for i in range(nu):
        for k in range(c):
            me = fn.get((i, k))
            if me is None:
                continue
            j = (k + 1) % c
            idx = [(i, k), (i, j), (i + 1, j), (i + 1, k)]
            pts = [rings[a][e] for a, e in idx]
            ns = [normal(a, k if e == k else k + 1, me) for a, e in idx]
            if flip:
                pts, ns = pts[::-1], [-q for q in ns[::-1]]
            vs = [min(max((e if e <= nv else c - 1 - e) / nv, 0), 1) for e in ((k, k + 1, k + 1, k))]
            uv = list(zip([i / nu, i / nu, (i + 1) / nu, (i + 1) / nu], vs))
            uv = uv[::-1] if flip else uv
            name = mat((i + .5) / nu, sum(vs) / 4) if callable(mat) else mat
            left = [list(zip(pts, ns, uv))]
            for stripe in stripes if name == P else ():
                left, rest = [], left
                for poly in rest:
                    for a, e, g in stripe:
                        out, poly = cut(poly, a, e, g)
                        left += [out] if len(out) > 2 else []
                        if len(poly) < 3:
                            break
                    else:
                        skin(b, poly, P2)
            for poly in left:
                skin(b, poly, name)
    for r, end, on in ((rings[0], 0, caps[0]), (rings[-1], 1, caps[1])):
        if not on:
            continue
        o = sum(r, V()) / c
        out = sum(rings[1], V()) / c if end == 0 else sum(rings[-2], V()) / c
        for k in range(c):
            q, w = r[k], r[(k + 1) % c]
            if (w - q).length < 1e-6:
                continue
            t = [o, q, w]
            if (q - o).cross(w - o).dot(o - out) < 0:
                t = [o, w, q]
            b.face(t, [(p.x, p.y) for p in t], mat(end, .5) if callable(mat) else mat)


def dome(b, at, hw, hh, deep, mat, power=4, rx=0, ry=0, n=16, taper=0.0, rim=.02):
    """Выпуклая линза лицом к +Z, taper сужает её книзу."""
    with b.at(at[0], at[1], at[2], rx=rx, ry=ry):
        def pt(t, k):
            a = math.tau * k / n
            c, s = math.cos(a), math.sin(a)
            y = math.copysign(abs(s) ** (2 / power), s)
            return V((math.copysign(abs(c) ** (2 / power), c) * hw * t * (1 + taper * y), y * hh * t, deep * (1 - t * t)))
        rows = [[pt(t, k) for k in range(n)] for t in (1, .7, .35)]
        nr = [[V((p.x * deep / hw ** 2 * 2, p.y * deep / hh ** 2 * 2, 1)).normalized() for p in r] for r in rows]
        for i in range(2):
            for k in range(n):
                j = (k + 1) % n
                b.face([rows[i][k], rows[i][j], rows[i + 1][j], rows[i + 1][k]], [(0, 0)] * 4, mat, [nr[i][k], nr[i][j], nr[i + 1][j], nr[i + 1][k]])
        b.face(rows[2], [(0, 0)] * n, mat, nr[2])
        back = [V((p.x, p.y, -rim)) for p in rows[0]]
        for k in range(n):
            j = (k + 1) % n
            b.face([back[k], back[j], rows[0][j], rows[0][k]], [(0, 0)] * 4, mat)


# ---------------------------------------------------------------- кузов

def rear_body(b, kind, zx):
    """Боковины под сиденьем, от пола до хвоста."""
    #        z     низ   верх  полуширина
    rows = {1: [(-.055, .27, .60, .140), (-.17, .29, .62, .160), (-.36, .375, .635, .172), (-.56, .47, .645, .168), (-.76, .545, .655, .145), (-.865, .575, .655, .125)],
            2: [(-.055, .265, .60, .135), (-.17, .285, .62, .163), (-.36, .375, .64, .178), (-.56, .475, .66, .165), (-.76, .565, .685, .125), (-.875, .615, .695, .088)],
            3: [(-.055, .265, .59, .130), (-.17, .280, .615, .165), (-.36, .365, .645, .185), (-.56, .480, .680, .168), (-.76, .590, .720, .118), (-.900, .660, .735, .060)]}[kind]
    st = []
    for z, y0, y1, w in rows:
        h = y1 - y0
        if kind == 1:      # гранёный, с поясом посередине
            half = [(0, y0), (w * .80, y0), (w * .97, y0 + h * .16), (w, y0 + h * .55), (w * .93, y0 + h * .62), (w * .84, y1), (0, y1)]
        elif kind == 2:
            half = [(0, y0), (w * .74, y0), (w * .96, y0 + h * .22), (w, y0 + h * .50), (w * .90, y0 + h * .78), (w * .76, y1), (0, y1)]
        else:
            half = [(0, y0), (w * .62, y0 + h * .01), (w * .93, y0 + h * .24), (w, y0 + h * .52), (w * .88, y0 + h * .80), (w * .66, y1), (0, y1)]
        st.append([(x, y, z) for x, y in half])

    def paint(u, v):
        if u < .035 or v < .16:
            return BK
        if kind == 1:
            return P2 if .36 < v < .62 and u > .10 else P
        return P
    marks = ()
    if zx:
        marks = [slash(.16, .22, .13), slash(.33, .22, .05), slash(.42, .22, .025)] if kind == 2 else \
            [[(1, 0, -.10), (0, 1, -.22), (.62, -1, .16), (-1, 0, .93)], slash(.10, .55, .03, .50, .84)]
    hull(b, st, paint, 5, 3, straight=kind == 1, stripes=marks)
    # сиденье
    bump = .012 if kind == 1 else .028
    y = rows[2][2]
    seat = [(-.045, y - .045, y - .010, .095), (-.09, y - .03, y + .040, .120), (-.24, y - .02, y + .055, .138), (-.40, y - .015, y + .058, .142),
            (-.48, y - .01, y + .058 + bump, .140), (-.66, y + .005, y + .062 + bump, .118), (-.715, y + .012, y + .045 + bump, .088)]
    hull(b, [[(0, a, z), (w * .9, a, z), (w, (a * 2 + c) / 3, z), (w * .93, (a + c * 3) / 4, z), (w * .7, c, z), (0, c + .004, z)] for z, a, c, w in seat], ST, 3, 2)


def tail(b, kind, zx):
    y, z, w = {1: (.617, -.868, .112), 2: (.655, -.868, .088), 3: (.690, -.885, .078)}[kind]
    with b.at(0, y, z, ry=180):
        if kind == 1:
            b.box(-.066, .066, -.034, .034, -.02, .022, "car_tail")
            for s in SIDES:
                b.box(*sorted((s * .068, s * .112)), -.034, .034, -.03, .018, "car_amber")
        else:
            dome(b, (0, 0, .0), w * .72, .033, .03, "car_tail", 4, rx=8)
    if kind > 1:
        for s in SIDES:
            dome(b, (s * w * .98, y, z + .035), .034, .026, .022, "car_amber", 3.5, ry=180 - s * 38)
    # щиток с номером и брызговик
    hull(b, [[(0, .60, z + .05), (.07, .60, z + .05), (.07, .59, z + .09), (0, .59, z + .09)], [(0, .47, z + .0), (.062, .47, z + .0), (.062, .46, z + .03), (0, .46, z + .03)],
             [(0, .30, z + .015), (.05, .30, z + .015), (.05, .30, z + .03), (0, .30, z + .03)]], BK, 2, 1, straight=True)
    b.box(-.055, .055, .445, .53, z - .012, z - .006, P2 if kind == 1 else "car_lens")
    top = {1: .655, 2: .69, 3: .725}[kind]
    if zx:       # антикрыло со стоп-сигналом вместо багажника
        g = .012 if kind == 3 else 0
        wing = []
        for x, lift, sweep in ((0, 0, 0), (.075, 0, .0), (.115, -.012, .015), (.135, -.045, .045), (.128, -.10 - g, .11)):
            wing.append((x, top + .125 + lift, -.865 + sweep))
        turn = [(0, 1), (.1, 1), (.6, .8), (1, .2), (1, 0)]  # куда смотрит верх профиля
        for s in SIDES:
            for i, ((x0, y0, z0), (x1, y1, z1)) in enumerate(zip(wing, wing[1:])):
                f = []
                for x, yy, zz, n in ((x0, y0, z0, turn[i]), (x1, y1, z1, turn[i + 1])):
                    f.append([V((s * (x + n[0] * h), yy + n[1] * h, zz + dz)) for h, dz in ((.011, -.07), (.014, -.02), (.0, .07), (-.008, .01), (-.006, -.065))])
                for k in range(5):
                    j = (k + 1) % 5
                    q = [f[0][k], f[0][j], f[1][j], f[1][k]]
                    b.face(q if s > 0 else q[::-1], [(p.x, p.z) for p in q], P)
        b.box(-.07, .07, top + .117, top + .135, -.947, -.934, "car_tail")
    else:        # трубчатый багажник
        for s in SIDES:
            b.tube([(s * .075, top - .02, -.70), (s * .085, top + .055, -.735), (s * .085, top + .065, -.86), (s * .05, top + .065, -.925), (0, top + .065, -.93)], .008, BK, 7)
        for zz in (-.77, -.85):
            across(b, -.085, .085, top + .062, zz, .006, BK, 6)


def apron(b, kind, zx):
    """Передний щиток: снаружи крашеный, со стороны коленей чёрный."""
    #        y    перед  полуширина  зад
    rows = {1: [(.245, .335, .165, .235), (.33, .352, .182, .255), (.43, .445, .195, .270), (.505, .545, .198, .270), (.63, .520, .195, .262), (.75, .455, .180, .235), (.835, .405, .150, .205)],
            2: [(.245, .330, .150, .235), (.33, .350, .178, .255), (.43, .450, .198, .270), (.505, .560, .202, .270), (.62, .535, .192, .262), (.74, .450, .160, .235), (.835, .375, .118, .205)],
            3: [(.245, .325, .145, .235), (.33, .348, .180, .255), (.43, .455, .204, .270), (.510, .575, .206, .270), (.62, .548, .190, .262), (.74, .455, .152, .235), (.835, .370, .108, .205)]}[kind]
    st = []
    for y, zf, w, zi in rows:
        d = zf - zi
        if kind == 1:
            half = [(0, zf), (w * .62, zf - d * .04), (w * .70, zf - d * .16), (w, zf - d * .48), (w * .97, zi + d * .1), (w * .8, zi), (0, zi)]
        elif kind == 2:
            half = [(0, zf), (w * .42, zf - d * .07), (w * .78, zf - d * .30), (w, zf - d * .62), (w * .97, zi + d * .12), (w * .78, zi), (0, zi)]
        else:
            half = [(0, zf), (w * .40, zf - d * .09), (w * .76, zf - d * .36), (w, zf - d * .74), (w * .97, zi + d * .1), (w * .78, zi), (0, zi)]
        st.append([(x, y, z) for x, z in half])

    def paint(u, v):
        if v > .62:
            return BK
        if kind == 1:
            return P2 if .50 < u < .60 else P
        if kind == 2:
            if v < .16 and .46 < u < .60:
                return BK          # решётка сигнала
        return P
    marks = ()
    if zx:
        marks = [slash(.56, .16, .10, .17, .62), slash(.70, .16, .04, .17, .62)] if kind == 2 else [slash(.38, .22, .13, .05, .62), slash(.55, .22, .03, .05, .62)]
    hull(b, st, paint, 4, 3, straight=kind == 1, stripes=marks)
    # поворотники
    if kind == 1:
        for s in SIDES:
            b.box(*sorted((s * .125, s * .185)), .64, .695, .40, .468, "car_amber")
    elif kind == 2:
        for s in SIDES:
            dome(b, (s * .137, .655, .445), .046, .024, .022, "car_amber", 4, rx=-28, ry=s * 42)
    else:
        for s in SIDES:
            dome(b, (s * .133, .690, .432), .055, .022, .024, "car_amber", 2.6, rx=-30, ry=s * 46)
    # пол
    hull(b, [[(0, .205, z), (w * .8, .205, z), (w, .24, z), (w * .985, .272, z), (w * .9, .276, z), (0, .276, z)] for z, w in ((.31, .145), (.18, .165), (.02, .165), (-.12, .140))],
         lambda u, v: P if .22 < v < .72 and (zx or kind == 1) else BK, 2, 2, straight=True)
    for s in SIDES:      # рёбра резинового коврика
        for x in (.05, .085, .12):
            b.box(*sorted((s * x, s * (x + .012))), .276, .280, -.04, .22, MD, skip="y")
    # карман и крючок за щитком
    b.tube([(0, .60, .262), (0, .595, .225), (0, .62, .222)], .007, CH, 6, cap=True)


def mechanics(b, kind, zx):
    """Вариатор слева, глушитель справа, амортизатор, кикстартер."""
    b.tube([(0, .25, .30), (0, .17, .20), (0, .17, -.10), (0, .30, -.22)], .024, BK, 8, cap=True)
    b.tube([LOW + V((0, -.02, .01)), (0, .27, .30)], .022, BK, 8)
    with b.at(.112, 0, 0, ry=0):
        hull(b, [[(0, c - h, z), (.030, c - h, z), (.040, c, z), (.030, c + h, z), (0, c + h, z)] for z, c, h in
                 ((-.13, .255, .05), (-.17, .250, .085), (-.30, .235, .078), (-.45, .220, .075), (-.56, .212, .085), (-.66, .210, .058), (-.69, .21, .03))], MG, 3, 2)
        across(b, .035, .046, .212, -.565, .050, MD, 12)
        across(b, .034, .045, .25, -.20, .055, MD, 12)
        b.tube([(.045, .25, -.20), (.06, .25, -.20), (.062, .19, -.33), (.095, .185, -.335)], .008, CH, 6, cap=True)
    b.box(-.085, .115, .19, .31, -.36, -.14, MD)
    b.tube([(-.05, .27, -.15), (-.06, .36, -.20)], .055, MG, 10, cap=True)
    # глушитель: труба и банка со щитком
    b.tube([(-.05, .20, -.16), (-.09, .15, -.20), (-.115, .155, -.36)], .014, MD, 7)
    hull_x = CH if zx else MD
    b.tube([(-.125, .165, -.30), (-.128, .175, -.36), (-.135, .215, -.70), (-.136, .222, -.74)], [.018, .046, .050, .024], MD, 12, cap=True)
    b.tube([(-.145, .185, -.38), (-.152, .222, -.68)], [.044, .047], hull_x, 12, cap=True)
    b.tube([(-.135, .215, -.72), (-.136, .220, -.79)], .012, MD, 7, cap=True)
    b.tube([(.10, .23, -.60), (.095, .40, -.60)], .016, BK, 8, cap=True)
    for k in range(6):
        b.tube([(.099, .25 + k * .025, -.60), (.099, .262 + k * .025, -.60)], .028, CH if not zx else "car_tail", 10, cap=True)
    b.tube([(.098, .39, -.60), (.07, .52, -.59)], .018, BK, 8, cap=True)
    sm.fender(b, REAR, R + .02, 20, 165, .05, BK, 9, .03)


def frame(b, kind, zx):
    rear_body(b, kind, zx)
    tail(b, kind, zx)
    apron(b, kind, zx)
    mechanics(b, kind, zx)


# ---------------------------------------------------------------- руль и колёса

def steer(b, kind, zx):
    b.M = Matrix.Translation(-LOW)
    b.tube([LOW, TOP], .018, BK, 8, cap=True)
    b.box(-.085, .085, .440, .462, .41, .50, BK)
    for s in SIDES:
        b.tube([(s * .072, .455, .462), (s * .074, .33, .520)], .016, CH, 8, cap=True)
        b.tube([(s * .074, .345, .513), (s * .074, R - .02, .575)], .023, BK if not zx else "car_rim", 8, cap=True)
    # крыло: острый нос, широкая середина
    rr = R + .026
    st = []
    for a, w, up in {1: [(8, .055, .004), (30, .068, .004), (70, .072, .008), (110, .070, .004), (150, .060, 0)],
                     2: [(14, .028, .03), (34, .062, .018), (70, .076, .012), (110, .074, .006), (150, .058, 0)],
                     3: [(18, .016, .042), (38, .060, .026), (70, .080, .016), (110, .076, .006), (150, .056, 0)]}[kind]:
        t = math.radians(a)
        d = V((0, math.sin(t), math.cos(t)))
        c = FRONT + d * (rr + up)
        st.append([c + d * -.012, c + d * -.014 + V((w * .82, 0, 0)), c + d * -.055 + V((w * .97, 0, 0)), c + d * -.050 + V((w, 0, 0)),
                   c + d * -.006 + V((w * .86, 0, 0)), c + d * .010 + V((w * .45, 0, 0)), c + d * .014])
    hull(b, st, lambda u, v: P if v > .45 else BK, 5, 2)
    # обтекатель руля с фарой
    rows = {1: [(.425, .825, .935, .125), (.405, .815, .955, .138), (.30, .825, .975, .140), (.17, .870, .955, .118)],
            2: [(.415, .832, .918, .132), (.385, .815, .945, .158), (.28, .825, .972, .148), (.16, .880, .950, .100)],
            3: [(.420, .842, .908, .122), (.385, .815, .942, .160), (.28, .825, .972, .138), (.15, .890, .950, .088)]}[kind]
    hull(b, [[(0, a, z), (w * .7, a, z), (w * .96, a + (c - a) * .3, z), (w, a + (c - a) * .6, z), (w * .8, c - (c - a) * .07, z), (0, c, z)] for z, a, c, w in rows],
         lambda u, v: BK if u > .62 else P, 4, 2, crease=30 if kind == 1 else 45)
    if kind == 1:
        dome(b, (0, .880, .424), .092, .042, .014, "car_lens", 9)
    elif kind == 2:
        dome(b, (0, .876, .410), .120, .038, .026, "car_lens", 5, rx=-14, taper=.10)
    elif not zx:
        dome(b, (0, .874, .408), .126, .037, .034, "car_lens", 2.8, rx=-16, taper=.08)
    else:                # две круглые фары за общим чёрным стеклом
        dome(b, (0, .874, .417), .130, .041, .022, BK, 3, rx=-16)
        for s in SIDES:
            dome(b, (s * .058, .874, .426), .046, .027, .011, "car_lens", 2.3, rx=-16, ry=s * 16)
    # приборы
    b.box(-.075, .075, .955 if kind > 1 else .962, .977, .20, .275, BK)
    b.box(-.065, .065, .977, .9785, .208, .268, "car_lens", skip="y")
    # руль, ручки, рычаги, зеркала
    for s in SIDES:
        b.tube([(s * .08, .915, .235), (s * .20, .925, .232), (s * .33, .915, .195)], .011, BK, 8, cap=True)
        b.tube([(s * .225, .924, .226), (s * .335, .915, .194)], .0175, MD, 10, cap=True)
        b.tube([(s * .333, .915, .1945), (s * .342, .914, .192)], .020, BK, 10, cap=True)
        b.tube([(s * .19, .925, .262), (s * .25, .922, .272), (s * .33, .912, .245)], .005, CH, 5, cap=True)
        b.box(*sorted((s * .175, s * .218)), .905, .945, .212, .258, BK)
        b.tube([(s * .17, .94, .25), (s * .20, 1.04, .262), (s * .225, 1.075, .258)], .0055, BK, 6)
        if kind == 1:
            b.box(*sorted((s * .165, s * .285)), 1.06, 1.13, .250, .268, BK)
            b.box(*sorted((s * .171, s * .279)), 1.066, 1.124, .2485, .25, CH, skip="Z")
        else:
            dome(b, (s * .225, 1.095, .258), .062, .038, .022, BK, 3)
            dome(b, (s * .225, 1.095, .238), .0612, .0372, .002, CH, 3, ry=180, rim=.004)
    b.M = Matrix.Identity(4)


def wheel(b, front, zx):
    sm.ring(b, R - TUBE, TUBE, "car_tire", 24, 7)
    rim = P2 if zx else "car_rim"
    sm.ring(b, R - 2 * TUBE + .002, .016, rim, 24, 5)
    across(b, -.042, .042, 0, 0, .030, rim, 10)
    across(b, -.078, .078, 0, 0, .009, MD, 6)
    far = R - 2 * TUBE
    for k in range(3 if zx else 5):
        a = math.tau * k / (3 if zx else 5)
        d, e = V((0, math.sin(a), math.cos(a))), V((0, math.cos(a), -math.sin(a)))
        for s in SIDES:
            b.tube([d * .018 + e * .010 * s, d * far + e * (.022 if zx else .010) * s], [.017, .013], rim, 6)
    if front and zx:
        across(b, .050, .054, 0, 0, .080, CH, 20)
    else:
        across(b, -.046, .046, 0, 0, .052, "car_rim", 14)


def stand(b):
    """Центральная подножка: скутер на ней стоит ровно."""
    for s in SIDES:
        b.tube([(s * .05, .175, -.25), (s * .10, .02, -.315), (s * .125, .008, -.335)], .010, MD, 6, cap=True)
    across(b, -.085, .085, .075, -.292, .007, MD, 6)


def scooter(kind, zx):
    sm.part("Frame", lambda b: frame(b, kind, zx))
    sm.part("Steer", lambda b: steer(b, kind, zx), LOW)
    sm.part("WheelF", lambda b: wheel(b, True, zx), FRONT - LOW, "Steer")
    sm.part("WheelR", lambda b: wheel(b, False, zx), REAR)
    sm.part("Kickstand", stand)
    for s, t in ((1, "L"), (-1, "R")):
        sm.point("Grip" + t, V((s * .28, .920, .210)) - LOW, "Steer")
        sm.point("Peg" + t, V((s * .105, .280, .10)))
    sm.point("Lamp", V((0, .876, .44)) - LOW, "Steer")
    sm.point("Seat", V((0, .700, -.20)))
    sm.point("Exhaust", V((-.136, .220, -.79)))


def main():
    for name in sys.argv[1:] or MODELS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        scooter(**MODELS[name])
        sm.save(name)


if __name__ == "__main__":
    main()
