#!/usr/bin/env python3
"""Уличные объекты и растительность -> assets/models/{props,vegetation}/*.glb.

Запуск: python3 tools/models/build_props.py [имя ...]   (нужен модуль bpy)
Координаты в коде — как в Godot: X вправо, Y вверх, Z к улице; перевод в Blender в Mesh.build().
UV в метрах, у карточек листвы 0..1. Внешний вид типовой для региона, по фото не подтверждён.
"""
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector as V
from mathutils.geometry import tessellate_polygon

ROOT = Path(__file__).resolve().parents[2] / "assets/models"
FONT = "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"
COLORS = {
    "roof_bitumen": (.15, .15, .15), "concrete": (.55, .54, .5), "brick_white": (.72, .7, .64), "brick_red": (.5, .22, .15), "slate": (.5, .5, .48),
    "plaster_blue": (.45, .6, .72), "wood_dark": (.25, .17, .1), "wood_light": (.5, .37, .22), "wood_green": (.13, .3, .17),
    "wood_blue": (.15, .32, .5), "paint_white": (.85, .85, .82), "paint_blue": (.05, .2, .55), "paint_green": (.1, .32, .17),
    "metal_grey": (.5, .51, .52), "metal_dark": (.1, .1, .11), "metal_blue": (.12, .27, .48), "metal_green": (.08, .27, .16),
    "metal_brown": (.24, .12, .08), "roof_metal_green": (.09, .28, .17), "glass": (.06, .08, .1), "bark": (.28, .22, .16),
    "plinth_grey": (.4, .4, .39), "paint_yellow": (.85, .62, .05), "paint_red": (.7, .05, .04), "paint_black": (.02, .02, .02),
}
ITEMS = {}


def item(folder, *names):
    """Регистрирует строитель; имя файла передаётся в функцию, если имён несколько."""
    def deco(fn):
        for n in names:
            ITEMS[n] = (folder, fn)
        return fn
    return deco


class Mesh:
    def __init__(self):
        self.v, self.f, self.uv, self.n, self.m, self.mats = [], [], [], [], [], []
        self.M = Matrix.Identity(4)
        self.col = []   # боксы коллизии: (матрица, x0, x1, y0, y1, z0, z1)

    def face(self, pts, uvs, mat, normals=None):
        pts = [self.M @ V(p) for p in pts]
        R = self.M.to_3x3()
        if normals:
            ns = [(R @ V(n)).normalized() for n in normals]
        else:
            nn = V((0, 0, 0))
            for i in range(len(pts)):
                nn += pts[i].cross(pts[(i + 1) % len(pts)])
            ns = [nn.normalized()] * len(pts)
        if mat not in self.mats:
            self.mats.append(mat)
        i = len(self.v)
        self.v += pts
        self.f.append(range(i, i + len(pts)))
        self.uv += uvs
        self.n += ns
        self.m.append(self.mats.index(mat))

    def box(self, x0, x1, y0, y1, z0, z1, mat, skip="", solid=False, grain=None):
        """Бокс; skip — грани без отрисовки (x X y Y z Z). У дерева волокно (v) идёт вдоль длинной стороны."""
        a, b = V((x0, y0, z0)), V((x1, y1, z1))
        s = b - a
        long = max(range(3), key=lambda i: s[i]) if mat.startswith("wood") else 1
        for ax in range(3):
            for hi in (0, 1):
                if "xyz"[ax] in skip and not hi or "XYZ"[ax] in skip and hi:
                    continue
                p, q = (ax + 1) % 3, (ax + 2) % 3
                cs = [(0, 0), (1, 0), (1, 1), (0, 1)]
                if not hi:
                    cs.reverse()
                vax = q if q == long else p if p == long else (q if q == 2 else p)
                uax = p + q - vax
                pts, uvs = [], []
                for cp, cq in cs:
                    o = [0, 0, 0]
                    o[ax], o[p], o[q] = hi, cp, cq
                    c = V((b[k] if o[k] else a[k] for k in range(3)))
                    pts.append(c)
                    u = c[uax] - a[uax]
                    if (uax == 0 and ax == 2 and not hi) or (uax == 2 and ax == 0 and hi):
                        u = s[uax] - u  # чтобы текстура не зеркалилась
                    uvs.append((u, c[vax] if vax == 1 else c[vax] - a[vax]))
                self.face(pts, uvs, mat)
        if solid:
            self.solid(x0, x1, y0, y1, z0, z1)

    def solid(self, *b):
        self.col.append((self.M.copy(), *b))

    def tube(self, pts, radii, mat, n=8, cap=False, smooth=True, inside=False):
        """Труба по точкам; u — по окружности, v — вдоль, в метрах."""
        pts = [V(p) for p in pts]
        if not hasattr(radii, "__len__"):
            radii = [radii] * len(pts)
        rings, L, ref = [], 0, None
        for i, p in enumerate(pts):
            t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if ref is None:
                ref = V((0, 0, 1)) if abs(t.z) < .9 else V((1, 0, 0))
            a = (ref - t * ref.dot(t)).normalized()
            ref = a
            b = t.cross(a)
            if i:
                L += (p - pts[i - 1]).length
            off = math.pi / 4 if n == 4 else 0
            dirs = [a * math.cos(off + k * math.tau / n) + b * math.sin(off + k * math.tau / n) for k in range(n + 1)]
            rings.append(([p + d * radii[i] for d in dirs], dirs, L))
        circ = math.tau * max(radii)
        for (r0, d0, l0), (r1, d1, l1) in zip(rings, rings[1:]):
            for k in range(n):
                if inside:
                    self.face([r0[k + 1], r0[k], r1[k], r1[k + 1]], [(0, 0)] * 4, mat, [-d0[k + 1], -d0[k], -d1[k], -d1[k + 1]])
                    continue
                self.face([r0[k], r0[k + 1], r1[k + 1], r1[k]],
                          [(circ * k / n, l0), (circ * (k + 1) / n, l0), (circ * (k + 1) / n, l1), (circ * k / n, l1)],
                          mat, [d0[k], d0[k + 1], d1[k + 1], d1[k]] if smooth and n > 4 else None)
        if cap:
            for (r, _, _), rev in ((rings[0], True), (rings[-1], False)):
                r = r[:n][::-1] if rev else r[:n]
                self.face(r, [(radii[0] * math.cos(k * math.tau / n), radii[0] * math.sin(k * math.tau / n)) for k in range(n)], mat)

    def poly(self, pts, z, mat):
        """Плоская фигура (x, y) лицом к +Z."""
        for t in tessellate_polygon([[V((x, y, 0)) for x, y in pts]]):
            t = [pts[i if isinstance(i, int) else i[0]] for i in t]
            (ax, ay), (bx, by), (cx, cy) = t
            if (bx - ax) * (cy - ay) - (by - ay) * (cx - ax) < 0:
                t.reverse()
            self.face([(x, y, z) for x, y in t], [(x, y) for x, y in t], mat)

    def plate(self, pts, z0, z1, front, back="metal_grey"):
        """Пластина: контур pts (против часовой), толщина z0..z1."""
        self.poly(pts, z1, front)
        M = self.M
        self.M = M @ Matrix.Diagonal((-1, 1, -1, 1))
        self.poly([(-x, y) for x, y in pts], -z0, back)
        self.M = M
        for (ax, ay), (bx, by) in zip(pts, pts[1:] + pts[:1]):
            ln = math.hypot(bx - ax, by - ay)
            self.face([(ax, ay, z1), (ax, ay, z0), (bx, by, z0), (bx, by, z1)], [(0, 0), (0, z1 - z0), (ln, z1 - z0), (ln, 0)], back)

    def text(self, s, cx, cy, z, size, mat, maxw=None):
        """Надпись мешем по центру (cx, cy), лицом к +Z."""
        c = bpy.data.curves.new("t", "FONT")
        c.font = bpy.data.fonts.load(FONT, check_existing=True)
        c.body, c.size, c.resolution_u = s, size, 2
        o = bpy.data.objects.new("t", c)
        bpy.context.scene.collection.objects.link(o)
        bpy.context.view_layer.update()
        me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        xs, ys = [v.co.x for v in me.vertices], [v.co.y for v in me.vertices]
        k = min(1, maxw / (max(xs) - min(xs))) if maxw else 1
        mx, my = (max(xs) + min(xs)) / 2, size * .35
        for p in me.polygons:
            q = [me.vertices[i].co for i in p.vertices]
            if p.normal.z < 0:
                q.reverse()
            q = [((a.x - mx) * k + cx, (a.y - my) * k + cy) for a in q]
            self.face([(x, y, z) for x, y in q], q, mat)
        bpy.data.objects.remove(o)

    def card(self, c, nrm, up, w, h, mat, center, soft=1.0, uv=(0, 0, 1, 1), lobe=None):
        """Карточка листвы с центром c; лицевая сторона и нормали — наружу от center."""
        c, nrm, out = V(c), V(nrm).normalized(), (V(c) - V(center)).normalized()
        if nrm.dot(out) < 0:
            nrm = -nrm
        x = V(up).cross(nrm)
        x = x.normalized() if x.length > 1e-3 else nrm.orthogonal().normalized()
        y = nrm.cross(x)
        pts = [c + x * (sx * w / 2) + y * (sy * h / 2) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        ns = []
        for p in pts:
            d = (p - V(center)).normalized()
            if lobe is not None:
                d = (d * .55 + (p - V(lobe)).normalized() * .45).normalized()
            ns.append((d * soft + nrm * (1 - soft) + V((0, .15, 0))).normalized())
        u0, v0, u1, v1 = uv
        self.face(pts, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], mat, ns)

    def at(self, x=0, y=0, z=0, rx=0, ry=0, rz=0):
        """Локальная система координат (градусы) для блока with."""
        return _At(self, Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(ry), 4, "Y")
                   @ Matrix.Rotation(math.radians(rx), 4, "X") @ Matrix.Rotation(math.radians(rz), 4, "Z"))

    def build(self, name):
        def obj(nm, vs, fs):
            me = bpy.data.meshes.new(nm)
            me.from_pydata([(p.x, -p.z, p.y) for p in vs], [], [list(f) for f in fs])
            o = bpy.data.objects.new(nm, me)
            bpy.context.scene.collection.objects.link(o)
            return o, me
        o, me = obj(name, self.v, self.f)
        for m in self.mats:
            me.materials.append(material(m))
        me.polygons.foreach_set("material_index", self.m)
        me.polygons.foreach_set("use_smooth", [True] * len(self.f))
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for uv in self.uv for c in uv])
        me.normals_split_custom_set([(n.x, -n.z, n.y) for n in self.n])
        me.validate()
        if self.col:
            vs, fs = [], []
            for M, x0, x1, y0, y1, z0, z1 in self.col:
                i = len(vs)
                vs += [M @ V((x, y, z)) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
                fs += [[i + k for k in f] for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3))]
            obj(name + "_col" + ("-convcolonly" if len(self.col) == 1 else "-colonly"), vs, fs)
        ys = [p.y for p in self.v]
        xs, zs = [p.x for p in self.v], [p.z for p in self.v]
        print(f"{name:24s} tris={sum(len(f) - 2 for f in self.f):5d}  x {min(xs):.2f}..{max(xs):.2f}  y {min(ys):.2f}..{max(ys):.2f}"
              f"  z {min(zs):.2f}..{max(zs):.2f}  {' '.join(self.mats)}")


