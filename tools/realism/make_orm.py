#!/usr/bin/env python3
"""Карты PBR для материалов игры: в одном PNG затенение (R), шероховатость (G), металличность (B), и карты нормалей.

Всё считается кодом из картинок самой игры, чужих текстур нет. Запуск из корня: python tools/realism/make_orm.py  (numpy pillow scipy)
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

TEX, OUT = Path("assets/textures"), Path("assets/realism")
OUT.mkdir(exist_ok=True)
rng = np.random.default_rng(2021)


def noise(n, low, high, power=1.0, stretch=(1, 1)):
    fx, fy = np.fft.fftfreq(n, 1 / n)[None] * stretch[0], np.fft.fftfreq(n, 1 / n)[:, None] * stretch[1]
    f = np.hypot(fx, fy)
    a = np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * ((f >= low) & (f <= high)) / np.maximum(f, 1) ** power).real
    return a / a.std()


def blur(a, s):
    return gaussian_filter(a, s, mode="wrap")


def orm(name, ao, rough, metal=0.0):
    rgb = np.dstack([ao, rough, np.broadcast_to(metal, ao.shape)])
    Image.fromarray((np.clip(rgb, 0, 1) * 255 + .5).astype("uint8")).save(OUT / f"{name}_orm.png", optimize=True)


def normal(name, h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    v = np.dstack([-dx, dy, np.ones_like(h)])  # Y вверх, как в Godot
    v /= np.linalg.norm(v, axis=2, keepdims=True)
    Image.fromarray(((v * .5 + .5) * 255 + .5).astype("uint8")).save(OUT / f"{name}_n.png", optimize=True)


def height(name, n=512):
    im = Image.open(TEX / f"{name}.png").convert("L").resize((n, n), Image.LANCZOS)
    h = np.asarray(im, float) / 255
    return (h - h.mean()) / max(h.std(), 1e-3)


# имя: глубина затенения швов, средняя шероховатость, насколько она гуляет, насколько швы шершавее
FROM_PICTURE = {
    "brick": (.16, .84, .06, .07), "concrete": (.08, .84, .07, .05), "concrete_old": (.1, .86, .07, .05),
    "plaster": (.07, .87, .05, .04), "slate": (.14, .8, .08, .06), "wood": (.12, .66, .1, .09),
    "tiles": (.14, .34, .1, .3), "paving_hex": (.2, .72, .09, .15), "asphalt": (.12, .86, .05, .05),
    "asphalt_worn": (.12, .8, .1, .08), "asphalt_walk": (.12, .82, .08, .08), "ribs": (.1, .5, .12, .1),
    "bark": (.2, .9, .03, .04), "worn_metal": (.08, .5, .12, .16), "facade_school": (.05, .84, .06, .04),
}
for name, (deep, rough, drift, seam) in FROM_PICTURE.items():
    n = 1024 if name.startswith("asphalt_") else 512
    h = height(name, n)
    low = np.clip(blur(h, n / 90) - blur(h, .8), 0, 2.5)  # где поверхность ниже соседей
    worn = np.clip(noise(n, 1, 6) * .6 + noise(n, 6, 40) * .4, -2, 2)
    orm(name, 1 - deep * low, rough + drift * worn + seam * low)
normal("paving_hex", blur(height("paving_hex"), 1.0), .55)
normal("facade_school", blur(noise(512, 12, 120, .6), .7), .12)

# Гладкая краска: пыль, разводы, мелкие царапины. Для материалов одного ровного цвета.
n = 512
smudge = np.clip(noise(n, 1, 5) * .6 + noise(n, 4, 24) * .5, -2, 2)
scratch = np.zeros((n, n))
yy, xx = np.mgrid[0:n, 0:n]
for _ in range(150):
    x, y, a, l = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(0, np.pi), int(rng.uniform(12, 90))
    t = np.arange(l)
    scratch[(y + np.sin(a) * t).astype(int) % n, (x + np.cos(a) * t + 3 * np.sin(t / 30)).astype(int) % n] = rng.uniform(.3, 1)
scratch = blur(scratch, .6) * 1.6
orm("paint", 1 - .05 * np.clip(-smudge, 0, 2), .5 + .1 * smudge + .22 * scratch)
normal("paint", blur(noise(n, 16, 90, .5), 1) * .8 - scratch * 1.2, .05)
# Металл: маслянистые пятна и налёт
spot = np.clip(noise(n, 3, 30, .8) - .9, 0, 1.5)
orm("metal", 1 - .08 * spot, .44 + .09 * smudge + .3 * spot + .2 * scratch, np.clip(1 - .75 * spot, 0, 1))
# Стекло: почти гладкое, но волной и с пылью по краям разводов. Из-за волны отражение ломается, как в настоящем окне
dust = np.clip(noise(n, 2, 14) * .5 + noise(n, 10, 60) * .3, 0, 2)
orm("glass", np.ones((n, n)), .05 + .09 * dust)
normal("glass", noise(n, 1, 4, .6), .55)
# Ткань: переплетение нитей
t = np.sin(xx * 2 * np.pi * 64 / n) * (np.sin(yy * 2 * np.pi * 64 / n) > 0) + np.sin(yy * 2 * np.pi * 64 / n) * (np.sin(xx * 2 * np.pi * 64 / n) > 0)
orm("fabric", 1 - .12 * np.clip(-t, 0, 1), .9 + .05 * noise(n, 2, 12))
normal("fabric", blur(t, .8), .35)
# Лужи: где собирается вода. R пятна луж, G мелкая рябь от капель
n = 512
water = noise(n, 2, 9, 1.0) + .18 * noise(n, 10, 50, .8)
Image.fromarray((np.clip(.5 + water * .2, 0, 1) * 255).astype("uint8")).save(OUT / "puddles.png", optimize=True)
