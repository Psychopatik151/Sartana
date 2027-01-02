"""Школа №8 (OSM w449497050) -> assets/models/school/school.glb.

Запуск: python3 tools/models/build_school.py   (нужен модуль bpy)
Контур и этажность по OSM; спортзал на 2-м этаже и античные панно - известные факты,
остальной облик условный (типовая позднесоветская школа), фотографиями не подтверждён.

Строим в местных осях здания: x - вдоль фасада на юг, y - вверх, z - наружу от
западного (главного) фасада. Затем поворот в мировые оси; начало координат модели -
мировая точка (407, 278), поэтому узел в сцене ставится без поворота.
"""
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Vector as V

sys.path.insert(0, str(Path(__file__).resolve().parent))
from make_school_wear import ATLAS  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "assets/models/school/school.glb"
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
ORIGIN, CENTRE, YAW = (407.0, 278.0), (407.2, 278.17), -1.2501
UP = V((0, 1, 0))

# (цвет, металличность, шероховатость) - только для предпросмотра
MATS = {
    "brick_white": ((.74, .72, .67), 0, .9), "plaster_white": ((.85, .84, .80), 0, .9),
    "school_beige": ((.48, .38, .29), 0, .9), "school_plinth": ((.23, .03, .02), 0, .9),
    "school_maroon": ((.15, .03, .02), 0, .9), "facade_school": ((.5, .4, .3), 0, .9),
    "school_slate": ((.45, .42, .38), 0, .9), "school_roof_hall": ((.16, .05, .04), 0, .9),
    "brick_yellow": ((.6, .4, .15), 0, .9), "curtain": ((.5, .55, .57), 0, .6), "flag_blue": ((.0, .1, .5), 0, .8), "flag_yellow": ((.9, .6, .0), 0, .8),
    "concrete": ((.52, .51, .49), 0, .9), "roof_bitumen": ((.09, .09, .10), 0, .95),
    "paint_white": ((.9, .9, .9), 0, .5), "paint_blue": ((.05, .18, .48), 0, .5),
    "metal_grey": ((.5, .52, .54), .6, .5), "metal_dark": ((.08, .08, .09), .5, .6),
    "glass": ((.03, .05, .07), .3, .1), "tile_entrance": ((.45, .28, .2), 0, .6),
    "wood_dark": ((.16, .07, .03), 0, .6), "metal_worn": ((.08, .07, .06), 0, .8), "school_wear": ((.4, .3, .25), 0, .9),
}
NAMES = list(MATS)

# Уровни
DEEP, GRADE, PLINTH, FLOOR = -2.5, 0.0, .75, 1.5  # низ фундамента, земля, верх цоколя, пол 1-го этажа
ST, ROOF, TOP = 3.3, 11.3, 11.9               # этаж, низ стен спортзала, верх стен корпусов
RISE, TREAD, STEPS = .15, .32, 4              # крыльца восточного корпуса: ступень, проступь, число ступеней
PORCH = RISE * STEPS                          # площадка и порог двух дверей на длинном фасаде
HTOP = 14.1                                   # карниз спортзала, конёк выше на 3,4 м
# Объёмы: x0, x1, z0, z1
W = (-30.70, 29.98, 11.09, 22.83)
E = (-30.66, 30.04, -22.83, -11.72)
C = (-24.62, 24.65, -11.72, 11.09)
N = (-33.65, -24.62, -6.95, 6.65)
S = (24.65, 33.65, -6.95, 6.65)

HALL = (-11.2, 11.2, -11.72, 11.09)

verts, faces, uvs, mats = [], [], [], []


def to_blender(p):
    """Местные оси здания -> мировые оси Godot -> оси Blender."""
    c, s = math.cos(YAW), math.sin(YAW)
    gx = CENTRE[0] - ORIGIN[0] + p[0] * c + p[2] * s
    gz = CENTRE[1] - ORIGIN[1] - p[0] * s + p[2] * c
    return gx, -gz, p[1]


def face(pts, mat, n, uv=None):
    """Грань с наружной нормалью n; развёртка по умолчанию в метрах."""
    pts, n = [V(p) for p in pts], V(n)
    real = (pts[1] - pts[0]).cross(pts[2] - pts[0])
    if uv is None:
        if abs(n.y) > .7:
            uv = [(p.x, -p.z) for p in pts]
        else:
            r = UP.cross(n).normalized()
            uv = [(p.dot(r), p.y) for p in pts]
    if real.dot(n) < 0:
        pts, uv = pts[::-1], uv[::-1]
    i = len(verts)
    verts.extend(to_blender(p) for p in pts)
    faces.append(tuple(range(i, i + len(pts))))
    uvs.extend(uv)
    mats.append(NAMES.index(mat))


