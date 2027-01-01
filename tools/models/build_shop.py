"""Магазин через дорогу от школы №8, по фото -> assets/models/shop/shop.glb.

Запуск из корня проекта: python tools/models/build_shop.py   (нужны модули bpy, numpy, shapely)
Фасад снят с ночной фотографии: 8.9 м шириной, масштаб по росту человека, поэтому размеры примерные.
Бока, зад и глубина условные. Фасад смотрит в +Z, середина фасада в начале координат, пол на высоте F.
Вывеска с текстом лежит отдельно, в world/shop.tscn: её ставит tools/build_shop.gd.
"""
import os
import sys

import bpy
from mathutils import Vector
from mathutils.geometry import tessellate_polygon

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_houses as bh  # noqa: E402
from build_houses import E, M, PAL, Roof, body_col, canopy, post, steps, walls, window  # noqa: E402

OUT = os.path.join(bh.HERE, "../../assets/models/shop")
PAL.update(brick_shop="bd5937", shop_window="ffffff", shop_glass="8ca8b2", sign_cream="e6d9b8", tile_entrance="a5644c")
W, D, TOP, F = 8.9, 11.0, 5.35, .45  # ширина, глубина, высота стены у карниза, пол
BRICK = "brick_shop"
MID = W / 2
DOOR = (2.85, 5.65, F, 2.95)
WINDOWS = ((.95, 2.75, 1.5, 2.95), (6.15, 7.95, 1.5, 2.95))  # витрины: слева зелень, справа холодильник
# верхние окна: от середины фасада, низ, верх у дальнего и у ближнего к коньку края, перекладина
UPPER = ((.2, .76, 4.68, 6.6, 6.84, 5.62), (2.02, 2.42, 4.66, 5.8, 5.98, 5.55), (2.8, 3.2, 4.64, 5.42, 5.6, 5.28))


def prism(m, e, mat, pts, o0, o1, skip=""):
    """Призма: контур (u, h) против часовой стрелки, вытянутый от o0 до o1 наружу. skip: f лицо, k зад."""
    if "f" not in skip:
        m.face(mat, [e.P(u, o1, h) for u, h in pts], list(pts))
    if "k" not in skip:
        m.face(mat, [e.P(u, o0, h) for u, h in pts[::-1]], list(pts[::-1]))
    for (a, x), (b, y) in zip(pts, pts[1:] + pts[:1]):
        k = abs(b - a) >= abs(y - x)
        uv = [(a, o1), (a, o0), (b, o0), (b, o1)] if k else [(o1, x), (o0, x), (o0, y), (o1, y)]
        m.face(mat, [e.P(a, o1, x), e.P(a, o0, x), e.P(b, o0, y), e.P(b, o1, y)], uv)


def holed(m, e, mat, outer, holes):
    """Стена с вырезами любой формы."""
    rings = [outer, *holes]
    flat = [p for r in rings for p in r]
    for t in tessellate_polygon([[Vector((u, h, 0)) for u, h in r] for r in rings]):
        q = [flat[i] for i in t]
        if (q[1][0] - q[0][0]) * (q[2][1] - q[0][1]) - (q[1][1] - q[0][1]) * (q[2][0] - q[0][0]) < 0:
            q.reverse()
        m.face(mat, [e.P(u, 0, h) for u, h in q], q)


def cheeks(m, e, mat, ring, deep):
    """Откосы выреза: контур против часовой стрелки, грани смотрят внутрь проёма."""
    for (a, x), (b, y) in zip(ring, ring[1:] + ring[:1]):
        uv = [(a, 0), (b, 0), (b, deep), (a, deep)] if abs(b - a) > abs(y - x) else [(0, x), (0, y), (deep, y), (deep, x)]
        m.face(mat, [e.P(a, 0, x), e.P(b, 0, y), e.P(b, -deep, y), e.P(a, -deep, x)], uv)


def rect(u0, u1, h0, h1):
    return [(u0, h0), (u1, h0), (u1, h1), (u0, h1)]


def upper_window(m, e, ring, bar):
    """Узкое окно со скошенным верхом: светлая рама и перекладина."""
    (u0, h0), (u1, _), (_, hr), (_, hl) = ring
    r, w = .1, .05
    cheeks(m, e, BRICK, ring, r)
    m.face("glass", [e.P(u, -r, h) for u, h in ring], ring)
    for q in (rect(u0, u0 + w, h0, hl), rect(u1 - w, u1, h0, hr), rect(u0 + w, u1 - w, h0, h0 + w), rect(u0 + w, u1 - w, bar - .025, bar + .025)):
        if q[2][1] == hl or q[2][1] == hr:  # стойки срезаны по скосу
            k = (hr - hl) / (u1 - u0)
            q[2], q[3] = (q[2][0], hl + k * (q[2][0] - u0)), (q[3][0], hl + k * (q[3][0] - u0))
        m.face("metal_grey", [e.P(u, -r + .03, h) for u, h in q], q)
    q = [(u0, hl - w * 1.2), (u1, hr - w * 1.2), (u1, hr), (u0, hl)]
    m.face("metal_grey", [e.P(u, -r + .03, h) for u, h in q], q)
    e.box(m, "metal_dark", u0 - .04, u1 + .04, 0, .05, h0 - .04, h0, "k")


