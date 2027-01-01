"""Школа №8 (OSM w449497050) -> assets/models/school/school.glb.

Запуск: python3 tools/models/build_school.py   (нужен модуль bpy)
Контур и этажность по OSM; спортзал на 2-м этаже и античные панно - известные факты,
остальной облик условный (типовая позднесоветская школа), фотографиями не подтверждён.

Строим в местных осях здания: x - вдоль фасада на юг, y - вверх, z - наружу от
западного (главного) фасада. Затем поворот в мировые оси; начало координат модели -
мировая точка (407, 278), поэтому узел в сцене ставится без поворота.
"""
import math
from pathlib import Path

import bpy
from mathutils import Vector as V

OUT = Path(__file__).resolve().parents[2] / "assets/models/school/school.glb"
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
ORIGIN, CENTRE, YAW = (407.0, 278.0), (407.2, 278.17), -1.2501
UP = V((0, 1, 0))

# (цвет, металличность, шероховатость) - только для предпросмотра
MATS = {
    "brick_white": ((.74, .72, .67), 0, .9), "plaster_white": ((.85, .84, .80), 0, .9),
    "plaster_cream": ((.80, .70, .50), 0, .9), "plinth_grey": ((.33, .33, .33), 0, .9),
    "concrete": ((.52, .51, .49), 0, .9), "roof_bitumen": ((.09, .09, .10), 0, .95),
    "paint_white": ((.9, .9, .9), 0, .5), "paint_blue": ((.05, .18, .48), 0, .5),
    "metal_grey": ((.5, .52, .54), .6, .5), "metal_dark": ((.08, .08, .09), .5, .6),
    "glass": ((.03, .05, .07), .3, .1), "tile_entrance": ((.45, .28, .2), 0, .6),
    "wood_dark": ((.16, .07, .03), 0, .6), "mosaic_antique": ((.62, .38, .15), 0, .8),
}
NAMES = list(MATS)

# Уровни
DEEP, GRADE, PLINTH = -2.5, 0.0, 0.9          # низ фундамента, земля, пол 1-го этажа
ST, ROOF, TOP = 3.3, 10.85, 11.5              # этаж, кровля и верх парапета корпусов
HROOF, HTOP = 13.0, 13.6                      # спортзал
# Объёмы: x0, x1, z0, z1
W = (-30.70, 29.98, 11.09, 22.83)
E = (-30.66, 30.04, -22.83, -11.72)
C = (-24.62, 24.65, -11.72, 11.09)
N = (-33.65, -24.62, -6.95, 6.65)
S = (24.65, 33.65, -6.95, 6.65)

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
                face([P(u, v0), P(u, PLINTH), P(u, PLINTH, out), P(u, v0, out)], "plinth_grey", n)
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

    def mural(self, u0, u1, v0, flip=False):
        """Панно 2:1 на тонкой плите с рамкой; UV 0..1."""
        v1 = v0 + (u1 - u0) / 2
        self.bar(u0 - .1, u1 + .1, v0 - .1, v1 + .1, 0, .04, "plaster_white")
        q = [(0, 0), (1, 0), (1, 1), (0, 1)]
        self.rect(u0, u1, v0, v1, .046, "mosaic_antique", [(1 - a, b) for a, b in q] if flip else q)

    def pipe(self, u, y1, y0=.25, off=.13, r=.055):
        """Водосточная труба с воронкой и отводом."""
        ring = [(math.cos(a) * r, math.sin(a) * r) for a in (i * math.tau / 6 for i in range(7))]
        for (a, b), (c, d) in zip(ring, ring[1:]):
            face([self.p(u + a, y0, off + b), self.p(u + c, y0, off + d), self.p(u + c, y1, off + d),
                  self.p(u + a, y1, off + b)], "metal_grey", self.r * (a + c) + self.n * (b + d))
        self.bar(u - .14, u + .14, y1 - .1, y1 + .2, .0, .28, "metal_grey")
        self.bar(u - .06, u + .06, y0 - .12, y0, .06, .32, "metal_grey")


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
    return [(u - width / 2, u + width / 2, PLINTH + f * ST + .85, PLINTH + f * ST + .85 + height, "win")
            for f in floors for u in us]


