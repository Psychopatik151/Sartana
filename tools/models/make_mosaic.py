"""Панно «античные сюжеты» для школы -> assets/textures/mosaic_antique.png (1024x512).

Запуск: python3 tools/models/make_mosaic.py
Оригинальная композиция в духе чернофигурной росписи: меандр, корабль, амфоры, лавр,
воин, атлет с диском. Рисуем силуэты, затем разбиваем на выцветшую смальту.
"""
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "assets/textures/mosaic_antique.png"
SX, W, H = 2, 1024, 512                     # рисуем вдвое крупнее
OCHRE, BLACK, RED, CREAM, BLUE = (205, 138, 66), (38, 32, 32), (150, 62, 38), (226, 206, 164), (74, 112, 128)
img = Image.new("RGB", (W * SX, H * SX), OCHRE)
dr = ImageDraw.Draw(img)


def S(pts):
    return [(x * SX, y * SX) for x, y in pts]


def poly(pts, c=BLACK):
    dr.polygon(S(pts), fill=c)


def line(pts, w, c=BLACK):
    dr.line(S(pts), fill=c, width=int(w * SX), joint="curve")
    for x, y in pts:
        disc(x, y, w / 2, c)


def disc(x, y, r, c=BLACK, ry=None):
    ry = ry or r
    dr.ellipse([(x - r) * SX, (y - ry) * SX, (x + r) * SX, (y + ry) * SX], fill=c)


def limb(pts, ws, c=BLACK):
    """Конечность с переменной толщиной."""
    for (a, b), (wa, wb) in zip(zip(pts, pts[1:]), zip(ws, ws[1:])):
        for i in range(25):
            t = i / 24
            disc(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, (wa + (wb - wa) * t) / 2, c)