def box(x0, x1, y0, y1, z0, z1, mat, skip="", top=None):
    """Коробка в местных осях; skip - пропускаемые стороны из 'xXyYzZ'."""
    a, b = (x0, y0, z0), (x1, y1, z1)
    for ax, (lo, hi) in enumerate(("xX", "yY", "zZ")):
        for side, key in ((a, lo), (b, hi)):
            if key in skip:
                continue
            o = [k for k in range(3) if k != ax]
            pts = []
            for i, j in ((0, 0), (1, 0), (1, 1), (0, 1)):
                p = [0, 0, 0]
                p[ax], p[o[0]], p[o[1]] = side[ax], (a, b)[i][o[0]], (a, b)[j][o[1]]
                pts.append(p)
            nrm = [0, 0, 0]
            nrm[ax] = 1 if side is b else -1
            face(pts, top if key == "Y" and top else mat, nrm)


class Wall:
    """Плоскость стены от a к b (слева направо при взгляде снаружи)."""

    def __init__(self, a, b):
        self.a = V((a[0], 0, a[1]))
        d = V((b[0], 0, b[1])) - self.a
        self.len, self.r = d.length, d.normalized()
        self.n = self.r.cross(UP)

    def p(self, u, v, w=0.0):
        return self.a + self.r * u + UP * v + self.n * w

    def rect(self, u0, u1, v0, v1, w, mat, uv=None):
        face([self.p(u0, v0, w), self.p(u1, v0, w), self.p(u1, v1, w), self.p(u0, v1, w)], mat, self.n, uv)

    def bar(self, u0, u1, v0, v1, w0, w1, mat, sides="lrbt"):
        """Брусок, выступающий от w0 до w1, без задней грани."""
        self.rect(u0, u1, v0, v1, w1, mat)
        for k, (q0, q1), nrm in (("l", ((u0, v0), (u0, v1)), -self.r), ("r", ((u1, v0), (u1, v1)), self.r),
                                 ("b", ((u0, v0), (u1, v0)), -UP), ("t", ((u0, v1), (u1, v1)), UP)):
            if k in sides:
                face([self.p(*q0, w0), self.p(*q1, w0), self.p(*q1, w1), self.p(*q0, w1)], mat, nrm)

    def grid(self, y0, y1, holes, mat, w=0.0, ends=(0.0, 0.0)):
        """Стена сеткой ячеек (без T-стыков) с вырезанными проёмами."""
        u0, u1 = -ends[0], self.len + ends[1]
        hs = [h for h in holes if h[3] > y0 and h[2] < y1]
        us = sorted({u0, u1, *(round(x, 4) for h in hs for x in h[:2])})
        vs = sorted({y0, y1, *(round(min(max(x, y0), y1), 4) for h in hs for x in h[2:4])})
        for a, b in zip(us, us[1:]):
            for c, d in zip(vs, vs[1:]):
                m = V(((a + b) / 2, (c + d) / 2))
                if not any(h[0] < m.x < h[1] and h[2] < m.y < h[3] for h in hs):
                    self.rect(a, b, c, d, w, mat(m.x, m.y) if callable(mat) else mat)

    def reveal(self, h, depth, out=0.0, bottom="metal_grey"):
        u0, u1, v0, v1 = h[:4]
        P = self.p
        for u, n in ((u0, self.r), (u1, -self.r)):
            face([P(u, v0, -depth), P(u, v1, -depth), P(u, v1), P(u, v0)], "plaster_white", n)
            if out:                                        # откос выступающего цоколя
                face([P(u, v0), P(u, PLINTH), P(u, PLINTH, out), P(u, v0, out)], "school_plinth", n)
        face([P(u0, v1, -depth), P(u1, v1, -depth), P(u1, v1), P(u0, v1)], "plaster_white", -UP)
        face([P(u0, v0, -depth), P(u1, v0, -depth), P(u1, v0, out), P(u0, v0, out)], bottom, UP)

    def sash(self, u0, u1, v0, v1, cols, rows, depth, t=.07):
        """Стекло в глубине проёма, рама, импосты; rows - доли высоты."""
        g, f = -depth, -depth + .06
        self.rect(u0, u1, v0, v1, g, "glass")
        self.bar(u0, u0 + t, v0, v1, g, f, "paint_white", "r")
        self.bar(u1 - t, u1, v0, v1, g, f, "paint_white", "l")
        self.bar(u0 + t, u1 - t, v0, v0 + t, g, f, "paint_white", "t")
        self.bar(u0 + t, u1 - t, v1 - t, v1, g, f, "paint_white", "b")
        for i in range(1, cols):
            c = u0 + (u1 - u0) * i / cols
            self.bar(c - t / 2, c + t / 2, v0 + t, v1 - t, g, f, "paint_white", "lr")
        for q in rows:
            c = v0 + (v1 - v0) * q
            self.bar(u0 + t, u1 - t, c - t / 2, c + t / 2, g, f - .006, "paint_white", "bt")

    def window(self, h, cols=3, rows=(.7,), depth=.17):
        u0, u1, v0, v1 = h[:4]
        self.reveal(h, depth)
        self.sash(u0, u1, v0, v1, cols, rows, depth)
        self.bar(u0 - .06, u1 + .06, v0 - .05, v0, 0, .08, "metal_grey")

    def leaf(self, u0, u1, v0, v1, w, knob):
        """Створка двери: филёнка снизу, стекло сверху, ручка."""
        self.bar(u0, u1, v0, v1, w, w + .05, "wood_dark", "lrt")
        m = v0 + (v1 - v0) * .48
        self.bar(u0 + .14, u1 - .14, v0 + .16, m - .1, w + .05, w + .07, "wood_dark")
        self.rect(u0 + .14, u1 - .14, m, v1 - .16, w + .054, "glass")
        k = u1 - .09 if knob > 0 else u0 + .06
        self.bar(k, k + .03, v0 + .9, v0 + 1.25, w + .05, w + .11, "metal_grey")

    def door(self, h, depth=.2):
        """Запасная двустворчатая дверь с фрамугой."""
        u0, u1, v0, v1 = h[:4]
        self.reveal(h, depth, .05, "concrete")
        t = v0 + 2.1
        self.sash(u0, u1, t, v1, 2, (), depth)
        c = (u0 + u1) / 2
        self.leaf(u0, c - .01, v0, t, -depth, 1)
        self.leaf(c + .01, u1, v0, t, -depth, -1)

    def pipe(self, u, y1, y0=.25, off=.13, r=.055):
        """Водосточная труба с воронкой и отводом."""
        ring = [(math.cos(a) * r, math.sin(a) * r) for a in (i * math.tau / 6 for i in range(7))]
        for (a, b), (c, d) in zip(ring, ring[1:]):
            face([self.p(u + a, y0, off + b), self.p(u + c, y0, off + d), self.p(u + c, y1, off + d),
                  self.p(u + a, y1, off + b)], "metal_grey", self.r * (a + c) + self.n * (b + d))
        self.bar(u - .14, u + .14, y1 - .1, y1 + .2, .0, .28, "metal_grey")
        self.bar(u - .06, u + .06, y0 - .12, y0, .06, .32, "metal_grey")


    def sticker(self, name, u0, v0, wide, high, w=.008, flip=False):
        """Наклейка износа из school_wear.png: потёк, трещина, закрашенное место. Левый нижний угол в u0, v0."""
        x0, y0, x1, y1 = (c / 1024 for c in ATLAS[name])
        if flip:
            x0, x1 = x1, x0
        self.rect(u0, u0 + wide, v0, v0 + high, w, "school_wear", [(x0, 1 - y1), (x1, 1 - y1), (x1, 1 - y0), (x0, 1 - y0)])


