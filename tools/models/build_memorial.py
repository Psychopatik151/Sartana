"""Памятник на братской могиле гражданской войны: фигура красноармейца, постамент, табличка, юкка.

Запуск из корня проекта: python3 tools/models/build_memorial.py [--preview]   (нужны bpy, numpy, scikit-image, pillow)
Результат: assets/models/memorial/memorial.glb, assets/models/memorial/yucca.glb, assets/textures/memorial_plaque.png.
Фигура лепится полем расстояний (SDF) по фотографиям 2019 и 2021 годов: будёновка с опущенными клапанами,
длинная шинель с откинутой полой, руки сложены на рукояти шашки. Оси как в Godot: X вправо от зрителя, Y вверх, Z к зрителю.
"""
import math
import random
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import gaussian_filter
from skimage.measure import marching_cubes

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/models/memorial"
BASE, TOP, TALL = 1.10, 0.98, 1.5  # полуширина постамента внизу и вверху, высота
PLINTH = 0.2  # белёная плита под постаментом
FONT = "/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf"


# ---------- поле расстояний ----------
def smin(a, b, k):
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def ease(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ball(p, c, r):
    """Эллипсоид: приближённое расстояние."""
    q = [(p[i] - c[i]) / r[i] for i in range(3)]
    n = np.sqrt(sum(v * v for v in q)) + 1e-9
    return (n - 1) * min(r)


def bone(p, a, b, ra, rb):
    """Капсула с разными радиусами на концах."""
    a, b = np.array(a, float), np.array(b, float)
    d = b - a
    t = np.clip(sum((p[i] - a[i]) * d[i] for i in range(3)) / (d @ d), 0, 1)
    return np.sqrt(sum((p[i] - a[i] - d[i] * t) ** 2 for i in range(3))) - (ra + (rb - ra) * t)


def slab(p, c, h, rot=(0, 0, 0), r=.02):
    """Коробка с закруглением: середина, полуразмеры, поворот в градусах."""
    m = np.array(Matrix.Rotation(math.radians(rot[1]), 3, "Y") @ Matrix.Rotation(math.radians(rot[0]), 3, "X") @ Matrix.Rotation(math.radians(rot[2]), 3, "Z"))
    d = [p[i] - c[i] for i in range(3)]
    q = [abs(sum(m[j][i] * d[j] for j in range(3))) - (h[i] - r) for i in range(3)]
    out = np.sqrt(sum(np.maximum(v, 0) ** 2 for v in q))
    return out + np.minimum(np.maximum(np.maximum(q[0], q[1]), q[2]), 0) - r


def grid(lo, hi, step):
    return np.meshgrid(*[np.arange(lo[i], hi[i], step, dtype="float32") for i in range(3)], indexing="ij", sparse=True)


def skin(field, lo, step):
    v, f, n, _ = marching_cubes(np.asarray(field, "float32"), 0.0)
    return v * step + np.array(lo), f


# ---------- фигура ----------
def body():
    lo, hi, step = (-1.15, -.02, -.95), (1.15, 3.8, 1.15), .018
    p = x, y, z = grid(lo, hi, step)
    keys = [0, .35, 1.0, 1.7, 2.5, 2.75, 3.1, 3.32, 3.47, 3.56, 3.68]
    half = np.interp(y, keys, [.63, .61, .57, .52, .45, .46, .51, .54, .50, .34, .2]).astype("float32")
    back = np.interp(y, keys, [-.52, -.52, -.5, -.46, -.38, -.38, -.39, -.36, -.30, -.24, -.16]).astype("float32")
    front = np.interp(y, keys, [.72, .78, .88, .66, .37, .37, .38, .36, .31, .25, .16]).astype("float32")
    mid, deep = (back + front) / 2, (front - back) / 2
    # сечение шинели: скруглённый прямоугольник, спереди скошенные грани
    n = ((np.abs(x) / half) ** 2.6 + (np.abs(z - mid) / deep) ** 2.6) ** (1 / 2.6)
    coat = (n - 1) * np.minimum(half, deep)
    skirt = 1 - ease(2.35, 2.6, y)
    facet_l = (-x * .72 + (z - mid) * .69) - (half * .72 + deep * .69) * (.80 - .07 * skirt)
    facet_r = (x * .80 + (z - mid) * .60) - (half * .80 + deep * .60) * (.80 - .03 * skirt)
    coat = smax(coat, np.maximum(facet_l, facet_r), .025)
    # передняя пола лежит поверх левой: её край от пояса вниз, дальше он уходит в дугу подола
    line = np.interp(y, [.2, 1.0, 2.5], [-.45, -.13, -.25])
    coat = coat - .052 * ease(-.014, .014, x - line) * ease(.05, .2, z) * skirt
    for x0, x1, dent, wide in ((.24, .40, .045, .05), (-.40, -.47, .022, .05), (.0, .13, .012, .06)):  # складки
        line = x1 + (x0 - x1) * np.clip(y / 2.5, 0, 1)
        coat = coat + dent * np.exp(-((x - line) / wide) ** 2) * ease(.2, .5, y) * (1 - ease(2.2, 2.5, y)) * ease(0, .25, z)
    # передняя пола откинута: под ней тёмная наклонная впадина, край уходит дугой влево вниз
    edge = -.47 + .40 * np.clip((y - .28) / .72, 0, 1) ** 1.7
    hem = 1.04 + .10 * (x + .05)
    inner = .16 + .50 * np.clip((y - .2) / .85, 0, 1) ** 1.25 + .10 * np.abs(x - .15)
    cut = np.maximum.reduce(np.broadcast_arrays(edge - x, y - hem, inner - z, x - .47))
    coat = smax(coat, -cut, .025)
    # пояс и подрез под ремнём
    coat = coat + .022 * np.exp(-((y - 2.5) / .035) ** 2)
    # кокетка на груди
    coat = coat - .009 * ease(-.01, .01, y - 3.24 + .02 * x) * ease(0, .1, z)
    # плечи и рукава
    sh_l, sh_r = bone(p, (-.38, 3.37, -.03), (-.50, 3.315, 0), .155, .172), bone(p, (.38, 3.37, -.03), (.50, 3.315, 0), .155, .172)
    arm_l = np.minimum(bone(p, (-.515, 3.30, -.01), (-.62, 2.78, .06), .175, .158), bone(p, (-.62, 2.77, .07), (-.13, 2.73, .50), .165, .118))
    arm_r = np.minimum(bone(p, (.515, 3.30, -.01), (.63, 2.74, .07), .175, .158), bone(p, (.63, 2.73, .08), (.22, 2.63, .47), .165, .122))
    cuffs = np.minimum(bone(p, (-.25, 2.74, .40), (-.15, 2.73, .485), .142, .138), bone(p, (.33, 2.655, .385), (.24, 2.635, .455), .145, .142))
    # складки рукавов: пологие волны вокруг руки
    wave = .006 * np.sin((y * 1.0 + z * .8) * 34) * ease(2.55, 2.7, y) * (1 - ease(3.05, 3.25, y))
    arm_l, arm_r = arm_l + wave, arm_r + wave
    coat = smin(coat, smin(sh_l, sh_r, .02), .05)
    coat = smin(coat, smin(smin(arm_l, arm_r, .02), cuffs, .015), .035)
    # кисти: правая лежит поверх, левая сжимает рукоять шашки
    hands = slab(p, (-.03, 2.725, .565), (.125, .052, .05), (8, 22, -6), .04)
    for k in range(4):
        hands = smin(hands, bone(p, (.05, 2.765 - k * .03, .605 - k * .004), (.165 - .012 * k, 2.745 - k * .033, .575), .021, .018), .012)
    hands = smin(hands, bone(p, (-.05, 2.765, .59), (.04, 2.80, .60), .024, .02), .015)
    hands = smin(hands, slab(p, (.15, 2.60, .555), (.095, .068, .065), (0, -18, -14), .045), .012)
    for k in range(4):
        hands = smin(hands, bone(p, (.06 + .004 * k, 2.645 - k * .035, .60), (.155 + .004 * k, 2.63 - k * .035, .645), .024, .022), .01)
    coat = smin(coat, hands, .015)
    # шашка в ножнах вдоль полы
    hilt = bone(p, (.06, 2.80, .60), (.14, 2.50, .60), .028, .026)
    sheath = bone(p, (.15, 2.48, .54), (.345, 1.72, .50), .040, .030)
    coat = smin(coat, smin(hilt, sheath, .03), .012)
    # ворот шинели
    coat = smin(coat, np.maximum(bone(p, (0, 3.48, -.01), (0, 3.60, .0), .235, .205), y - 3.62), .03)
    # камень под ногами: угловатая глыба
    rock = slab(p, (0, .10, .02), (.90, .24, .82), (0, 2, 1.5), .05)
    for nx, ny, nz, d in ((-.55, .8, .2, .47), (.6, .75, .25, .50), (.1, .82, .56, .50), (-.3, .75, -.6, .5), (.2, .9, -.45, .52), (-.62, .6, .5, .66), (.66, .55, .5, .70)):
        L = math.sqrt(nx * nx + ny * ny + nz * nz)
        rock = np.maximum(rock, (x * nx + (y - .05) * ny + z * nz) / L - d)
    rng = np.random.default_rng(4)
    shape = np.broadcast(x, y, z).shape
    rough = gaussian_filter(rng.standard_normal(shape).astype("float32"), 3.2)
    rough /= rough.std()
    rock = rock + .010 * rough
    coat = coat + .0022 * rough
    return skin(smin(coat, np.maximum(rock, y - .46), .05), lo, step)


def head():
    lo, hi, step = (-.42, -.42, -.46), (.48, .56, .42), .0085
    p = x, y, z = grid(lo, hi, step)
    m = np.abs(x)
    q = (m, y, z)
    # лицо
    face = smin(ball(p, (0, .06, -.02), (.145, .205, .185)), ball(p, (0, -.07, .035), (.100, .140, .135)), .05)
    face = smin(face, slab(p, (0, -.150, .098), (.042, .030, .042), (-8, 0, 0), .028), .05)  # подбородок
    face = smin(face, ball(q, (.078, -.005, .100), (.038, .030, .042)), .04)  # скулы
    face = smin(face, bone(q, (.01, .088, .172), (.095, .083, .132), .020, .016), .025)  # брови
    face = smax(face, -ball(q, (.056, .050, .178), (.034, .021, .030)), .02)  # глазницы
    face = smin(face, ball(q, (.055, .048, .143), (.024, .017, .020)), .006)
    face = smin(face, bone(q, (.034, .060, .158), (.078, .057, .146), .007, .006), .006)  # веки
    nose = smin(bone(p, (0, .085, .168), (0, -.020, .212), .016, .021), ball(q, (.019, -.027, .190), (.016, .015, .018)), .016)
    face = smin(face, nose, .016)
    face = smin(face, ball(p, (0, -.078, .148), (.044, .014, .020)), .014)  # губы
    face = smin(face, ball(p, (0, -.102, .144), (.038, .015, .020)), .014)
    face = smax(face, -bone(q, (0, -.0895, .171), (.040, -.092, .158), .0045, .002), .008)
    face = smin(face, bone(p, (0, -.13, -.02), (0, -.40, -.05), .105, .125), .04)  # шея
    # будёновка: купол с тупым шишаком, клапаны опущены и расходятся к плечам
    cap = smin(ball(p, (0, .125, -.035), (.200, .215, .232)), bone(p, (0, .26, -.045), (0, .355, -.05), .095, .035), .09)
    cap = smin(cap, slab(p, (0, .135, -.035), (.165, .060, .205), (4, 0, 0), .05), .06)
    wrap = np.maximum(bone(p, (0, .10, -.035), (0, -.30, -.03), .200, .212), -(y + .30))
    flap = smin(wrap, slab(p, (.215, -.15, -.135), (.100, .115, .034), (0, 42, 18), .02), .04)  # отогнутый угол слева
    flap = smin(flap, slab(p, (-.175, -.20, -.10), (.045, .09, .05), (0, -30, -8), .03), .05)
    hood = smin(cap, flap, .035)
    # вырез для лица: над бровями прямой, к подбородку сужается
    wide = np.interp(y, [-.22, -.17, -.08, .03, .12], [.03, .080, .114, .120, .085]).astype("float32")
    opening = np.maximum.reduce(np.broadcast_arrays(np.abs(x) - wide, y - .122, -(y + .205), .075 - z))
    hood = smax(hood, -opening, .028)
    hood = smin(hood, slab(p, (0, .150, .158), (.085, .020, .034), (-14, 0, 0), .016), .035)  # отворот над лбом
    v, f = skin(smin(face, hood, .010), lo, step)
    turn = np.array(Matrix.Rotation(math.radians(-13), 3, "Y") @ Matrix.Rotation(math.radians(-3), 3, "X"))
    return v * 1.36 @ turn.T + np.array((-.005, 3.80, .02)), f


def simplify(name, v, f, count):
    me = bpy.data.meshes.new(name)
    me.from_pydata([(a, -c, b) for a, b, c in v.tolist()], [], f.tolist())
    me.update()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    mod = o.modifiers.new("d", "DECIMATE")
    mod.ratio = count / len(f)
    bpy.ops.object.modifier_apply(modifier="d")
    me = o.data
    bm_flip = sum(p.normal.dot(p.center - Vector((0, 0, 2.0 if name == "body" else 3.9))) * p.area for p in me.polygons)
    if bm_flip < 0:
        me.flip_normals()
    pts = np.array([w.co[:] for w in me.vertices])
    tri = [tuple(p.vertices) for p in me.polygons]
    nrm = np.array([w.normal[:] for w in me.vertices])
    bpy.data.objects.remove(o)
    return pts, tri, nrm


# ---------- общая сетка в осях Blender ----------
class Pile:
    def __init__(s):
        s.v, s.f, s.n, s.uv, s.c, s.m, s.mats = [], [], [], [], [], [], []

    def face(s, mat, pts, normals, uvs, tones):
        i = len(s.v)
        s.v += pts
        s.n += normals
        s.uv += uvs
        s.c += tones
        s.f.append(tuple(range(i, i + len(pts))))
        if mat not in s.mats:
            s.mats.append(mat)
        s.m.append(s.mats.index(mat))

    def quad(s, mat, a, b, c, d, uv=None, tone=1.0):
        """Четыре точки в осях Godot против часовой стрелки, если смотреть снаружи."""
        q = [Vector((x, -z, y)) for x, y, z in (a, b, c, d)]
        n = (q[1] - q[0]).cross(q[3] - q[0]).normalized()
        if uv is None:
            uv = [(w.x + w.y, w.z) for w in q] if abs(n.z) < .7 else [(w.x, w.y) for w in q]
        tones = tone if isinstance(tone, list) else [tone] * 4
        s.face(mat, [w[:] for w in q], [n[:]] * 4, uv, tones)

    def obj(s, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata(s.v, [], s.f)
        for m in s.mats:
            me.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
        me.polygons.foreach_set("material_index", s.m)
        loops = [i for f in s.f for i in f]
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for i in loops for c in s.uv[i]])
        col = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
        col.data.foreach_set("color", [c for i in loops for c in (s.c[i], s.c[i], s.c[i], 1.0)])
        me.polygons.foreach_set("use_smooth", [True] * len(s.f))
        me.normals_split_custom_set([s.n[i] for i in loops])
        me.update()
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return o