def meander(y0, h):
    """Полоса греческого ключа с кантами."""
    dr.rectangle([0, y0 * SX, W * SX, (y0 + h) * SX], fill=CREAM)
    for y in (y0, y0 + h - 5):
        dr.rectangle([0, y * SX, W * SX, (y + 5) * SX], fill=RED)
    p, t, b = 64, y0 + 13, y0 + h - 13
    q = (b - t) / 3
    for k in range(W // p):
        x = k * p
        line([(x, b), (x + 8, b), (x + 8, t), (x + 52, t), (x + 52, t + 2 * q), (x + 26, t + 2 * q),
              (x + 26, t + q + 1), (x + 38, t + q + 1)], 6)
        line([(x + 8, b), (x + 64, b)], 6)


def laurel(x0, y0, x1, y1, bend):
    """Лавровая ветвь по дуге."""
    n = 11
    at = lambda t: (x0 + (x1 - x0) * t + bend * math.sin(math.pi * t), y0 + (y1 - y0) * t)
    line([at(i / 20) for i in range(21)], 3)
    for i in range(1, n):
        (x, y), (u, v) = at(i / n), at(i / n + .02)
        a = math.atan2(v - y, u - x)
        for s in (-1, 1):
            b = a + s * .75
            c, d = math.cos(b), math.sin(b)
            pts = [(x + c * r - d * w, y + d * r + c * w) for r, w in ((0, 0), (10, 5), (20, 4), (29, 0), (20, -4), (10, -5))]
            poly(pts)


def amphora(x, y, k):
    """Амфора: силуэт телом вращения, ручки, светлый пояс."""
    prof = [(17, 0), (17, 7), (10, 11), (9, 34), (20, 44), (35, 62), (38, 82), (30, 110), (15, 138), (8, 148), (18, 153), (18, 160)]
    for s in (-1, 1):
        line([(x + s * 9 * k, y + 12 * k), (x + s * 27 * k, y + 17 * k), (x + s * 30 * k, y + 32 * k), (x + s * 27 * k, y + 53 * k)], 6 * k)
    poly([(x + a * k, y + b * k) for a, b in prof] + [(x - a * k, y + b * k) for a, b in prof[::-1]])
    poly([(x - 36 * k, y + 67 * k), (x + 36 * k, y + 67 * k), (x + 37 * k, y + 88 * k), (x - 37 * k, y + 88 * k)], OCHRE)
    z = [(x + (i * 9 - 31.5) * k, y + (72 if i % 2 else 83) * k) for i in range(8)]
    line(z, 3.5 * k)
    for i in range(-2, 3):                  # лучи у основания
        poly([(x + (i * 7 - 2) * k, y + 134 * k), (x + (i * 7 + 2) * k, y + 134 * k), (x + i * 9 * k, y + 108 * k)], OCHRE)


def ship(x, y):
    """Ладья с парусом, вёслами и загнутым ахтерштевнем."""
    hull = [(x - 150, y - 10), (x - 128, y - 4), (x + 105, y - 4), (x + 138, y - 28), (x + 152, y - 66), (x + 140, y - 92),
            (x + 164, y - 74), (x + 168, y - 40), (x + 150, y + 6), (x + 118, y + 30), (x - 108, y + 30), (x - 172, y + 20)]
    poly(hull)
    line([(x - 2, y), (x - 2, y - 196)], 6)
    line([(x - 92, y - 182), (x + 92, y - 182)], 6)
    sail = [(x - 88, y - 178), (x + 88, y - 178)] + [(x + 88 - 9 * math.sin(math.pi * t) + 8 * t, y - 178 + 118 * t) for t in (.25, .5, .75, 1)]
    sail += [(x + 60, y - 50), (x, y - 44), (x - 60, y - 50)] + [(x - 96 + 9 * math.sin(math.pi * t) - 0 * t, y - 178 + 118 * t) for t in (1, .75, .5, .25)]
    poly(sail, CREAM)
    line(sail + sail[:1], 4)
    for i in (-2, -1, 1, 2):
        line([(x + i * 32, y - 176), (x + i * 33, y - 52)], 2.5, RED)
    dr.ellipse([(x - 24) * SX, (y - 138) * SX, (x + 24) * SX, (y - 90) * SX], fill=RED)      # солнце на парусе
    for i in range(12):
        a = i * math.tau / 12
        line([(x + 30 * math.cos(a), y - 114 + 30 * math.sin(a)), (x + 39 * math.cos(a), y - 114 + 39 * math.sin(a))], 4, RED)
    for s in (-1, 1):
        line([(x - 2, y - 192), (x + s * 130, y - 8)], 2)
    for i in range(8):                      # гребцы и вёсла
        u = x - 98 + i * 27
        disc(u, y - 20, 6)
        poly([(u - 7, y - 4), (u + 7, y - 4), (u + 4, y - 16), (u - 4, y - 16)])
        line([(u + 4, y + 8), (u - 18, y + 54)], 4)
    line([(x - 112, y + 9), (x + 120, y + 9)], 3, OCHRE)
    disc(x - 138, y + 6, 8, CREAM)
    disc(x - 138, y + 6, 3.5)


def waves(x0, x1, y):
    poly([(x0, y + 14), (x1, y + 14), (x1, y + 34), (x0, y + 34)], BLUE)
    for i in range(int((x1 - x0) / 32)):
        x = x0 + i * 32
        pts = [(x + 16 + (15 - a * 2.1) * math.cos(a + 2.6), y + 12 + (15 - a * 2.1) * math.sin(a + 2.6)) for a in np.linspace(0, 5.6, 18)]
        line(pts, 5, BLUE)


def head(x, y, s):
    """Голова в профиль, s - куда смотрит."""
    disc(x, y, 13, ry=15)
    poly([(x + s * 9, y - 9), (x + s * 19, y + 3), (x + s * 10, y + 5), (x + s * 11, y + 14), (x, y + 17), (x - s * 4, y)])
    disc(x + s * 5, y - 2, 2.2, OCHRE)


def warrior(x, y):
    """Воин в шлеме с гребнем, щитом и копьём; y - линия земли."""
    limb([(x - 4, y - 118), (x - 26, y - 62), (x - 40, y - 8)], (24, 16, 9))
    limb([(x + 4, y - 118), (x + 28, y - 66), (x + 24, y - 8)], (24, 16, 9))
    limb([(x - 40, y - 6), (x - 22, y - 4)], (9, 6))
    limb([(x + 24, y - 6), (x + 44, y - 4)], (9, 6))
    poly([(x - 22, y - 186), (x + 22, y - 186), (x + 15, y - 142), (x + 27, y - 100), (x - 27, y - 100), (x - 15, y - 142)])
    for i in range(-2, 3):
        line([(x + i * 9, y - 126), (x + i * 11, y - 102)], 2, OCHRE)
    limb([(x, y - 184), (x, y - 200)], (13, 12))
    head(x + 2, y - 212, 1)
    poly([(x - 15, y - 208), (x - 13, y - 226), (x + 4, y - 234), (x + 17, y - 222), (x + 18, y - 215), (x - 2, y - 212), (x - 7, y - 196), (x - 17, y - 194)], RED)
    line([(x + 16, y - 238), (x + 2, y - 245), (x - 14, y - 240), (x - 25, y - 224), (x - 29, y - 200)], 9)
    limb([(x - 18, y - 178), (x - 44, y - 158), (x - 34, y - 192)], (14, 11, 8))
    line([(x - 92, y - 166), (x + 112, y - 222)], 4.5)
    poly([(x + 110, y - 230), (x + 140, y - 230), (x + 114, y - 214)])
    for r, c in ((41, BLACK), (35, RED), (30, BLACK)):
        disc(x + 32, y - 146, r, c)
    for i in range(8):                      # звезда на щите
        a = i * math.tau / 8
        poly([(x + 32 + 25 * math.cos(a), y - 146 + 25 * math.sin(a)), (x + 32 + 8 * math.cos(a + .39), y - 146 + 8 * math.sin(a + .39)),
              (x + 32 + 8 * math.cos(a - .39), y - 146 + 8 * math.sin(a - .39))], CREAM)


def athlete(x, y):
    """Атлет, замахнувшийся диском."""
    limb([(x + 4, y - 112), (x - 32, y - 70), (x - 24, y - 8)], (26, 17, 9))
    limb([(x + 6, y - 112), (x + 34, y - 62), (x + 62, y - 14)], (26, 16, 9))
    limb([(x - 24, y - 6), (x - 44, y - 4)], (9, 6))
    limb([(x + 62, y - 12), (x + 50, y - 4)], (9, 6))
    limb([(x + 5, y - 116), (x - 4, y - 146), (x - 16, y - 176)], (27, 25, 36))
    poly([(x - 14, y - 128), (x + 24, y - 128), (x + 27, y - 96), (x - 12, y - 92)], CREAM)
    line([(x - 14, y - 124), (x + 24, y - 124)], 3, RED)
    limb([(x - 20, y - 186), (x - 27, y - 200)], (13, 12))
    head(x - 31, y - 212, -1)
    line([(x - 44, y - 220), (x - 18, y - 220)], 3.5, RED)
    limb([(x - 28, y - 178), (x - 60, y - 152), (x - 76, y - 178)], (15, 11, 7))
    limb([(x - 2, y - 182), (x + 36, y - 194), (x + 64, y - 222)], (15, 11, 7))
    disc(x + 74, y - 234, 20)
    disc(x + 74, y - 234, 15, RED)
    disc(x + 74, y - 234, 5, CREAM)


meander(0, 62)
meander(H - 62, 62)
G = H - 76
dr.rectangle([0, G * SX, W * SX, (H - 62) * SX], fill=BLACK)
ship(512, 352)
waves(312, 728, 394)
warrior(150, G)
athlete(868, G)
amphora(282, G - 160, 1)
amphora(742, G - 160, 1)
laurel(30, G - 8, 34, 92, 16)
laurel(994, G - 8, 990, 92, -16)
for x in (270, 754):                        # розетты
    for i in range(8):
        a = i * math.tau / 8
        disc(x + 15 * math.cos(a), 118 + 15 * math.sin(a), 6, RED)
    disc(x, 118, 7, BLACK)

# --- смальта: неровная сетка камешков, разнотон, швы, выцветание, утраты
rng = np.random.default_rng(8)
a = np.asarray(img.resize((W, H), Image.LANCZOS)).astype("f4")


def noise(w, h, amp):
    n = Image.fromarray(rng.random((h, w)).astype("f4")).resize((W, H), Image.BICUBIC)
    return (np.asarray(n) - .5) * 2 * amp


T = 5.5
yy, xx = np.mgrid[0:H, 0:W].astype("f4")
gx, gy = (xx + noise(60, 30, 2.4)) / T, (yy + noise(60, 30, 2.4)) / T
gx += np.where(np.floor(gy) % 2 == 0, .5, 0)
cx, cy = np.floor(gx).astype(int) + 4, np.floor(gy).astype(int) + 4
idn = cy * 400 + cx
cnt = np.maximum(np.bincount(idn.ravel()), 1)
mean = np.stack([np.bincount(idn.ravel(), a[..., c].ravel()) / cnt for c in range(3)], -1)
m = len(cnt)
mean = mean * rng.normal(1, .11, (m, 1)) + rng.normal(0, 6, (m, 3))
lost = rng.random(m) < .006
mean[lost] = (150, 144, 132)
res = mean[idn]
edge = np.minimum(np.minimum(gx % 1, 1 - gx % 1), np.minimum(gy % 1, 1 - gy % 1))
g = np.clip((edge - .03) / .13, 0, 1)[..., None]
res = np.array((138, 130, 116)) * (1 - g) + res * g
grey = res.mean(-1, keepdims=True)
res = grey + (res - grey) * .80                                   # выцвело
res = res * .84 + np.array((196, 186, 166)) * .16
res *= (1 + noise(9, 5, .09) + noise(160, 7, .05))[..., None]    # пятна и потёки
OUT.parent.mkdir(parents=True, exist_ok=True)
Image.fromarray(np.clip(res, 0, 255).astype("u1")).filter(ImageFilter.GaussianBlur(.35)).save(OUT, optimize=True)
print(OUT, OUT.stat().st_size // 1024, "КБ")