GRILLES = random.Random(12)
AGE = random.Random(37)  # свой счётчик, чтобы износ не менял шторы главного фасада


def age_wall(w, holes, old=1.0, cracks=0, patches=0):
    """Износ стены: потёки под окнами, трещины у углов окон, шторы, cracks трещин посреди стены, patches закрашенных мест."""
    wins = [h for h in holes if h[4] == "win"]
    for h in wins:
        u0, u1, v0, v1 = h[:4]
        if AGE.random() < .5 * old:
            high = AGE.uniform(.8, 1.25)
            w.sticker(f"drip{AGE.randrange(2)}", u0 - .1, v0 - .05 - high, u1 - u0 + .2, high, .010, AGE.random() < .5)
        if AGE.random() < .13 * old:                       # трещина вверх или вниз от угла окна
            high, wide = AGE.uniform(.9, 1.3), AGE.uniform(.45, .6)
            up = AGE.random() < .5
            u = AGE.choice((u0, u1)) - wide / 2
            v = v1 + .02 if up else v0 - .06 - high
            if .1 < u and u + wide < w.len - .1 and v + high < TOP - .1:
                w.sticker(f"crack{AGE.randrange(2)}", u, v, wide, high, .012, AGE.random() < .5)
        cols = 3 if u1 - u0 > 1.7 else 2
        for i in range(cols):
            if AGE.random() < .3:
                q = [u0 + (u1 - u0) * j / cols for j in (i, i + 1)]
                w.rect(*q, v0 + (0 if AGE.random() < .6 else .7), v1, -.165, "curtain")

    taken = [(h[0] - .1, h[1] + .1, h[2] - .1, h[3] + .1) for h in holes]

    def free(wide, high, low, top):
        for _ in range(60):
            u, v = AGE.uniform(.08, w.len - .08 - wide), AGE.uniform(low, max(low, top - high))
            if all(u + wide < a or u > b or v + high < c or v > d for a, b, c, d in taken):
                taken.append((u - 2, u + wide + 2, v - .5, v + high + .5))
                return u, v
        return None

    for i in range(cracks):
        size = AGE.uniform(.75, 1.25)
        at = free(size, size, PLINTH + .02, 2.3 if i % 3 else TOP - .2)  # чаще внизу
        if at:
            w.sticker(f"crack{AGE.randrange(2)}", at[0] + size * .27, at[1], size * .46, size, .014, AGE.random() < .5)
    for _ in range(patches):
        wide, high = AGE.uniform(1.0, 1.9), AGE.uniform(.6, .95)
        at = free(wide, high, PLINTH + .15, 2.25)
        if at:
            w.sticker("patch", *at, wide, high, .006)


