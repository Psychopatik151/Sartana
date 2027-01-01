"""Генератор домов и хозпостроек улицы (Blender bpy, без GUI).

Запуск:  python3 build_houses.py street_buildings.json [--r16 карта.r16] [--only id,id] [--no-far]
         python3 build_houses.py buildings.json --pack     (сжать исходный JSON)
Контуры реальные (OSM/Overture), облик фасадов УСЛОВНЫЙ: выбирается по хешу id.
План: X = X Godot, Y = -Z Godot, H вверх (то есть сразу оси Blender). UV в метрах.
"""
import bpy, json, sys, os, math, random, hashlib, re
import numpy as np, shapely
from shapely.geometry import Polygon, LineString, box
from shapely.ops import unary_union
from shapely.geometry.polygon import orient

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '../../assets/models/houses')
R16 = 'raw_data/height_street.r16'
SCHOOL = 'w449497050'
PUBLIC = {'w775752694', 'w775752655', 'w335597550', 'w335598119'}
MUSEUM = 'w956564021'
KINDER = 'w335597551'
FAR_ORIGIN = (350.0, 250.0)
PAL = dict(plaster_white='d9d6cc', plaster_cream='d8c9a3', plaster_yellow='d3b268', plaster_blue='9fb6c4',
    plaster_green='a9bd9b', plaster_pink='d3a899', brick_red='93503d', brick_white='c4beb0', plinth_grey='85827c',
    concrete='9b9890', brick_cream='cfc1a3', slate='8b8c88', roof_metal_red='84392f', roof_metal_green='3f5f4a', roof_metal_brown='5b4034',
    roof_bitumen='47464a', wood_dark='56402f', wood_light='a5835a', wood_green='4f7357', wood_blue='4c7796',
    paint_white='ecebe6', paint_blue='3f74a3', paint_green='48785a', metal_grey='8d9194', metal_dark='3a3d40',
    metal_blue='35597f', metal_green='39604a', metal_brown='5b4234', glass='26323a')


# ---------- сетка ----------
class M:
    """Накопитель граней: у каждой грани свои вершины, материал и UV."""
    def __init__(s): s.v, s.f, s.m, s.uv, s.mats = [], [], [], [], []
    def face(s, mat, pts, uvs=None):
        i = len(s.v); s.v += pts; s.f.append(list(range(i, i + len(pts))))
        if mat not in s.mats: s.mats.append(mat)
        s.m.append(s.mats.index(mat)); s.uv += uvs or [(0, 0)] * len(pts)
    def tris(s): return sum(len(f) - 2 for f in s.f)
    def obj(s, name, visible=True):
        me = bpy.data.meshes.new(name); me.from_pydata(s.v, [], s.f)
        if visible:
            for n in s.mats: me.materials.append(material(n))
            me.polygons.foreach_set('material_index', s.m)
            me.uv_layers.new(name='UVMap').data.foreach_set('uv', [c for p in s.uv for c in p])
        me.update(); o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o); return o


