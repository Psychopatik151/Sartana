#!/usr/bin/env python3
"""Текстуры футбольной площадки у школы №8 -> assets/textures/{turf,turf_n,mesh_welded,goal_net,goal_net_old}.png.

Запуск из корня проекта: python tools/models/make_pitch_textures.py   (нужны numpy pillow)
Цвет газона и разметки задан в assets/materials/turf.tres, цвет сетки в самой текстуре.
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

TEX = Path("assets/textures")
N = 1024
rng = np.random.default_rng(8)

# Искусственный газон: короткие изогнутые волокна, плитка 0,9 м
height = Image.new("L", (N, N), 70)
draw = ImageDraw.Draw(height)
COUNT = 26000
for k in range(COUNT):
    x, y = rng.uniform(0, N, 2)
    a, bend, step = rng.uniform(0, np.pi * 2), rng.normal(0, .35), rng.uniform(4, 8)
    pts = [(x, y)]
    for _ in range(4):
        x, y, a = x + np.cos(a) * step, y + np.sin(a) * step, a + bend
        pts.append((x, y))
    tone = int(np.clip(70 + 150 * k / COUNT + rng.normal(0, 22), 20, 255))
    for ox in (-N, 0, N):
        for oy in (-N, 0, N):
            if -40 < pts[0][0] + ox < N + 40 and -40 < pts[0][1] + oy < N + 40:
                draw.line([(px + ox, py + oy) for px, py in pts], fill=tone, width=3)
h = np.asarray(height, "float32") / 255
h = sum(np.roll(h, (i, j), (0, 1)) for i in (-1, 0, 1) for j in (-1, 0, 1)) / 9  # мягче, чтобы не рябило
lo, hi = np.percentile(h, (2, 98))
tone = np.clip(.3 + .7 * (h - lo) / (hi - lo), 0, 1)
Image.fromarray((tone * 255).astype("uint8")).convert("RGB").save(TEX / "turf.png", optimize=True)
dx, dy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 2.5, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 2.5
n = np.dstack([-dx, dy, np.ones_like(dx)])
n /= np.linalg.norm(n, axis=2, keepdims=True)
Image.fromarray(((n * .5 + .5) * 255).astype("uint8")).save(TEX / "turf_n.png", optimize=True)

V, U = (np.mgrid[0:N, 0:N] + .5) / N


def near(t, count, width):
    """Покрытие линии шириной width плитки, count линий на плитку, край в пиксель."""
    d = np.abs((t * count + .5) % 1 - .5) / count
    return np.clip((width / 2 - d) * N + .5, 0, 1)


def wires(name, alpha, rgb):
    out = np.zeros((N, N, 4), "uint8")
    out[..., :3] = rgb
    out[..., 3] = alpha * 255
    Image.fromarray(out).save(TEX / f"{name}.png", optimize=True)


# Сварная сетка забора: прутья 6 мм, ячейка 5 x 20 см, плитка 1 м
wires("mesh_welded", np.maximum(near(U, 20, .0065), near(V, 5, .008)), (30, 54, 42))
# Сетка ворот: ромбы 10 см, плитка 0,5 м
wires("goal_net", np.maximum(near(U + V, 5, .014), near(U - V, 5, .014)), (232, 232, 226))
# Старая толстая сетка больших ворот: нитки местами разлохмачены, плитка 0,5 м
fray = .8 + .25 * np.sin(2 * np.pi * (3 * U + 2 * V)) * np.sin(2 * np.pi * (5 * V - U))
wires("goal_net_old", np.maximum(near(U + V, 4, .03 * fray), near(U - V, 4, .03 * fray)), (226, 222, 205))