def build_wall(a, b, holes, top, mat="brick_white", ends=(.05, .05)):
    w = Wall(a, b)
    wins = [h for h in holes if h[4] == "win"]

    def paint(u, v):     # межоконные пояса под окнами - штукатурка
        if mat == "brick_white" and v < PLINTH + 3 * ST - .4:
            for h in wins:
                if h[0] < u < h[1]:
                    return "plaster_cream"
        return mat
    w.grid(PLINTH, top, holes, paint)
    w.grid(DEEP, PLINTH, holes, "plinth_grey", .05, ends)
    u = [-ends[0], *(x for h in sorted(holes) if h[2] < PLINTH for x in h[:2]), w.len + ends[1]]
    for p, q in zip(u[::2], u[1::2]):
        face([w.p(p, PLINTH), w.p(q, PLINTH), w.p(q, PLINTH, .05), w.p(p, PLINTH, .05)], "plinth_grey", UP)
    for h in holes:
        if h[4] == "win":
            w.window(h, 3 if h[1] - h[0] > 1.7 else 2)
        elif h[4] == "tall":
            w.window(h, 3, (.2, .4, .6, .8), .22)
        elif h[4] == "door":
            w.door(h)
    return w


def parapet(a, b, roof, top, ea=0.0, eb=0.0):
    """Внутренняя грань парапета и металлический отлив; ea/eb - удлинение концов."""
    w, t = Wall(a, b), .32
    face([w.p(-min(ea, 0), roof, -t), w.p(w.len + min(eb, 0), roof, -t), w.p(w.len + min(eb, 0), top, -t),
          w.p(-min(ea, 0), top, -t)], "brick_white", -w.n)
    w.bar(-ea, w.len + eb, top, top + .05, -t - .04, .06, "metal_grey")
    face([w.p(-ea, top, -t - .04), w.p(w.len + eb, top, -t - .04), w.p(w.len + eb, top + .05, -t - .04),
          w.p(-ea, top + .05, -t - .04)], "metal_grey", -w.n)
    for e, u, n in ((ea, 0, -w.r), (eb, w.len, w.r)):      # торец у стены спортзала
        if e == 0:
            face([w.p(u, roof, -t), w.p(u, roof), w.p(u, top), w.p(u, top, -t)], "brick_white", n)