def shade(pts, tri):
    """Затенение впадин: сколько поверхности закрывает небо над точкой, 0.55..1."""
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons([tuple(w) for w in pts], tri)
    nrm = np.zeros_like(pts)
    for t in tri:
        a, b, c = pts[list(t)]
        k = np.cross(b - a, c - a)
        for i in t:
            nrm[i] += k
    nrm /= np.linalg.norm(nrm, axis=1)[:, None] + 1e-9
    rays = []
    for i in range(28):
        h = 1 - 2 * (i + .5) / 28
        r, a = math.sqrt(1 - h * h), i * 2.39996
        rays.append(np.array((r * math.cos(a), r * math.sin(a), h)))
    out = []
    for w, n in zip(pts, nrm):
        o = Vector(w + n * .012)
        total = free = 0.0
        for r in rays:
            k = float(r @ n)
            if k > .05:
                k *= 1.3 if r[2] > 0 else .55
                total += k
                free += k * (tree.ray_cast(o, Vector(r), .7)[0] is None)
        out.append(.5 + .5 * (free / max(total, 1e-6)) ** .8)
    return out


def statue(pile):
    y0 = PLINTH + TALL
    for name, (v, f), count in (("body", body(), 7500), ("head", head(), 4200)):
        pts, tri, nrm = simplify(name, v, f, count)
        dark = shade(pts, tri)
        for t in tri:
            k = [pts[i] for i in t]
            g = np.cross(k[1] - k[0], k[2] - k[0])
            g /= np.linalg.norm(g) + 1e-12
            axis = int(np.argmax(np.abs(g)))
            uv = [((w[1], w[2]) if axis == 0 else (w[0], w[2]) if axis == 1 else (w[0], w[1])) for w in k]
            ns = [nrm[i] if nrm[i] @ g > .55 else g for i in t]  # острые рёбра остаются острыми
            pile.face("memorial_stone", [(w[0], w[1], w[2] + y0) for w in k], [tuple(n) for n in ns], [tuple(u) for u in uv], [dark[i] for i in t])