def shop_window(m, e, box, half):
    """Витрина: стекло, рама на три створки, за ней неглубокая ниша с картинкой товара."""
    u0, u1, h0, h1 = box
    deep, g = .42, -.08
    ring = rect(*box)
    cheeks(m, e, "paint_white", ring, deep)
    uv = [(half * .5 + u * .5, v) for u, v in ((0, 0), (1, 0), (1, 1), (0, 1))]
    m.face("shop_window", [e.P(u, -deep, h) for u, h in ring], uv)
    m.face("shop_glass", [e.P(u, g, h) for u, h in ring], ring)
    for a in ((u0, u0 + .06, h0, h1), (u1 - .06, u1, h0, h1), (u0 + .06, u1 - .06, h0, h0 + .06), (u0 + .06, u1 - .06, h1 - .06, h1)):
        e.box(m, "paint_white", *a[:2], g - .03, g + .03, *a[2:])
    for k in (1 / 3, 2 / 3):
        c = u0 + (u1 - u0) * k
        e.box(m, "paint_white", c - .035, c + .035, g - .03, g + .03, h0 + .06, h1 - .06, "bt")
    e.box(m, "metal_grey", u0 - .05, u1 + .05, 0, .09, h0 - .05, h0, "k")


def entrance(m, e):
    """Тёмный вход: двустворчатая дверь и глухие панели по бокам, всё закрыто."""
    u0, u1, h0, h1 = DOOR
    r, c = .3, (u0 + u1) / 2
    cheeks(m, e, BRICK, rect(*DOOR), r)
    e.quad(m, "metal_dark", u0, u1, h0, h1, -r)
    for a, b in ((u0 + .06, c - .9), (c + .9, u1 - .06)):
        e.box(m, "metal_dark", a, b, -r, -r + .03, h0 + .1, h1 - .1, "k")
    for a, b, x in ((c - .84, c - .01, c - .13), (c + .01, c + .84, c + .08)):
        e.box(m, "metal_dark", a, b, -r, -r + .06, h0 + .03, h0 + 2.1, "k")
        e.quad(m, "glass", a + .12, b - .12, h0 + .95, h0 + 1.95, -r + .063)
        e.box(m, "metal_grey", x, x + .05, -r + .06, -r + .12, h0 + .8, h0 + 1.25, "k")
    e.quad(m, "glass", c - .8, c + .8, h0 + 2.18, h1 - .08, -r + .01)


def porch(m, c, e):
    """Двускатный козырёк на двух тонких стойках: тёмный, со светлой кромкой и перекладиной."""
    u, half, low, top, d = (DOOR[0] + DOOR[1]) / 2, 1.7, 3.08, 3.95, 1.35
    k = (top - low) / half
    line = lambda x, off=0: top - k * abs(x - u) + off  # noqa: E731
    for a, b in ((u - half, u), (u, u + half)):
        prism(m, e, "metal_dark", [(a, line(a)), (b, line(b)), (b, line(b, .08)), (a, line(a, .08))], 0, d, "k")
        prism(m, e, "metal_grey", [(a, line(a, -.01)), (b, line(b, -.01)), (b, line(b, .09)), (a, line(a, .09))], d, d + .03, "k")
    prism(m, e, "metal_dark", [(u - half, low), (u + half, low), (u, top)], d - .08, d - .04, "k")
    m.face("metal_dark", [e.P(x, o, low) for x, o in ((u - half, 0), (u + half, 0), (u + half, d), (u - half, d))], [(0, 0), (3, 0), (3, 1), (0, 1)])
    e.box(m, "metal_grey", u - half, u + half, d - .06, d + .03, low - .06, low + .01, "k")
    x = half * .5
    e.box(m, "metal_grey", u - x, u + x, d - .04, d, line(u - x) - .03, line(u - x) + .01, "k")
    for s in (-1.5, 1.5):
        post(m, c, e, u + s, d - .08, F - .02, low - .05, "metal_grey", .07)


def brick_fence(m, c, a, b, h, ends=""):
    """Кирпичный забор с плоской крышкой, столбы на концах l и r."""
    e = E(a, b)
    parts = [(0, e.L, .12, h)] + [(x, x + .42, .21, h + .15) for x, s in ((0, "l"), (e.L - .42, "r")) if s in ends]
    for u0, u1, t, top in parts:
        e.box(m, BRICK, u0, u1, -t, t, -1, top, "bt")
        e.box(m, "concrete", u0 - .05, u1 + .05, -t - .05, t + .05, top, top + .07)
    e.box(c, "c", 0, e.L, -.15, .15, -1, h, "")