def building():
    # --- Западный корпус, главный фасад: 21 ось, вход в трёх средних
    L = W[1] - W[0]
    bay = L / 21
    ax = [bay * (i + .5) for i in range(21)]
    mid = ax[10]
    side = [ax[i] for i in range(21) if i not in (9, 10, 11)]
    ground = [u for i, u in enumerate(ax) if not 7 <= i <= 13]
    holes = storeys(ground, 2.1, (0,)) + storeys(side[2:-2], 2.1, (1, 2))
    holes += [(ax[i] - 1.05, ax[i] + 1.05, 5.5, 10.1, "tall") for i in (9, 10, 11)]
    main = (mid - 3.1, mid + 3.1, PLINTH, PLINTH + 2.9, "main")
    w = Wall((W[0], W[3]), (W[1], W[3]))
    lo, hi = ax[9] - bay / 2, ax[11] + bay / 2
    f = build_wall((W[0], W[3]), (W[1], W[3]), holes + [main], TOP)
    # входная группа
    w.reveal(main, .35, 0, "tile_entrance")
    u0, u1, v0, v1 = main[:4]
    w.sash(u0, mid - 1.05, v0, v1, 2, (.25, .74), .35)
    w.sash(mid + 1.05, u1, v0, v1, 2, (.25, .74), .35)
    w.sash(mid - 1.05, mid + 1.05, v0 + 2.15, v1, 2, (), .35)
    w.leaf(mid - 1.05, mid - .01, v0, v0 + 2.15, -.35, 1)
    w.leaf(mid + .01, mid + 1.05, v0, v0 + 2.15, -.35, -1)
    for u in (lo, hi):                                     # пилястры входной группы
        w.bar(u - .2, u + .2, PLINTH, TOP, 0, .12, "plaster_white", "lrb")
    # панно: два больших на глухих торцевых осях, два у входа
    w.mural(.35, 2 * bay - .35, 6.2)
    w.mural(L - 2 * bay + .35, L - .35, 6.2, True)
    w.mural(ax[7] - 1.2, ax[8] + 1.2, 1.45, True)
    w.mural(ax[12] - 1.2, ax[13] + 1.2, 1.45)
    # адресная табличка на простенке справа от входа
    u = mid + 3.62
    w.bar(u - .44, u + .44, 2.5, 2.86, 0, .03, "paint_blue")
    text("вул. Генерала", .105, w, u, 2.715, .034, "paint_white")
    text("Куркчі, 37", .13, w, u, 2.55, .034, "paint_white")
    for u in (2 * bay, ax[6] + bay / 2, ax[14] - bay / 2, L - 2 * bay):
        w.pipe(u, TOP - .9)

    # --- крыльцо, козырёк, вывеска (координаты x здания)
    cx, z = W[0] + mid, W[3]
    hw, zp = 4.2, z + 3.0
    box(cx - hw, cx + hw, DEEP, PLINTH, z, zp, "concrete", "yz", "tile_entrance")
    for i in range(-2, 6):                                 # две нижние ступени скрыты в земле
        z1 = zp + .32 * (6 - i)
        box(cx - hw, cx + hw, -1.0 if i == -2 else (i - 1) * .15, i * .15, zp, z1, "concrete", "yz")
    zc = z + 3.5
    box(cx - 4.6, cx + 4.6, 4.0, 4.3, z, zc, "plaster_white", "z", "roof_bitumen")
    box(cx - 4.66, cx + 4.66, 4.3, 4.36, zc - .3, zc + .06, "metal_grey")
    for s in (-1, 1):
        x = cx + s * 4.5
        box(min(x, x + s * .16), max(x, x + s * .16), 4.3, 4.36, z, zc - .3, "metal_grey", "zZ")
    for dx in (-3.9, -1.75, 1.75, 3.9):
        box(cx + dx - .17, cx + dx + .17, PLINTH, 4.0, zp - .5, zp - .16, "plaster_white", "yY")
        box(cx + dx - .21, cx + dx + .21, PLINTH, PLINTH + .25, zp - .54, zp - .12, "plinth_grey", "y")
    for s in (-1, 1):                                      # перила площадки
        x = cx + s * 4.1
        for y in (1.35, 1.85):
            box(x - .025, x + .025, y - .025, y + .025, z, zp - .5, "metal_dark", "z")
        for k in range(1, 4):
            box(x - .02, x + .02, PLINTH, 1.825, z + k * .62 - .02, z + k * .62 + .02, "metal_dark", "yY")
    text("Школа №8", 1.15, w, mid, 4.62, 3.38, "paint_blue", .05)
    for y in (4.72, 5.3):                                  # рама за буквами
        box(cx - 3.3, cx + 3.3, y - .02, y + .02, z + 3.27, z + 3.31, "metal_dark")
    for k in range(-2, 3):
        box(cx + k * 1.6 - .02, cx + k * 1.6 + .02, 4.3, 5.35, z + 3.23, z + 3.27, "metal_dark", "y")

    # --- остальные фасады
    d = W[3] - W[2]
    e3 = [d * k for k in (.18, .5, .82)]
    build_wall((W[1], W[3]), (W[1], W[2]), storeys(e3, 2.1), TOP)
    build_wall((W[0], W[2]), (W[0], W[3]), storeys(e3, 2.1), TOP)
    build_wall((W[1], W[2]), (C[1], W[2]), storeys([2.9], 2.1), TOP, ends=(.05, -.05))
    build_wall((C[0], W[2]), (W[0], W[2]), storeys([2.9], 2.1), TOP, ends=(-.05, .05))
    d = E[3] - E[2]
    e3 = [d * k for k in (.18, .5, .82)]
    back = [(E[1] - E[0]) / 21 * (i + .5) for i in range(21)]
    dr = [(u - .8, u + .8, .15, 2.85, "door") for u in (back[3], back[17])]
    eh = storeys([u for i, u in enumerate(back) if i not in (3, 17)], 2.1, (0,)) + storeys(back, 2.1, (1, 2)) + dr
    we = build_wall((E[1], E[2]), (E[0], E[2]), eh, TOP)
    for k in (1, 7, 14, 20):
        we.pipe(back[0] * 2 * k, TOP - .9)
    ws = build_wall((E[1], E[3]), (E[1], E[2]), storeys(e3, 2.1), TOP)
    build_wall((E[0], E[2]), (E[0], E[3]), storeys(e3, 2.1), TOP)
    build_wall((C[1], E[3]), (E[1], E[3]), storeys([2.5], 2.1), TOP, ends=(-.05, .05))
    build_wall((E[0], E[3]), (C[0], E[3]), storeys([2.9], 2.1), TOP, ends=(.05, -.05))
    # центральный объём: первый этаж и высокие окна спортзала на втором
    for x, zz in ((C[1], (W[2], S[3])), (C[1], (S[2], E[3])), (C[0], (E[3], N[2])), (C[0], (N[3], W[2]))):
        m = abs(zz[1] - zz[0]) / 2
        build_wall((x, zz[0]), (x, zz[1]), storeys([m], 2.1, (0,)) + [(m - 1.3, m + 1.3, 5.3, 10.4, "tall")],
                   HTOP, ends=(-.05, -.05))
    # верх спортзала над кровлями с ленточными окнами
    for a, b in (((C[0], C[3]), (C[1], C[3])), ((C[1], C[2]), (C[0], C[2]))):
        up = Wall(a, b)
        st = up.len / 12
        hs = [(st * (i + .5) - 1.5, st * (i + .5) + 1.5, 11.7, 12.8) for i in range(12)]
        up.grid(ROOF, HTOP, hs, "brick_white")
        for h in hs:
            up.window(h, 3, ())
    for a, b in (((C[1], S[3]), (C[1], S[2])), ((C[0], N[2]), (C[0], N[3]))):
        Wall(a, b).grid(ROOF, HTOP, [], "brick_white")
    # лестничные объёмы: дверь, окна на промежуточных площадках, классы по бокам
    for x0, x1, out in ((S[0], S[1], 1), (N[1], N[0], -1)):
        z0, z1 = S[2], S[3]
        d = z1 - z0
        m = d / 2
        hs = [(m - .8, m + .8, .15, 2.85, "door")] + storeys([2.2, d - 2.2], 2.1)
        hs += [(m - 1.3, m + 1.3, y, y + 2.3, "win") for y in (3.9, 7.2)]
        if out > 0:
            build_wall((x1, z1), (x1, z0), hs, TOP, "plaster_white")
            build_wall((x0, z1), (x1, z1), storeys([(x1 - x0) / 2], 2.1), TOP, "plaster_white", (-.05, .05))
            build_wall((x1, z0), (x0, z0), storeys([(x1 - x0) / 2], 2.1), TOP, "plaster_white", (.05, -.05))
        else:
            build_wall((x1, z0), (x1, z1), hs, TOP, "plaster_white")
            build_wall((x1, z1), (x0, z1), storeys([(x0 - x1) / 2], 2.1), TOP, "plaster_white", (.05, -.05))
            build_wall((x0, z0), (x1, z0), storeys([(x0 - x1) / 2], 2.1), TOP, "plaster_white", (-.05, .05))
        zm = (z0 + z1) / 2                                 # козырёк и приступок
        a, b = sorted((x1, x1 + out * 1.5))
        box(a, b, 3.2, 3.36, zm - 1.3, zm + 1.3, "concrete", "x" if out > 0 else "X")
        box(a, b, -1, .15, zm - 1.2, zm + 1.2, "concrete", "yx" if out > 0 else "yX")
    for u in (back[3], back[17]):
        x = E[1] - u
        box(x - 1.3, x + 1.3, 3.2, 3.36, E[2] - 1.3, E[2], "concrete", "Z")
        box(x - 1.2, x + 1.2, -1, .15, E[2] - 1.3, E[2], "concrete", "yZ")

    # --- кровли и парапеты
    for (x0, x1, z0, z1), y in ((W, ROOF), (E, ROOF), (N, ROOF), (S, ROOF), (C, HROOF)):
        face([(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)], "roof_bitumen", UP)
    g, o = -.36, .06                                       # укорочение и вынос отлива
    for x0, x1, z0, z1, y, t in ((*C, HROOF, HTOP),):
        parapet((x0, z1), (x1, z1), y, t, o, o)
        parapet((x1, z0), (x0, z0), y, t, o, o)
        parapet((x1, z1), (x1, z0), y, t, g, g)
        parapet((x0, z0), (x0, z1), y, t, g, g)
    parapet((W[0], W[3]), (W[1], W[3]), ROOF, TOP, o, o)
    parapet((W[1], W[3]), (W[1], W[2]), ROOF, TOP, g, g)
    parapet((W[0], W[2]), (W[0], W[3]), ROOF, TOP, g, g)
    parapet((W[1], W[2]), (C[1], W[2]), ROOF, TOP, o, 0)
    parapet((C[0], W[2]), (W[0], W[2]), ROOF, TOP, 0, o)
    parapet((E[1], E[2]), (E[0], E[2]), ROOF, TOP, o, o)
    parapet((E[1], E[3]), (E[1], E[2]), ROOF, TOP, g, g)
    parapet((E[0], E[2]), (E[0], E[3]), ROOF, TOP, g, g)
    parapet((C[1], E[3]), (E[1], E[3]), ROOF, TOP, 0, o)
    parapet((E[0], E[3]), (C[0], E[3]), ROOF, TOP, o, 0)
    parapet((S[0], S[3]), (S[1], S[3]), ROOF, TOP, 0, o)
    parapet((S[1], S[2]), (S[0], S[2]), ROOF, TOP, o, 0)
    parapet((S[1], S[3]), (S[1], S[2]), ROOF, TOP, g, g)
    parapet((N[0], N[3]), (N[1], N[3]), ROOF, TOP, o, 0)
    parapet((N[1], N[2]), (N[0], N[2]), ROOF, TOP, 0, o)
    parapet((N[0], N[2]), (N[0], N[3]), ROOF, TOP, g, g)
    # вентшахты и выход на кровлю
    for x, zz, y in ((-22, 15, ROOF), (-9, 15, ROOF), (11, 15, ROOF), (23, 15, ROOF), (-20, -17, ROOF),
                     (0, -17, ROOF), (18, -17, ROOF), (-14, 3, HROOF), (14, 3, HROOF)):
        box(x - .7, x + .7, y, y + 1.5, zz - .35, zz + .35, "brick_white", "yY")
        box(x - .85, x + .85, y + 1.5, y + 1.6, zz - .5, zz + .5, "concrete")
    box(27.2, 30.2, ROOF, ROOF + 2.2, -2, 1, "plaster_white", "y", "roof_bitumen")
    hatch = Wall((27.2, 1), (30.2, 1))
    hatch.bar(1, 2, ROOF + .1, ROOF + 1.95, 0, .04, "metal_grey")

    # --- пожарная лестница на южном торце восточного корпуса
    u = (e3[1] + e3[2]) / 2
    for s in (-.3, .3):
        ws.bar(u + s - .025, u + s + .025, 2.6, TOP + 1.0, .17, .22, "metal_dark")
        face([ws.p(u + s - .025, 2.6, .17), ws.p(u + s + .025, 2.6, .17), ws.p(u + s + .025, TOP + 1, .17),
              ws.p(u + s - .025, TOP + 1, .17)], "metal_dark", -ws.n)
        for y in (2.9, 6.2, 9.5):
            ws.bar(u + s - .02, u + s + .02, y - .02, y + .02, 0, .17, "metal_dark")
    for i in range(29):
        y = 2.8 + i * .32
        ws.bar(u - .275, u + .275, y - .012, y + .012, .18, .21, "metal_dark", "bt")
    return cx