def text(s, size, wall, u, v, w, mat, extrude=0.0):
    """Кириллический текст как меш, по центру u, базовая линия v."""
    c = bpy.data.curves.new("t", "FONT")
    c.body, c.size, c.extrude, c.align_x = s, size, extrude, "CENTER"
    c.font = bpy.data.fonts.load(FONT, check_existing=True)
    c.resolution_u = 2 if extrude else 1
    o = bpy.data.objects.new("t", c)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.update()
    m = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    for f in m.polygons:
        n = f.normal
        if not extrude and n.z < 0:
            n = -n
        face([wall.p(u + m.vertices[i].co.x, v + m.vertices[i].co.y, w + m.vertices[i].co.z) for i in f.vertices],
             mat, wall.r * n.x + UP * n.y + wall.n * n.z)
    bpy.data.objects.remove(o)


def storeys(us, width, floors=(0, 1, 2), height=1.95):
    """Проёмы классов: центры us на этажах floors."""
    return [(u - width / 2, u + width / 2, FLOOR + f * ST + .85, FLOOR + f * ST + .85 + height, "win")
            for f in floors for u in us]


def build_wall(a, b, holes, top, mat="school_beige", ends=(.05, .05), old=1.0, cracks=0, patches=0):
    w = Wall(a, b)
    w.grid(PLINTH, top, holes, mat)
    w.grid(DEEP, PLINTH, holes, "school_plinth", .05, ends)
    u = [-ends[0], *(x for h in sorted(holes) if h[2] < PLINTH for x in h[:2]), w.len + ends[1]]
    for p, q in zip(u[::2], u[1::2]):
        face([w.p(p, PLINTH), w.p(q, PLINTH), w.p(q, PLINTH, .05), w.p(p, PLINTH, .05)], "school_plinth", UP)
    for h in holes:
        if h[4] == "win":
            w.window(h, 3 if h[1] - h[0] > 1.7 else 2)
        elif h[4] == "tall":
            w.window(h, 3, (.2, .4, .6, .8), .22)
        elif h[4] == "door":
            w.door(h)
    age_wall(w, holes, old, cracks, patches)
    for h in holes:                                        # сбоку и сзади решётки первого этажа ржавые, рисунок разный
        if h[4] == "win" and h[2] < 4:
            grille(w, h, 1, "metal_worn", (GRILLES.choice(("sun", "sun", "rhombs")),))
    return w


random.seed(8)


def grille(w, h, panels, mat, kinds=("sun",)):
    """Сварная решётка на окне первого этажа, по рисунку на каждую из panels секций: лучи, веер из угла, ромбы."""
    near, far = .05, .068                                  # решётка стоит чуть перед стеной на штырях

    def rod(a, b, t=.016):
        d = (V(b) - V(a)).normalized()
        e = V((-d.y, d.x)) * t / 2
        q = [V(a) - e, V(b) - e, V(b) + e, V(a) + e]
        face([w.p(*c, far) for c in q], mat, w.n)
        for c0, c1, k in ((q[0], q[1], -1), (q[3], q[2], 1)):
            face([w.p(*c0, near), w.p(*c1, near), w.p(*c1, far), w.p(*c0, far)], mat, (w.r * e.x + UP * e.y) * k)

    def reach(o, a, box):
        """Где луч из точки o под углом a упрётся в рамку."""
        c, s = math.cos(a), math.sin(a)
        ts = [(lim - q) / k for q, k, lims in ((o[0], c, box[:2]), (o[1], s, box[2:])) for lim in lims if abs(k) > 1e-6]
        return min(t for t in ts if t > 1e-6)

    def fan(o, a0, a1, n, r, box):
        """Солнце: полукруг радиуса r, лучи до рамки и дуга, которая держит их посередине."""
        at = lambda a, t: (o[0] + math.cos(a) * t, o[1] + math.sin(a) * t)
        for i in range(n + 1):
            a = a0 + (a1 - a0) * i / n
            if 0 < i < n:
                rod(at(a, r), at(a, reach(o, a, box)))
            if i:
                b = a0 + (a1 - a0) * (i - 1) / n
                for k in (r, r * 3.1):
                    rod(at(b, k), at(a, k))

    wide = (h[1] - h[0]) / panels
    for i in range(panels):
        u0, u1, v0, v1 = h[0] + wide * i + .01, h[0] + wide * (i + 1) - .01, h[2] + .03, h[3] - .03
        box = (u0, u1, v0, v1)
        for a, b in (((u0, v0), (u1, v0)), ((u0, v1), (u1, v1)), ((u0, v0), (u0, v1)), ((u1, v0), (u1, v1))):
            rod(a, b, .026)
        for u in (u0, u1):                                 # штыри в откос
            for v in (v0 + .25, v1 - .25):
                w.bar(u - .01, u + .01, v - .01, v + .01, -.03, near, mat, "lrbt")
        kind = kinds[i % len(kinds)]
        if kind == "sun":
            fan(((u0 + u1) / 2, v0), 0, math.pi, 12, .2, box)
        elif kind == "left":
            fan((u0, v0), 0, math.pi / 2, 7, .2, box)
        elif kind == "right":
            fan((u1, v0), math.pi, math.pi / 2, 7, .2, box)
        else:                                              # ромбы посередине, прутья сверху и снизу
            n = round((u1 - u0) / .21)
            m, s = (v0 + v1) / 2, (u1 - u0) / n
            for k in range(n):
                c = u0 + s * (k + .5)
                rod((c, v0), (c, m - .3))
                rod((c, m + .3), (c, v1))
                for x in (-1, 1):
                    rod((c, m - .3), (c + x * s / 2, m))
                    rod((c + x * s / 2, m), (c, m + .3))