class _At:
    def __init__(self, b, M):
        self.b, self.N = b, M

    def __enter__(self):
        self.old = self.b.M
        self.b.M = self.old @ self.N

    def __exit__(self, *a):
        self.b.M = self.old


def material(name):
    m = bpy.data.materials.get(name)
    if not m:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        s = m.node_tree.nodes["Principled BSDF"]
        s.inputs["Base Color"].default_value = (*COLORS.get(name, (.2, .35, .1)), 1)
        s.inputs["Roughness"].default_value = .5 if name.startswith(("metal", "paint")) else .9
        s.inputs["Metallic"].default_value = .6 if name in ("metal_grey", "metal_dark") else 0
        m.use_backface_culling = not name.startswith(("leaves", "grass", "weeds", "flowers", "iris", "chainlink"))
    return m


# ---------------------------------------------------------------- заборы

def sheet(b, prof, y0, y1, z, mat, th=.012, smooth=False):
    """Профилированный лист из точек (x, dz): лицо, тыл и верхняя кромка."""
    ns = []
    for i in range(len(prof)):
        (ax, az), (bx, bz) = prof[max(i - 1, 0)], prof[min(i + 1, len(prof) - 1)]
        ns.append(V((az - bz, 0, bx - ax)).normalized())
    for i, ((ax, az), (bx, bz)) in enumerate(zip(prof, prof[1:])):
        n = [ns[i], ns[i + 1], ns[i + 1], ns[i]] if smooth else None
        uv = [(ax, y0), (bx, y0), (bx, y1), (ax, y1)]
        b.face([(ax, y0, z + az), (bx, y0, z + bz), (bx, y1, z + bz), (ax, y1, z + az)], uv, mat, n)
        b.face([(bx, y0, z + bz - th), (ax, y0, z + az - th), (ax, y1, z + az - th), (bx, y1, z + bz - th)],
               [uv[1], uv[0], uv[3], uv[2]], mat, n and [-n[1], -n[0], -n[0], -n[1]])
        b.face([(ax, y1, z + az), (bx, y1, z + bz), (bx, y1, z + bz - th), (ax, y1, z + az - th)],
               [(ax, 0), (bx, 0), (bx, th), (ax, th)], mat)
    for (x, dz), s in ((prof[0], -1), (prof[-1], 1)):    # торцы
        q = [(x, y0, z + dz), (x, y0, z + dz - th), (x, y1, z + dz - th), (x, y1, z + dz)]
        b.face(q[::s], [(0, y0), (th, y0), (th, y1), (0, y1)][::s], mat)


def trapezoid(x0, x1, pitch=.125, d=.018):
    out = []
    for i in range(round((x1 - x0) / pitch)):
        x = x0 + i * pitch
        out += [(x, 0), (x + pitch * .36, 0), (x + pitch * .5, d), (x + pitch * .86, d)]
    return [p for p in out if p[0] < x1 - .005] + [(x1, 0)]


def post(b, x, top, r=.03, mat="metal_grey", z=0.0):
    b.box(x - r, x + r, -1, top, z - r, z + r, mat, skip="y")


@item("props", "fence_profsheet_green", "fence_profsheet_brown")
def fence_profsheet(b, name):
    c = name.split("_")[-1]
    for x in (0, 2):
        post(b, x, 1.83, z=-.07)
    for y in (.35, 1.5):
        b.box(0, 2, y, y + .04, -.04, -.015, "metal_grey")
    sheet(b, trapezoid(0, 2), -.12, 1.9, 0, "metal_" + c)
    b.solid(0, 2, -.5, 1.9, -.08, .03)


@item("props", "fence_slate")
def fence_slate(b):
    for x in (0, 2):
        post(b, x, 1.7, .035, "metal_dark", -.085)
    for y in (.4, 1.35):
        b.box(0, 2, y, y + .05, -.06, -.03, "wood_dark")
    p, n = 2 / 14, 4
    for (i0, i1, top, dz) in ((0, 7, 1.68, 0), (7, 14, 1.73, .008)):   # два листа, чуть вразнобой
        pr = [((i0 + k / n) * p, .02 * math.sin(k * math.tau / n) + dz) for k in range((i1 - i0) * n + 1)]
        sheet(b, pr, -.15, top, 0, "slate", .01, True)
    b.solid(0, 2, -.5, 1.7, -.09, .03)


@item("props", "fence_picket_blue", "fence_picket_green")
def fence_picket(b, name):
    mat = "wood_" + name.split("_")[-1]
    rng = random.Random(3)
    for x in (0, 2):
        post(b, x, 1.15, .04, "wood_dark", -.075)
    for y in (.3, .88):
        b.box(0, 2, y, y + .06, -.035, 0, mat)
    for i in range(15):
        x, t, w = (i + .5) * 2 / 15, 1.2 + rng.uniform(-.015, .015), .044
        with b.at(x=x, rz=rng.uniform(-.6, .6)):
            pts = [(-w, .06), (w, .06), (w, t), (0, t + .06), (-w, t)]
            for s, z in ((1, .022), (-1, 0)):
                q = pts if s > 0 else pts[::-1]
                b.face([(a, h, z) for a, h in q], [(a + x, h) for a, h in q], mat)
            for (ax, ay), (bx, by) in zip(pts[1:], pts[2:] + pts[:1]):
                ln = math.hypot(bx - ax, by - ay)
                b.face([(ax, ay, .022), (ax, ay, 0), (bx, by, 0), (bx, by, .022)], [(0, 0), (.022, 0), (.022, ln), (0, ln)], mat)
    b.solid(0, 2, -.5, 1.25, -.06, .03)