def shop(m, c):
    Q = [(-MID, 0), (MID, 0), (MID, D), (-MID, D)]
    front, right, back, left = es = [E(Q[i], Q[(i + 1) % 4]) for i in range(4)]
    roof = Roof(Q, .85, .47, TOP, "gable", .16)
    upper = []
    for a, b, low, far, near, bar in UPPER:
        upper += [([(MID - b, low), (MID - a, low), (MID - a, near), (MID - b, far)], bar), ([(MID + a, low), (MID + b, low), (MID + b, far), (MID + a, near)], bar)]
    edge = [(u, h - roof.th) for u, h in roof.profile(front)]
    holed(m, front, BRICK, [(0, -1), (W, -1), *edge[::-1]], [rect(*DOOR), *(rect(*w) for w in WINDOWS), *(r for r, _ in upper)])
    for ring, bar in upper:
        upper_window(m, front, ring, bar)
    for i, w in enumerate(WINDOWS):
        shop_window(m, front, w, i)
    entrance(m, front)
    porch(m, c, front)
    for a, b in ((.6, 2.5), (6.0, 8.3)):  # навесы над витринами
        canopy(m, front, a, b if a > 3 else 2.5, 3.5, .75, .38, "metal_dark", .06, "metal_dark")
    for u in (.56, MID - .9, MID + 1.3, W - .56):  # швы кладки, на фото они тёмные
        front.quad(m, "metal_brown", u - .012, u + .012, 3.6 if .6 < u < 8 else 0, 4.62 if u < .6 or u > 8 else 7.0 - .47 * abs(u - MID), .004)
    front.box(m, "sign_cream", .6, 2.78, 0, .06, 3.66, 4.22, "k")
    steps(m, c, front, (DOOR[0] + DOOR[1]) / 2, 3.3, F, 1.4, "tile_entrance")
    # бока и зад условные
    style = dict(kind="2", sill="metal_grey")
    for e, us in ((right, (3.6, 7.4)), (left, (3.6, 7.4))):
        for u in us:
            window(m, e, u, 1.2, 1.5, 1.3, BRICK, style)
    back.box(m, "metal_brown", 2, 3, 0, .05, 0, 2.1, "k")
    walls(m, es[1:], BRICK, -1, roof)
    roof.build(m, "roof_metal_brown", "metal_brown", "wood_light")
    right.box(m, "paint_white", 1.0, 1.75, .05, .33, 3.7, 4.25, "")  # кондиционер и труба сбоку, как на фото
    right.box(m, "metal_dark", 1.12, 1.55, .33, .34, 3.77, 4.18, "k")
    right.box(m, "metal_grey", .5, .6, .02, .12, -.5, 3.4, "k")
    bh.chimney(m, MID - 1.6, D - 2.5, 5.8, 8.1, BRICK)
    body_col(c, Q, TOP)
    # площадка перед фасадом и проход через полоску травы к тротуару
    y = .03
    front.box(m, "concrete", -.1, W + .1, 0, 1.95, -1, y, "kb")
    front.box(m, "concrete", MID - 1.9, MID + 1.5, 1.95, 3.0, -1, y, "kb")
    front.box(c, "c", -.1, W + .1, 0, 1.95, -1, y, "")
    front.box(c, "c", MID - 1.9, MID + 1.5, 1.95, 3.0, -1, y, "")
    # справа проход с тёмной калиткой и высокий забор, слева забор пониже
    gate = E((MID, .4), (5.55, .4))
    gate.box(m, "metal_dark", 0, gate.L, -.03, .03, .08, 2.2, "")
    gate.box(c, "c", 0, gate.L, -.05, .05, -1, 2.2, "")
    brick_fence(m, c, (5.55, -1.4), (6.5, -1.4), 2.45, "l")
    brick_fence(m, c, (5.67, -1.3), (5.67, .5), 2.3)
    brick_fence(m, c, (-7.0, -1.4), (-5.3, -1.4), 1.75, "r")
    brick_fence(m, c, (-5.45, .2), (-MID, .2), 1.65)
    brick_fence(m, c, (-5.5, -1.3), (-5.5, .3), 1.65)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m, c = M(), M()
    shop(m, c)
    bh.reset()
    m.obj("shop")
    c.obj("shop-colonly", False)
    os.makedirs(OUT, exist_ok=True)
    bh.export(os.path.join(OUT, "shop.glb"))
    print("треугольников", m.tris(), "материалов", len(m.mats), "форма", c.tris())


if __name__ == "__main__":
    main()
