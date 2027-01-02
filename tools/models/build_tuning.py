#!/usr/bin/env python3
"""Тюнинг ВАЗ-2103 и ВАЗ-2101 -> assets/models/tuning/{parts_2103,parts_2101,wheels}.glb.

Запуск из корня проекта: python3 tools/models/build_tuning.py [parts_2103|parts_2101|wheels]   (нужен модуль bpy)
Оси как у машины: метры, нос +Z, левый борт +X, начало координат на земле между осями. Детали подогнаны
по кузову: поверхности берутся лучами из .glb машины. Имена узлов и материалов у обеих машин одинаковые
(car_paint, car_seat), свой цвет ставит игра.
Каждая деталь — отдельный узел в координатах машины. Исключения: WheelSport и WheelWood ставятся на место узла
SteeringWheel (ось вращения — местная Y), у дисков начало в центре колеса, ось X, лицо к +X.
"""
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector as V
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_props import COLORS, ROOT, Mesh  # noqa: E402

COLORS.update(car_paint=(0, .37, .47), car_black=(.03, .03, .03), car_chrome=(.78, .79, .8), car_rim=(.72, .73, .74),
              car_tire=(.035, .035, .035), car_metal=(.12, .12, .12), car_seat=(.16, .07, .04), car_tail=(.5, .02, .02),
              car_trim=(.19, .1, .06), sparta_gold=(.78, .56, .2), tuning_fog=(1, .75, .1), tuning_bucket=(.04, .04, .04),
              tuning_bucket_red=(.5, .03, .03), tuning_plush=(.6, .03, .05), tuning_air=(.1, .4, .15),
              tuning_acryl=(.9, .95, 1), tuning_rose=(.6, .02, .06), tuning_wood=(.35, .15, .05))
CARS = ("2103", "2101")
OUT = ROOT / "tuning"
KNOB = V((-.0095, .6725, .376))  # центр родного набалдашника, радиус .0205
PIPE = (-.255, .219)  # ось родного глушителя, он торчит назад до z = -2.19
SEAT_X = .3625


# --- кузов ---------------------------------------------------------------------------------------