@item("props", "fence_mesh")
def fence_mesh(b):
    for x in (0, 2):
        post(b, x, 1.6, .025, "metal_dark")
    b.box(0, 2, 1.47, 1.5, -.012, .012, "metal_dark")
    b.face([(0, 0, .027), (2, 0, .027), (2, 1.5, .027), (0, 1.5, .027)], [(0, 0), (2, 0), (2, 1.5), (0, 1.5)], "chainlink")
    b.solid(0, 2, -.5, 1.55, -.03, .03)


@item("props", "fence_brick")
def fence_brick(b):
    for x in (0, 2):
        b.box(x - .19, x + .19, -1, 2, -.19, .19, "brick_white", skip="yY")
        b.box(x - .23, x + .23, 2, 2.06, -.23, .23, "concrete", skip="Y")
        for k in range(4):   # пирамидальная шапка
            with b.at(x=x, ry=90 * k):
                b.face([(-.23, 2.06, .23), (.23, 2.06, .23), (0, 2.16, 0)], [(0, 0), (.46, 0), (.23, .25)], "concrete")
    b.box(.19, 1.81, -1, .25, -.16, .16, "plinth_grey", skip="yxX")
    b.box(.19, 1.81, .25, 1.75, -.125, .125, "brick_white", skip="yYxX")
    b.box(.19, 1.81, 1.75, 1.81, -.17, .17, "concrete", skip="xX")
    b.solid(0, 2, -.5, 1.81, -.16, .16)
    for x in (0, 2):
        b.solid(x - .19, x + .19, -.5, 2.1, -.19, .19)


def curl(b, x, y, s, k=1.0):
    """Кованый завиток: полоса по спирали; s задаёт сторону."""
    pts = [(x + s * k * (.1 + .1 * math.cos(t) * (1 - t / 7)), y + k * .12 * math.sin(t) * (1 - t / 7)) for t in (i * .75 for i in range(8))]
    for z, flip in ((.006, 1), (-.006, -1)):
        if flip > 0:
            limb(b, pts, .014, z, "metal_dark")
        else:
            with b.at(0, 0, 0, ry=180):
                limb(b, [(-q, r) for q, r in pts], .014, .006, "metal_dark")


def forged(b, x0, x1, y0, y1, brace=0):
    """Кованая секция школьной ограды по фото: рама, прутья, завитки, раскос у ворот."""
    for x in (x0, x1 - .05):
        b.box(x, x + .05, y0, y1, -.025, .025, "metal_dark")
    for y in (y0, y1 - .05):
        b.box(x0 + .05, x1 - .05, y, y + .05, -.025, .025, "metal_dark", skip="xX")
    n = max(2, round((x1 - x0) / .16))
    for i in range(1, n):
        x = x0 + (x1 - x0) * i / n
        b.box(x - .008, x + .008, y0 + .05, y1 - .05, -.008, .008, "metal_dark", skip="yY")
    m, h = (x0 + x1) / 2, y1 - y0
    for q in ((m - (x1 - x0) / 4, m + (x1 - x0) / 4) if x1 - x0 > 1.4 else (m,)):
        for s in (-1, 1):
            curl(b, q, y0 + h * .68, s, 1.1)
            curl(b, q, y0 + h * .42, s, 1.3)
            curl(b, q, y0 + .17, s, .8)
    if brace:
        d, up = math.hypot(x1 - x0, h), (1 if brace > 0 else -1)
        with b.at(x0 if up > 0 else x1, y0, 0, rz=math.degrees(math.atan2(h, (x1 - x0) * up))):
            b.box(0, d, -.018, .018, -.015, .015, "metal_dark")


@item("props", "fence_school")
def fence_school(b):
    b.box(0, 2, -1, .3, -.13, .13, "brick_white", skip="y")
    b.box(-.05, .05, .3, 1.95, -.05, .05, "metal_dark", skip="y")
    forged(b, .07, 1.93, .38, 1.8)
    b.solid(0, 2, -.5, 1.9, -.13, .13)


@item("props", "fence_school_broken")
def fence_school_broken(b):
    """Две секции fence_school с выломанной дырой 1,15..2,85 м. Улица по -Z: туда отогнуты прутья и лежит вырванный кусок."""
    rng = random.Random(8)
    iron = lambda pts, r=.0115: b.tube(pts, r, "metal_dark", 4, cap=True)

    def brick(x, y, z, ry, rx=0, rz=0):
        with b.at(x, y, z, rx, ry, rz):
            b.box(-.125, .125, 0, .065, -.06, .06, "brick_white")

    # цоколь: по краям целый, в проёме выбит по кирпичу
    b.box(0, .95, -1, .3, -.13, .13, "brick_white", skip="y")
    b.box(3.05, 4, -1, .3, -.13, .13, "brick_white", skip="y")
    tops = (.3, .225, .225, .15, .075, .075, .03, .03, .0, .03, .03, .075, .03, .075, .15, .225, .225, .3)
    step = 2.1 / len(tops)
    for i, top in enumerate(tops):
        for z0, z1, drop in ((-.13, 0, .075 if i % 3 == 1 else 0), (0, .13, .075 if i % 4 == 2 else 0)):
            b.box(.95 + i * step, .95 + (i + 1) * step, -1, max(.0, top - drop), z0, z1, "brick_white", skip="y")
    for x, z, ry, rx in ((1.3, -.42, 25, 0), (1.62, -.62, -50, 0), (2.72, -.45, 80, 0), (2.95, -.75, 10, 90), (1.15, .4, -15, 0),
                         (2.6, .36, 40, 0), (1.05, -.3, 70, 12), (2.98, .3, -35, 0)):
        brick(x, -.01 + (.05 if rx == 90 else 0), z, ry, rx)

    b.box(-.05, .05, .3, 1.95, -.05, .05, "metal_dark", skip="y")
    # средний столбик срезан: остался погнутый пенёк
    b.tube([(1.99, -.3, 0), (1.99, .1, 0), (2.02, .2, -.05)], [.06, .06, .05], "metal_dark", 4, cap=True)

    for side in (1, -1):    # 1: левая секция, -1: правая, зеркально от x = 4
        X = (lambda x: x) if side > 0 else (lambda x: 4 - x)
        edge = .07 if side > 0 else .02    # у правой рамка доходит до столбика следующей секции
        b.box(*sorted((X(edge), X(edge + .05))), .38, 1.8, -.025, .025, "metal_dark")
        long = 1.0 if side > 0 else 1.12
        # верхняя и нижняя полосы рамы: ровные, потом рваный загнутый конец
        iron([(X(edge), 1.775, 0), (X(.7), 1.775, 0), (X(long - .06), 1.74, -.05), (X(long + .1), 1.6, -.2), (X(long + .16), 1.38, -.36)], .03)
        iron([(X(edge), .405, 0), (X(.72), .405, 0), (X(long - .04), .37, -.06), (X(long + .1), .24, -.2), (X(long + .14), .2, -.42)], .03)
        bars = 7
        for i in range(1, bars + 1):
            x = edge + .155 * i
            k = max(0, (i - 3) / (bars - 3))    # чем ближе к дыре, тем сильнее погнуто
            if (side, i) in ((1, 6), (-1, 5)):    # прут оторван снизу и торчит
                iron([(X(x), 1.74, -.05 * k), (X(x + .02), 1.3, -.06), (X(x - .05), .98, -.2), (X(x - .16), .8, -.42)])
                continue
            if (side, i) == (-1, 7):    # прут оторван сверху
                iron([(X(x), .4, -.06), (X(x - .03), .8, -.05), (X(x + .0), 1.1, -.2), (X(x + .1), 1.28, -.45)])
                continue
            sway = -.13 * k * rng.uniform(.7, 1.3)
            out = -.2 * k * rng.uniform(.5, 1.2)
            iron([(X(x), .405, -.06 * k), (X(x + sway * .7), .8, out * .8), (X(x + sway), 1.15, out), (X(x + sway * .5), 1.5, out * .6), (X(x), 1.76 - .04 * k, -.07 * k)])
        for s in (-1, 1):
            curl(b, X(.47), .38 + 1.42 * .68, s, 1.1)
            curl(b, X(.47), .55, s, .8)

    # вырванный кусок решётки прислонён к забору со стороны улицы
    with b.at(3.55, .02, -.72, rx=23, rz=6):
        iron([(-.62, .02, 0), (-.2, .03, .0), (.25, .0, .05), (.6, .06, .12)], .027)
        iron([(-.66, 1.34, .05), (-.25, 1.38, 0), (.2, 1.37, 0), (.55, 1.27, -.1)], .027)
        for i in range(8):
            x = -.56 + i * .155
            bend = rng.uniform(-.07, .07)
            if i == 5:
                iron([(x, .02, .04), (x + .03, .4, .03), (x + .12, .62, -.14)])
                continue
            iron([(x, .02, .01 + .012 * i), (x + bend, .5, rng.uniform(-.05, .05)), (x + bend * .6, .9, rng.uniform(-.04, .04)), (x, 1.35, 0)])
        curl(b, -.1, .97, 1, 1.1)
        curl(b, -.1, .97, -1, 1.1)
    # срезанный столбик и отдельные прутья на земле
    b.tube([(.35, .04, -.62), (1.0, .05, -.95), (1.62, .04, -1.22)], .05, "metal_dark", 4, cap=True)
    iron([(1.25, .02, .72), (1.7, .05, .6), (2.1, .02, .74), (2.5, .03, .66)])
    iron([(.5, .02, .45), (.85, .07, .62), (1.25, .02, .55)])
    iron([(2.5, .02, -1.0), (2.9, .06, -1.25), (3.3, .02, -1.3), (3.75, .02, -1.55)])
    b.solid(0, 1.12, -.5, .3, -.13, .13)
    b.solid(2.88, 4, -.5, .3, -.13, .13)
    b.solid(1.12, 2.88, -.5, .03, -.13, .13)
    with b.at(3.55, 0, -.45, rx=23):
        b.solid(-.62, .62, -.05, 1.35, -.05, .05)


