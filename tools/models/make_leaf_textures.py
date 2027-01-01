#!/usr/bin/env python3
"""Процедурные RGBA-текстуры листвы, травы, цветов и сетки-рабицы (512x512).

Запуск: python3 tools/models/make_leaf_textures.py [папка_вывода]
Рисуем с двойным разрешением, затем уменьшаем; цвет «растекается» в прозрачные
пиксели, чтобы на краях карточек не было тёмного ореола.
"""
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / "assets/textures"
S = 1024  # рабочий размер


def canvas():
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


def fill(c, w):
    """Push-pull: пустые пиксели получают средний цвет ближайших непрозрачных."""
    if len(w) == 1:
        return c / max(float(w[0, 0]), 1e-6)
    h = len(w) // 2
    low = fill(c.reshape(h, 2, h, 2, 3).mean((1, 3)), w.reshape(h, 2, h, 2).mean((1, 3)))
    low = low.repeat(2, 0).repeat(2, 1)
    k = np.clip(w * 4, 0, 1)[..., None]
    return c / np.maximum(w, 1e-6)[..., None] * k + low * (1 - k)


def save(im, name, gain=1.15):
    """Уменьшение с премультипликацией + растекание цвета + лёгкое усиление альфы."""
    a = np.asarray(im).astype(np.float32) / 255
    pre = np.dstack([a[..., :3] * a[..., 3:], a[..., 3]])
    pre = pre.reshape(S // 2, 2, S // 2, 2, 4).mean((1, 3))
    alpha = pre[..., 3]
    rgb = fill(pre[..., :3], alpha)
    rgba = np.dstack([rgb, np.clip(alpha * gain, 0, 1)])
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray((np.clip(rgba, 0, 1) * 255 + .5).astype(np.uint8), "RGBA").save(OUT / f"{name}.png", optimize=True)
    print(f"{name}.png  coverage={float((rgba[..., 3] > .5).mean()):.2f}")


def shade(c, k):
    return tuple(int(max(0, min(255, v * k))) for v in c) + (255,)


# Контуры листа: (доля длины, полуширина в долях длины)
SHAPES = {
    "ovate": [(0, 0), (.08, .2), (.25, .37), (.45, .39), (.65, .3), (.85, .13), (1, 0)],
    "ellipse": [(0, 0), (.12, .13), (.35, .24), (.6, .24), (.82, .14), (1, 0)],
    "oval": [(0, 0), (.1, .16), (.35, .26), (.7, .25), (.92, .14), (1, 0)],
    "delta": [(0, 0), (.04, .26), (.16, .42), (.32, .38), (.6, .2), (.82, .07), (1, 0)],
    "heart": [(.06, 0), (0, .16), (.1, .36), (.3, .42), (.55, .31), (.8, .12), (1, 0)],
    "grape": [(.1, 0), (0, .2), (.12, .44), (.25, .36), (.3, .3), (.5, .52), (.62, .34), (.64, .2), (.82, .2), (1, 0)],
    "blade": [(0, .02), (.3, .035), (.7, .025), (1, 0)],
}


def leaf(d, x, y, ang, ln, shape, col, k=1.0):
    """Лист: две половинки разной яркости и светлая жилка. ang: 0 = вверх."""
    dx, dy = math.sin(ang), -math.cos(ang)
    px, py = -dy, dx
    pr = SHAPES[shape]
    for side, kk in ((1, 1.07), (-1, .9)):
        pts = [(x + dx * ln * t + px * ln * w * side, y + dy * ln * t + py * ln * w * side) for t, w in pr]
        pts += [(x + dx * ln, y + dy * ln), (x, y)]
        d.polygon(pts, fill=shade(col, k * kk))
    if ln > 26:
        d.line([(x, y), (x + dx * ln * .9, y + dy * ln * .9)], fill=shade(col, k * 1.28), width=max(2, int(ln / 34)))


def path(x, y, ang, ln, bend, n=10):
    """Изогнутая веточка: список (x, y, угол)."""
    out = [(x, y, ang)]
    for _ in range(n):
        ang += bend / n
        x += math.sin(ang) * ln / n
        y -= math.cos(ang) * ln / n
        out.append((x, y, ang))
    return out


def vary(rng, col, amt=.12):
    k = rng.uniform(1 - amt, 1 + amt)
    return (col[0] * k * rng.uniform(.93, 1.1), col[1] * k, col[2] * k * rng.uniform(.85, 1.1))


TWIG = (96, 78, 54)


def cluster(name, shape, col, leaf_px, twigs, per, seed, berry=None, droop=0.0):
    """Гроздь простых листьев на веточках, расходящихся из центра; 3 слоя — от тёмного к светлому."""
    rng = random.Random(seed)
    im, d = canvas()
    for layer, (k, rad) in enumerate(((.62, 1.0), (.84, .95), (1.06, .84))):
        for i in range(twigs):
            a = (i + rng.uniform(-.3, .3) + layer * .37) * math.tau / twigs
            p = path(S / 2 + rng.uniform(-60, 60), S / 2 + rng.uniform(-60, 60), a, S * .40 * rad * rng.uniform(.78, 1.05),
                     rng.uniform(-.8, .8), per)
            d.line([q[:2] for q in p], fill=shade(TWIG, k), width=5)
            for j, (x, y, an) in enumerate(p[1:]):
                for s in (-1, 1):
                    leaf(d, x, y, an + s * rng.uniform(.5, 1.25), leaf_px * rng.uniform(.75, 1.15), shape, vary(rng, col), k)
                if berry and layer == 2 and rng.random() < berry[2]:
                    r = berry[1] * rng.uniform(.9, 1.1)
                    bx, by = x + rng.uniform(-25, 25), y + rng.uniform(5, 40)
                    d.ellipse([bx - r, by - r, bx + r, by + r], fill=shade(berry[0], 1))
                    d.ellipse([bx - r * .5, by - r * .6, bx, by - r * .1], fill=shade(berry[0], 1.3))
            leaf(d, *p[-1], leaf_px, shape, vary(rng, col), k * 1.05)
    save(im, name)


def pinnate(name, shape, col, leaf_px, count, pairs, ln, seed):
    """Перистые листья (орех, акация): стержень и парные листочки."""
    rng = random.Random(seed)
    im, d = canvas()
    for k, rad in ((.62, .3), (.84, .2), (1.06, .06)):
        for i in range(count):
            a = (i + rng.uniform(-.35, .35) + rad) * math.tau / count
            r0 = S * rng.uniform(-.06, .07)
            p = path(S / 2 + math.sin(a) * r0, S / 2 - math.cos(a) * r0, a, ln * rng.uniform(.8, 1.06) * (.85 + rad * .5),
                     rng.uniform(-.7, .7), pairs)
            c = vary(rng, col)
            d.line([q[:2] for q in p], fill=shade((128, 130, 70), k), width=4)
            for x, y, an in p[1:-1]:
                for s in (-1, 1):
                    leaf(d, x, y, an + s * rng.uniform(.95, 1.3), leaf_px * rng.uniform(.85, 1.1), shape, vary(rng, c, .06), k)
            leaf(d, *p[-1], leaf_px, shape, c, k)
    save(im, name)


def spruce():
    """Еловая лапа: стержень снизу вверх, боковые веточки, хвоя."""
    rng = random.Random(6)
    im, d = canvas()
    col = (56, 84, 52)

    def twig(x, y, a, ln, k):
        p = path(x, y, a, ln, rng.uniform(-.25, .25), max(4, int(ln / 9)))
        d.line([q[:2] for q in p], fill=shade((92, 72, 46), k), width=6)
        for x1, y1, an in p:
            for s in (-1, 1):
                for _ in range(2):
                    b = an + s * rng.uniform(.35, 1.1)
                    n = rng.uniform(26, 42)
                    d.line([(x1, y1), (x1 + math.sin(b) * n, y1 - math.cos(b) * n)], fill=shade(vary(rng, col), k), width=5)

    for k, off in ((.65, 0), (.9, .5), (1.12, .25)):
        for i in range(15):
            t = (i + off) / 15
            y = S * (1 - .9 * t)
            ln = S * .5 * (1 - t) ** .75 * min(1, .55 + t * 3) + 40
            for s in (-1, 1):
                twig(S / 2, y, s * rng.uniform(.75, 1.05), ln * rng.uniform(.85, 1.1), k)
        twig(S / 2, S, 0, S * .94, k)
    save(im, "leaves_spruce")


def grass():
    rng = random.Random(7)
    im, d = canvas()
    for i in range(190):
        k = .6 + .5 * i / 190
        x = S / 2 + rng.gauss(0, .17) * S
        a = (x - S / 2) / S * 1.1 + rng.uniform(-.22, .22)
        ln = S * rng.uniform(.4, .93) * (1 - abs(x - S / 2) / S * .8)
        p = path(x, S + 6, a, ln, rng.uniform(-.7, .7), 8)
        c = vary(rng, (150, 142, 78) if rng.random() < .25 else (104, 124, 54))
        w = rng.uniform(7, 12)
        L = [(q[0] - w * (1 - j / 8) , q[1]) for j, q in enumerate(p)]
        R = [(q[0] + w * (1 - j / 8) , q[1]) for j, q in enumerate(p)]
        d.polygon(L + R[::-1], fill=shade(c, k))
    save(im, "grass_clump", 1.3)


def weeds():
    """Высокий бурьян: полынь/амброзия, цикорий, жёлтые зонтики."""
    rng = random.Random(8)
    im, d = canvas()
    for i in range(17):
        k = .62 + .45 * i / 17
        x = S * (.5 + rng.uniform(-.3, .3))
        ln = S * rng.uniform(.55, .9)
        p = path(x, S + 5, (x / S - .5) * .5 + rng.uniform(-.1, .1), ln, rng.uniform(-.3, .3), 18)
        c = vary(rng, rng.choice([(98, 120, 60), (118, 130, 82), (88, 112, 48)]))
        d.line([q[:2] for q in p], fill=shade((120, 116, 66), k), width=8)
        for j, (x1, y1, an) in enumerate(p[2:]):
            for s in (-1, 1):
                n = 120 * (1 - j / 24) * rng.uniform(.6, 1.1)
                b = an + s * rng.uniform(.6, 1.1)
                leaf(d, x1, y1, b, n, "ellipse", c, k)
                if rng.random() < .4:
                    leaf(d, x1, y1, b + s * .5, n * .6, "ellipse", c, k * .95)
        kind, (x1, y1, _) = i % 4, p[-1]
        if kind == 1:  # цикорий
            for q in p[9::2]:
                fx, fy = q[0] + rng.uniform(-28, 28), q[1]
                for m in range(8):
                    leaf(d, fx, fy, m * math.tau / 8, 20, "oval", (128, 146, 205))
        elif kind == 2:  # жёлтые соцветия
            for _ in range(24):
                fx, fy = x1 + rng.gauss(0, 34), y1 + rng.uniform(-6, 40)
                d.ellipse([fx - 9, fy - 7, fx + 9, fy + 7], fill=shade((206, 176, 60), rng.uniform(.8, 1.1)))
        elif kind == 3:  # сухая метёлка
            for _ in range(36):
                fy = rng.uniform(0, 150)
                fx = rng.gauss(0, 5 + fy * .12)
                d.ellipse([x1 + fx - 6, y1 + fy - 10, x1 + fx + 6, y1 + fy + 8], fill=shade((158, 138, 88), rng.uniform(.8, 1.1)))
    save(im, "weeds", 1.25)


def flowers():
    """Клумба: бархатцы, петунии, астры."""
    rng = random.Random(9)
    im, d = canvas()
    for i in range(150):
        x, y = rng.uniform(.06, .94) * S, rng.uniform(.5, 1.03) * S
        leaf(d, x, y, rng.uniform(-1.1, 1.1), rng.uniform(70, 130), "ellipse", vary(rng, (74, 108, 44)), .6 + .4 * i / 150)
    pal = [(226, 138, 30), (222, 178, 46), (196, 52, 92), (226, 222, 214), (150, 74, 160), (200, 48, 36)]
    for i in range(44):
        x, t = rng.uniform(.08, .92) * S, i / 44
        y = S * (.16 + .55 * t + rng.uniform(-.08, .08))
        d.line([(x, y), (x + rng.uniform(-30, 30), y + S * .3)], fill=shade((84, 112, 48), .85), width=7)
        leaf(d, x, y + 50, rng.choice([-1, 1]) * rng.uniform(.6, 1.2), 75, "ellipse", (86, 122, 50))
        c, r = rng.choice(pal), rng.uniform(34, 50)
        for ring, k in ((1, .8), (.72, 1), (.42, 1.12)):
            for m in range(11):
                leaf(d, x, y, m * math.tau / 11 + ring, r * ring, "oval", c, k)
        d.ellipse([x - 8, y - 8, x + 8, y + 8], fill=shade((196, 150, 40), 1))
    save(im, "flowers", 1.2)


def iris():
    """Куст ириса: широкие мечевидные листья и несколько лиловых цветков."""
    rng = random.Random(11)
    im, d = canvas()
    for i in range(46):
        k = .55 + .5 * i / 46
        x = S / 2 + rng.gauss(0, .1) * S
        a = (x - S / 2) / S * 2.6 + rng.uniform(-.12, .12)
        p = path(x, S + 6, a, S * rng.uniform(.5, .92) * (1 - abs(a) * .25), rng.uniform(-.3, .5) * (1 if a > 0 else -1), 9)
        c, w = vary(rng, (88, 122, 62)), rng.uniform(15, 25)
        side = [w * min(1, (9 - j) / 4) * (.8 + .2 * min(j, 2)) for j in range(10)]
        mid = [(q[0], q[1]) for q in p]
        d.polygon([(q[0] - s, q[1]) for q, s in zip(p, side)] + mid[::-1], fill=shade(c, k * .88))
        d.polygon([(q[0] + s, q[1]) for q, s in zip(p, side)] + mid[::-1], fill=shade(c, k * 1.08))
    for i in range(5):
        x, y = S * (.24 + .13 * i) + rng.uniform(-25, 25), S * rng.uniform(.12, .3)
        d.line([(x, y), (S / 2 + (x - S / 2) * .5, S)], fill=shade((96, 126, 66), .9), width=9)
        for a, ln, k in ((-2.3, 62, .8), (2.3, 62, .85), (3.14, 66, 1), (-.45, 66, 1.05), (.45, 66, 1.12)):
            leaf(d, x, y, a + rng.uniform(-.15, .15), ln, "ovate", vary(rng, (118, 84, 168)), k)
        d.ellipse([x - 8, y - 6, x + 8, y + 12], fill=shade((222, 178, 60), 1))
    save(im, "iris", 1.25)


def chainlink():
    """Рабица: плитка 0.5 м, ячейка ~6 см (8 ромбов), бесшовная."""
    im, d = canvas()
    n, w = 8, 11
    st = S / n
    for i in range(-n, 2 * n + 1):
        for s in (1, -1):
            x0 = i * st
            a, b = (x0, 0), (x0 + s * S, S)
            d.line([a, b], fill=(118, 121, 120, 255), width=w)
            d.line([(a[0] - 2, 0), (b[0] - 2, S)], fill=(164, 167, 164, 255), width=3)
    save(im, "chainlink", 1.5)


if __name__ == "__main__":
    cluster("leaves_apricot", "ovate", (102, 134, 52), 92, 9, 6, 1, berry=((222, 146, 58), 19, .10))
    pinnate("leaves_walnut", "ellipse", (94, 122, 50), 112, 9, 4, S * .36, 2)
    pinnate("leaves_acacia", "oval", (112, 140, 66), 48, 14, 10, S * .385, 3)
    cluster("leaves_poplar", "delta", (92, 120, 52), 74, 11, 7, 4)
    cluster("leaves_cherry", "ellipse", (74, 108, 44), 104, 10, 6, 5, berry=((150, 24, 26), 13, .16))
    cluster("leaves_bush", "ellipse", (92, 118, 54), 66, 13, 8, 10)
    cluster("leaves_lilac", "heart", (80, 112, 52), 104, 9, 6, 11)
    cluster("leaves_grape", "grape", (108, 138, 54), 150, 8, 4, 12)
    spruce()
    grass()
    weeds()
    flowers()
    iris()
    chainlink()
