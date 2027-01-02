#!/usr/bin/env python3
"""Износ стен школы №8 -> assets/textures/school_grime.png и school_wear.png.

Запуск из корня проекта: python3 tools/models/make_school_wear.py   (нужны numpy и pillow)
school_grime: бесшовные маски для school_wall.gdshader. R крупные пятна, G потёки сверху вниз, B облезшая краска.
school_wear: наклейки на стены, раскладка в ATLAS, по ней их клеит build_school.py.
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

TEX = Path(__file__).resolve().parents[2] / "assets/textures"
# x0, y0, x1, y1 в пикселях картинки 1024 x 1024
ATLAS = {
    "patch": (896, 0, 1024, 448),
    "drip0": (0, 512, 256, 1024), "drip1": (256, 512, 512, 1024),
    "crack0": (512, 512, 704, 1024), "crack1": (704, 512, 896, 1024), "rust": (896, 512, 1024, 1024),
}


def noise(rng, w, h, low, high, power=1.0, sx=1.0, sy=1.0):
    """Бесшовный шум, частоты в волнах на 512 пикселей. sy больше 1 вытягивает его по вертикали."""
    fx, fy = np.meshgrid(np.fft.fftfreq(w, 1 / 512) * sx, np.fft.fftfreq(h, 1 / 512) * sy)
    f = np.hypot(fx, fy)
    out = np.fft.ifft2(np.fft.fft2(rng.standard_normal((h, w))) * ((f >= low) & (f <= high)) / np.maximum(f, 1) ** power).real
    return out / out.std()


def smooth(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def grime():
    rng = np.random.default_rng(81)
    wide = .5 + .19 * noise(rng, 512, 512, 1, 12, 1.1)
    runs = smooth(noise(rng, 512, 512, 3, 90, .6, 1, 12), .1, 2.6)
    peel = .5 + .17 * noise(rng, 512, 512, 2, 120, 1.15)
    save(np.stack([wide, runs, peel], -1), "school_grime")


def save(a, name):
    Image.fromarray((np.clip(a, 0, 1) * 255).astype("uint8")).save(TEX / f"{name}.png", optimize=True)


def drip(rng, w, h):
    """Грязный потёк под подоконником: сильнее у его концов, книзу сходит на нет."""
    u, v = np.meshgrid(np.linspace(-1, 1, w), np.linspace(0, 1, h))
    col = noise(rng, w, h, 2, 60, .7, 1, 30)
    reach = .55 + .2 * col + .35 * np.exp(-((np.abs(u) - .82) / .1) ** 2)
    a = np.clip(1 - v / np.maximum(reach, .12), 0, 1) ** 1.2 * (.5 + .22 * col)
    a *= (1 - smooth(np.abs(u), .9, 1)) * (1 - smooth(v, .9, 1)) * smooth(v, -.01, .01)
    return np.dstack([np.broadcast_to([.20, .175, .14], (h, w, 3)), np.clip(a * .72, 0, .45)])


def rust(rng, w, h):
    u, v = np.meshgrid(np.linspace(-1, 1, w), np.linspace(0, 1, h))
    col = noise(rng, w, h, 3, 80, .7, 1, 20)
    a = (1 - smooth(np.abs(u) + .1 * col, .15, .85)) * (1 - v) ** .8 * (.5 + .15 * col) * (1 - smooth(np.abs(u), .85, 1))
    return np.dstack([np.broadcast_to([.36, .19, .09], (h, w, 3)), np.clip(a * .8, 0, .48)])


def crack(rng, w, h):
    """Ломаная трещина сверху вниз с ответвлениями."""
    k = 4
    im = Image.new("L", (w * k, h * k))
    d = ImageDraw.Draw(im)

    def walk(x, y, turn, length, wide):
        n = int(length / 7)
        for i in range(n):
            turn = turn * .7 + rng.normal(0, .5) - (x / (w * k) - .5) * .9
            nx, ny = x + np.sin(turn) * 7 * k, y + np.cos(turn) * 7 * k
            if not .05 * w * k < nx < .95 * w * k or ny > h * k * .97:
                break
            d.line([x, y, nx, ny], fill=255, width=max(2, round(wide * k * (1 - i / n * .7))))
            x, y = nx, ny
            if wide > 2 and rng.random() < .07:
                walk(x, y, rng.choice([-1, 1]) * 1.3, length * .22, wide * .55)

    walk(w * k * .5, h * k * .02, 0, h * 1.05, 3.4)
    a = np.asarray(im.resize((w, h), Image.LANCZOS).filter(ImageFilter.GaussianBlur(.6))) / 255
    return np.dstack([np.broadcast_to([.17, .15, .13], (h, w, 3)), a * .8])


def patch(rng, w, h):
    """Закрашенное место: прямоугольник краски немного другого оттенка."""
    u, v = np.meshgrid(np.linspace(-1, 1, w), np.linspace(-1, 1, h))
    edge = np.maximum(np.abs(u), np.abs(v)) + .012 * noise(rng, w, h, 4, 60, .6)
    rgb = np.array([.66, .60, .52]) * (1 + .02 * noise(rng, w, h, 2, 80, .6, 1, .2)[..., None])
    return np.dstack([rgb, .75 * (1 - smooth(edge, .9, .96))])


def atlas():
    out = np.zeros((1024, 1024, 4))
    out[..., :3] = .3
    made = {"patch": patch, "drip": drip, "crack": crack, "rust": rust}
    for i, (name, (x0, y0, x1, y1)) in enumerate(ATLAS.items(), 92):
        out[y0:y1, x0:x1] = made[name.rstrip("01")](np.random.default_rng(i), x1 - x0, y1 - y0)
    save(out, "school_wear")


if __name__ == "__main__":
    grime()
    atlas()