@item("props", "pillar_school")
def pillar_school(b):
    b.box(-.26, .26, -1, 1.95, -.26, .26, "brick_white", skip="y")
    for i, (r, y) in enumerate(((.33, 1.95), (.27, 2.05), (.18, 2.15))):
        b.box(-r, r, y, y + .1, -r, r, "brick_white")
    b.solid(-.26, .26, -.5, 2.2, -.26, .26)


@item("props", "gate_school")
def gate_school(b):
    """Створка школьных ворот, 3 м."""
    forged(b, .03, 1.5, .1, 1.95, -1)
    forged(b, 1.5, 2.97, .1, 1.95, 1)
    b.solid(0, 3, -.5, 1.95, -.05, .05)


@item("props", "wicket_school")
def wicket_school(b):
    forged(b, .03, 1.0, .1, 1.95, -1)
    forged(b, 1.0, 1.95, .1, 1.95)
    b.solid(0, 1.95, -.5, 1.95, -.05, .05)


@item("props", "post_school")
def post_school(b):
    b.tube([(0, -1, 0), (0, 2.1, 0)], .09, "metal_dark", 10)
    b.tube([(0, 2.1, 0), (0, 2.2, 0)], [.12, .04], "metal_dark", 10, cap=True)
    b.solid(-.09, .09, -.5, 2.1, -.09, .09)


@item("props", "gazebo")
def gazebo(b):
    """Восьмигранная беседка школьного двора, вход с +Z."""
    r, n = 2.1, 8
    P = [(r * math.cos((i + .5) * math.tau / n), r * math.sin((i + .5) * math.tau / n)) for i in range(n)]
    for i, (x, z) in enumerate(P):
        b.box(x - .04, x + .04, -.6, 2.4, z - .04, z + .04, "metal_dark", skip="yY")
        b.solid(x - .05, x + .05, -.5, 2.4, z - .05, z + .05)
        x2, z2 = P[(i + 1) % n]
        R = 1.24
        q = [(x * R, 2.25, z * R), (x2 * R, 2.25, z2 * R), (0, 3.2, 0)]
        uv = [(0, 0), (1.95, 0), (.98, 2.7)]
        b.face(q[::-1], uv[::-1], "slate_plain")
        b.face(q, uv, "slate_plain")
        if i == 1:
            continue                                       # вход
        d = math.dist((x, z), (x2, z2))
        with b.at(x, 0, z, ry=math.degrees(math.atan2(-(z2 - z), x2 - x))):
            for y in (.18, .95):
                b.box(0, d, y, y + .05, -.02, .02, "paint_green")
            for k in range(1, 9):
                b.box(d * k / 9 - .01, d * k / 9 + .01, .2, .95, -.01, .01, "paint_green", skip="yY")
            b.box(.05, d - .05, .42, .47, -.42, -.06, "wood_green")
            b.solid(0, d, -.3, 1.0, -.05, .05)


# ---------------------------------------------------------------- ворота и калитки

def leafdoor(b, x0, x1, c, top=1.95):
    """Створка: рама, лист и сварной декор из полосы."""
    metal, trim = "metal_" + c, "metal_dark" if c != "blue" else "paint_white"
    y0, w, cx = .1, x1 - x0, (x0 + x1) / 2
    for a, d in ((x0, x0 + .04), (x1 - .04, x1)):
        b.box(a, d, y0, top, -.02, .02, metal)
    for y in (y0, top - .04):
        b.box(x0 + .04, x1 - .04, y, y + .04, -.02, .02, metal, skip="xX")
    if c == "brown":     # профлист
        n = max(1, round((w - .08) / .125))
        pr = [(x0 + .04 + x * (w - .08) / (n * .125), z) for x, z in trapezoid(0, n * .125)]
        sheet(b, pr, y0 + .04, top - .04, -.005, metal)
        return
    b.box(x0 + .04, x1 - .04, y0 + .04, top - .04, -.006, .006, metal, skip="xXyY")
    hw, hh, cy = min(.3, w * .3), .42, (y0 + top) / 2

    def bar(ax, ay, bx, by, t=.012):
        ln = math.hypot(bx - ax, by - ay)
        with b.at(ax, ay, 0, rz=math.degrees(math.atan2(by - ay, bx - ax))):
            b.box(0, ln, -t, t, .006, .02, trim, skip="z")
    for s in (-1, 1):     # ромб и лучи к углам
        bar(cx, cy - hh, cx + s * hw, cy)
        bar(cx + s * hw, cy, cx, cy + hh)
        for t in (-1, 1):
            bar(cx + s * hw / 2, cy + t * hh / 2, cx + s * (w / 2 - .05), cy + t * (top - y0 - .1) / 2)
    if c == "green":      # гребень из прутков над створкой
        n = max(3, round(w / .14))
        for i in range(n):
            x = x0 + (i + .5) * w / n
            b.tube([(x, top - .01, 0), (x, top + .1 + .12 * math.sin(math.pi * (i + .5) / n), 0)], [.012, .004], metal, 4)


@item("props", "gate_green", "gate_brown", "gate_blue")
def gate(b, name):
    c = name.split("_")[-1]
    for x in (.05, 3.45):
        post(b, x, 2.15, .05, "metal_" + c)
        b.box(x - .06, x + .06, 2.15, 2.17, -.06, .06, "metal_dark")
    leafdoor(b, .12, 1.74, c)
    leafdoor(b, 1.76, 3.38, c)
    b.box(1.62, 1.88, 1.0, 1.05, .02, .045, "metal_dark")   # засов
    b.solid(0, 3.5, -.5, 2.0, -.05, .05)


@item("props", "wicket_green", "wicket_brown", "wicket_blue")
def wicket(b, name):
    c = name.split("_")[-1]
    for x in (.04, .96):
        post(b, x, 2.1, .04, "metal_" + c)
    leafdoor(b, .1, .9, c)
    b.box(.78, .86, .95, 1.13, .02, .03, "metal_dark")
    b.box(.72, .84, 1.06, 1.08, .045, .065, "metal_grey")
    b.solid(0, 1, -.5, 2.0, -.05, .05)


# ---------------------------------------------------------------- столбы

INSULATORS = (-.8, -.3, .3, .8)