def load_car(car):
    """Грани машины: узел -> (вершины, [(индексы, материал)]) в координатах игры; у руля в его местных осях."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(ROOT / f"car_{car}/car_{car}.glb"))
    car = {}

    def common(name):
        """car_paint_orange -> car_paint: цвет у машин свой, деталь одна."""
        return next((k for k in ("car_paint", "car_seat") if name.startswith(k)), name)
    for o in bpy.data.objects:
        if o.type == "MESH":
            M = Matrix() if o.name == "SteeringWheel" else o.matrix_world
            vs = [M @ v.co for v in o.data.vertices]
            car[o.name] = ([V((p.x, p.z, -p.y)) for p in vs],
                           [(tuple(f.vertices), common(o.data.materials[f.material_index].name)) for f in o.data.polygons])
    return car


def islands(node, mat):
    """Связные куски материала: списки граней-точек."""
    vs, fs = CAR_DATA[node]
    fs = [[vs[i] for i in f] for f, m in fs if m == mat]
    key, up = {}, []

    def find(a):
        while up[a] != a:
            up[a] = up[up[a]]
            a = up[a]
        return a
    ids = []
    for f in fs:
        row = []
        for p in f:
            k = tuple(round(c, 4) for c in p)
            if k not in key:
                key[k] = len(up)
                up.append(len(up))
            row.append(key[k])
        ids.append(row[0])
        for a in row[1:]:
            up[find(a)] = find(row[0])
    groups = {}
    for f, i in zip(fs, ids):
        groups.setdefault(find(i), []).append(f)
    return list(groups.values())


def bounds(faces):
    ps = [p for f in faces for p in f]
    return V([min(p[i] for p in ps) for i in range(3)]), V([max(p[i] for p in ps) for i in range(3)])


def hit(o, d):
    """Точка крашеного кузова по лучу."""
    return PAINT.ray_cast(V(o), V(d).normalized())[0]


def top(x, z):
    return hit((x, 1.25 if z < -1.5 else 2, z), (0, -1, 0)).y


def apron(y, end, n=40, rear=False, turn=45):
    """Линия низа кузова под бампером на высоте y: [(точка, наружу)], от правого борта к левому."""
    s = -1 if rear else 1
    half = []
    corner, cz = .46, 1.35 * s if not rear else -1.75
    for k in range(n // 2 + 1):
        t = k / (n // 2)
        if t < .55:
            x = corner * t / .55
            p, d = hit((x, y, 3 * s), (0, 0, -s)), V((0, 0, s))
        else:
            a = math.radians(90 - (90 - turn) * (t - .55) / .45)
            d = V((math.cos(a), 0, s * math.sin(a)))
            p = hit(V((corner, y, cz)) + d * 1.5, -d)
        if p is None or abs(p.x) > end:
            break
        half.append(p)
    pts = [V((-p.x, p.y, p.z)) for p in half[:0:-1]] + half
    out = []
    for i, p in enumerate(pts):
        t = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
        out.append((p, V((-t.z, 0, t.x)).normalized() * (1 if V((-t.z, 0, t.x)).z * s > 0 else -1)))
    return out


# --- построение ----------------------------------------------------------------------------------

def solid(b, faces, mat, angle=38, orient=True):
    """Замкнутое тело из граней: нормали сглажены там, где излом меньше angle. Грань — точки или (точки, материал)."""
    items = []
    for f in faces:
        pts, m = f if isinstance(f, tuple) else (f, mat)
        clean = []
        for p in pts:
            p = V(p)
            if all((p - q).length > 1e-5 for q in clean):
                clean.append(p)
        if len(clean) > 2:
            n = V((0, 0, 0))
            for i in range(len(clean)):
                n += clean[i].cross(clean[(i + 1) % len(clean)])
            if n.length > 1e-10:
                items.append([clean, m, n])
    if orient:
        mid = sum((i[0][0] for i in items), V((0, 0, 0))) / len(items)
        if sum((p[0] - mid).dot(n) for p, _, n in items) < 0:
            items = [[p[::-1], m, -n] for p, m, n in items]
    near = {}
    for p, _, n in items:
        for q in p:
            near.setdefault(tuple(round(c, 5) for c in q), []).append(n)
    lim = math.cos(math.radians(angle))
    for p, m, n in items:
        u = n.normalized()
        ns = [sum((k for k in near[tuple(round(c, 5) for c in q)] if k.normalized().dot(u) > lim), V((0, 0, 0))) for q in p]
        b.face(p, [(0, 0)] * len(p), m, ns)


def loft(rings, mats=None, cap=True):
    """Оболочка по одинаковым замкнутым сечениям; mats(i, k) — материал полосы."""
    out, n = [], len(rings[0])
    for i, (a, c) in enumerate(zip(rings, rings[1:])):
        for k in range(n):
            q = [a[k], a[(k + 1) % n], c[(k + 1) % n], c[k]]
            out.append((q, mats(i, k)) if mats else q)
    if cap:
        out += [list(rings[0])[::-1], list(rings[-1])]
    return out


def mirror(faces):
    def flip(ps):
        return [V((-p[0], p[1], p[2])) for p in ps][::-1]
    return [(flip(f[0]), f[1]) if isinstance(f, tuple) else flip(f) for f in faces]


def both(b, faces, mat, angle=38):
    solid(b, faces, mat, angle)
    solid(b, mirror(faces), mat, angle)


def lathe(b, prof, mat, n=32, axis="x", flat=False):
    """Тело вращения: prof — точки (вдоль оси, радиус); при обходе по +оси наружу смотрит от оси."""
    def at(x, r, a):
        c, s = math.cos(a), math.sin(a)
        return V((x, r * s, r * c)) if axis == "x" else V((r * s, x, r * c)) if axis == "y" else V((r * c, r * s, x))
    nrm = []
    for (x0, r0), (x1, r1) in zip(prof, prof[1:]):
        ln = math.hypot(x1 - x0, r1 - r0)
        nrm.append(((r0 - r1) / ln, (x1 - x0) / ln))
    for i, ((x0, r0), (x1, r1)) in enumerate(zip(prof, prof[1:])):
        na = nb = nrm[i]
        if not flat:
            if i:
                na = (nrm[i - 1][0] + na[0], nrm[i - 1][1] + na[1])
            if i + 1 < len(nrm):
                nb = (nrm[i + 1][0] + nb[0], nrm[i + 1][1] + nb[1])
        for k in range(n):
            a0, a1 = math.tau * k / n, math.tau * (k + 1) / n
            q = [(at(x0, r0, a0), at(*na, a0)), (at(x0, r0, a1), at(*na, a1)), (at(x1, r1, a1), at(*nb, a1)), (at(x1, r1, a0), at(*nb, a0))]
            if r0 < 1e-5:
                q = q[1:]
            elif r1 < 1e-5:
                q = q[:3]
            g = (q[1][0] - q[0][0]).cross(q[2][0] - q[0][0])
            if g.dot(sum((m for _, m in q), V((0, 0, 0)))) < 0:
                q.reverse()
            b.face([p for p, _ in q], [(0, 0)] * len(q), mat, [m for _, m in q])


def torus(b, r, tube, mat, n=40, m=8, flat=1.0, x=0.0, axis="x"):
    lathe(b, [(x - tube * flat * math.cos(a), r + tube * math.sin(a)) for a in (math.tau * k / m for k in range(m + 1))], mat, n, axis)


def turned(pts, a):
    """Поворот точек вокруг оси X."""
    c, s = math.cos(a), math.sin(a)
    return [V((p[0], p[1] * c - p[2] * s, p[1] * s + p[2] * c)) for p in pts]


def span(a, b, n):
    return [a + (b - a) * i / n for i in range(n + 1)]


# --- кузовные детали -----------------------------------------------------------------------------

def trunk_spoiler(b, half, front, rise, rear, power, edge):
    """Накладка на край багажника: низ утоплен в крышку на 4 мм, верх поднимается дугой."""
    rings = []
    xs = [half * math.sin(t * math.pi / 2) for t in span(-1, 1, 30)]
    foot = span(front, -2.143, 5)
    for x in xs:
        k = 1 - abs(x / half) ** power
        low = [V((x, top(x, z) - .004, z)) for z in foot]
        tip = low[-1].y + .004 + edge + rise * k
        back = -2.143 - .012 - (rear + 2.143 + .012) * -1 * k
        up = [V((x, tip, back)), V((x, tip - .005, back - .004)), V((x, tip - .012, back - .002))]
        y0, z0 = top(x, front), front
        skin = []
        for t in (.12, .3, .5, .68, .84):
            z = z0 + (back - z0) * t
            base = top(x, max(z, -2.143))
            skin.append(V((x, base + (tip - base) * t ** 2.1 + .002, z)))
        rings.append([V((x, y0 - .004, z0))] + skin + up + low[:0:-1])
    solid(b, loft(rings), "car_paint", 42)


def spoiler_lip(b):
    trunk_spoiler(b, .645, -2.03, .026, -2.176, 6, .008)


def spoiler_duck(b):
    trunk_spoiler(b, .70, -1.92, .095, -2.225, 3.2, .006)


def spoiler_wing(b):
    prof = [(0, .004), (.02, .017), (.06, .026), (.11, .026), (.16, .018), (.2, .008), (.2, .002), (.15, .005), (.09, .003), (.03, -.006)]
    rings = []
    for x in [-.74, -.725, -.70, -.67, -.62, -.55, -.3, 0, .3, .55, .62, .67, .70, .725, .74]:
        e = max(0, (abs(x) - .55) / .19)
        k = 1 - .22 * e ** 2
        rings.append([V((x, 1.045 - .085 * e ** 2.2 + h * k + d * .10, -1.965 - .02 * e - d * k)) for d, h in prof])
    solid(b, loft(rings), "car_paint", 40)
    with_strip = [[V((x, 1.045 + h, z)) for h, z in ((.026, -2.158), (.040, -2.166), (.040, -2.170), (.024, -2.167))] for x in (-.54, .54)]
    solid(b, loft(with_strip), "car_black", 20)  # чёрная кромка
    lamp = [[V((x, 1.045 + h, z)) for h, z in ((.022, -2.163), (.033, -2.1705), (.033, -2.1725), (.022, -2.1695))] for x in (-.17, .17)]
    solid(b, loft(lamp), "car_tail", 20)
    for s in (-1, 1):
        x0 = s * .44
        rings = []
        for t in span(0, 1, 6):
            lean = .06 * t ** 1.5
            z0, z1 = -1.93 - lean - .025 * math.sin(t * math.pi / 2), -2.085 - lean + .035 * math.sin(t * math.pi)
            w = .014 - .004 * t
            r = []
            for u, d in ((0, 0), (.15, 1), (.5, 1.15), (.85, 1), (1, 0), (.85, -1), (.5, -1.15), (.15, -1)):
                z = z0 + (z1 - z0) * u
                low = top(x0, max(z, -2.143)) - .003
                r.append(V((x0 + d * w, low + (1.060 + (-1.965 - z) * .10 - low) * t, z)))
            rings.append(r)
        solid(b, loft(rings), "car_paint", 50)
        rings = []
        for h, g in ((-.003, 1.0), (.007, 1.0), (.012, .9)):
            rings.append([V((x0 + math.cos(a) * .030 * g, top(x0, -2.01 + math.sin(a) * .097 * g) + h, -2.01 + math.sin(a) * .097 * g))
                          for a in (math.tau * i / 16 for i in range(16))])
        solid(b, loft(rings), "car_black", 40)


def front_lip(b):
    line = apron(.318, .735, 44, turn=42)
    prof = [(-.004, .340), (.008, .334), (.014, .30), (.020, .262), (.030, .236), (.058, .222), (.064, .216), (.062, .208), (.0, .206), (-.03, .214), (-.03, .30)]
    rings = []
    for i, (p, d) in enumerate(line):
        e = min(i, len(line) - 1 - i)
        k = min(1, .15 + e * .17)
        up = hit(p + d + V((0, .022, 0)), -d)
        slope = (up - p).dot(d) if up else .005
        rings.append([p + d * ((o if o < .02 else .02 + (o - .02) * k) + (slope if j == 0 else 0)) + V((0, .34 - (.34 - y) * (.45 + .55 * k) - p.y, 0)) for j, (o, y) in enumerate(prof)])
    solid(b, loft(rings), "car_black", 35)
    for s in (-1, 1):  # распорки сплиттера
        b.tube([(s * .30, .219, 1.718), (s * .30, .285, 1.690)], .004, "car_chrome", 6, cap=True)
        b.tube([(s * .56, .219, 1.700), (s * .56, .285, 1.668)], .004, "car_chrome", 6, cap=True)


def rear_lip(b):
    line = apron(.305, .735, 60, rear=True, turn=40)
    mid = PIPE[0]

    def low(x):
        """Низ юбки: вырез под выхлоп справа, по краям клыки."""
        cut = max(0, min(1, (.165 - abs(x - mid)) / .05))
        cut = cut * cut * (3 - 2 * cut)
        return .200 + .088 * cut
    rings = []
    for i, (p, d) in enumerate(line):
        e = min(1, min(i, len(line) - 1 - i) / 9)
        y0 = .288 - (.288 - low(p.x)) * math.sin(e * math.pi / 2)
        k = (.318 - y0) / .118
        up = hit(p + d + V((0, .020, 0)), -d)
        slope = (up - p).dot(d) if up else .005
        pts = [(-.004 + slope, .325), (.010, .319), (.018, .318 - .03 * k), (.022, .318 - .07 * k), (.030, y0 + .010), (.028, y0 + .003),
               (.020, y0), (-.02, y0), (-.026, y0 + .008), (-.02, .318 - .05 * k)]
        rings.append([p + d * o + V((0, y - p.y, 0)) for o, y in pts])
    solid(b, loft(rings), "car_paint", 35)
    z = line[len(line) // 2][0].z
    # чёрная вставка с рёбрами справа от выреза
    solid(b, loft([[V((x, y, z + dz)) for y, dz in ((.290, -.016), (.285, -.0275), (.212, -.0355), (.206, -.029), (.206, 0), (.29, 0))]
                   for x in (-.06, .34)]), "car_black", 20)
    for i in range(6):
        x = -.03 + i * .068
        solid(b, loft([[V((x + w, y, z + dz)) for y, dz in ((.288, -.02), (.275, -.040), (.200, -.056), (.190, -.050), (.190, .03), (.215, .03))]
                       for w in (-.003, .003)]), "car_black", 20)


def side_skirts(b):
    rings = []
    for z in [.842, .825, .79, .74, .65, .5, .25, 0, -.25, -.5, -.65, -.74, -.79, -.815, -.828]:
        e = min(1, (.842 - z) / .11, (z + .828) / .11)
        e = math.sin(max(0, e) * math.pi / 2)
        q = [hit((2, y, max(-.8, min(.8, z))), (-1, 0, 0)).x for y in (.330, .322, .30)]
        o = .010 + .016 * e
        d = .010 * (1 - e)
        rings.append([V((x, y, z)) for x, y in (
            (q[0] - .004, .330), (q[1] + .004, .323), (q[2] + .006 + .006 * e, .295), (.797 + o, .250), (.800 + o, .205 + d), (.804 + o + .006 * e, .180 + d),
            (.804 + o + .006 * e, .166 + d), (.798 + o, .160 + d), (.775, .160 + d), (.770, .168 + d), (.770, .24))])
    both(b, loft(rings), "car_paint", 32)
    dark = [[V((x, y, z)) for x, y in ((.8245, .197), (.8290, .190), (.8290, .187), (.8235, .187))] for z in (.70, -.69)]
    both(b, loft(dark), "car_black", 20)


def roof_rack(b):
    m = "metal_grey"
    y0, y1, w0, w1, z0, z1 = 1.438, 1.530, .505, .545, .0, -.93

    def loop(w, y, za, zb, r, n=7):
        c = .07
        pts = []
        for cx, cz, a0 in ((w - c, za - c, 0), (-w + c, za - c, 90), (-w + c, zb + c, 180), (w - c, zb + c, 270)):
            for k in range(4):
                a = math.radians(a0 + 30 * k)
                pts.append((cx + c * math.cos(a), y, cz + c * math.sin(a)))
        b.tube(pts + pts[:1], r, m, n)
    loop(w0, y0, z0, z1, .010)
    loop(w1, y1, z0 + .03, z1 - .03, .010)
    for i in range(9):  # продольные прутья
        x = -.42 + .84 * i / 8
        b.tube([(x, y0 + .004, z0), (x, y0 + .004, z1)], .0055, m, 5)
    for z in (-.14, -.465, -.79):  # поперечины на стойках к водостокам
        b.tube([(-w0, y0 - .008, z), (w0, y0 - .008, z)], .010, m, 7)
    posts = [(sx * .98, 1, z) for z in (-.14, -.465, -.79) for sx in (-1, 1)]
    for sx, _, z in posts:
        b.tube([(sx * w0 / .98, y0, z), (sx * w1 / .98, y1, z)], .007, m, 6)
    for x in (-.36, 0, .36):
        b.tube([(x, y0, z0), (x, y1, z0 + .03)], .007, m, 6)
        b.tube([(x, y0, z1), (x, y1, z1 - .03)], .007, m, 6)
    for z in (-.14, -.465, -.79):
        for s in (-1, 1):
            foot = top(s * .598, z)
            b.tube([(s * .48, y0 - .008, z), (s * .56, y0 - .012, z), (s * .594, foot + .035, z), (s * .598, foot + .008, z)], .009, m, 7)
            solid(b, loft([[V((s * .598 + dx * g, top(s * .598 + dx * g, z + dz * g) + h, z + dz * g))
                            for dx, dz in ((-.018, -.035), (.018, -.035), (.018, .035), (-.018, .035))]
                           for h, g in ((-.002, 1), (.010, 1), (.016, .7))]), "car_black", 20)


def fog_lights(b):
    for s in (-1, 1):
        with b.at(s * .312, .487, 1.776):
            lathe(b, [(0, .0001), (.001, .026), (.010, .046), (.028, .060), (.046, .064), (.058, .064)], "car_black", 28, "z")
            lathe(b, [(.050, .0645), (.052, .0675), (.062, .0675), (.066, .0640), (.0655, .0590), (.058, .0575)], "car_chrome", 28, "z")
            lens = [(.0585, .0585), (.066, .050), (.071, .036), (.0735, .018), (.074, .0001)][::-1]
            lathe(b, [(x, r) for x, r in lens][::-1], "tuning_fog", 28, "z")
            for x in (-.036, -.018, 0, .018, .036):  # вертикальные рёбра стекла
                h = math.sqrt(.055 ** 2 - x * x)
                zs = [.0745 - .0155 * ((x * x + y * y) / .0585 ** 2) ** 1.25 for y in (0, h * .6, h)]
                line = [(x, -h, zs[2]), (x, -h * .6, zs[1]), (x, 0, zs[0]), (x, h * .6, zs[1]), (x, h, zs[2])]
                b.tube(line, .0022, "tuning_fog", 4)
            # лапка на верхней полке бампера
            solid(b, loft([[V((dx * w, y, z + dz)) for dx, dz in ((-1, -.006), (1, -.006), (1, .006), (-1, .006))]
                           for y, z, w in ((-.094, .002, .016), (-.078, .004, .016), (-.056, .030, .013))]), "car_black", 25)
            b.tube([(0, -.078, .004), (0, -.066, .006)], .008, "car_chrome", 6, cap=True)


def lashes(b):
    """Реснички: накладка на верхнюю треть ободка каждой фары, плоскость берётся с самого ободка."""
    for isl in islands("Body", "car_chrome"):
        lo, hi = bounds(isl)
        if not (.50 < lo.y < .54 and .69 < hi.y < .72 and len(isl) > 300 and lo.x > .3):
            continue
        c = (lo + hi) / 2
        ps = {tuple(round(k, 4) for k in p) for f in isl for p in f}
        # передняя кромка: самая дальняя точка в каждом секторе
        edge = {}
        for p in ps:
            a = int(math.degrees(math.atan2(p[1] - c.y, p[0] - c.x)) // 20)
            if a not in edge or p[2] > edge[a][2]:
                edge[a] = p
        e = [V(p) for p in edge.values()]
        mid = sum(e, V((0, 0, 0))) / len(e)
        n = V((0, 0, 0))
        order = sorted(e, key=lambda p: math.atan2(p.y - mid.y, p.x - mid.x))
        for p, q in zip(order, order[1:] + order[:1]):
            n += (p - mid).cross(q - mid)
        n.normalize()
        R = max(math.hypot(p[0] - c.x, p[1] - c.y) for p in ps) + .0015
        u = V((0, 1, 0)).cross(n).normalized()
        v = n.cross(u)
        o = mid + n * .001
        rings = []
        lim = math.radians(74)
        for t in span(-1, 1, 20):
            x = R * math.sin(t * lim)
            t_up = math.sqrt(max(0, R * R - x * x))
            low = (.5 - .1 * x / R + .1 * (x / R) ** 2 - .17 * (1 - (x / R) ** 2)) * R
            low = min(low, t_up - .004)
            h = t_up - low
            dome = .012 * (1 - t ** 4)
            pts = [(t_up + .002, -.030), (t_up + .003, 0), (t_up - .001, .004 + dome * .3), (t_up - h * .35, .004 + dome * .8), (t_up - h * .7, .004 + dome),
                   (low, .003 + dome), (low - .001, .0015 + dome * .6), (low + .003, 0), (t_up - .003, 0), (t_up - .002, -.030)]
            k = 1 + .0 * t
            rings.append([o + u * x * k + v * a + n * d for a, d in pts])
        both(b, loft(rings), "car_paint", 40)


def exhaust_sport(b):
    with b.at(*PIPE, 0):
        out = [(-2.100, .0235), (-2.103, .027), (-2.130, .029), (-2.165, .046), (-2.180, .049), (-2.290, .051), (-2.297, .0505), (-2.300, .048), (-2.297, .045), (-2.285, .0440)]
        lathe(b, out[::-1], "car_chrome", 32, "z")
        lathe(b, [(-2.285, .044), (-2.205, .043), (-2.203, .0001)], "car_black", 32, "z")
        torus(b, .0295, .0035, "car_metal", 20, 5, x=-2.116, axis="z")


def exhaust_twin(b):
    with b.at(*PIPE, 0):
        rings = []
        for z, w, h in ((-2.100, .0245, .0245), (-2.112, .028, .028), (-2.140, .060, .031), (-2.158, .072, .031), (-2.166, .070, .028)):
            r = []
            for k in range(20):
                a = math.tau * k / 20
                c, s = math.cos(a), math.sin(a)
                r.append(V(((w - h) * (1 if c > 0 else -1) * min(1, abs(c) * 3) + h * c, h * s, z)))
            rings.append(r)
        solid(b, loft(rings), "car_metal", 45)
        for s in (-1, 1):
            with b.at(s * .0425, 0, 0):
                out = [(-2.155, .028), (-2.172, .033), (-2.262, .036), (-2.285, .0385), (-2.289, .037), (-2.288, .034), (-2.275, .032)]
                lathe(b, out[::-1], "car_chrome", 26, "z")
                lathe(b, [(-2.275, .032), (-2.200, .031), (-2.199, .0001)], "car_black", 26, "z")


# --- салон ---------------------------------------------------------------------------------------

def mirror_loop(b, x, mat):
    """Петля шнурка вокруг корпуса зеркала, возвращает нижнюю точку."""
    b.tube([(x, 1.212, .351), (x, 1.216, .3355), (x, 1.250, .3355), (x, 1.2845, .340), (x, 1.2845, .352), (x, 1.262, .3645), (x, 1.222, .3645), (x, 1.212, .351)],
           .0011, mat, 4)
    return V((x, 1.212, .351))


def dice(b):
    rnd = random.Random(7)
    start = mirror_loop(b, -.055, "car_black")
    h, n = .0235, 9
    for c, rot, ends in ((V((-.040, 1.118, .351)), (14, 35, 20), 1), (V((-.094, 1.088, .356)), (-18, -20, -12), 2)):
        R = (Matrix.Rotation(math.radians(rot[1]), 3, "Y") @ Matrix.Rotation(math.radians(rot[0]), 3, "X") @ Matrix.Rotation(math.radians(rot[2]), 3, "Z"))
        knot = c + V((0, .029, 0))
        b.tube([start, start.lerp(knot, .5) + V((.002, 0, 0)), knot, c], .0011, "car_black", 4)
        faces = []

        def place(ax, sg, p, q, lift=0.0):
            v = V((0, 0, 0))
            v[ax], v[(ax + 1) % 3], v[(ax + 2) % 3] = sg, p * sg, q
            inner = V([max(-.72, min(.72, k)) for k in v])
            d = v - inner
            d = d.normalized() if d.length > 1e-6 else v
            return c + R @ ((inner + d * .28) * h + d * lift), R @ d
        fluff = {}  # плюш: неровная поверхность, общие точки граней сдвинуты одинаково
        for ax in range(3):
            for sg in (-1, 1):
                def bumpy(i, j):
                    p, d = place(ax, sg, -1 + 2 * i / n, -1 + 2 * j / n)
                    k = tuple(round(c, 4) for c in p)
                    return p + d * fluff.setdefault(k, rnd.uniform(-.0008, .0008))
                g = [[bumpy(i, j) for j in range(n + 1)] for i in range(n + 1)]
                faces += [[g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]] for i in range(n) for j in range(n)]
        solid(b, faces, "tuning_plush", 60)
        pip = {1: [(0, 0)], 2: [(-.4, -.4), (.4, .4)], 3: [(-.45, -.45), (0, 0), (.45, .45)], 4: [(s, t) for s in (-.4, .4) for t in (-.4, .4)]}
        pip[5], pip[6] = pip[4] + [(0, 0)], [(s, t) for s in (-.4, .4) for t in (-.5, 0, .5)]
        for ax in range(3):
            for sg in (-1, 1):
                for p, q in pip[(ax + 1) if sg > 0 else (6 - ax)]:
                    pts = [place(ax, sg, p + .15 * math.cos(a), q + .15 * math.sin(a), .0013) for a in (math.tau * k / 8 for k in range(8))]
                    b.face([a for a, _ in pts], [(0, 0)] * 8, "paint_white", [R @ V([sg if i == ax else 0 for i in range(3)])] * 8)


def air_tree(b):
    start = mirror_loop(b, .058, "paint_white")
    hole = V((.058, 1.170, .352))
    b.tube([start, hole], .0009, "paint_white", 4)
    half = [(0, 0), (.006, -.004), (.021, -.030), (.014, -.029), (.029, -.055), (.019, -.054), (.037, -.085), (.009, -.083), (.009, -.090), (.019, -.090), (.019, -.103), (0, -.103)]
    shape = [(-x, y) for x, y in half[1:-1]]
    shape = half[::-1] + shape  # против часовой, если смотреть с +Z
    with b.at(hole.x, hole.y + .003, hole.z, ry=168):
        for sgn in (1, -1):
            pts = [(x * sgn, y) for x, y in shape][::sgn]
            with b.at(ry=0 if sgn > 0 else 180):
                b.poly([(x * sgn * sgn, y) for x, y in pts], .0012, "tuning_air")
                b.poly([(-.016, -.1005), (.016, -.1005), (.016, -.0925), (-.016, -.0925)], .0014, "paint_white")
                for y, w in ((-.040, .010), (-.064, .014), (-.0765, .020)):  # ветки светлым тиснением
                    b.poly([(-w, y - .006), (0, y), (w, y - .006), (w, y - .0045), (0, y + .0018), (-w, y - .0045)], .0014, "paint_white")
        ring = shape + shape[:1]
        for (ax, ay), (bx, by) in zip(ring, ring[1:]):
            q = [(ax, ay, .0012), (ax, ay, -.0012), (bx, by, -.0012), (bx, by, .0012)]
            g = (V(q[1]) - V(q[0])).cross(V(q[2]) - V(q[0]))
            b.face(q if g.dot(V((by - ay, ax - bx, 0))) > 0 else q[::-1], [(0, 0)] * 4, "tuning_air")


def icons(b):
    """Три золотых плашки в рамках на общей планке, силуэты условные."""
    def disc(cx, cy, r, z, mat, n=16, sy=1.0):
        b.poly([(cx + r * math.cos(a), cy + r * sy * math.sin(a)) for a in (math.tau * k / n for k in range(n))], z, mat)
    z = .712
    y = max(CAR_ALL.ray_cast(V((x, .99, z + dz)), V((0, -1, 0)))[0].y for x in (-.15, -.21, -.27) for dz in (-.014, 0, .012))
    with b.at(-.212, y - .001, z, ry=180 - 12):
        with b.at(rx=-4):
            b.box(-.071, .071, -.004, .006, -.010, .010, "car_trim")
        for i, (x, h) in enumerate(((-.046, .050), (0, .060), (.046, .050))):
            with b.at(x, .005, .001, rx=-12):
                w, f = .019, .0035
                b.box(-w, w, 0, h, -.003, .001, "sparta_gold")
                for bx in ((-w, -w + f, 0, h), (w - f, w, 0, h), (-w + f, w - f, 0, f), (-w + f, w - f, h - f, h)):
                    b.box(*bx, .001, .0045, "sparta_gold", skip="z")
                in_w = w - f
                b.poly([(-in_w, f), (in_w, f), (in_w, h - f), (-in_w, h - f)], .0012, "car_trim")
                cy = h * .62
                disc(0, cy, .0118, .0016, "sparta_gold", 20)
                disc(0, cy, .0100, .0019, "car_trim", 20)
                body = [(-.0125, f), (.0125, f), (.0120, h * .30), (.0075, h * .43), (.0025, h * .47), (-.0025, h * .47), (-.0075, h * .43), (-.0120, h * .30)]
                b.poly(body, .0022, "sparta_gold")
                disc(0, cy, .0058, .0026, "sparta_gold", 14, 1.25)
                if i == 1:
                    disc(0, h * .28, .0045, .0027, "car_trim", 12)
                    disc(0, h * .28 + .001, .0028, .0030, "sparta_gold", 10)


def rose_knob(b):
    """Прозрачный набалдашник больше родного: чёрный шарик машины прячется внутри, под чашечкой розы."""
    with b.at(*KNOB, rx=-29):  # наклон рычага
        def shell(k):
            prof = [(-.027, .0085), (-.0245, .0135), (-.018, .0200), (-.008, .0262), (.004, .0290), (.016, .0292), (.028, .0255), (.037, .0185), (.0425, .0095), (.044, .0001)]
            return [(y * k + .0 * y, r * k) for y, r in prof]
        lathe(b, shell(1), "tuning_acryl", 28, "y")
        lathe(b, [(-.036, .0062), (-.035, .0092), (-.0275, .0100), (-.0250, .0120), (-.0245, .0060)], "car_chrome", 20, "y")
        # чашечка с листьями закрывает родной шарик
        lathe(b, [(-.0215, .0001), (-.0212, .0070), (-.0165, .0140), (-.0080, .0200), (.0010, .0216), (.0100, .0190), (.0170, .0135), (.0215, .0040), (.0217, .0001)], "tuning_air", 16, "y")
        for k in range(5):  # чашелистики
            a = math.tau * k / 5 + .3
            rows = [[V((rr * math.sin(a + t), y, rr * math.cos(a + t))) for t in (-w, 0, w)] for rr, y, w in ((.0222, -.006, .30), (.0245, .004, .34), (.0262, .012, .20), (.0268, .018, .01))]
            solid(b, [[p[i], p[i + 1], q[i + 1], q[i]] for p, q in zip(rows, rows[1:]) for i in range(2)], "tuning_air", 60, orient=False)
        for ring_n, r, y0, hgt, lean, wide, off in ((6, .0175, .008, .017, .0045, .0115, 0), (5, .0120, .013, .0175, .0030, .0095, .4), (4, .0070, .018, .0155, .0012, .0070, .9), (3, .0030, .021, .0145, 0, .0040, 1.4)):
            for k in range(ring_n):
                a = math.tau * k / ring_n + off
                rows = []
                for j, t in enumerate((0, .45, .85, 1)):
                    row = []
                    for s in (-1, -.5, 0, .5, 1):
                        rr = r + lean * (t ** 2) * 1.6 - abs(s) * r * .10 + (.0016 if j == 3 else 0)
                        w = wide * s * (.75 + .5 * t - .35 * t ** 3)
                        aa = a + w / max(rr, .003)
                        row.append(V((rr * math.sin(aa), y0 + hgt * (t - .18 * abs(s) ** 2 * t), rr * math.cos(aa))))
                    rows.append(row)
                faces = [[p[i], p[i + 1], q[i + 1], q[i]] for p, q in zip(rows, rows[1:]) for i in range(4)]
                mid = sum((p for row in rows for p in row), V((0, 0, 0))) / 20
                f = faces[5]
                if (f[1] - f[0]).cross(f[2] - f[0]).dot(V((mid.x, 0, mid.z))) < 0:
                    faces = [q[::-1] for q in faces]
                solid(b, faces, "tuning_rose", 70, orient=False)


def bucket(b, x0):
    """Ковш на месте родного кресла: те же плоскости подушки и спинки, сверху борта поддержки и подголовник."""
    def back_z(y):  # передняя плоскость родной спинки
        return -.137 - (y - .40) * .372 if y < .84 else -.3007 - (y - .84) * .25
    us = [-1, -.94, -.84, -.74, -.66, -.60, -.3, 0, .3, .60, .66, .74, .84, .94, 1]
    rows = [(.385, .262, 0), (.41, .270, .45), (.46, .276, .8), (.52, .279, 1), (.58, .281, 1), (.64, .282, 1), (.70, .281, 1), (.76, .278, .95), (.81, .268, .8),
            (.85, .245, .6), (.885, .205, .38), (.915, .170, .22), (.945, .155, .2), (.975, .153, .25), (1.01, .150, .25), (1.04, .138, .2), (1.057, .112, .08), (1.064, .075, 0)]
    rings, tone = [], []
    for y, w, side in rows:
        zf = back_z(y)
        quilt = 0
        front = []
        for u in us:
            a = abs(u)
            bol = max(0, min(1, (a - .62) / .24))
            bol = bol * bol * (3 - 2 * bol) * (1 - .55 * max(0, (a - .86) / .14) ** 2)
            front.append(V((x0 + u * w, y, zf + .075 * side * bol + quilt - .012 * (1 - (u / .6) ** 2 if a < .6 else 0))))
        rear = []
        deep = .085 if y < .86 else .085 - .035 * min(1, (y - .86) / .06)
        for u in (.97, .80, .4, 0, -.4, -.80, -.97):
            rear.append(V((x0 + u * w, y, zf - deep * (1 - .55 * u ** 4))))
        rings.append(front + rear)

    def paint(i, k):
        y = (rows[i][0] + rows[i + 1][0]) / 2
        if k >= len(us) - 1:
            return "car_black"  # пластиковая скорлупа сзади
        u = abs(us[k] + us[k + 1]) / 2
        if .60 < u < .66 and .44 < y < .90:
            return "tuning_bucket_red"  # кант вдоль бортов
        if u < .6 and .955 < y < 1.045:
            return "tuning_bucket_red"
        return "tuning_bucket"
    solid(b, loft(rings, paint), "car_black", 62)
    for y in (.52, .595, .67, .745):  # прострочка вставки
        line = [(x0 + u * .281, y, back_z(y) - .012 * (1 - (u / .6) ** 2) + .0005) for u in (-.6, -.3, 0, .3, .6)]
        b.tube(line, .0035, "tuning_bucket_red" if y == .745 else "car_black", 5)
    for s in (-1, 1):  # прорези под ремни
        cx, y = x0 + s * .078, .895
        pts = [(cx + dx, y + dy) for dx, dy in ((-.038, -.013), (.038, -.013), (.038, .013), (-.038, .013))]
        for m, g, lift in (("tuning_bucket_red", 1.0, .004), ("car_black", .80, .007)):
            q = [V((cx + (px - cx) * (g if g == 1 else .88), y + (py - y) * (g if g == 1 else .6))) .to_3d() for px, py in pts]
            solid(b, loft([[V((p.x, p.y, back_z(p.y) + d - .012 * (1 - ((p.x - x0) / .11) ** 2) * (1 if abs(p.x - x0) < .11 else 0))) for p in q] for d in (-.008, lift)]), m, 20)

    def seat_y(z):  # верх родной подушки
        return .352 + (z + .1) * .168 if z < .25 else .4108 + .012 * math.sin(min(1, (z - .25) / .05) * 1.57) - max(0, z - .30) ** 1.2 * .9
    us2 = us
    rows2 = [(-.215, .255, .6), (-.17, .262, .9), (-.10, .268, 1), (-.03, .272, 1), (.04, .275, 1), (.11, .276, .95), (.17, .276, .8), (.225, .273, .55), (.27, .268, .32), (.305, .260, .15), (.33, .248, .05), (.346, .232, 0)]
    rings = []
    for z, w, side in rows2:
        yt = seat_y(z) - (.018 if z > .34 else 0)
        up = []
        for u in us2:
            a = abs(u)
            bol = max(0, min(1, (a - .62) / .22))
            bol = bol * bol * (3 - 2 * bol) * (1 - .5 * max(0, (a - .84) / .16) ** 2)
            up.append(V((x0 + u * w, yt + .062 * side * bol, z)))
        low = .292 if z < .33 else .31
        rings.append(up + [V((x0 + u * w, low, z)) for u in (1, .96, .4, -.4, -.96, -1)])

    def paint2(i, k):
        if k >= len(us2) - 1:
            return "car_black"
        u = abs(us2[k] + us2[k + 1]) / 2
        return "tuning_bucket_red" if .60 < u < .66 and -.1 < rows2[i][0] else "tuning_bucket"
    solid(b, loft(rings, paint2), "car_black", 62)
    for z in (.03, .10, .17, .24):
        b.tube([(x0 + u * .275, seat_y(z) - .0005, z) for u in (-.6, 0, .6)], .0035, "car_black", 5)


def bucket_seats(b):
    for s in (-1, 1):
        bucket(b, s * SEAT_X)
    # задний диван и чехол рычага — копия родных: в игре поверхность car_seat прячется целиком
    for isl in islands("Body", "car_seat"):
        lo, hi = bounds(isl)
        if hi.z < -.43 and hi.x - lo.x > 1 or lo.z > .35:
            solid(b, isl, "car_seat", 50, orient=False)


# --- рули ----------------------------------------------------------------------------------------

def column(b):
    """Родной кожух рулевой колонки: он часть узла SteeringWheel и пропадает вместе с ним."""
    for isl in islands("SteeringWheel", "car_black"):
        lo, hi = bounds(isl)
        if lo.y < -.2:
            isl = [f for f in isl if all(abs(p.x) < .06 for p in f)]  # без родных спиц
            solid(b, isl, "car_black", 45, orient=False)


def grip(b, r, tube, mat, squash=1.0, n=48, m=10):
    torus(b, r, tube, mat, n, m, squash, axis="y")


def spoke(b, a, pts, mat, holes=0):
    """Плоская спица: pts — (радиус, ширина, высота по оси, толщина), угол a от правой стороны вверх."""
    rings = []
    d, s = V((math.cos(a), 0, -math.sin(a))), V((math.sin(a), 0, math.cos(a)))
    for r, w, y, t in pts:
        rings.append([d * r + s * (w * i) + V((0, y + t * j, 0)) for i, j in ((-1, -.5), (-.9, .5), (.9, .5), (1, -.5))])
    solid(b, loft(rings), mat, 30)
    for i in range(holes):
        r = .066 + i * .030
        y = pts[0][2] + (pts[-1][2] - pts[0][2]) * (r - pts[0][0]) / (pts[-1][0] - pts[0][0])
        c, q = d * r + V((0, y + .0023, 0)), .0095 - i * .0015
        b.face([c + d * q * math.cos(t) + s * q * math.sin(t) for t in (-math.tau * k / 14 for k in range(14))][::-1], [(0, 0)] * 14, "car_black", [V((0, 1, 0))] * 14)


def wheel_sport(b):
    column(b)
    grip(b, .166, .0145, "tuning_bucket", 1.0)
    # метка «двенадцать часов»: верх обода смотрит в +Z
    for k in range(3):
        a0, a1 = ((k - 1.5) * .05 + d for d in (0, .05))
        rows = [[V(((.166 + .0150 * math.cos(c)) * math.sin(a), .0150 * math.sin(c), (.166 + .0150 * math.cos(c)) * math.cos(a)))
                 for c in (math.tau * j / 10 for j in range(11))] for a in (a0, a1)]
        faces = [[rows[0][j], rows[0][j + 1], rows[1][j + 1], rows[1][j]] for j in range(10)]
        solid(b, faces, "tuning_bucket_red", 50)
    for a in (0, math.pi, math.pi / 2):
        spoke(b, a, [(.030, .021, -.030, .004), (.075, .0165, -.026, .004), (.125, .0135, -.014, .004), (.160, .016, -.002, .004)], "car_metal", 3)
    lathe(b, [(-.060, .030), (-.036, .040), (-.030, .040), (-.027, .039)], "car_black", 24, "y")
    lathe(b, [(-.029, .0395), (-.0255, .0385), (-.0250, .030)], "car_metal", 24, "y")
    lathe(b, [(-.026, .029), (-.014, .0275), (-.010, .024), (-.0085, .012), (-.008, .0001)], "car_black", 24, "y")
    torus(b, .0235, .0016, "tuning_bucket_red", 24, 4, x=-.0102, axis="y")
    for k in range(6):
        a = math.tau * (k + .5) / 6
        with b.at(.0342 * math.sin(a), -.0255, .0342 * math.cos(a)):
            lathe(b, [(0, .0028), (.002, .0026), (.0021, .0001)], "car_chrome", 6, "y")


def wheel_wood(b):
    column(b)
    grip(b, .190, .0105, "tuning_wood", 1.0, 52, 8)
    torus(b, .1795, .0028, "car_chrome", 52, 4, axis="y")
    for k in range(20):  # заклёпки по ободу
        a = math.tau * (k + .5) / 20
        with b.at(.190 * math.sin(a), .0100, .190 * math.cos(a)):
            lathe(b, [(0, .0026), (.0016, .0016), (.0019, .0001)], "car_chrome", 5, "y")
    for a in (math.radians(-4), math.radians(184), math.pi / 2):
        for off in (-.085, .085):  # парные тонкие спицы
            spoke(b, a + off * 1.3, [(.028, .0065, -.026, .004), (.10, .0055, -.018, .004), (.181, .0055, 0, .0035)], "car_chrome")
    lathe(b, [(-.060, .030), (-.034, .038), (-.026, .039), (-.021, .036), (-.019, .031)], "car_chrome", 28, "y")
    lathe(b, [(-.019, .031), (-.010, .0275), (-.0045, .018), (-.003, .0001)], "tuning_wood", 28, "y")
    torus(b, .0295, .002, "car_chrome", 28, 5, x=-.0165, axis="y")


# --- колёса --------------------------------------------------------------------------------------

LIP = .219  # наружная кромка диска, дюймов 16 в масштабе машины
SEG = 40


def tyre(b):
    t = "car_tire"
    side = [(.0790, LIP - .004), (.0850, LIP + .006), (.0935, LIP + .020), (.0965, .258), (.0945, .276), (.0890, .2925)]
    for s in (1, -1):
        p = [(x * s, r) for x, r in (side if s > 0 else side[::2] + side[-1:])]
        lathe(b, p[::-1] if s > 0 else p, t, SEG)
    torus(b, .2485, .0016, t, SEG, 4, .9, x=.0958)
    lathe(b, [(-.0890, .2925), (-.0780, .3010), (.0780, .3010), (.0890, .2925)], t, SEG, flat=True)
    lathe(b, [(-.0215, .301), (-.0200, .3085), (.0200, .3085), (.0215, .301)], t, SEG, flat=True)
    for i in range(SEG):  # шашки плечевых дорожек
        a0, a1 = math.tau * (i + .07) / SEG, math.tau * (i + .93) / SEG
        for s in (1, -1):
            skew = .05 * s
            pr = [(.0290, .300, 0), (.0290, .3085, 0), (.0740, .3080, skew), (.0895, .2955, skew * 1.3), (.0880, .2915, skew * 1.3)]
            e0 = [V((x * s, r * math.sin(a0 + k), r * math.cos(a0 + k))) for x, r, k in pr]
            e1 = [V((x * s, r * math.sin(a1 + k), r * math.cos(a1 + k))) for x, r, k in pr]
            m = math.sin((a0 + a1) / 2 + skew), math.cos((a0 + a1) / 2 + skew)
            faces = [[e0[j], e0[j + 1], e1[j + 1], e1[j]] for j in range(4)]
            for f in faces[1:3] + ([e0[1:4] + [e0[4]], e1[1:4] + [e1[4]]] if s > 0 else [e0[1:5], e1[1:5]]):
                g = (f[1] - f[0]).cross(f[2] - f[0])
                want = V((0, *m)) * .6 + V((s * .4, 0, 0)) if f in faces else V((0, math.cos(a0), -math.sin(a0))) * (-1 if f[0] == e0[1] else 1)
                b.face(f if g.dot(want) > 0 else f[::-1], [(0, 0)] * 4, t)


def barrel(b, mat, lip_mat=None, deep=.050):
    """Обод: закраина, полка до глубины deep и тёмное нутро с барабаном тормоза."""
    lathe(b, [(.0780, LIP - .006), (.0800, LIP), (.0850, LIP + .0025), (.0885, LIP), (.0890, LIP - .005), (.0850, LIP - .011), (.0760, LIP - .015), (deep, LIP - .022)][::-1],
          lip_mat or mat, SEG)
    lathe(b, [(deep, LIP - .022), (-.070, LIP - .026), (-.080, LIP - .004)][::-1], "car_metal", SEG)
    lathe(b, [(-.080, LIP - .004), (-.088, LIP + .001), (-.080, LIP + .003)][::-1], "car_metal", SEG // 2)
    lathe(b, [(-.030, .0001), (-.030, .140), (-.060, .142)][::-1], "car_black", 24, flat=True)


def nuts(b, n, r, x, size=.0085, phase=0.0, mat="car_chrome"):
    for k in range(n):
        a = math.tau * k / n + phase
        with b.at(x, r * math.sin(a), r * math.cos(a)):
            lathe(b, [(.014, .0001), (.0135, size * .6), (.010, size), (-.004, size)][::-1], mat, 6, flat=True)


def cap(b, x, r, mat, ring_mat=None):
    lathe(b, [(x - .030, r), (x - .003, r), (x, r * .88), (x + .0015, r * .5), (x + .002, .0001)], mat, 24)
    if ring_mat:
        torus(b, r * .86, .0016, ring_mat, 24, 4, x=x)


def wheel_star(b):
    tyre(b)
    barrel(b, "car_rim", deep=.045)
    for k in range(5):
        rings = []
        for r, w, x, d in ((.030, .024, .046, .030), (.060, .030, .052, .030), (.090, .0265, .0545, .028), (.130, .0250, .058, .026), (.170, .0290, .0635, .024), (.192, .0370, .0690, .022), (.2035, .0470, .0725, .022)):
            rings.append([V((x + dx, t, r)) for t, dx in ((-w, -d), (-w, -.008), (-w * .78, -.001), (-w * .30, 0), (-w * .2, -.0045), (w * .2, -.0045), (w * .30, 0), (w * .78, -.001), (w, -.008), (w, -d))])
        solid(b, loft([turned(r, math.tau * k / 5) for r in rings]), "car_rim", 32)
    lathe(b, [(.015, .062), (.046, .060), (.0515, .055), (.0525, .030)], "car_rim", 30)
    nuts(b, 5, .046, .047, .0075, math.pi / 5 + math.pi / 2)
    cap(b, .060, .027, "car_black", "car_chrome")


def wheel_mesh(b):
    tyre(b)
    barrel(b, "car_rim", "car_chrome", deep=.045)
    n = 12
    for k in range(n):
        for s in (-1, 1):
            a0, a1 = math.tau * (k + .5) / n - s * .10, math.tau * (k + .5) / n + s * .29
            p0, p1 = V((.049, .056 * math.sin(a0), .056 * math.cos(a0))), V((.0625, .2005 * math.sin(a1), .2005 * math.cos(a1)))
            d = (p1 - p0).normalized()
            t = d.cross(V((1, 0, 0))).normalized()
            rings = []
            for q, w in ((0, .0072), (.5, .0056), (1, .0068)):
                c = p0.lerp(p1, q) + V((.004 * math.sin(q * math.pi) + (.0006 if s > 0 else 0), 0, 0))
                rings.append([c + t * w * i + V((j, 0, 0)) for i, j in ((-1, -.018), (-1, -.004), (-.45, 0), (.45, 0), (1, -.004), (1, -.018))])
            solid(b, loft(rings, cap=False), "car_rim", 30)
    lathe(b, [(.040, .1935), (.0640, .1935), (.0665, .1965), (.0665, .2035), (.064, .2055)][::-1], "car_rim", SEG)
    for k in range(18):  # болты разборного обода
        a = math.tau * k / 18
        with b.at(.0665, .2000 * math.sin(a), .2000 * math.cos(a)):
            lathe(b, [(-.001, .0032), (.0025, .0026), (.0028, .0001)], "car_chrome", 5)
    lathe(b, [(.010, .066), (.046, .066), (.0520, .061), (.0520, .030)], "car_rim", 30)
    nuts(b, 4, .047, .048, .0075, math.pi / 4)
    cap(b, .066, .029, "car_black", "car_chrome")


def holed(b, n, r0, r1, rc, hole, face, mat, depth=.014, m=16, sy=1.0):
    """Диск с n круглыми окнами: face(r) — глубина лицевой стороны, rc — радиус центров окон."""
    half = math.pi / n
    for k in range(n):
        mid = math.tau * k / n
        ring, edge = [], []
        for j in range(m):
            t = math.tau * j / m
            h = V((rc + hole * math.cos(t), hole * sy * math.sin(t)))  # вдоль радиуса и поперёк
            # та же сторона сектора: луч до границы прямоугольника (r, угол)
            c, s = math.cos(t), math.sin(t)
            g = min(((r1 - rc) if c > 0 else (rc - r0)) / abs(c) if abs(c) > 1e-6 else 9, half * rc / abs(s) if abs(s) > 1e-6 else 9)
            ring.append((math.hypot(h.x, h.y), math.atan2(h.y, h.x)))
            edge.append((rc + g * c, g * s / rc))
        # углы сектора
        corners = [(r1, half), (r0, half), (r0, -half), (r1, -half)]

        def at(p, dx=0.0):
            return V((face(p[0]) + dx, p[0] * math.sin(mid + p[1]), p[0] * math.cos(mid + p[1])))

        def nrm(p):
            sl = (face(p[0] + .002) - face(p[0] - .002)) / .004
            return V((1, -sl * math.sin(mid + p[1]), -sl * math.cos(mid + p[1]))).normalized()
        for j in range(m):
            i = (j + 1) % m
            poly = [ring[j], edge[j], edge[i], ring[i]]
            for c in corners:  # вставить угол, если он между соседними лучами
                e0, e1 = edge[j], edge[i]
                on0 = abs(abs(e0[1]) - half) < 1e-4, abs(e0[0] - r1) < 1e-5 or abs(e0[0] - r0) < 1e-5
                on1 = abs(abs(e1[1]) - half) < 1e-4, abs(e1[0] - r1) < 1e-5 or abs(e1[0] - r0) < 1e-5
                if on0 != on1 and not all(on0) and not all(on1) and abs(c[0] - (e0[0] if on0[1] else e1[0])) < 1e-5 and c[1] * (e0[1] if on0[0] else e1[1]) > 0:
                    poly = [ring[j], edge[j], c, edge[i], ring[i]]
            pts = [at(p) for p in poly]
            g = (pts[1] - pts[0]).cross(pts[2] - pts[0])
            ns = [nrm(p) for p in poly]
            if g.x < 0:
                pts, ns = pts[::-1], ns[::-1]
            b.face(pts, [(0, 0)] * len(pts), mat, ns)
            a, c = at(ring[j]), at(ring[i])
            mid_h = at((rc, 0))
            q = [a, c, c - V((depth, 0, 0)), a - V((depth, 0, 0))]
            qn = [V((0, mid_h.y - p.y, mid_h.z - p.z)) for p in q]
            if (q[1] - q[0]).cross(q[2] - q[0]).dot(qn[0]) < 0:
                q, qn = q[::-1], qn[::-1]
            b.face(q, [(0, 0)] * 4, mat, qn)


def wheel_deep(b):
    tyre(b)
    barrel(b, "car_chrome", deep=.012)

    holed(b, 8, .108, .197, .1385, .0235, lambda r: .012, "car_rim", .016)
    lathe(b, [(.0112, .1125), (.0124, .107), (.0135, .100), (.022, .088), (.030, .076), (.034, .064), (.0350, .054), (.0355, .030)], "car_rim", 36)
    torus(b, .1930, .0035, "car_chrome", SEG, 5, x=.013)
    nuts(b, 5, .050, .036, .0085)
    cap(b, .062, .0285, "car_chrome", "car_black")


def wheel_steel_wide(b):
    tyre(b)
    barrel(b, "car_rim", deep=.020)
    # хромовое кольцо поверх закраины
    lathe(b, [(.0885, LIP + .003), (.0925, LIP - .002), (.0925, LIP - .008), (.0860, LIP - .017), (.0750, LIP - .024), (.0735, LIP - .026)][::-1], "car_chrome", SEG)

    def face(r):
        u = max(0, min(1, (.197 - r) / .057))
        return .020 + .026 * u * u * (3 - 2 * u)
    holed(b, 12, .138, .197, .168, .0125, face, "car_rim", .014, 10, 1.15)
    lathe(b, [(.0445, .1425), (.0463, .137), (.0475, .126), (.0455, .108), (.036, .088), (.034, .074), (.037, .066), (.0375, .030)], "car_rim", 36)
    nuts(b, 4, .050, .037, .0095, math.pi / 4)
    lathe(b, [(.030, .0315), (.050, .0305), (.0570, .0265), (.0600, .016), (.0605, .0001)], "car_chrome", 24)


# --- сборка --------------------------------------------------------------------------------------

PARTS = {
    "SpoilerLip": spoiler_lip, "SpoilerDuck": spoiler_duck, "SpoilerWing": spoiler_wing, "FrontLip": front_lip, "SideSkirts": side_skirts,
    "RearLip": rear_lip, "RoofRack": roof_rack, "FogLights": fog_lights, "Lashes": lashes, "ExhaustSport": exhaust_sport,
    "ExhaustTwin": exhaust_twin, "Dice": dice, "AirTree": air_tree, "Icons": icons, "RoseKnob": rose_knob, "BucketSeats": bucket_seats,
    "WheelSport": wheel_sport, "WheelWood": wheel_wood}
WHEELS = {"WheelStar": wheel_star, "WheelMesh": wheel_mesh, "WheelDeep": wheel_deep, "WheelSteelWide": wheel_steel_wide}
FILES = {**{f"parts_{car}": PARTS for car in CARS}, "wheels": WHEELS}


def main():
    global CAR_DATA, PAINT, CAR_ALL
    OUT.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[1:] or FILES:
        if name.startswith("parts_"):
            CAR_DATA = load_car(name[6:])
            vs, fs = CAR_DATA["Body"]
            PAINT = BVHTree.FromPolygons(vs, [f for f, m in fs if m == "car_paint"])
            CAR_ALL = BVHTree.FromPolygons(vs, [f for f, _ in fs])
        bpy.ops.wm.read_factory_settings(use_empty=True)
        for title, fill in FILES[name].items():
            b = Mesh()
            fill(b)
            b.build(title)
        bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), export_format="GLB", export_yup=True, export_apply=True,
                                  export_cameras=False, export_lights=False, export_animations=False, export_image_format="NONE")


if __name__ == "__main__":
    main()