def pedestal(pile):
    """Пять рядов блоков с утопленными швами, стенки чуть сужаются кверху."""
    rnd = random.Random(5)
    half = lambda y: BASE + (TOP - BASE) * y / TALL
    gap, deep = .011, .012
    for side in range(4):
        c, s = [(1, 0), (0, 1), (-1, 0), (0, -1)][side]
        spot = lambda u, y, o: (u * c + (half(y) + o) * s, y + PLINTH, -u * s + (half(y) + o) * c)
        rows = [0, .305, .61, .915, 1.22, TALL]
        for r, (y0, y1) in enumerate(zip(rows, rows[1:])):
            w0, w1 = half(y0), half(y1)
            cuts = [-.56, -.02, .52] if r % 2 else [-.80, -.27, .27, .80]
            ks = [-1.0] + [k + rnd.uniform(-.02, .02) for k in cuts] + [1.0]
            for a, b in zip(ks, ks[1:]):
                tone = rnd.uniform(.80, 1.0)
                ga, gb = (0 if a == -1 else gap), (0 if b == 1 else gap)
                o = [(a * w0, y0), (b * w0, y0), (b * w1, y1), (a * w1, y1)]
                i = [(a * w0 + ga, y0 + gap), (b * w0 - gb, y0 + gap), (b * w1 - gb, y1 - gap), (a * w1 + ga, y1 - gap)]
                pile.quad("memorial_stone", *[spot(*q, 0) for q in i], tone=[tone * .93, tone * .93, tone, tone])
                for k in range(4):
                    j = (k + 1) % 4
                    pile.quad("memorial_stone", spot(*o[k], -deep), spot(*o[j], -deep), spot(*i[j], 0), spot(*i[k], 0), tone=[.5, .5, tone, tone])
    t = TOP
    y = PLINTH + TALL
    pile.quad("memorial_stone", (-t, y, t), (t, y, t), (t, y, -t), (-t, y, -t), tone=.9)
    b, low = BASE + .17, -.35  # белёная плита уходит в землю
    for side in range(4):
        c, s = [(1, 0), (0, 1), (-1, 0), (0, -1)][side]
        q = lambda u, yy, d: (u * c + d * s, yy, -u * s + d * c)
        pile.quad("kerb_white", q(-b, low, b), q(b, low, b), q(b, PLINTH - .03, b), q(-b, PLINTH - .03, b), tone=.95)
        e = b - .03
        pile.quad("kerb_white", q(-b, PLINTH - .03, b), q(b, PLINTH - .03, b), q(e, PLINTH, e), q(-e, PLINTH, e))
    e = b - .03
    pile.quad("kerb_white", (-e, PLINTH, e), (e, PLINTH, e), (e, PLINTH, -e), (-e, PLINTH, -e))
    # табличка: чёрный камень, на фото левее середины, под верхним рядом
    w, h, x, y = .29, .215, -.20, .93
    f = lambda u, v, o: (x + u, PLINTH + y + v, half(y + v) + o)
    uv = [(0, 0), (1, 0), (1, 1), (0, 1)]
    pile.quad("memorial_plaque", f(-w, -h, .03), f(w, -h, .03), f(w, h, .03), f(-w, h, .03), uv)
    ring = [(-w, -h), (w, -h), (w, h), (-w, h)]
    for k in range(4):
        a, c_ = ring[k], ring[(k + 1) % 4]
        pile.quad("memorial_plaque", f(*a, -.01), f(*c_, -.01), f(*c_, .03), f(*a, .03), [(.01, .01)] * 4)