@item("props", "pole_concrete", "pole_lamp")
def pole(b, name):
    lv = [(-1, .125, .09), (8.5, .085, .075)]   # полуразмеры стойки СВ: по z и по x
    (y0, z0, x0), (y1, z1, x1) = lv
    for ax, az, bx, bz in ((-1, 1, 1, 1), (1, 1, 1, -1), (1, -1, -1, -1), (-1, -1, -1, 1)):
        w = (x0 if az == bz else z0) * 2
        b.face([(ax * x0, y0, az * z0), (bx * x0, y0, bz * z0), (bx * x1, y1, bz * z1), (ax * x1, y1, az * z1)],
               [(0, y0), (w, y0), (w * .85, y1), (w * .15, y1)], "concrete")
    b.face([(-x1, y1, z1), (x1, y1, z1), (x1, y1, -z1), (-x1, y1, -z1)], [(0, 0), (.15, 0), (.15, .17), (0, .17)], "concrete")
    b.box(-.95, .95, 7.92, 7.98, .09, .15, "metal_dark")
    b.box(-.11, .11, 7.9, 8.0, -.105, .09, "metal_dark")
    for s in (-1, 1):     # подкосы
        b.tube([(s * .09, 7.5, .1), (s * .6, 7.93, .12)], .014, "metal_dark", 4, cap=True)
    for x in INSULATORS:   # штыревой изолятор, проволока — на верхней шейке y=8.16, z=0.12
        b.tube([(x, 7.97, .12), (x, 8.06, .12)], .01, "metal_dark", 4)
        b.tube([(x, 8.04, .12), (x, 8.09, .12), (x, 8.12, .12), (x, 8.15, .12), (x, 8.165, .12), (x, 8.19, .12)],
               [.045, .04, .024, .034, .024, .03], "paint_white", 8, cap=True)
    b.solid(-.1, .1, -.5, 8.5, -.12, .12)
    if name == "pole_lamp":
        b.tube([(0, 6.9, .08), (0, 7.35, .35), (0, 7.55, .9), (0, 7.6, 1.5)], .024, "metal_grey", 6)
        b.box(-.05, .05, 6.85, 6.95, .07, .1, "metal_dark")
        with b.at(0, 7.6, 1.45, rx=-6):
            b.box(-.1, .1, -.02, .09, 0, .55, "metal_grey")
            b.box(-.085, .085, -.06, -.02, .12, .52, "paint_white", skip="Y")


# ---------------------------------------------------------------- знаки и таблички

def disc(cx, cy, r, n=10):
    return [(cx + r * math.cos(i * math.tau / n), cy + r * math.sin(i * math.tau / n)) for i in range(n)]


def limb(b, pts, w, z, mat="paint_black"):
    """Ломаная толщиной w — часть силуэта."""
    for (ax, ay), (bx, by) in zip(pts, pts[1:]):
        d = math.hypot(bx - ax, by - ay)
        nx, ny = -(by - ay) / d * w / 2, (bx - ax) / d * w / 2
        ex, ey = (bx - ax) / d * w * .3, (by - ay) / d * w * .3
        b.poly([(ax - nx - ex, ay - ny - ey), (bx - nx + ex, by - ny + ey), (bx + nx + ex, by + ny + ey), (ax + nx - ex, ay + ny - ey)], z, mat)


def walker(b, cx, y, h, z, run=0.0):
    """Силуэт идущего (бегущего) человека высотой h, стопы на y."""
    def P(*q):
        return [(cx + a * h, y + c * h) for a, c in q]
    b.poly(disc(cx + (.03 + run * .06) * h, y + .9 * h, .085 * h), z, "paint_black")
    limb(b, P((0, .47), (.02 + run * .05, .74)), .17 * h, z)
    limb(b, P((0, .45), (.13 + run * .08, .25), (.15 + run * .03, .03)), .09 * h, z)
    limb(b, P((0, .45), (-.06 - run * .04, .24), (-.2 - run * .16, .05 + run * .1)), .09 * h, z)
    limb(b, P((.02, .73), (.17, .56), (.28, .6 + run * .1)), .06 * h, z)
    limb(b, P((.02, .73), (-.14, .58), (-.2, .44 + run * .1)), .06 * h, z)


def rect(x0, x1, y0, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def chamfer(x0, x1, y0, y1, c):
    return [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c), (x0, y0 + c)]


def signpost(b, top, solid=True):
    b.tube([(0, -1, 0), (0, top, 0)], .03, "metal_grey", 8, cap=True)
    if solid:
        b.solid(-.04, .04, -.5, top, -.04, .04)


STREETS = {"street_sign": "вул. Генерала Куркчі", "street_sign_zhovtneva": "вул. Жовтнева",
           "street_sign_partyzanska": "вул. Партизанська", "street_sign_lermontova": "вул. Лермонтова"}


@item("props", *STREETS)
def street_sign(b, name):
    signpost(b, 2.45)
    for ry in (0, 180):    # надпись с обеих сторон
        with b.at(y=2.3, ry=ry):
            b.plate(chamfer(-.3, .3, -.1, .1, .012), 0, .035, "paint_white", "metal_grey")
            b.poly(chamfer(-.29, .29, -.09, .09, .01), .038, "paint_blue")
            b.text(STREETS[name], 0, 0, .041, .085, "paint_white", .53)


@item("props", "sign_children")
def sign_children(b):
    signpost(b, 2.95)
    with b.at(y=2.2, z=.035):
        def tri(r, c):    # треугольник с вписанной окружностью r и срезанными углами
            h = r * 3
            a = h / math.sqrt(3)
            cy = .26
            P = [V((-a, cy - r)), V((a, cy - r)), V((0, cy + 2 * r))]
            out = []
            for i in range(3):
                p, q, s = P[i], P[i - 1], P[(i + 1) % 3]
                out += [tuple(p + (q - p).normalized() * c), tuple(p + (s - p).normalized() * c)]
            return out
        b.plate(tri(.26, .05), -.004, 0, "paint_red")
        b.poly(tri(.205, .03), .004, "paint_white")
        walker(b, .1, .1, .32, .008, 1)
        walker(b, -.115, .1, .25, .008, 1)


@item("props", "sign_crossing")
def sign_crossing(b):
    signpost(b, 2.95)
    with b.at(y=2.2, z=.035):
        b.plate(chamfer(-.35, .35, 0, .7, .03), -.004, 0, "paint_blue")
        b.poly([(-.29, .08), (.29, .08), (0, .62)], .004, "paint_white")
        walker(b, 0, .13, .33, .008)
        for i in range(5):
            x = -.2 + i * .09
            b.poly([(x, .095), (x + .045, .095), (x + .035, .125), (x - .005, .125)], .008, "paint_black")


@item("props", "bus_stop")
def bus_stop(b):
    W = "brick_white"
    b.box(-2.15, 2.15, -1, .12, -1.1, 1.25, "concrete", skip="y", solid=True)
    b.box(-2, 2, .12, 2.35, -1, -.75, W, skip="yY", solid=True)
    for s in (-1, 1):       # боковые стены с проёмом
        x0, x1 = sorted((s * 2, s * 1.75))
        b.box(x0, x1, .12, 1.0, -.75, 1, W, skip="yz")
        b.box(x0, x1, 1.0, 1.85, -.75, -.3, W, skip="yYz")
        b.box(x0, x1, 1.0, 1.85, .55, 1, W, skip="yY")
        b.box(x0, x1, 1.85, 2.35, -.75, 1, W, skip="Yz")
        b.box(x0 - .02, x1 + .02, 1.0, 1.04, -.3, .55, "concrete")
        b.solid(x0, x1, .12, 2.35, -.75, 1)
    b.box(-1.75, 1.75, .12, 1.1, -.75, -.735, "plaster_blue", skip="yzxX")    # крашеная панель внутри
    b.box(-1.75, 1.75, 2.1, 2.35, .8, 1, "concrete", skip="xXY")
    b.box(-2.25, 2.25, 2.35, 2.5, -1.25, 1.45, "concrete", solid=True)
    b.box(-2.27, 2.27, 2.5, 2.52, -1.27, 1.47, "roof_bitumen")
    with b.at(y=2.36, z=1.46):
        b.plate(rect(-.95, .95, -.16, .16), 0, .02, "paint_blue")
        b.text("Школа №8", 0, 0, .024, .24, "paint_white")
    for x in (-1.3, 0, 1.3):
        b.box(x - .08, x + .08, .12, .5, -.7, -.35, "concrete", skip="yY")
    for z in (-.72, -.58, -.44):
        b.box(-1.55, 1.55, .5, .54, z, z + .12, "wood_green")
    b.solid(-1.55, 1.55, .12, .54, -.75, -.32)
    with b.at(x=2.75, z=1.3):     # знак 5.41 «Зупинка автобуса»
        signpost(b, 2.95)
        with b.at(y=2.2, z=.035):
            b.plate(chamfer(-.3, .3, 0, .7, .03), -.004, 0, "paint_blue")
            b.poly(rect(-.22, .22, .14, .58), .004, "paint_white")
            b.poly(chamfer(-.18, .18, .26, .47, .02), .008, "paint_black")
            for x in (-.15, -.065, .02, .105):
                b.poly(rect(x, x + .055, .37, .44), .012, "paint_white")
            for x in (-.1, .1):
                b.poly(disc(x, .255, .036), .012, "paint_black")