def slopes(x0, x1, z0, z1, y, rise, mat, along="x", over=.25, ends=True):
    """Пологая двускатная кровля, конёк вдоль оси along."""
    if along == "x":
        m = (z0 + z1) / 2
        k = rise / (m - z0) * over
        for a, b, n in ((z1 + over, m, (0, 1, .1)), (z0 - over, m, (0, 1, -.1))):
            q = [(x0, y - k, a), (x1, y - k, a), (x1, y + rise, b), (x0, y + rise, b)]
            ln = math.hypot(m - z0, rise)
            face(q, mat, n, [(x0, 0), (x1, 0), (x1, ln), (x0, ln)])
        tri = [(x, [(x, y, z0), (x, y, z1), (x, y + rise, m)], (sx, 0, 0)) for x, sx in ((x0, -1), (x1, 1))]
    else:
        m = (x0 + x1) / 2
        k = rise / (m - x0) * over
        for a, b, n in ((x1 + over, m, (.1, 1, 0)), (x0 - over, m, (-.1, 1, 0))):
            q = [(a, y - k, z0), (a, y - k, z1), (b, y + rise, z1), (b, y + rise, z0)]
            ln = math.hypot(m - x0, rise)
            face(q, mat, n, [(z0, 0), (z1, 0), (z1, ln), (z0, ln)])
        tri = [(z, [(x0, y, z), (x1, y, z), (m, y + rise, z)], (0, 0, sz)) for z, sz in ((z0, -1), (z1, 1))]
    if ends:
        for _, q, n in tri:
            face(q, "school_beige", n)


def porch(x):
    """Крыльцо у двери восточного корпуса: площадка и ступени на три стороны, снизу вверх."""
    for i in range(STEPS):
        out = TREAD * (STEPS - 1 - i)
        yield x - 1.2 - out, x + 1.2 + out, RISE * i if i else -1, RISE * (i + 1), E[2] - 1.3 - out, E[2]