def plaque():
    """Надпись с настоящей таблички, читается на фото 2021 года."""
    size = (768, 568)
    rng = np.random.default_rng(1)
    stone = rng.normal(0, 1, (size[1], size[0]))
    stone = 30 + 5 * gaussian_filter(stone, .7) * 2 + 4 * gaussian_filter(stone, 5) * 12
    img = Image.fromarray(np.clip(np.stack([stone, stone * 1.03, stone * 1.02], -1), 8, 70).astype("uint8"))
    d = ImageDraw.Draw(img)
    big, small = ImageFont.truetype(FONT, 84), ImageFont.truetype(FONT, 49)
    y = 42
    for line, font, step in (("Подвиг ваш", big, 88), ("бессмертен!", big, 122), ("Здесь в братской могиле", small, 62),
                             ("похоронены герои", small, 62), ("гражданской войны в", small, 62), ("борьбе с белогвардейцами", small, 62)):
        d.text((size[0] / 2 + 2, y + 2), line, font=font, fill=(6, 6, 6), anchor="ma")
        d.text((size[0] / 2, y), line, font=font, fill=(196, 196, 188), anchor="ma")
        y += step
    img.save(ROOT / "assets/textures/memorial_plaque.png", optimize=True)


def yucca():
    """Куст юкки: розетка узких жёстких листьев."""
    pile, rnd = Pile(), random.Random(3)
    for i in range(64):
        k = (i + .5) / 64
        a, up = i * 2.39996 + rnd.uniform(-.1, .1), math.radians(84 - 76 * k ** .8 + rnd.uniform(-5, 5))
        L, w = rnd.uniform(.62, .82) * (1 - .12 * k), rnd.uniform(.017, .024)
        d, s = Vector((math.cos(a), 0, math.sin(a))), Vector((-math.sin(a), 0, math.cos(a)))
        pts, sag = [], rnd.uniform(.02, .14) * k
        for t, wide in ((0, .8), (.45, 1.0), (1, .05)):
            c = d * (L * t * math.cos(up) + .03) + Vector((0, .04 + L * t * math.sin(up) - sag * t * t, 0))
            pts.append((c - s * w * wide, c + s * w * wide))
        for (p, q), (r, u), v0, v1 in ((pts[0], pts[1], .1, .5), (pts[1], pts[2], .5, .95)):
            n = (q - p).cross(r - p).normalized()
            n = n if n.y > 0 else -n
            n = (n + Vector((0, .7, 0))).normalized()
            pile.face("yucca", [(w_.x, -w_.z, w_.y) for w_ in (p, q, u, r)], [(n.x, -n.z, n.y)] * 4, [(0, v0), (1, v0), (1, v1), (0, v1)],
                      [.42 + .58 * v0 + rnd.uniform(-.08, .08)] * 2 + [.42 + .62 * v1] * 2)
    return pile.obj("yucca")


def export(path):
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, export_image_format="NONE", export_animations=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=True, export_active_vertex_color_when_no_material=True)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    plaque()
    if "--plaque" in sys.argv:
        return
    pile = Pile()
    statue(pile)
    pedestal(pile)
    o = pile.obj("memorial")
    print("памятник, треугольников:", sum(len(f) - 2 for f in pile.f))
    if "--preview" in sys.argv:
        bpy.ops.wm.save_as_mainfile(filepath="/tmp/memorial.blend")
    export(OUT / "memorial.glb")
    bpy.data.objects.remove(o)
    yucca()
    export(OUT / "yucca.glb")


main()