# ---------------------------------------------------------------- малые формы

@item("props", "bench")
def bench(b):
    for x in (-.7, .7):
        b.box(x - .05, x + .05, -1, .4, -.2, .2, "concrete", skip="yY")
        with b.at(x=x, y=.4, z=-.2, rx=-12):
            b.box(-.02, .02, -.1, .5, -.03, 0, "metal_dark")
    for z in (-.2, -.06, .08):
        b.box(-.95, .95, .4, .44, z, z + .12, "wood_green")
    with b.at(y=.4, z=-.2, rx=-12):
        for y in (.17, .34):
            b.box(-.95, .95, y, y + .12, 0, .03, "wood_green")
    b.solid(-.95, .95, 0, .44, -.22, .22)
    b.solid(-.95, .95, .44, .88, -.32, -.2)


@item("props", "trash_bin")
def trash_bin(b):
    for s in (-1, 1):
        b.box(s * .24 - .015, s * .24 + .015, -1, .72, -.015, .015, "metal_dark", skip="y")
    b.tube([(0, .16, 0), (0, .75, 0)], [.16, .22], "paint_green", 12)
    b.tube([(0, .75, 0), (0, .30, 0)], [.205, .17], "metal_dark", 12, inside=True)       # изнанка
    b.face([(.17 * math.cos(-k * math.tau / 12), .3, .17 * math.sin(-k * math.tau / 12)) for k in range(12)], [(0, 0)] * 12, "metal_dark")
    b.face([(.16 * math.cos(k * math.tau / 12), .16, .16 * math.sin(k * math.tau / 12)) for k in range(12)], [(0, 0)] * 12, "metal_dark")
    for k in range(12):    # отбортовка
        a, c = k * math.tau / 12, (k + 1) * math.tau / 12
        b.face([(r * math.cos(t), .75, r * math.sin(t)) for r, t in ((.205, a), (.205, c), (.22, c), (.22, a))], [(0, 0)] * 4, "paint_green")
    b.solid(-.2, .2, 0, .75, -.2, .2)


@item("props", "well")
def well(b):
    b.box(-.6, .6, -1, .1, -.6, .6, "concrete", skip="y")
    for i in range(5):       # сруб
        y, e = .1 + i * .15, i % 2
        for s in (-1, 1):
            b.box(*((-.56, .56) if e else (-.4, .4)), y, y + .145, s * .45 - .05, s * .45 + .05, "wood_dark")
            b.box(s * .45 - .05, s * .45 + .05, y, y + .145, *((-.4, .4) if e else (-.56, .56)), "wood_dark")
    b.box(-.55, .55, .85, .9, -.55, -.1, "wood_blue")
    b.box(-.55, .55, .85, .9, .3, .55, "wood_blue")
    b.face([(-.4, .55, .4), (.4, .55, .4), (.4, .55, -.4), (-.4, .55, -.4)], [(0, 0), (.8, 0), (.8, .8), (0, .8)], "paint_black")
    for s in (-1, 1):
        b.box(s * .58 - .05, s * .58 + .05, 0, 2.0, -.05, .05, "wood_blue", skip="y")
        b.face([(-s * 0 + s * .6, 1.95, s * .7), (s * .6, 1.95, -s * .7), (s * .6, 2.5, 0)], [(0, 0), (1.4, 0), (.7, .55)], "wood_blue")
        b.face([(s * .59, 1.95, -s * .7), (s * .59, 1.95, s * .7), (s * .59, 2.5, 0)], [(0, 0), (1.4, 0), (.7, .55)], "wood_blue")
    b.tube([(-.6, 1.35, 0), (.6, 1.35, 0)], .09, "wood_light", 10, cap=True)
    b.tube([(.6, 1.35, 0), (.8, 1.35, 0), (.8, 1.05, .05), (1.0, 1.05, .05)], .014, "metal_dark", 5)
    b.tube([(.1, 1.35, .09), (.1, 1.16, .09)], .008, "metal_grey", 4)
    b.tube([(.1, .9, .09), (.1, 1.14, .09)], [.1, .135], "metal_grey", 10, cap=True)
    ang = math.degrees(math.atan2(.6, .8))
    for ry in (0, 180):        # двускатная крыша
        with b.at(y=2.55, ry=ry, rx=ang):
            b.box(-.8, .8, -.03, .0, 0, 1.0, "roof_metal_green", skip="z")
    b.solid(-.6, .6, -.5, .9, -.55, .55)
    b.solid(-.65, .65, .9, 2.5, -.1, .1)


@item("props", "football_goal")
def football_goal(b):
    for s in (-1, 1):
        x = s * 3.72
        b.tube([(x, -1, 0), (x, 2.5, 0)], .06, "paint_white", 10, cap=True)
        b.tube([(x, 2.45, 0), (x, 2.35, -.7), (x, 0, -1.6), (x, -.3, -1.7)], .025, "paint_white", 6)
        b.tube([(x, .05, 0), (x, .05, -1.58)], .025, "paint_white", 6)
        b.solid(x - .06, x + .06, -.5, 2.5, -.06, .06)
        b.solid(x - .03, x + .03, 0, .1, -1.6, 0)
        with b.at(x, 2.4, -.65, rx=-21):
            b.solid(-.03, .03, -2.55, 0, -.03, .03)
    b.tube([(-3.72, 2.5, 0), (3.72, 2.5, 0)], .06, "paint_white", 10, cap=True)
    b.tube([(-3.72, .05, -1.58), (3.72, .05, -1.58)], .025, "paint_white", 6)
    b.solid(-3.78, 3.78, 2.44, 2.56, -.06, .06)


@item("props", "basketball_hoop")
def basketball_hoop(b):
    b.tube([(0, -1, -1.2), (0, 3.1, -1.2)], .07, "paint_blue", 10, cap=True)
    for y, yy in ((2.75, 3.1), (3.05, 3.7)):
        b.tube([(0, y, -1.2), (0, yy, -.03)], .03, "paint_blue", 6)
    b.box(-.9, .9, 2.9, 3.95, -.03, .0, "paint_white")
    for x0, x1, y0, y1 in ((-.9, .9, 2.9, 2.95), (-.9, .9, 3.9, 3.95), (-.9, -.85, 2.95, 3.9), (.85, .9, 2.95, 3.9),
                           (-.3, .3, 3.05, 3.09), (-.3, .3, 3.46, 3.5), (-.3, -.26, 3.09, 3.46), (.26, .3, 3.09, 3.46)):
        b.poly(rect(x0, x1, y0, y1), .004, "paint_red")
    ring = [(.225 * math.sin(i * math.tau / 16), 3.05, .375 + .225 * math.cos(i * math.tau / 16)) for i in range(17)]
    b.tube(ring, .01, "paint_red", 5)
    b.box(-.06, .06, 3.0, 3.06, 0, .155, "paint_red", skip="z")
    b.solid(-.07, .07, -.5, 3.1, -1.27, -1.13)
    b.solid(-.9, .9, 2.9, 3.95, -.04, 0)