def material(n):
    m = bpy.data.materials.get(n)
    if not m:
        m = bpy.data.materials.new(n); m.use_nodes = True
        c = [(int(PAL[n][i:i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4)] + [1]
        p = next(x for x in m.node_tree.nodes if x.type == 'BSDF_PRINCIPLED')
        p.inputs['Base Color'].default_value = c
        p.inputs['Roughness'].default_value = .15 if n == 'glass' else .85
        m.diffuse_color = c; m.use_backface_culling = True
    return m


class E:
    """Сторона здания: u вдоль, o наружу, h вверх (контур обходится против часовой стрелки)."""
    def __init__(s, a, b):
        s.a = a; s.L = math.dist(a, b); s.t = ((b[0] - a[0]) / s.L, (b[1] - a[1]) / s.L); s.n = (s.t[1], -s.t[0])
        s.b = b; s.open = []; s.busy = []
    def P(s, u, o, h): return (s.a[0] + s.t[0] * u + s.n[0] * o, s.a[1] + s.t[1] * u + s.n[1] * o, h)
    def quad(s, m, mat, u0, u1, h0, h1, o=0):
        q = [(u0, h0), (u1, h0), (u1, h1), (u0, h1)]; m.face(mat, [s.P(u, o, h) for u, h in q], q)
    def box(s, m, mat, u0, u1, o0, o1, h0, h1, skip='b'):
        """skip: f перед, k зад, l/r бока, t верх, b низ."""
        P = s.P
        def g(k, pts, uv):
            if k not in skip: m.face(mat, [P(*p) for p in pts], uv)
        g('f', [(u0, o1, h0), (u1, o1, h0), (u1, o1, h1), (u0, o1, h1)], [(u0, h0), (u1, h0), (u1, h1), (u0, h1)])
        g('k', [(u0, o0, h0), (u0, o0, h1), (u1, o0, h1), (u1, o0, h0)], [(u0, h0), (u0, h1), (u1, h1), (u1, h0)])
        g('l', [(u0, o0, h0), (u0, o1, h0), (u0, o1, h1), (u0, o0, h1)], [(o0, h0), (o1, h0), (o1, h1), (o0, h1)])
        g('r', [(u1, o0, h0), (u1, o0, h1), (u1, o1, h1), (u1, o1, h0)], [(o0, h0), (o0, h1), (o1, h1), (o1, h0)])
        g('t', [(u0, o0, h1), (u0, o1, h1), (u1, o1, h1), (u1, o0, h1)], [(u0, o0), (u0, o1), (u1, o1), (u1, o0)])
        g('b', [(u0, o0, h0), (u1, o0, h0), (u1, o1, h0), (u0, o1, h0)], [(u0, o0), (u1, o0), (u1, o1), (u0, o1)])


def sub(p, q): return (p[0] - q[0], p[1] - q[1])


# ---------- контур ----------
def rectify(P, tol=.5):
    """Контур почти прямоугольный: сшиваем близкие координаты, убираем мелкие уступы."""
    P = [(x, -z) for x, z in P]; n = len(P)
    def snap(ax):
        w = {}
        for i in range(n):
            d = (abs(P[i][0] - P[i - 1][0]), abs(P[i][1] - P[i - 1][1]))
            if d[ax] <= d[1 - ax]:
                for p in (P[i], P[i - 1]): w[p[ax]] = w.get(p[ax], 0) + d[1 - ax]
        for p in P: w.setdefault(p[ax], .01)
        out, grp = {}, []
        for v in sorted(w) + [1e9]:
            if grp and v - grp[0] > tol:
                c = sum(g * w[g] for g in grp) / sum(w[g] for g in grp)
                for g in grp: out[g] = round(c, 3)
                grp = []
            grp.append(v)
        return out
    X, Y = snap(0), snap(1); Q = [(X[x], Y[y]) for x, y in P]; done = False
    while not done:
        done = True
        for i in range(len(Q)):
            a, b, c = Q[i - 1], Q[i], Q[(i + 1) % len(Q)]
            if b == a or abs((b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])) < 1e-9:
                Q.pop(i); done = False; break
    pg = Polygon(Q)
    bad = any(Q[i][0] != Q[i - 1][0] and Q[i][1] != Q[i - 1][1] for i in range(len(Q)))
    assert pg.is_valid and not bad, 'контур не прямоугольный'
    return list(orient(pg).exterior.coords)[:-1]


def offset(Q, d):
    """Смещение прямоугольного контура наружу на d, порядок вершин сохраняется."""
    r = []
    for i in range(len(Q)):
        e, g = E(Q[i - 1], Q[i]), E(Q[i], Q[(i + 1) % len(Q)])
        r.append((Q[i][0] + d * (e.n[0] + g.n[0]), Q[i][1] + d * (e.n[1] + g.n[1])))
    return r


def max_rects(Q):
    pg = Polygon(Q).buffer(1e-4, join_style='mitre'); xs, ys = sorted({p[0] for p in Q}), sorted({p[1] for p in Q})
    c = [(a, b, x, y) for a in xs for x in xs if x > a for b in ys for y in ys if y > b and pg.contains(box(a, b, x, y))]
    r = [k for k in c if not any(o != k and o[0] <= k[0] and o[1] <= k[1] and o[2] >= k[2] and o[3] >= k[3] for o in c)]
    return sorted(r, key=lambda k: -(k[2] - k[0]) * (k[3] - k[1]))


# ---------- крыша ----------
def clip(poly, a, b, c):
    """Часть выпуклого многоугольника, где a*x+b*y+c > 0."""
    r = []
    for i in range(len(poly)):
        p, q = poly[i - 1], poly[i]; f, g = a * p[0] + b * p[1] + c, a * q[0] + b * q[1] + c
        if (f > 0) != (g > 0): k = f / (f - g); r.append((p[0] + k * (q[0] - p[0]), p[1] + k * (q[1] - p[1])))
        if g > 0: r.append(q)
    return r


class Roof:
    """Крыша над прямоугольным контуром: верхняя огибающая вальмовых/двускатных крыш вписанных прямоугольников
    (для вальмы это точный straight skeleton). kind: hip | gable | mono."""
    def __init__(s, Q, over, tan, wall_top, kind, th=.14, rise=None):
        s.Q, s.O = Q, offset(Q, over); s.tan, s.th = tan, th; s.base = wall_top + th - tan * over
        R = max_rects(s.O); s.rects = R; fs = []; edge = Polygon(s.O).exterior.buffer(1e-3)
        for k, (x0, y0, x1, y1) in enumerate(R):
            w, h = x1 - x0, y1 - y0; m = min(w, h) / 2; lx = w >= h
            S, N, W, O_ = (0, 1, -y0), (0, -1, y1), (1, 0, -x0), (-1, 0, x1)
            if kind == 'mono':   # одна плоскость на весь контур
                if k == 0: fs.append((k, s.O, rise or (S if lx else W)))
            # фронтон допустим, только если оба торца лежат на наружном контуре, иначе вальма
            elif kind == 'gable' and all(edge.covers(LineString(l)) for l in ([[(x, y0), (x, y1)] for x in (x0, x1)] if lx else [[(x0, y), (x1, y)] for y in (y0, y1)])):
                if lx: ym = y0 + m; fs += [(k, [(x0, y0), (x1, y0), (x1, ym), (x0, ym)], S), (k, [(x0, ym), (x1, ym), (x1, y1), (x0, y1)], N)]
                else: xm = x0 + m; fs += [(k, [(x0, y0), (xm, y0), (xm, y1), (x0, y1)], W), (k, [(xm, y0), (x1, y0), (x1, y1), (xm, y1)], O_)]
            else:
                a, b = ((x0 + m, y0 + m), (x1 - m, y0 + m)) if lx else ((x0 + m, y0 + m), (x0 + m, y1 - m))
                A, B, C, D = (x0, y0), (x1, y0), (x1, y1), (x0, y1)
                fs += [(k, [A, B, b, a], S), (k, [C, D, a, b], N), (k, [D, A, a], W), (k, [B, C, b], O_)] if lx else \
                      [(k, [A, B, a], S), (k, [C, D, b], N), (k, [D, A, a, b], W), (k, [B, C, b, a], O_)]
        vis = {}
        for k, poly, pl in fs:
            g = Polygon(poly)
            for k2, p2, q in fs:
                if k2 == k: continue
                e = 1e-6 if k2 < k else -1e-6
                c = clip(p2, q[0] - pl[0], q[1] - pl[1], q[2] - pl[2] + e)
                if len(c) > 2: g = g.difference(Polygon(c).buffer(1e-7, join_style='mitre'))
            if g.area > 1e-3: vis.setdefault(tuple(round(v, 4) for v in pl), []).append(g)
        s.F = []
        for pl, gs in vis.items():
            u = unary_union([g.buffer(1e-5, join_style='mitre') for g in gs]).buffer(-1e-5, join_style='mitre')
            u = u.buffer(-3e-4, join_style='mitre').buffer(3e-4, join_style='mitre')   # убрать иглы нулевой ширины
            for g in getattr(u, 'geoms', [u]):
                g = orient(Polygon(g.exterior).simplify(1e-4))
                if g.area > .01: s.F.append((g, pl))
        s.top = max(s.H(pl, p) for g, pl in s.F for p in g.exterior.coords)
    def H(s, pl, p): return s.base + s.tan * (pl[0] * p[0] + pl[1] * p[1] + pl[2])
    def at(s, p):
        return max((s.H(pl, p) for g, pl in s.F if g.buffer(1e-3).covers(shapely.Point(p))), default=s.base)
    def profile(s, e):
        """Ломаная высоты верха крыши вдоль стороны e."""
        a, b = e.P(.002, -.002, 0)[:2], e.P(e.L - .002, -.002, 0)[:2]; r = []
        for g, pl in s.F:
            i = LineString([a, b]).intersection(g)
            for l in getattr(i, 'geoms', [i]):
                if l.length > .005:
                    for p in (l.coords[0], l.coords[-1]):
                        u = (p[0] - e.a[0]) * e.t[0] + (p[1] - e.a[1]) * e.t[1]
                        r.append((0 if u < .01 else e.L if u > e.L - .01 else u, s.H(pl, p)))
        r.sort(); o = []
        for u, h in r:
            if o and abs(u - o[-1][0]) < .01 and abs(h - o[-1][1]) < .01: continue
            if len(o) > 1:   # убрать точку, лежащую на прямой между соседями
                (a, x), (b, y) = o[-2:]
                if abs((b - a) * (h - x) - (y - x) * (u - a)) < .005 * math.hypot(u - a, h - x): o.pop()
            o.append((u, h))
        return o
    def build(s, m, mat, fascia, soffit='wood_light', caps=True, far=False):
        k = math.hypot(1, s.tan)
        for g, pl in s.F:
            p = list(g.exterior.coords)[:-1]
            m.face(mat, [(*q, s.H(pl, q)) for q in p],
                   [(q[0] * pl[1] - q[1] * pl[0], (pl[0] * q[0] + pl[1] * q[1] + pl[2]) * k) for q in p])
        n = len(s.O); lip = .045
        for i in range(n):
            e = E(s.O[i], s.O[(i + 1) % n]); pr = s.profile(e)
            for (u0, h0), (u1, h1) in zip(pr, pr[1:]):
                if u1 - u0 < .02: continue
                for mt, d0, d1 in ([(fascia, s.th, 0)] if far else [(mat, lip, 0), (fascia, s.th, lip)]):
                    q = [(u0, h0 - d0), (u1, h1 - d0), (u1, h1 - d1), (u0, h0 - d1)]
                    m.face(mt, [e.P(u, 0, h) for u, h in q], q)
            if far: continue
            tr = Polygon([s.O[i], s.O[(i + 1) % n], s.Q[(i + 1) % n], s.Q[i]])
            for g, pl in s.F:
                x = tr.intersection(g)
                for y in getattr(x, 'geoms', [x]):
                    if y.geom_type == 'Polygon' and y.area > .003:
                        p = list(orient(y, -1).exterior.coords)[:-1]
                        m.face(soffit, [(*q, s.H(pl, q) - s.th) for q in p], p)
        if caps and not far:   # коньковые накладки на выпуклых рёбрах
            for i, (g, a) in enumerate(s.F):
                for h, b in s.F[:i]:
                    x = g.buffer(2e-4).intersection(h.boundary)
                    for l in getattr(x, 'geoms', [x]):
                        if l.geom_type != 'LineString' or l.length < .3: continue
                        C = list(l.coords); p, q = max(zip(C, C[1:]), key=lambda s: math.dist(*s))
                        if math.dist(p, q) < .3: continue
                        for pl, ot in ((a, b), (b, a)):
                            d = (q[0] - p[0], q[1] - p[1]); L = math.hypot(*d); nn = (-d[1] / L, d[0] / L)
                            if nn[0] * (pl[0] - ot[0]) + nn[1] * (pl[1] - ot[1]) > 0: nn = (-nn[0], -nn[1])
                            # ребро выпуклое, если внутрь своей грани своя плоскость ниже чужой
                            t = ((p[0] + q[0]) / 2 + nn[0] * .05, (p[1] + q[1]) / 2 + nn[1] * .05)
                            if not (g if pl is a else h).buffer(1e-3).covers(shapely.Point(t)): continue
                            z = [(p, .05, 0), (q, .05, 0), (q, .01, .13), (p, .01, .13)]
                            v = [(x[0] + nn[0] * w, x[1] + nn[1] * w) for x, _, w in z]
                            pts = [(*c, s.H(pl, c) + up) for c, (_, up, _) in zip(v, z)]; uv = [(0, 0), (L, 0), (L, .13), (0, .13)]
                            if (v[1][0] - v[0][0]) * (v[2][1] - v[0][1]) - (v[1][1] - v[0][1]) * (v[2][0] - v[0][0]) < 0: pts, uv = pts[::-1], uv[::-1]
                            m.face(mat, pts, uv)


# ---------- детали ----------
def walls(m, es, mat, h0, roof=None, top=None, gable=None):
    """Стены с вырезами под окна; под двускатной крышей добавляется фронтон."""
    for e in es:
        pr = [(u, h - roof.th) for u, h in roof.profile(e)] if roof else [(0, top), (e.L, top)]
        hm = min(h for _, h in pr); us = sorted({0, e.L, *[o[0] for o in e.open], *[o[1] for o in e.open]})
        for a, b in zip(us, us[1:]):
            if b - a < 1e-4: continue
            h = h0
            for o in sorted((o for o in e.open if o[0] < b - 1e-4 and o[1] > a + 1e-4), key=lambda o: o[2]):
                if o[2] > h + 1e-4: e.quad(m, mat, a, b, h, o[2])
                h = o[3]
            e.quad(m, mat, a, b, h, hm)
        if max(h for _, h in pr) > hm + .02:
            for (u0, a), (u1, b) in zip(pr, pr[1:]):
                q = [(u0, hm), (u1, hm)] + [(u, h) for u, h in ((u1, b), (u0, a)) if h > hm + .002]
                if u1 - u0 > .01 and len(q) > 2: m.face(gable or mat, [e.P(u, 0, h) for u, h in q], q)


def plinth(m, Q, f, mat='plinth_grey', d=.05):
    O = offset(Q, d)
    for i in range(len(Q)):
        j = (i + 1) % len(Q); e = E(O[i], O[j]); e.quad(m, mat, 0, e.L, -1, f)
        m.face(mat, [(*O[i], f), (*O[j], f), (*Q[j], f), (*Q[i], f)], [O[i], O[j], Q[j], Q[i]])


def reveal(m, e, mat, u0, u1, h0, h1, r, bottom=True):
    e.open.append((u0, u1, h0, h1)); P = e.P
    F = [[(u0, 0, h0), (u0, -r, h0), (u0, -r, h1), (u0, 0, h1)], [(u1, -r, h0), (u1, 0, h0), (u1, 0, h1), (u1, -r, h1)],
         [(u0, -r, h1), (u1, -r, h1), (u1, 0, h1), (u0, 0, h1)]]
    if bottom: F.append([(u0, 0, h0), (u1, 0, h0), (u1, -r, h0), (u0, -r, h0)])
    for f in F: m.face(mat, [P(*p) for p in f], [(p[1] + p[0], p[2]) for p in f])


def frame(m, e, mat, u0, u1, h0, h1, o, w=.07, d=.05, bottom=True):
    """Рамка: лицевые грани и внутренние торцы."""
    a, b, c, g = u0 + w, u1 - w, h0 + w, h1 - w
    if not bottom: h0 = c
    e.quad(m, mat, u0, a, h0, h1, o); e.quad(m, mat, b, u1, h0, h1, o); e.quad(m, mat, a, b, g, h1, o)
    if bottom: e.quad(m, mat, a, b, h0, c, o)
    for f in ([(a, o, c), (a, o - d, c), (a, o - d, g), (a, o, g)], [(b, o - d, c), (b, o, c), (b, o, g), (b, o - d, g)],
              [(a, o, c), (b, o, c), (b, o - d, c), (a, o - d, c)])[:3 if bottom else 2]:
        m.face(mat, [e.P(*p) for p in f], [(p[0], p[2]) for p in f])


def window(m, e, uc, w, h0, hh, wall, st):
    """st: fr материал рамы, kind T|2|1|lite, trim материал наличника, shut ставни, header козырёк наличника."""
    u0, u1, h1, r = uc - w / 2, uc + w / 2, h0 + hh, .13; fr = st.get('fr', 'paint_white'); k = st.get('kind', '2')
    reveal(m, e, wall, u0, u1, h0, h1, r); e.quad(m, 'glass', u0, u1, h0, h1, -r)
    if k == 'lite':
        o = -r + .03; W = .07
        for a in ((u0, u0 + W, h0, h1), (u1 - W, u1, h0, h1), (u0 + W, u1 - W, h0, h0 + W), (u0 + W, u1 - W, h1 - W, h1)): e.quad(m, fr, *a, o)
        for i in range(1, st.get('n', 2)): c = u0 + w * i / st.get('n', 2); e.quad(m, fr, c - .035, c + .035, h0 + W, h1 - W, o)
    else:
        o = -r + .05; frame(m, e, fr, u0, u1, h0, h1, o)
        tr = h0 + hh * .7 if k == 'T' else h1
        if k == 'T': e.box(m, fr, u0 + .07, u1 - .07, -r, o, tr - .03, tr + .03, 'klr')
        if k in 'T2': c = uc + (w * .12 if st.get('asym') else 0); e.box(m, fr, c - .035, c + .035, -r, o + .01, h0 + .07, tr - (.03 if k == 'T' else .07), 'kbt')
    e.box(m, st.get('sill', 'metal_grey'), u0 - .05, u1 + .05, 0, .07, h0 - .035, h0 + .005, '')
    t = st.get('trim')
    if t:
        q = .11
        for a in ((u0 - q, u0, h0, h1 + q), (u1, u1 + q, h0, h1 + q), (u0, u1, h1, h1 + q)): e.box(m, t, a[0], a[1], 0, .035, a[2], a[3], 'k' if a[2] == h0 else 'klr')
        e.box(m, t, u0 - q, u1 + q, 0, .035, h0 - .2, h0 - .035, 'kt')
        if st.get('header'): e.box(m, t, u0 - q - .06, u1 + q + .06, 0, .1, h1 + q, h1 + q + .07, 'k')
    if st.get('shut'):
        q = .11 if t else .02; sw = w / 2 - .04
        for a in (u0 - q - sw, u1 + q):
            e.box(m, st['shut'], a, a + sw, 0, .04, h0, h1, 'k')
            e.box(m, st['shut'], a + .08, a + sw - .08, .04, .055, h0 + .1, h0 + hh * .45, 'k'); e.box(m, st['shut'], a + .08, a + sw - .08, .04, .055, h0 + hh * .53, h1 - .1, 'k')


def door(m, e, uc, w, f, hh, wall, leaf, fr='paint_white', transom=0, double=False, glazed=False):
    u0, u1, r = uc - w / 2, uc + w / 2, .12; reveal(m, e, wall, u0, u1, f, f + hh + transom, r)
    if transom: e.quad(m, 'glass', u0, u1, f + hh, f + hh + transom, -r); e.box(m, fr, u0, u1, -r, -r + .05, f + hh - .03, f + hh + .03, 'klr')
    frame(m, e, fr, u0, u1, f - .07, f + hh + transom, -r + .05, bottom=False); e.quad(m, 'glass' if glazed else leaf, u0, u1, f, f + hh, -r)
    n = 2 if double else 1; g = (w - .14) / n
    for i in range(n):
        a = u0 + .07 + g * i; b = a + g; o = -r + .02
        if glazed: frame(m, e, leaf, a, b, f, f + hh - (.03 if transom else .07), -r + .035, .08, .035)
        else:
            for p, q in ((.15, .42), (.5, .93)): e.box(m, leaf, a + .12, b - .12, -r, o, f + hh * p, f + hh * q, 'k')
        x = b - .1 if i == 0 else a + .05
        e.box(m, 'metal_grey', x, x + .04, -r + .02, -r + .09, f + .95, f + 1.1, 'k')


def steps(m, c, e, uc, w, f, depth=1.1, mat='concrete'):
    """Площадка и ступени от стены наружу; коллайдер: площадка и пандус. Ступени уходят ниже нуля под уклон."""
    u0, u1 = uc - w / 2, uc + w / 2; n = max(1, math.ceil((f - .02) / .17)); rz = (f - .05) / n   # нижняя ступень на 3 см выше нуля
    e.box(m, mat, u0, u1, 0, depth, -1, f - .02, 'kb')
    for i in range(1, n + 2): e.box(m, mat, u0, u1, depth + .29 * (i - 1), depth + .29 * i, -1, f - .02 - rz * i, 'kb')
    e.box(c, 'c', u0, u1, 0, depth, -1, f - .02, '')
    k = rz / .29; o0, o1, h0 = depth, depth + .29 * (n + 1), f - .02; h1 = h0 - k * (o1 - o0); P = e.P
    A, B = [P(u0, o0, -1), P(u0, o1, -1), P(u0, o1, h1), P(u0, o0, h0)], [P(u1, o0, -1), P(u1, o1, -1), P(u1, o1, h1), P(u1, o0, h0)]
    for q in (A, B[::-1], [A[3], A[2], B[2], B[3]], [A[1], B[1], B[2], A[2]], [A[0], A[3], B[3], B[0]], [A[0], B[0], B[1], A[1]]): c.face('c', q)


def canopy(m, e, u0, u1, hw, d, drop, mat, th=.07, under='wood_light'):
    """Козырёк или односкатная кровля, примыкающая к стене."""
    P = e.P; k = math.hypot(d, drop)
    q = [(u0, 0, hw), (u0, d, hw - drop), (u1, d, hw - drop), (u1, 0, hw)]
    m.face(mat, [P(*p) for p in q], [(u0, k), (u0, 0), (u1, 0), (u1, k)])
    m.face(under, [P(u, o, h - th) for u, o, h in q[::-1]], [(u, o) for u, o, _ in q[::-1]])
    for a, b in ((0, 1), (1, 2), (2, 3)):
        r = [(*q[a][:2], q[a][2] - th), (*q[b][:2], q[b][2] - th), q[b], q[a]]; m.face(mat, [P(*p) for p in r], [(p[0] + p[1], p[2]) for p in r])


def post(m, c, e, u, o, h0, h1, mat, s=.1):
    e.box(m, mat, u - s / 2, u + s / 2, o - s / 2, o + s / 2, h0, h1, 'bt'); e.box(c, 'c', u - s / 2, u + s / 2, o - s / 2, o + s / 2, h0, h1, '')


def chimney(m, x, y, h0, h1, mat='brick_red', s=.5):
    e = E((x - s / 2, y - s / 2), (x + s / 2, y - s / 2)); e.box(m, mat, 0, s, -s, 0, h0, h1, 'bt')
    e.box(m, mat, -.05, s + .05, -s - .05, .05, h1, h1 + .14, ''); e.box(m, 'concrete', -.02, s + .02, -s - .02, .02, h1 + .14, h1 + .2)


def text(m, e, uc, hc, o, s, size, mat='paint_white'):
    cu = bpy.data.curves.new('t', 'FONT'); cu.body = s; cu.size = size; cu.align_x = 'CENTER'; cu.align_y = 'CENTER'; cu.resolution_u = 1
    p = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
    if os.path.exists(p): cu.font = bpy.data.fonts.load(p, check_existing=True)
    ob = bpy.data.objects.new('t', cu); bpy.context.scene.collection.objects.link(ob); bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(ob)
    for f in me.polygons:
        q = [me.vertices[i].co for i in f.vertices]
        if f.normal.z < 0: q = q[::-1]
        m.face(mat, [e.P(uc + v.x, o, hc + v.y) for v in q], [(v.x, v.y) for v in q])
    bpy.data.objects.remove(ob)


def body_col(c, Q, top):
    for i in range(len(Q)): e = E(Q[i], Q[(i + 1) % len(Q)]); e.quad(c, 'c', 0, e.L, -1, top)
    c.face('c', [(*p, top) for p in Q])


# ---------- здания ----------
class Site:
    """Контур, стороны, свободное место вокруг."""
    def __init__(s, b, others):
        s.b = b; s.Q = rectify(b['footprint_local']); n = len(s.Q); s.es = [E(s.Q[i], s.Q[(i + 1) % n]) for i in range(n)]
        s.rnd = random.Random(int(hashlib.sha1((b['id'] + 'sartana_v1').encode()).hexdigest()[:8], 16))
        c, k = math.cos(b['yaw']), math.sin(b['yaw']); s.ob = []
        for g in others:
            if g['id'] == b['id'] or math.hypot(g['x'] - b['x'], g['z'] - b['z']) > 60 + g['L'] / 2: continue
            s.ob.append(Polygon([((x - b['x']) * c - (z - b['z']) * k, -((x - b['x']) * k + (z - b['z']) * c)) for x, z in g['W_']]))
        s.own = Polygon(s.Q); d = b['street_dir_local']; l = math.hypot(*d); s.dir = (d[0] / l, -d[1] / l)
        def sc(e):
            m = e.P(e.L / 2, 0, 0); return (e.n[0] * s.dir[0] + e.n[1] * s.dir[1]) * 10 + (m[0] * s.dir[0] + m[1] * s.dir[1]) * .3 + min(e.L, 8) * .3
        s.street = max((e for e in s.es if e.L > 2.4), key=sc)
    def free(s, e, u0, u1, d):
        """Свободна ли полоса глубиной d перед участком стены."""
        p = Polygon([e.P(u0, .05, 0)[:2], e.P(u1, .05, 0)[:2], e.P(u1, d, 0)[:2], e.P(u0, d, 0)[:2]])
        return not any(p.intersects(o) for o in s.ob) and p.intersection(s.own).area < .01


def spread(e, margin, gap, w):
    """Центры окон в свободных промежутках стены."""
    r, cur = [], margin
    for a, b in sorted(e.busy) + [(e.L - margin, None)]:
        L = a - cur
        if L >= w: n = max(1, int((L - w) / gap) + 1); r += [cur + L * (i + .5) / n for i in range(n)]
        if b is not None: cur = max(cur, b)
    return r


WALLS = [('brick_white', 20), ('brick_red', 18), ('plaster_white', 20), ('plaster_cream', 15), ('plaster_yellow', 9),
         ('plaster_blue', 8), ('plaster_green', 6), ('plaster_pink', 5)]
ROOFS = [('slate', 82), ('roof_metal_red', 5), ('roof_metal_brown', 8), ('roof_metal_green', 5)]
# Цвет крыши по спутнику Sentinel-2, июль-август 2021; видны только крупные яркие крыши
ROOF_SAT = dict.fromkeys(('w775763378', 'w775763344', 'w775763238', 'w775749263', 'w775744211', 'w775749257'), 'roof_metal_red')
def pick(r, t): return r.choices([x[0] for x in t], [x[1] for x in t])[0]


used = []
def look(s):
    """Цвет стен и крыши; соседям в радиусе 40 м одинаковая пара не достаётся."""
    b = s.b
    for _ in range(12):
        w, r = pick(s.rnd, WALLS), pick(s.rnd, ROOFS)
        if not any((w, r) == u[2] or (w == u[2][0] and math.hypot(u[0] - b['x'], u[1] - b['z']) < 25) for u in used if math.hypot(u[0] - b['x'], u[1] - b['z']) < 40): break
    r = ROOF_SAT.get(b['id'], r)
    used.append((b['x'], b['z'], (w, r))); return w, r


def dwelling(s, m, c):
    r = s.rnd; wall, rm = look(s); f = r.choice([.42, .45, .5]); top = f + 2.9; Q = s.Q; rect = len(Q) == 4
    half = min(max_rects(Q)[0][2] - max_rects(Q)[0][0], max_rects(Q)[0][3] - max_rects(Q)[0][1]) / 2
    tan = min(r.uniform(.5, .66), 3.5 / half); over = r.choice([.4, .45, .5]); kind = 'gable' if r.random() < (.33 if rect else .15) else 'hip'
    roof = Roof(Q, over, tan, top, kind); old = rm == 'slate'
    fas = r.choice(['wood_blue', 'wood_green', 'wood_light', 'paint_white'] if old else ['paint_white', 'wood_dark', 'metal_brown'])
    st = dict(fr='paint_white', kind='T' if old and r.random() < .6 else r.choice('22T'), sill='paint_white' if old else 'metal_grey', asym=r.random() < .3)
    if old and r.random() < .65 or r.random() < .15:
        st['trim'] = r.choice(['paint_blue', 'paint_green', 'paint_white', 'paint_blue', 'plaster_white']); st['header'] = r.random() < .5
    ww, hh = r.choice([(1.2, 1.4), (1.3, 1.4), (1.4, 1.45), (1.1, 1.4)]); sh = r.choice(['wood_blue', 'wood_green', 'paint_white']) if st.get('trim') and r.random() < .35 else None
    # вход: боковая сторона с наибольшим свободным местом
    ver = r.random() < .33; dw = .95; pr = r.random(); cand = []
    for e in s.es:
        if e is s.street or e.L < 3: continue
        for k in range(1, 8):
            u = e.L * k / 8; vw = min(3.6, e.L - 1)
            if u < 1.1 or u > e.L - 1.1: continue
            v = ver and vw > 2.6 and vw / 2 + .3 < u < e.L - vw / 2 - .3 and s.free(e, u - vw / 2 - .2, u + vw / 2 + .2, 4)
            if not v and not s.free(e, u - 1, u + 1, 2.6): continue
            side = 1 - abs(e.n[0] * s.dir[0] + e.n[1] * s.dir[1])
            cand.append((side * 3 + (1.5 if v else 0) + min(e.L, 9) * .1 + (1 if s.free(e, u - 1, u + 1, 5) else 0) + r.random() * 1.2, v, e, u, vw))
    leaf = r.choice(['wood_dark', 'wood_light', 'metal_brown', 'wood_blue', 'paint_white']); dp = None
    if not cand: cand = [(0, False, s.street, s.street.L / 2, 0)]
    _, v, e, u, vw = max(cand, key=lambda t: t[0])
    if v:
        d = r.choice([1.7, 2.0]); a, b = u - vw / 2, u + vw / 2; e.busy.append((a - .1, b + .1)); g = r.choice(['wood_blue', 'wood_green', 'wood_light', 'paint_white', wall])
        e.box(m, 'plinth_grey', a - .04, b + .04, 0, d + .04, -1, f, 'kb'); e.box(c, 'c', a, b, 0, d, -1, f + 2.4, '')
        p = [e.P(a, 0, 0)[:2], e.P(a, d, 0)[:2], e.P(b, d, 0)[:2], e.P(b, 0, 0)[:2]]; bar = 'paint_white'
        for i in range(3):
            x = E(p[i], p[i + 1]); L = x.L; lo, hi, tp = f + .85, f + 2.0, f + 2.38; a0 = 0
            if i == 1:
                a0 = 1.05; x.quad(m, leaf, 0, a0, f, f + 2.02, -.05); frame(m, x, bar, 0, a0, f - .07, f + 2.02, 0, .07, .05, False); x.quad(m, bar, 0, a0, f + 2.02, tp)
                x.box(m, leaf, .2, .85, -.05, -.03, f + .2, f + .85, 'k'); x.quad(m, 'glass', .22, .83, f + 1.0, f + 1.8, -.035); x.box(m, 'metal_grey', .87, .91, -.04, .03, f + .95, f + 1.1, 'k')
                steps(m, c, E(x.P(0, .04, 0)[:2], x.P(L, .04, 0)[:2]), a0 / 2, 1.3, f, .35); dp = x.P(a0 / 2, 1.2, 0)
            x.quad(m, g, a0, L, f, lo); x.quad(m, 'glass', a0, L, lo, hi); x.quad(m, bar, a0, L, hi, tp)
            x.box(m, bar, a0, L, 0, .04, lo - .04, lo + .04, 'klr'); k = max(2, round((L - a0) / .75))
            for j in range(k + 1): t = a0 + (L - a0) * j / k; t = min(max(t, a0 + .04), L - .04); x.box(m, bar, t - .04, t + .04, 0, .025, lo, hi, 'kbt')
            if i != 1:   # щель под скатом веранды сбоку
                n = f + 2.65; q = [(0, 0, tp), (L, 0, tp), (L, 0, n)] if i == 2 else [(0, 0, tp), (L, 0, tp), (0, 0, n)]
                m.face(bar, [x.P(*z) for z in q], [(z[0], z[2]) for z in q])
        canopy(m, e, a - .2, b + .2, f + 2.72, d + .25, .27 * (d + .25) / d, rm)
    else:
        e.busy.append((u - .95, u + .95)); door(m, e, u, dw, f, 2.05, wall, leaf, transom=.35 if r.random() < .3 else 0)
        steps(m, c, e, u, 1.5, f); dp = e.P(u, 2.2, 0)
        if pr < .75:
            dd = 1.3; canopy(m, e, u - .95, u + .95, f + 2.68, dd, .22, rm)
            if pr < .45:
                for q in (-.68, .68): post(m, c, e, u + q, 1.0, f - .02, f + 2.68 - .17 - .07, r.choice(['metal_grey', 'paint_white']), .09)
            else:
                for q in (-.8, .76): e.box(m, 'metal_dark', u + q, u + q + .04, 0, .04, f + 2.1, f + 2.6, 'k')
    # окна
    for e in s.es:
        n0 = len(e.busy); st2 = dict(st)
        if e is s.street:
            if sh and e.L / 2 > ww * 2 + .7: st2['shut'] = sh
            n = 3 if e.L > 8.6 and not st2.get('shut') else 2 if e.L > 4.6 else 1
            cs = [e.L * (i + .5) / n for i in range(n)] if not n0 else spread(e, .7, 3, ww)
        else:
            back = e.n[0] * s.dir[0] + e.n[1] * s.dir[1] < -.7; cs = spread(e, .75, 5.5 if back else r.choice([3.3, 3.9, 4.4]), ww)
        for u in cs:
            if e is not s.street and not s.free(e, u - .6, u + .6, .9): continue
            small = e is not s.street and r.random() < .15
            window(m, e, u, .7 if small else ww, f + (1.35 if small else .88), .9 if small else hh, wall, dict(st2, kind='1') if small else st2)
    if r.random() < (.35 if wall.startswith('plaster') else .2):   # лопатки на углах
        mt = 'plaster_white' if wall != 'plaster_white' else 'plaster_cream'; mt = {'brick_red': 'brick_white', 'brick_white': 'brick_red'}.get(wall, mt)
        for i, e in enumerate(s.es):
            g = s.es[i - 1]
            if g.t[0] * e.t[1] - g.t[1] * e.t[0] > 0:
                e.box(m, mt, 0, .36, 0, .03, f, top, 'klt'); g.box(m, mt, g.L - .36, g.L + .03, 0, .03, f, top, 'kt')
    plinth(m, Q, f, r.choice(['plinth_grey', 'plinth_grey', 'concrete'])); gm = r.choice([None, None, 'wood_light', fas]) if kind == 'gable' else None
    walls(m, s.es, wall, f, roof, gable=gm); roof.build(m, rm, fas, 'paint_white' if fas == 'paint_white' else 'wood_light')
    if kind == 'gable':
        for e in s.es:   # слуховое окошко на фронтоне
            p = [(u, h) for u, h in roof.profile(e)]; k = max(p, key=lambda t: t[1])
            if k[1] - top > 1.6 and .2 * e.L < k[0] < .8 * e.L: e.box(m, 'paint_white', k[0] - .32, k[0] + .32, 0, .04, top + .45, top + 1.1, 'k'); e.quad(m, 'glass', k[0] - .25, k[0] + .25, top + .52, top + 1.03, .045)
    x0, y0, x1, y1 = roof.rects[0]; lx = x1 - x0 >= y1 - y0; q = r.choice([.35, .6, .65]); w = r.choice([-.7, .7]); cx, cy = (x0 + (x1 - x0) * q, (y0 + y1) / 2 + w) if lx else ((x0 + x1) / 2 + w, y0 + (y1 - y0) * q)
    h = roof.at((cx, cy)); chimney(m, cx, cy, h - .6, max(h + .9, roof.at((cx - w * (not lx), cy - w * lx)) + .45), r.choice(['brick_red', 'brick_red', 'brick_white']))
    body_col(c, Q, top); return dp


def outbuilding(s, m, c):
    r = s.rnd; b = s.b; a = b['area']; Q = s.Q; f = .15
    wall = pick(r, [('brick_red', 25), ('brick_white', 30), ('plaster_white', 20), ('plaster_cream', 8), ('concrete', 10)] + ([('wood_dark', 18)] if a < 25 else []))
    rm = pick(r, [('slate', 60), ('roof_bitumen', 20), ('metal_grey', 10), ('roof_metal_brown', 5), ('roof_metal_red', 5)]); H = 2.25 if a < 16 else 2.45 if a < 40 else 2.6
    R = max_rects(Q)[0]; W = min(R[2] - R[0], R[3] - R[1]); e = s.street; gar = 17 < a < 60 and 2.9 < e.L < 7.5 and min(b['L'], b['W']) > 3 and s.free(e, .2, e.L - .2, 4) and r.random() < .6
    kit = not gar and a > 27
    kind = 'mono' if W < 5.2 and (r.random() < .65 or rm == 'roof_bitumen') else 'gable' if r.random() < .8 or W < 4 else 'hip'
    if kind == 'mono': roof = Roof(Q, .25, r.uniform(.1, .17), f + H, 'mono', .1)
    else: roof = Roof(Q, .3, r.uniform(.42, .58), f + H, kind, .1)
    fas = r.choice(['wood_dark', 'wood_light', 'metal_grey']); dc = r.choice(['wood_dark', 'wood_green', 'wood_blue', 'metal_brown', 'metal_grey']); dp = None
    if gar:
        g = r.choice(['metal_green', 'metal_blue', 'metal_brown', 'metal_grey']); u = e.L / 2; w = min(2.7, e.L - .6) / 2; h = 2.15; e.busy.append((0, e.L))
        e.box(m, 'metal_dark', u - w - .07, u + w + .07, 0, .07, 0, h + .07, 'kb')
        for x in (u - w, u + .01): e.box(m, g, x, x + w - .01, .07, .1, .03, h, 'kb'); [e.box(m, g, x + .04, x + w - .05, .1, .125, y, y + .07, 'k') for y in (.35, 1.75)]
        e.box(m, 'metal_dark', u - .1, u + .1, .1, .15, 1.0, 1.12, 'k'); e.box(m, 'concrete', u - w - .1, u + w + .1, 0, .9, -.6, .03, 'kb'); dp = e.P(u, 1.5, 0)
    else:
        es = [x for x in s.es if x.L > 1.5]; e = max(es, key=lambda x: (2 if s.free(x, x.L * .2, x.L * .8, 1.6) else 0) + min(x.L, 7) * .12 + (x.n[0] * s.dir[0] + x.n[1] * s.dir[1]) * .3 + r.random())
        u = min(max(e.L * r.choice([.25, .5, .7]), .75), e.L - .75); e.busy.append((u - .75, u + .75)); door(m, e, u, .85, f, 2.0, wall, dc, r.choice(['wood_dark', 'paint_white', 'wood_light']))
        e.box(m, 'concrete', u - .55, u + .55, .05, .55, -1, .1, 'kb'); dp = e.P(u, 1.2, 0)
    n = 4 if kit else 1 if r.random() < .55 and a > 9 else 0; st = dict(fr=r.choice(['paint_white', 'wood_blue', 'wood_light']), kind='2' if kit else '1', sill='concrete')
    for e in sorted(s.es, key=lambda x: -len(x.busy) * 100 - x.L):
        for u in spread(e, .6, 3.2, 1):
            if n > 0 and s.free(e, u - .5, u + .5, .8): n -= 1; window(m, e, u, 1.05 if kit else .7, f + (.95 if kit else 1.2), 1.1 if kit else .6, wall, st)
    plinth(m, Q, f, 'concrete', .04); walls(m, s.es, wall, f, roof, gable=r.choice([None, None, 'wood_dark', 'wood_light'])); roof.build(m, rm, fas, caps=kind != 'mono')
    if kit:
        x, y = R[0] + (R[2] - R[0]) * .3, R[1] + (R[3] - R[1]) * .35; h = roof.at((x, y)); chimney(m, x, y, h - .4, h + .9, s=.4)
    body_col(c, Q, f + H); return dp, 'garage' if gar else 'summer_kitchen' if kit else 'shed'


def museum(s, m, c):
    """Музей: 2 этажа, светлый кирпич, шиферная вальма и белые окна по фото; вход и вывеска условные."""
    f, h1 = .6, 3.4; top = f + 2 * h1 + .1; wall = 'brick_cream'; tr = 'brick_cream'; e = s.street; u = e.L / 2; st = dict(kind='2', sill='metal_grey')
    dw = 1.7; door(m, e, u, dw, f, 2.15, wall, 'wood_dark', transom=.45, double=True); steps(m, c, e, u, 3.6, f, 1.9)
    canopy(m, e, u - 1.9, u + 1.9, f + 2.95, 1.9, .15, 'roof_metal_brown', .2, 'paint_white')
    for q in (-1.6, 1.6): post(m, c, e, u + q, 1.65, f - .02, f + 2.63, 'paint_white', .22)
    sb = 3.6; sh = f + 3.52   # вывеска между этажами, над козырьком
    e.box(m, 'metal_dark', u - sb, u + sb, 0, .06, sh - .44, sh + .44, 'k'); frame(m, e, 'metal_grey', u - sb, u + sb, sh - .44, sh + .44, .075, .035, .015)
    text(m, e, u, sh + .17, .07, 'Музей історії та етнографії', .36); text(m, e, u, sh - .2, .07, "греків Приазов'я", .36)
    for g in s.es:
        n = max(1, round((g.L - .8) / 2.75))
        for i in range(n):
            x = .4 + (g.L - .8) * (i + .5) / n
            if g is not e or abs(x - u) > 2.3: window(m, g, x, 1.25, f + .85, 1.7, wall, st)
            window(m, g, x, 1.25, f + h1 + 1.0, 1.55, wall, st)
        g.box(m, tr, 0, g.L, 0, .05, f + h1 - .09, f + h1 + .06, 'klr') if g is not e else [g.box(m, tr, a, b, 0, .05, f + h1 - .09, f + h1 + .06, 'k') for a, b in ((0, u - sb), (u + sb, g.L))]
        g.box(m, tr, 0, g.L, 0, .09, top - .28, top, 'klrt')
    for i, g in enumerate(s.es):
        q = s.es[i - 1]
        if q.t[0] * g.t[1] - q.t[1] * g.t[0] > 0: g.box(m, tr, 0, .45, 0, .1, f, top, 'klt'); q.box(m, tr, q.L - .45, q.L + .1, 0, .1, f, top, 'kt')
    roof = Roof(s.Q, .5, .4, top, 'hip', .18); plinth(m, s.Q, f); walls(m, s.es, wall, f, roof); roof.build(m, 'slate', 'paint_white', 'paint_white')
    body_col(c, s.Q, top); return e.P(u, 3.4, 0)


def flat_roof(m, Q, wall, h, top):
    """Плоская кровля на высоте h за парапетом высотой до top."""
    I = offset(Q, -.3); k = len(I); O = offset(Q, .05)
    for j in range(k):   # парапет изнутри и его крышка
        a, b = j, (j + 1) % k; g = E(I[b], I[a]); g.quad(m, wall, 0, g.L, h, top)
        m.face('metal_grey', [(*O[a], top + .03), (*O[b], top + .03), (*I[b], top + .03), (*I[a], top + .03)], [O[a], O[b], I[b], I[a]])
        g = E(O[a], O[b]); g.quad(m, 'metal_grey', 0, g.L, top - .05, top + .03); g = E(I[b], I[a]); g.quad(m, 'metal_grey', 0, g.L, top - .001, top + .03)
        m.face('metal_grey', [(*O[b], top - .05), (*O[a], top - .05), (*Q[a], top - .05), (*Q[b], top - .05)], [O[b], O[a], Q[a], Q[b]])
    m.face('roof_bitumen', [(*p, h) for p in I], I)


def kindergarten(s, m, c):
    """Детский сад №166: контур и 2 этажа из OSM, фасад УСЛОВНЫЙ (типовой советский проект, фото нет).
    Главный вход в западном дворике между крыльями, напротив подъезда от улицы Шевченко."""
    f, h1, par = .6, 3.3, .5; h = f + 2 * h1 + .1; top = h + par; wall = 'brick_white'; w, hh, sl = 2.0, 1.75, .8; lite = dict(kind='lite', n=3)
    west = [g for g in s.es if g.n[0] * s.dir[0] + g.n[1] * s.dir[1] > .7]
    e = min(west, key=lambda g: math.dist(g.P(g.L / 2, 0, 0)[:2], (0, 0))); u = e.L / 2; sb = 2.9; sh = f + 3.42
    # главный вход: двустворчатая дверь, крыльцо, козырёк на столбах, вывеска
    door(m, e, u, 1.8, f, 2.1, wall, 'paint_white', transom=.5, double=True, glazed=True); steps(m, c, e, u, 4.6, f, 2.2); e.busy.append((u - 1.8, u + 1.8))
    for q in (-1.4, 1.4): window(m, e, u + q, .7, f + sl, 1.8, wall, dict(kind='1'))
    canopy(m, e, u - 2.5, u + 2.5, f + 2.98, 2.3, .08, 'metal_grey', .16, 'paint_white')
    for q in (-2.15, 2.15): post(m, c, e, u + q, 2.0, f - .02, f + 2.76, 'paint_white', .16)
    e.box(m, 'metal_blue', u - sb, u + sb, 0, .06, sh - .3, sh + .3, 'k'); text(m, e, u, sh, .07, 'Дитячий садок №166', .4)
    # входы групп: внутренние стены крыльев и торцы главного корпуса
    for g in s.es:
        inner = abs(g.P(0, 0, 0)[0]) < 9 and abs(g.n[0]) > .7
        if not inner and not (abs(g.n[0]) > .7 and abs(g.P(0, 0, 0)[0]) > 25): continue
        v = g.L / 2; door(m, g, v, 1.1, f, 2.05, wall, 'metal_brown' if inner else 'metal_grey', transom=.45); steps(m, c, g, v, 2.0, f, 1.3)
        canopy(m, g, v - .95, v + .95, f + 2.85, 1.3, .06, 'metal_grey', .1, 'concrete'); g.busy.append((v - 1.1, v + 1.1))
    for k, g in enumerate(s.es):
        n = max(1, round((g.L - .9) / 2.95)); cs = [.45 + (g.L - .9) * (i + .5) / n for i in range(n)]
        for i, x in enumerate(cs):
            door_ = any(a < x + 1 and b > x - 1 for a, b in g.busy)
            if not door_: window(m, g, x, w, f + sl, hh, wall, lite)
            window(m, g, x, w, f + h1 + sl, hh, wall, lite)
            # цветные вставки в простенке между этажами, не над входами
            if g not in west and i % 2 or door_: continue
            g.box(m, ('plaster_yellow', 'plaster_blue', 'plaster_green')[(i + k) % 3], x - w / 2, x + w / 2, 0, .03, f + sl + hh + .16, f + h1 + sl - .16, 'k')
        q = s.es[(k + 1) % len(s.es)]; out = g.t[0] * q.t[1] - g.t[1] * q.t[0] > 0   # пояс заходит за внешний угол
        g.box(m, 'concrete', 0, g.L + .05 * out, 0, .05, h - .12, h + .05, 'kl' if out else 'klr')
    g = next(g for g in s.es if g.L > 9 and g.n[0] > .7 and g.P(0, 0, 0)[0] > 25); x = .34   # пожарная лестница на торце
    for a in (x - .3, x + .26): g.box(m, 'metal_dark', a, a + .04, .2, .24, 2.6, top + .9, ''); [g.box(m, 'metal_dark', a, a + .04, 0, .2, y, y + .04, 'k') for y in (2.9, 5.2, top - .3)]
    for i in range(int((top - 2.4) / .32)): g.box(m, 'metal_dark', x - .26, x + .26, .21, .23, 2.75 + .32 * i, 2.77 + .32 * i, 'lr')
    plinth(m, s.Q, f); walls(m, s.es, wall, f, top=top); flat_roof(m, s.Q, wall, h, top)
    for r in max_rects(s.Q):   # вентшахты
        lx = r[2] - r[0] > r[3] - r[1]
        for q in (.15, .85): x, y = (r[0] + (r[2] - r[0]) * (q if lx else .5), r[1] + (r[3] - r[1]) * (.6 if lx else q)); chimney(m, x, y, h, h + 1.1, 'brick_red', .7)
    body_col(c, s.Q, top); return e.P(u, 4.2, 0)


def public(s, m, c):
    """Одноэтажные общественные/хозяйственные корпуса с плоской кровлей и парапетом."""
    i = s.b['id']; wall, H, gap, n = {'w775752694': ('brick_white', 3.7, 3.9, 3), 'w775752655': ('plaster_cream', 3.3, 3.0, 2),
        'w335597550': ('plaster_white', 3.4, 3.3, 3), 'w335598119': ('brick_white', 3.4, 4.0, 3)}[i]
    f = .35; par = .45; top = f + H + par; e = s.street; dp = None
    if i == 'w775752694':
        u = e.L * .5; door(m, e, u, 1.8, f, 2.2, wall, 'paint_white', transom=.5, double=True, glazed=True); steps(m, c, e, u, 4.4, f, 1.6); dp = e.P(u, 3, 0)
        for q in (-3.1, 3.1): window(m, e, u + q, 3.1, f + .45, 2.25, wall, dict(kind='lite', n=3))
        canopy(m, e, u - 5, u + 5, f + 3.0, 1.5, .06, 'metal_grey', .16, 'paint_white'); e.busy.append((u - 5.3, u + 5.3))
        e.box(m, 'metal_blue', u - 2.6, u + 2.6, 0, .12, f + 3.12, f + 3.98, 'k'); text(m, e, u, f + 3.53, .13, 'Продукти', .72)
        ds = [(max((g for g in s.es if g is not e), key=lambda g: g.L * (g.n[0] * s.dir[0] + g.n[1] * s.dir[1] < -.7)), .25)]
    else: ds = [(e, .5)] + [(g, q) for g in sorted(s.es, key=lambda g: -g.L)[:3] if g is not e for q in ((.2, .8) if g.L > 60 else (.5,))]
    for g, q in ds:
        u = g.L * q; main = g is e; w = 1.7 if main or g.L > 60 else 1.0; door(m, g, u, w, f, 2.15, wall, 'metal_brown' if not main else 'paint_white', transom=.45 if main else 0, double=w > 1.5, glazed=main)
        steps(m, c, g, u, w + .9, f, 1.3); canopy(m, g, u - w / 2 - .5, u + w / 2 + .5, f + 2.85, 1.3, .06, 'metal_grey', .12, 'concrete'); g.busy.append((u - w / 2 - .7, u + w / 2 + .7)); dp = dp or g.P(u, 2.6, 0)
    for g in s.es:
        for u in spread(g, .9, gap, 1.9): window(m, g, u, 1.9 if n == 3 else 1.6, f + .95, 1.6, wall, dict(kind='lite', n=n))
        g.box(m, 'concrete', 0, g.L, 0, .05, f + H - .1, f + H + .05, 'klr')
    plinth(m, s.Q, f); walls(m, s.es, wall, f, top=top); h = f + H; flat_roof(m, s.Q, wall, h, top); r = max_rects(s.Q)[0]
    for q in (.2, .5, .8):   # вентшахты
        x, y = r[0] + (r[2] - r[0]) * q, r[1] + (r[3] - r[1]) * .6; chimney(m, x, y, h, h + .9, 'brick_white' if wall != 'brick_white' else 'brick_red', .7)
    body_col(c, s.Q, top); return dp


# ---------- фон ----------
def far_building(s, m, base, is_dw):
    """Простой объём дальнего дома в мировых осях: стены, крыша, плоские окна."""
    b = s.b; t = M(); r = s.rnd
    if is_dw: wall, rm = look(s); f, H = .45, 2.9
    else: wall, rm, f, H = r.choice(['brick_red', 'brick_white', 'plaster_white']), r.choice(['slate', 'slate', 'roof_bitumen', 'metal_grey']), .15, 2.4
    big = b['area'] > 400; top = f + (3.4 if big else H); R = max_rects(s.Q)[0]; W = min(R[2] - R[0], R[3] - R[1])
    kind = 'mono' if not is_dw and W < 5 and r.random() < .6 else 'gable' if r.random() < (.3 if is_dw else .8) else 'hip'
    if W > 16: kind = 'hip'
    roof = Roof(s.Q, .4 if is_dw else .25, .13 if kind == 'mono' else min(.56, 3.4 / (W / 2)), top, kind); roof.build(t, rm, 'wood_light' if is_dw else 'wood_dark', far=True)
    for e in s.es:
        e.quad(t, 'plinth_grey', 0, e.L, -1, f)
        if is_dw and len(s.es) <= 10:
            for u in spread(e, .8, 5 if e.L < 25 else 7, 1.3):
                e.quad(t, 'paint_white', u - .72, u + .72, f + .8, f + 2.35, .025); e.quad(t, 'glass', u - .6, u + .6, f + .92, f + 2.23, .05)
    walls(t, s.es, wall, f, roof); c, k = math.cos(b['yaw']), math.sin(b['yaw']); ox, oz = b['x'] - FAR_ORIGIN[0], b['z'] - FAR_ORIGIN[1]; i = 0
    for fc, mi in zip(t.f, t.m):
        n = len(fc); m.face(t.mats[mi], [(ox + x * c - y * k, -oz + x * k + y * c, h + base) for x, y, h in t.v[i:i + n]], t.uv[i:i + n]); i += n
    return t.tris()


def ground(far, path):
    """Сглаженный рельеф (гаусс, сигма 12 м); возвращает функцию минимума под контуром."""
    a = np.memmap(path, '<u2', 'r', shape=(4096, 4096)); P = np.array([p for b in far for p in b['W_']]); pad = 50
    c0, r0 = (np.floor(P.min(0)) + 2048 - pad).astype(int).clip(0); c1, r1 = (np.ceil(P.max(0)) + 2048 + pad).astype(int).clip(0, 4096)
    g = a[r0:r1, c0:c1].astype(float) / 65535 * 200 - 50; k = np.exp(-.5 * (np.arange(-40, 41) / 12) ** 2); k /= k.sum()
    for ax in (0, 1):
        q = np.pad(g, [(40, 40) if i == ax else (0, 0) for i in (0, 1)], 'edge'); g = np.apply_along_axis(lambda v: np.convolve(v, k, 'valid'), ax, q)
    def low(b):
        W = Polygon(b['W_']); x0, z0, x1, z1 = W.bounds; X, Z = np.meshgrid(np.arange(math.floor(x0), math.ceil(x1) + 1), np.arange(math.floor(z0), math.ceil(z1) + 1))
        i = shapely.intersects_xy(W.buffer(.8), X, Z); return float(g[Z[i].astype(int) + 2048 - r0, X[i].astype(int) + 2048 - c0].min())
    return low


def is_dwelling(b): return b['area'] >= 90 or (b['area'] >= 60 and b['street_dist'] < 25)
def fname(i): return re.sub(r'[^a-z0-9_]', '_', i.lower())
def reset():
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    for x in list(bpy.data.meshes): bpy.data.meshes.remove(x)
def export(p):
    bpy.ops.export_scene.gltf(filepath=p, export_format='GLB', export_yup=True, export_apply=True, export_cameras=False, export_lights=False, export_animations=False, export_image_format='NONE')


def load(path):
    d = json.load(open(path))
    for b in d['near'] + d['far']:
        c, s = math.cos(b['yaw']), math.sin(b['yaw']); b['W_'] = [(b['x'] + x * c + z * s, b['z'] - x * s + z * c) for x, z in b['footprint_local']]
    return d


def main():
    A = sys.argv[1:]; src = A[0]
    if '--pack' in A:
        K = ('id', 'x', 'z', 'yaw', 'L', 'W', 'area', 'fill', 'street_dist', 'street_dir_local', 'footprint_local'); d = json.load(open(src))
        json.dump({k: [{q: b[q] for q in K} for b in v] for k, v in d.items()}, open(os.path.join(HERE, 'street_buildings.json'), 'w'), separators=(',', ':')); return
    d = load(src); allb = d['near'] + d['far']; only = A[A.index('--only') + 1].split(',') if '--only' in A else None; os.makedirs(OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True); man, stat = [], []
    for b in d['near']:
        if b['id'] == SCHOOL: continue
        s, m, c = Site(b, allb), M(), M(); i = b['id']; n = fname(i)
        if i == MUSEUM: dp, kind = museum(s, m, c), 'museum'
        elif i == KINDER: dp, kind = kindergarten(s, m, c), 'kindergarten'
        elif i in PUBLIC: dp, kind = public(s, m, c), 'shop' if i == 'w775752694' else 'public'
        elif is_dwelling(b): dp, kind = dwelling(s, m, c), 'dwelling'
        else: dp, kind = outbuilding(s, m, c)
        man.append(dict(id=i, file=n + '.glb', x=b['x'], z=b['z'], yaw=b['yaw'], kind=kind, door=[round(dp[0], 2), round(-dp[1], 2)])); stat.append((m.tris(), c.tris(), i, kind))
        if only and i not in only: continue
        reset(); m.obj(n); c.obj(n + '-colonly', False); export(os.path.join(OUT, n + '.glb'))
    json.dump(man, open(os.path.join(HERE, 'houses_manifest.json'), 'w'), ensure_ascii=False, indent=0)
    stat.sort(); print('TRIS max', stat[-7:], 'sum', sum(x[0] for x in stat), 'col max', max(x[1] for x in stat))
    if '--no-far' in A: return
    low = ground(d['far'], A[A.index('--r16') + 1] if '--r16' in A else R16); reset(); ch, T = {}, []
    q = lambda v, e: sum(v > x for x in e); xs, zs = (sorted(b[k] for b in d['far']) for k in 'xz'); n = len(xs); ex, ez = [xs[n // 3], xs[2 * n // 3]], [zs[n // 3], zs[2 * n // 3]]
    for b in d['far']: T.append(far_building(Site(b, []), ch.setdefault((q(b['x'], ex), q(b['z'], ez)), M()), low(b), is_dwelling(b)))
    for (i, j), m in sorted(ch.items()): m.obj(f'bg_{i}_{j}')
    export(os.path.join(OUT, 'background.glb')); print('FAR tris', sum(T), 'max', max(T), 'chunks', {k: m.tris() for k, m in ch.items()})


if __name__ == '__main__': main()