def building():
    # --- Западный корпус, главный фасад по фото: симметричные ленточные окна, узор, вход-портал
    mid = (W[1] - W[0]) / 2
    wide = ((.6, 5.5), (6.2, 11.3), (12.8, 17.8), (24.5, 29.6))
    small = ((18.5, 20.4), (21.6, 23.5))
    holes = []
    for f in range(3):
        v0 = FLOOR + f * ST + .85
        for a, b in wide + small:
            if f == 0 and a < 1:
                continue                                   # здесь портал входа
            holes += [(mid + a, mid + b, v0, v0 + 1.85, "win"), (mid - b, mid - a, v0, v0 + 1.85, "win")]
    hw, hp, deep = 5.2, 4.25, 6.5                          # портал: полуширина, высота, глубина
    main = (mid - hw, mid + hw, DEEP, hp, "main")
    w = Wall((W[0], W[3]), (W[1], W[3]))
    w.grid(PLINTH, TOP, holes + [main], "facade_school")
    w.grid(DEEP, PLINTH, [main], "school_plinth", .05, (.05, .05))
    for a, b in ((-.05, mid - hw), (mid + hw, w.len + .05)):
        face([w.p(a, PLINTH), w.p(b, PLINTH), w.p(b, PLINTH, .05), w.p(a, PLINTH, .05)], "school_plinth", UP)
    for h in holes:
        n = h[1] - h[0]
        k = 8 if n > 3 else 3
        w.window(h, k, ())
        for i in range(k):                                 # светлые шторы за частью стёкол
            if random.random() < (.55 if n > 3 else .3):
                q = [h[0] + n * j / k for j in (i, i + 1)]
                w.rect(*q, h[2] + (0 if random.random() < .7 else .6), h[3], -.165, "curtain")
        if h[2] < 4:
            grille(w, h, 4 if n > 3 else 1, "metal_dark", ("left", "right") if n > 3 else ("sun",))
    # портал: стены, потолок, ступени во всю ширину, стеклянные двери в глубине
    cx, z = W[0] + mid, W[3]
    zb = z - deep
    for x, n in ((cx - hw, 1), (cx + hw, -1)):
        face([(x, DEEP, zb), (x, DEEP, z + .05), (x, hp, z + .05), (x, hp, zb)], "school_maroon", (n, 0, 0))
    face([(cx - hw, hp, zb), (cx + hw, hp, zb), (cx + hw, hp, z), (cx - hw, hp, z)], "plaster_white", -UP)
    for i in range(-2, 10):                                # две нижние ступени скрыты в земле
        top = i * .15 + .15
        z1 = z - .25 - .32 * i
        z0 = z1 - .32 if i < 9 else zb
        face([(cx - hw, top, z0), (cx + hw, top, z0), (cx + hw, top, z1), (cx - hw, top, z1)], "concrete", UP)
        face([(cx - hw, top - .15, z1), (cx + hw, top - .15, z1), (cx + hw, top, z1), (cx - hw, top, z1)], "concrete", (0, 0, 1))
    box(cx - .22, cx + .22, DEEP, hp, z - .42, z + .02, "school_maroon", "yY")
    box(cx - .16, cx + .16, hp - .3, hp, zb, z - .42, "school_maroon", "zZY")
    back_wall = Wall((cx - hw, zb), (cx + hw, zb))
    for s in (0, 1):
        a = .15 + s * 5.05
        b = a + 4.95
        back_wall.sash(a, b, FLOOR + 2.15, hp - .1, 6, (), .0)
        back_wall.sash(a, a + 1.55, FLOOR, FLOOR + 2.15, 2, (.3,), .0)
        back_wall.sash(b - 1.55, b, FLOOR, FLOOR + 2.15, 2, (.3,), .0)
        m = (a + b) / 2
        for q0, q1 in ((m - .92, m - .01), (m + .01, m + .92)):
            back_wall.sash(q0, q1, FLOOR, FLOOR + 2.15, 1, (.42,), .0, .1)
    back_wall.rect(0, .15, FLOOR, hp, 0, "school_maroon")
    back_wall.rect(2 * hw - .25, 2 * hw, FLOOR, hp, 0, "school_maroon")
    back_wall.rect(5.1, 5.2, FLOOR, hp, .0, "school_maroon")
    back_wall.rect(0, 2 * hw, hp - .1, hp, .0, "school_maroon")
    # тёмная памятная доска без изображения, адрес и вывеска (место вывески условное)
    w.bar(mid + 5.45, mid + 5.95, 2.1, 3.35, 0, .05, "metal_dark")
    w.bar(mid - 5.95, mid - 5.3, 2.5, 2.95, 0, .03, "paint_blue")
    text("Школа №8", .13, w, mid - 5.625, 2.76, .034, "paint_white")
    text("вул. Генерала", .07, w, mid - 5.625, 2.65, .034, "paint_white")
    text("Куркчі, 37", .07, w, mid - 5.625, 2.55, .034, "paint_white")
    # флаг у средней колонны
    box(cx - .015, cx + .015, 3.5, 3.53, z, z + 1.1, "metal_grey")
    for y, m in ((3.13, "flag_blue"), (2.8, "flag_yellow")):
        box(cx - .008, cx + .008, y, y + .33, z + .45, z + 1.08, m)
    for s in (-1, 1):                                      # прожекторы
        w.bar(mid + s * 8.9 - .2, mid + s * 8.9 + .2, 8.15, 8.45, .1, .35, "metal_dark")

    # --- остальные фасады
    d = W[3] - W[2]
    e3 = [d * k for k in (.18, .5, .82)]
    build_wall((W[1], W[3]), (W[1], W[2]), storeys(e3, 2.1), TOP, old=.8, cracks=1)
    build_wall((W[0], W[2]), (W[0], W[3]), storeys(e3, 2.1), TOP, old=.8, cracks=1, patches=1)
    build_wall((W[1], W[2]), (C[1], W[2]), storeys([2.9], 2.1), TOP, ends=(.05, -.05))
    build_wall((C[0], W[2]), (W[0], W[2]), storeys([2.9], 2.1), TOP, ends=(-.05, .05))
    d = E[3] - E[2]
    e3 = [d * k for k in (.18, .5, .82)]
    back = [(E[1] - E[0]) / 21 * (i + .5) for i in range(21)]
    dr = [(u - .8, u + .8, PORCH, 3.1, "door") for u in (back[3], back[17])]
    eh = storeys([u for i, u in enumerate(back) if i not in (3, 17)], 2.1, (0,)) + storeys(back, 2.1, (1, 2)) + dr
    we = build_wall((E[1], E[2]), (E[0], E[2]), eh, TOP, cracks=4, patches=2)
    for k in (1, 7, 14, 20):
        u = back[0] * 2 * k
        broken = k == 14                                   # у этой трубы отвалился низ, стена под ней мокнет
        we.pipe(u, TOP - .9, 2.9 if broken else .25)
        we.sticker("rust", u - .3, 2.0 if broken else 4.6, .6, 6.5 if broken else 5.9, .016)
        if broken:
            we.sticker("drip0", u - .55, PLINTH, 1.1, 2.0, .018)
    ws = build_wall((E[1], E[3]), (E[1], E[2]), storeys(e3, 2.1), TOP, cracks=1, patches=1)
    build_wall((E[0], E[2]), (E[0], E[3]), storeys(e3, 2.1), TOP, cracks=1)
    build_wall((C[1], E[3]), (E[1], E[3]), storeys([2.5], 2.1), TOP, ends=(-.05, .05))
    build_wall((E[0], E[3]), (C[0], E[3]), storeys([2.9], 2.1), TOP, ends=(.05, -.05))
    # центральный объём и поднятый над ним спортзал с окнами под фронтоном
    for x, zz in ((C[1], (W[2], S[3])), (C[1], (S[2], E[3])), (C[0], (E[3], N[2])), (C[0], (N[3], W[2]))):
        m = abs(zz[1] - zz[0]) / 2
        build_wall((x, zz[0]), (x, zz[1]), storeys([m], 2.1), TOP, ends=(-.05, -.05))
    hall = [(HALL[1] - HALL[0]) / 2 + (i - 3.5) * 2.55 for i in range(8)]
    for a, b in (((HALL[0], HALL[3]), (HALL[1], HALL[3])), ((HALL[1], HALL[2]), (HALL[0], HALL[2]))):
        up = Wall(a, b)
        hs = [(u - (.95 if 0 < i < 7 else .7), u + (.95 if 0 < i < 7 else .7), TOP + .75, TOP + (1.95 if 0 < i < 7 else 1.5))
              for i, u in enumerate(hall)]
        up.grid(ROOF, HTOP, hs, "school_beige")
        for q in hs:
            up.reveal(q, .17)
            up.rect(*q, -.17, "glass")
            for c in (q[0] + .04, (q[0] + q[1]) / 2, q[1] - .04):
                up.bar(c - .04, c + .04, q[2], q[3], -.17, -.11, "wood_dark")
    for a, b in (((HALL[1], HALL[3]), (HALL[1], HALL[2])), ((HALL[0], HALL[2]), (HALL[0], HALL[3]))):
        Wall(a, b).grid(ROOF, HTOP, [], "school_beige")
    # лестничные объёмы: дверь, окна на промежуточных площадках, классы по бокам
    for x0, x1, out in ((S[0], S[1], 1), (N[1], N[0], -1)):
        z0, z1 = S[2], S[3]
        d = z1 - z0
        m = d / 2
        hs = [(m - .8, m + .8, .15, 2.85, "door")] + storeys([2.2, d - 2.2], 2.1)
        hs += [(m - 1.3, m + 1.3, y, y + 2.3, "win") for y in (4.5, 7.8)]
        if out > 0:
            build_wall((x1, z1), (x1, z0), hs, TOP, "school_beige", cracks=1, patches=1)
            build_wall((x0, z1), (x1, z1), storeys([(x1 - x0) / 2], 2.1), TOP, "school_beige", (-.05, .05))
            build_wall((x1, z0), (x0, z0), storeys([(x1 - x0) / 2], 2.1), TOP, "school_beige", (.05, -.05))
        else:
            build_wall((x1, z0), (x1, z1), hs, TOP, "school_beige", cracks=1, patches=1)
            build_wall((x1, z1), (x0, z1), storeys([(x0 - x1) / 2], 2.1), TOP, "school_beige", (.05, -.05))
            build_wall((x0, z0), (x1, z0), storeys([(x0 - x1) / 2], 2.1), TOP, "school_beige", (-.05, .05))
        zm = (z0 + z1) / 2                                 # козырёк и приступок
        a, b = sorted((x1, x1 + out * 1.5))
        box(a, b, 3.2, 3.36, zm - 1.3, zm + 1.3, "concrete", "x" if out > 0 else "X")
        box(a, b, -1, .15, zm - 1.2, zm + 1.2, "concrete", "yx" if out > 0 else "yX")
    for u in (back[3], back[17]):
        x = E[1] - u
        box(x - 1.3, x + 1.3, 3.2, 3.36, E[2] - 1.3, E[2], "concrete", "Z")
        for v in porch(x):
            box(*v, "concrete", "yZ")

    # --- кровли из шифера, металлический отлив, трубы
    slopes(*W, TOP, .9, "school_slate")
    slopes(*E, TOP, .9, "school_slate")
    slopes(*N, TOP, .5, "school_slate", "z", 0)
    slopes(*S, TOP, .5, "school_slate", "z", 0)
    slopes(C[0], HALL[0], C[2], C[3], TOP, .9, "school_slate")
    slopes(HALL[1], C[1], C[2], C[3], TOP, .9, "school_slate")
    slopes(*HALL, HTOP, 3.4, "school_roof_hall", "z", .5)
    for x0, x1, zz, s_ in ((W[0], W[1], W[3], 1), (E[0], E[1], E[2], -1)):
        za, zc = sorted((zz - s_ * .1, zz + s_ * .27))
        box(x0 - .1, x1 + .1, TOP - .16, TOP + .03, za, zc, "metal_grey")
    for x, zz, y in ((-25, 14, TOP), (-11.5, 20, TOP), (11.5, 20, TOP), (25.5, 14, TOP), (-20, -17, TOP),
                     (0, -17, TOP), (18, -17, TOP), (-18, 0, TOP), (18, 0, TOP)):
        box(x - .8, x + .8, y - .2, y + 1.5, zz - .4, zz + .4, "brick_yellow" if abs(x) > 20 else "concrete", "yY")
        box(x - 1, x + 1, y + 1.5, y + 1.62, zz - .6, zz + .6, "concrete")

    # --- пожарная лестница на южном торце восточного корпуса
    u = (e3[1] + e3[2]) / 2
    for s in (-.3, .3):
        ws.bar(u + s - .025, u + s + .025, 2.6, TOP + 1.0, .17, .22, "metal_dark")
        face([ws.p(u + s - .025, 2.6, .17), ws.p(u + s + .025, 2.6, .17), ws.p(u + s + .025, TOP + 1, .17),
              ws.p(u + s - .025, TOP + 1, .17)], "metal_dark", -ws.n)
        for y in (2.9, 6.2, 9.5):
            ws.bar(u + s - .02, u + s + .02, y - .02, y + .02, 0, .17, "metal_dark")
    for i in range(30):
        y = 2.8 + i * .32
        ws.bar(u - .275, u + .275, y - .012, y + .012, .18, .21, "metal_dark", "bt")
    return cx