@item("props", "horizontal_bars")
def horizontal_bars(b):
    hs = (2.4, 2.1, 1.6)
    for i, x in enumerate((-2.1, -.7, .7, 2.1)):
        h = max(hs[max(i - 1, 0)], hs[min(i, 2)])
        b.tube([(x, -1, 0), (x, h + .06, 0)], .04, "paint_blue", 8, cap=True)
        b.solid(x - .04, x + .04, -.5, h + .06, -.04, .04)
        if i < 3:
            b.tube([(x, hs[i], 0), (x + 1.4, hs[i], 0)], .017, "paint_yellow", 8)
            b.solid(x, x + 1.4, hs[i] - .02, hs[i] + .02, -.02, .02)


# ---------------------------------------------------------------- деревья

def rnd_dir(rng):
    z, a = rng.uniform(-1, 1), rng.uniform(0, math.tau)
    r = math.sqrt(1 - z * z)
    return V((r * math.cos(a), z, r * math.sin(a)))


def scatter(b, rng, c, rad, n, size, mat, center, inner=.55, flat=.38):
    """n карточек в оболочке эллипсоида (c, rad), развёрнутых примерно наружу."""
    c = V(c)
    for _ in range(n):
        d = rnd_dir(rng)
        r = rng.uniform(inner, 1) if rng.random() > .12 else rng.uniform(1, 1.22)   # часть веток торчит наружу
        p = c + V((d.x * rad[0], d.y * rad[1], d.z * rad[2])) * r
        s = size * rng.uniform(.8, 1.2)
        b.card(p, d * (1 - flat) + rnd_dir(rng) * flat * 1.4, rnd_dir(rng), s, s, mat, center, .9, lobe=c)


def limb3(b, rng, a, c, r0, r1, n, seg=4, sag=.12):
    """Изогнутая ветка от a к c; сначала идёт круче вверх."""
    a, c = V(a), V(c)
    L = (c - a).length
    bend = rnd_dir(rng) * L * .06 + V((0, L * sag, 0))
    pts = [a.lerp(c, t / seg) + bend * math.sin(math.pi * t / seg) for t in range(seg + 1)]
    b.tube(pts, [r0 + (r1 - r0) * t / seg for t in range(seg + 1)], "bark", n)
    return pts


# h — высота, fork — высота развилки, r — радиус ствола, R — радиус кроны, lobes, cards, size карточки
TREES = {
    "tree_apricot": dict(h=4.8, fork=1.0, r=.13, R=2.2, lobes=10, cards=1150, size=.82, lobe=.44, seed=21),
    "tree_walnut": dict(h=9.0, fork=2.1, r=.24, R=4.0, lobes=14, cards=1150, size=1.45, lobe=.38, seed=22),
    "tree_acacia": dict(h=10.5, fork=3.4, r=.18, R=2.9, lobes=13, cards=1050, size=1.2, lobe=.40, seed=23),
    "tree_cherry": dict(h=3.9, fork=.8, r=.09, R=1.6, lobes=9, cards=900, size=.66, lobe=.46, seed=24),
}