def make_mesh():
    me = bpy.data.meshes.new("school")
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
    for n, v, t in (("wall_w", W, TOP), ("wall_e", E, TOP), ("wall_n", N, TOP), ("wall_s", S, TOP), ("hall", C, HTOP)):
        cbox(n, v[0], v[1], DEEP, t, v[2], v[3])
    z = W[3]
    zp, run = z + 3.0, 1.92
    cbox("porch", cx - 4.2, cx + 4.2, DEEP, PLINTH, z, zp)
    # пандус по кромкам ступеней, продолжен на 0,45 м ниже земли
    k = run / PLINTH
    cbox("steps", cx - 4.2, cx + 4.2, -.45, PLINTH, zp - .2, zp + .32 + run * 1.5 - .32, (0, 0, 0, 1.35 * k))
    cbox("canopy", cx - 4.6, cx + 4.6, 4.0, 4.33, z, z + 3.5)
    for i, dx in enumerate((-3.9, -1.75, 1.75, 3.9)):
        cbox(f"pillar{i}", cx + dx - .17, cx + dx + .17, PLINTH, 4.0, zp - .5, zp - .16)
    for i, s in enumerate((-1, 1)):
        cbox(f"rail{i}", cx + s * 4.1 - .04, cx + s * 4.1 + .04, PLINTH, 1.9, z, zp - .5)
    zm = (S[2] + S[3]) / 2
    cbox("step_s", S[1], S[1] + 1.9, -1, .15, zm - 1.6, zm + 1.6, (0, .5, .5, .5))
    cbox("step_n", N[0] - 1.9, N[0], -1, .15, zm - 1.6, zm + 1.6, (.5, 0, .5, .5))
    st = (E[1] - E[0]) / 21
    for i, q in enumerate((3.5, 17.5)):
        x = E[1] - st * q
        cbox(f"step_e{i}", x - 1.6, x + 1.6, -1, .15, E[2] - 1.7, E[2], (.5, .5, .5, 0))


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cx = building()
    tris = make_mesh()
    colliders(cx)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True, export_apply=True,
                              export_cameras=False, export_lights=False)
    print(f"{OUT}: {tris} треугольников, {OUT.stat().st_size / 1e6:.2f} МБ")