def make_mesh():
    me = bpy.data.meshes.new("school")
    # фасад с узором: одна картинка на всю стену (facade_school.png)
    i = 0
    for f, m in zip(faces, mats):
        if NAMES[m] == "facade_school":
            for k in range(len(f)):
                uvs[i + k] = ((uvs[i + k][0] - W[0]) / (W[1] - W[0]), uvs[i + k][1] / TOP)
        i += len(f)
    me.from_pydata(verts, [], faces)
    for n in NAMES:
        m = bpy.data.materials.new(n)
        m.use_nodes = True
        col, metal, rough = MATS[n]
        m.diffuse_color = (*col, 1)
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*col, 1)
        b.inputs["Metallic"].default_value, b.inputs["Roughness"].default_value = metal, rough
        me.materials.append(m)
    me.polygons.foreach_set("material_index", mats)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for uv in uvs for c in uv])
    bpy.context.collection.objects.link(bpy.data.objects.new("school", me))
    me.calc_loop_triangles()
    return len(me.loop_triangles)


def collider(name, pts):
    """Выпуклый коллайдер из 8 точек: низ (4) и верх (4)."""
    me = bpy.data.meshes.new(name)
    f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    me.from_pydata([to_blender(p) for p in pts], [], f)
    bpy.context.collection.objects.link(bpy.data.objects.new(name + "-convcolonly", me))