@item("vegetation", *TREES)
def tree(b, name):
    p = TREES[name]
    rng = random.Random(p["seed"])
    h, fork, r, R = p["h"], p["fork"], p["r"], p["R"]
    mat = "leaves_" + name.split("_")[1]
    bot = fork + (h - fork) * .12
    cy, ry = (h + bot) / 2, (h - bot) / 2
    cen = V((0, cy - ry * .25, 0))
    lean = V((rng.uniform(-.06, .06) * h, 0, rng.uniform(-.06, .06) * h))
    top = V((lean.x, h * .8, lean.z))
    b.tube([(0, -1, 0), (0, 0, 0), (0, .25, 0), (lean.x * .15, fork * .6, lean.z * .2), (lean.x * .35, fork, lean.z * .3),
            lean * .6 + V((0, (fork + h * .8) / 2, 0)), top],
           [r * 1.5, r * 1.45, r * 1.1, r, r * .92, r * .5, r * .12], "bark", 8)
    n, Lr = p["lobes"], p["lobe"]
    for i in range(n):      # доли кроны: спираль по эллипсоиду, снизу вверх
        t = (i + .5) / n
        y = -.66 + 1.35 * t
        a = i * 2.39996 + rng.uniform(-.3, .3)
        if i == n - 1:
            y = 1.05     # макушка
        q = math.sqrt(max(0, 1 - min(1, abs(y)) ** 2)) * (1 - Lr * .75)
        k = rng.uniform(.85, 1.12)
        c = V((math.cos(a) * R * q * k + lean.x * .6, cy + y * ry * (1 - Lr * .55), math.sin(a) * R * q * k + lean.z * .6))
        s = rng.uniform(.88, 1.15)
        rad = (R * Lr * s * 1.12, ry * Lr * s * (.95 if ry < R * 1.2 else .72), R * Lr * s * 1.12)
        y0 = min(fork + (h * .72 - fork) * max(0, t - .15) * .8, c.y - .2)
        f = min(1, max(0, (y0 - fork) / (h * .8 - fork)))
        br = r * (.55 - .3 * t)
        pts = limb3(b, rng, (lean.x * (.35 + .5 * f), y0, lean.z * (.3 + .5 * f)), c, br, br * .35, 5)
        for _ in range(3):
            e = c + V([d * m * .8 for d, m in zip(rnd_dir(rng), rad)])
            limb3(b, rng, pts[rng.choice((2, 3))], e, br * .4, br * .12, 3, 2)
        scatter(b, rng, c, rad, p["cards"] // n, p["size"], mat, cen)
    b.solid(-r, r, -.5, max(fork, 2.2), -r, r)


@item("vegetation", "tree_poplar")
def tree_poplar(b):
    """Пирамидальный тополь, 16 м."""
    rng = random.Random(25)
    h = 16.0
    b.tube([(0, -1, 0), (0, 0, 0), (0, .4, 0), (.05, 4, .03), (-.04, 9, .05), (0, 15, 0)], [.38, .36, .27, .22, .13, .02], "bark", 8)
    n = 20
    for i in range(n):
        t = i / (n - 1)
        y = 1.9 + 13 * t
        R = 1.45 * min(1, .45 + t * 2.2) * (1 - t ** 2.6) + .28
        a = i * 2.39996
        c = V((math.cos(a) * R * .28, y, math.sin(a) * R * .28))
        for k in range(2):
            a2 = a + k * 2.6
            e = V((math.cos(a2) * R * .75, y + .9, math.sin(a2) * R * .75))
            limb3(b, rng, (0, max(1.2, y - 1.1), 0), e, .05 * (1.2 - t), .012, 4, 3, .0)
        for _ in range(56):
            d = rnd_dir(rng)
            q = rng.uniform(.6, 1)
            p = c + V((d.x * R * .8 * q, d.y * .95 * q, d.z * R * .8 * q))
            s = 1.0 * rng.uniform(.75, 1.15)
            b.card(p, V((d.x, d.y * .3, d.z)) * .6 + rnd_dir(rng) * .55, V((0, 1, 0)) + rnd_dir(rng) * .5, s, s * 1.2, "leaves_poplar",
                   (0, y - 1.5, 0), .9, lobe=c)
    b.solid(-.24, .24, -.5, 2.6, -.24, .24)


@item("vegetation", "tree_spruce", "tree_spruce_blue")
def tree_spruce(b, name):
    """Ель у школы, 9 м: ярусы лап «домиком»."""
    leaf = "leaves_spruce_blue" if name.endswith("blue") else "leaves_spruce"
    rng = random.Random(26)
    h = 9.0
    b.tube([(0, -1, 0), (0, 0, 0), (0, .3, 0), (0, h * .97, 0)], [.2, .19, .15, .015], "bark", 7)
    tiers = 27
    for i in range(tiers):
        t = i / (tiers - 1)
        y_t = .6 + (h - 1.0) * t ** .8
        L = 2.15 * (1 - t) ** .85 + .3
        n = max(5, round(13 * (1 - t) + 4))
        for k in range(n):
            a = (k + rng.uniform(-.3, .3)) * math.tau / n + i * 1.1
            y = y_t + rng.uniform(-.2, .2) * (1.1 - t)
            ln = L * rng.uniform(.82, 1.12)
            out, side = V((math.cos(a), 0, math.sin(a))), V((-math.sin(a), 0, math.cos(a)))
            rise = .5 * t - .36 + rng.uniform(-.1, .1)     # внизу лапы опущены, вверху приподняты
            w = ln * .44 + .08
            base, mid, tip = V((0, y, 0)), V((0, y, 0)) + out * ln * .55 + V((0, rise * ln * .6, 0)), None
            tip = V((0, y, 0)) + out * ln + V((0, rise * ln * .85, 0))
            for s in (-1, 1):
                sd = side * s * w + V((0, -w * .62, 0))
                for p, q, v0, v1 in ((base, mid, 0, .55), (mid, tip, .55, 1)):
                    ps = [p, q, q + sd, p + sd]
                    uv = [(.5, v0), (.5, v1), (.5 + s * .5, v1), (.5 + s * .5, v0)]
                    ns = [(out * .8 + V((0, .75, 0)) + side * s * .25 * m) for m in (0, 0, 1, 1)]
                    if (ps[1] - ps[0]).cross(ps[2] - ps[0]).y < 0:
                        ps, uv, ns = ps[::-1], uv[::-1], ns[::-1]
                    b.face(ps, uv, leaf, ns)
    for k in range(3):
        a = k * math.pi / 3
        b.card((0, h - .35, 0), (math.cos(a), 0, math.sin(a)), (0, 1, 0), .5, .9, leaf, (0, h - 2, 0))
    b.solid(-.16, .16, -.5, 2.2, -.16, .16)


# ---------------------------------------------------------------- кусты, цветы, трава

@item("vegetation", "bush_a")
def bush_a(b):
    rng = random.Random(31)
    for i in range(6):
        a = i * math.tau / 6
        limb3(b, rng, (0, -.2, 0), (math.cos(a) * .45, .9, math.sin(a) * .45), .018, .006, 3, 2)
    for c, r, n in (((0, .65, 0), (.65, .6, .6), 90), ((.4, .5, .15), (.42, .45, .42), 50), ((-.35, .5, -.25), (.45, .48, .42), 50),
                    ((-.1, .45, .4), (.42, .42, .4), 50)):
        scatter(b, rng, c, r, n, .5, "leaves_bush", (0, .2, 0))


@item("vegetation", "bush_lilac")
def bush_lilac(b):
    rng = random.Random(32)
    for i in range(9):
        a = i * 2.4
        q = .35 + .5 * (i % 3) / 2
        limb3(b, rng, (math.cos(a) * .12, -.3, math.sin(a) * .12), (math.cos(a) * q, 2.0 + .3 * (i % 2), math.sin(a) * q), .03, .01, 4, 3)
    for i in range(8):
        a = i * 2.39996
        q = .62 if i < 6 else .2
        y = (.75, 1.25, 1.7)[i % 3] if i < 6 else 2.15
        scatter(b, rng, (math.cos(a) * q, y, math.sin(a) * q), (.62, .58, .62), 56, .62, "leaves_lilac", (0, .9, 0))


@item("vegetation", "grapevine")
def grapevine(b):
    """Виноград на перголе 3x2.5 м: центр в начале координат, проход вдоль Z."""
    rng = random.Random(33)
    X, Z, H, M = 1.5, 1.25, 2.3, "metal_dark"
    for sx in (-1, 1):
        for sz in (-1, 1):
            x, z = sx * (X - .05), sz * (Z - .05)
            b.tube([(x, -1, z), (x, H, z)], .025, M, 6, cap=True)
            b.solid(x - .04, x + .04, -.5, H, z - .04, z + .04)
            limb3(b, rng, (x * .96, -.1, z * .8), (x * .9, H, z * .55), .028, .014, 5, 4, .0)
        b.tube([(sx * (X - .05), H, -Z), (sx * (X - .05), H, Z)], .02, M, 5)
    for i in range(6):
        z = -Z + .1 + i * (2 * Z - .2) / 5
        b.tube([(-X, H + .02, z), (X, H + .02, z)], .012, M, 4)
    for _ in range(330):       # навес
        p = V((rng.uniform(-X, X), H + .1 + rng.uniform(-.14, .16), rng.uniform(-Z, Z)))
        s = rng.uniform(.5, .8)
        b.card(p, V((0, 1, 0)) + rnd_dir(rng) * .75, rnd_dir(rng), s, s, "leaves_grape", (p.x * .5, H - 1.6, p.z * .5))
    for _ in range(190):       # боковые стенки, снизу реже
        s = rng.choice((-1, 1))
        y = .25 + 2.1 * rng.random() ** .7
        p = V((s * (X + rng.uniform(-.1, .1)), y, rng.uniform(-Z, Z)))
        b.card(p, V((s, .2, 0)) + rnd_dir(rng) * .6, V((0, 1, 0)) + rnd_dir(rng) * .6, *[rng.uniform(.45, .7)] * 2, "leaves_grape", (0, y - .3, p.z * .6))
    for _ in range(26):        # гроздья
        x, z, y = rng.uniform(-1.3, 1.3), rng.uniform(-1.1, 1.1), H - .08
        b.tube([(x, y, z), (x, y - .05, z), (x, y - .2, z)], [.02, .05, .008], "grape_berries", 6)


COLORS["grape_berries"] = (.09, .05, .14)


def tuft(b, w, h, mat, n, c=(0, 0, 0), lean=0.0, rot=0.0, cup=.25):
    """n вертикальных карточек крестом, обе стороны отдельными гранями (сдвиг 3 мм):
    нормали смотрят вверх, поэтому освещение верно и с cull_back, и с двусторонним материалом."""
    for i in range(n):
        a = rot + i * math.pi / n
        x, d = V((math.cos(a), 0, math.sin(a))), V((-math.sin(a), 0, math.cos(a)))
        for s in (1, -1):
            o = V(c) + d * .003 * s
            pts = [o - x * w / 2, o + x * w / 2, o + x * w / 2 + V((0, h, 0)) + d * lean, o - x * w / 2 + V((0, h, 0)) + d * lean]
            uv = [(0, 0), (1, 0), (1, 1), (0, 1)]
            ns = [V((0, 1, 0)) + x * k * cup for k in (-1, 1, 1, -1)]
            nn = (pts[1] - pts[0]).cross(pts[2] - pts[0])
            if nn.dot(d * s) < 0:
                pts, uv, ns = pts[::-1], uv[::-1], ns[::-1]
            b.face(pts, uv, mat, ns)


@item("vegetation", "grass_clump")
def grass_clump(b):
    tuft(b, .55, .38, "grass_clump", 3, (0, -.03, 0), .05)


@item("vegetation", "weeds_tall")
def weeds_tall(b):
    tuft(b, 1.0, 1.15, "weeds", 3, (0, -.05, 0), .08)
    tuft(b, .8, .8, "weeds", 2, (.25, -.05, .2), .1, .5)


@item("vegetation", "flowers_bed")
def flowers_bed(b):
    rng = random.Random(34)
    for s in (-1, 1):          # бордюр из кирпича, поставленного наискось
        for i in range(16):
            with b.at(x=-.94 + i * .125, z=s * .3, rz=28):
                b.box(-.05, .05, -.12, .1, -.03, .03, "brick_white", skip="y")
    for row, z in enumerate((-.17, 0, .17)):
        for i in range(5):
            tuft(b, .5, .5, "flowers", 2, (-.8 + i * .4 + rng.uniform(-.05, .05), -.03, z + rng.uniform(-.03, .03)), .04, rng.uniform(-.5, .5))


@item("vegetation", "flowers_clump")
def flowers_clump(b):
    tuft(b, .55, .52, "flowers", 3, (0, -.03, 0), .05)


@item("vegetation", "iris_clump")
def iris_clump(b):
    tuft(b, .75, .72, "iris", 3, (0, -.03, 0), .06)
    tuft(b, .5, .5, "iris", 2, (.16, -.03, .12), .16, .5)


def main():
    names = sys.argv[1:] or list(ITEMS)
    for n in names:
        folder, fn = ITEMS[n]
        bpy.ops.wm.read_factory_settings(use_empty=True)
        b = Mesh()
        fn(b, n) if fn.__code__.co_argcount > 1 else fn(b)
        b.build(n)
        (ROOT / folder).mkdir(parents=True, exist_ok=True)
        bpy.ops.export_scene.gltf(filepath=str(ROOT / folder / f"{n}.glb"), export_format="GLB", export_yup=True, export_apply=True,
                                  export_cameras=False, export_lights=False, export_animations=False, export_image_format="NONE")


if __name__ == "__main__":
    main()