def cbox(name, x0, x1, y0, y1, z0, z1, inset=(0, 0, 0, 0)):
    """Коробка; inset - отступы верха по x0, x1, z0, z1 (получается пандус)."""
    a, b, c, d = inset
    collider(name, [(x0, y0, z1), (x1, y0, z1), (x1, y0, z0), (x0, y0, z0),
                    (x0 + a, y1, z1 - d), (x1 - b, y1, z1 - d), (x1 - b, y1, z0 + c), (x0 + a, y1, z0 + c)])


def colliders(cx):
    for n, v, t in (("wall_e", E, TOP), ("wall_n", N, TOP), ("wall_s", S, TOP), ("middle", C, TOP), ("hall", HALL, HTOP)):
        cbox(n, v[0], v[1], DEEP, t, v[2], v[3])
    z, hw = W[3], 5.2
    cbox("wall_w_left", W[0], cx - hw, DEEP, TOP, W[2], z)
    cbox("wall_w_right", cx + hw, W[1], DEEP, TOP, W[2], z)
    cbox("wall_w_top", cx - hw, cx + hw, 4.25, TOP, W[2], z)
    cbox("wall_w_back", cx - hw, cx + hw, DEEP, 4.25, W[2], z - 6.5)
    cbox("column", cx - .22, cx + .22, DEEP, 4.25, z - .42, z + .02)
    cbox("landing", cx - hw, cx + hw, DEEP, FLOOR, z - 6.5, z - 3.1)
    run = .32 / .15                                        # пандус по кромкам ступеней
    cbox("steps", cx - hw, cx + hw, -.3, FLOOR, z - 3.3, z - .25 + .32 + .3 * run, (0, 0, 0, 1.8 * run))
    zm = (S[2] + S[3]) / 2
    cbox("step_s", S[1], S[1] + 1.9, -1, .15, zm - 1.6, zm + 1.6, (0, .5, .5, .5))
    cbox("step_n", N[0] - 1.9, N[0], -1, .15, zm - 1.6, zm + 1.6, (.5, 0, .5, .5))
    st = (E[1] - E[0]) / 21
    for i, q in enumerate((3.5, 17.5)):
        x = E[1] - st * q
        for k, v in enumerate(porch(x)):
            cbox(f"step_e{i}_{k}", *v)


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cx = building()
    tris = make_mesh()
    colliders(cx)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True, export_apply=True,
                              export_cameras=False, export_lights=False)
    print(f"{OUT}: {tris} треугольников, {OUT.stat().st_size / 1e6:.2f} МБ")
