"""Создаёт текстуры щебня для дороги у школы: assets/textures/gravel_stones.png (в альфе высота камней) и gravel_stones_n.png.

Запуск из корня проекта: python tools/models/make_gravel.py
Плитка 2 x 2 м: куча гранёных камней 3-10 см. Цвет, колеи и траву задаёт материал assets/materials/gravel_grass.tres.
"""
from pathlib import Path

import numpy as np
from PIL import Image

TEX = Path("assets/textures")
N = 1024  # пикселей на сторону плитки
rng = np.random.default_rng(1780)


def noise(low, high, power):
    """Бесшовный шум: оставляет частоты от low до high периодов на плитку."""
    f = np.hypot(*np.meshgrid(np.fft.fftfreq(N, 1 / N), np.fft.fftfreq(N, 1 / N)))
    out = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * ((f >= low) & (f <= high)) / np.maximum(f, 1) ** power).real
    return out / out.std()


def blur(a, radius):
    f2 = np.fft.fftfreq(N)[:, None] ** 2 + np.fft.fftfreq(N)[None] ** 2
    return np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * (np.pi * radius) ** 2 * f2)).real


height, tone, warm = np.zeros((N, N)), np.full((N, N), .3), np.full((N, N), .03)
for _ in range(5200):
    size = np.clip(rng.lognormal(2.55, .38), 7, 27)  # радиус камня в пикселях
    half = int(size * 1.7) + 2
    cx, cy = rng.integers(0, N, 2)
    y, x = np.mgrid[-half:half + 1, -half:half + 1] / size
    lean = rng.normal(0, .28, 2)
    stone = .62 + lean[0] * x + lean[1] * y  # верхняя грань
    count = rng.integers(5, 8)
    for a in np.arange(count) * 2 * np.pi / count + rng.uniform(-.35, .35, count):  # боковые сколы
        stone = np.minimum(stone, (rng.uniform(.7, 1.15) - x * np.cos(a) - y * np.sin(a)) * rng.uniform(.9, 2.6))
    level = stone * size + rng.uniform(-3, 10)
    rows, cols = np.ix_((np.arange(-half, half + 1) + cy) % N, (np.arange(-half, half + 1) + cx) % N)
    on = (stone > 0) & (level > height[rows, cols])
    height[rows, cols] = np.where(on, level, height[rows, cols])
    tone[rows, cols] = np.where(on, np.clip(rng.normal(.76, .07), .55, .92), tone[rows, cols])
    warm[rows, cols] = np.where(on, rng.normal(.014, .011), warm[rows, cols])

rough = noise(70, 330, .5)
height = height + .22 * rough
hollow = np.clip((blur(height, 9) - height) / 11, -.4, 1) + .5 * np.clip((blur(height, 3) - height) / 4, -.2, 1)
slope = (np.roll(height, -2, 1) - np.roll(height, 2, 1) + np.roll(height, -2, 0) - np.roll(height, 2, 0)) / 8
shade = np.clip(1.04 - .75 * hollow, .25, 1.12) * np.clip(1 - .1 * slope, .8, 1.15)
tone = (tone + .025 * rough + .02 * noise(3, 20, .5)) * shade
rgb = np.stack([tone + warm, tone + warm * .4, tone - warm * .9], 2)
low, high = np.percentile(height, (1, 99))
h = np.clip((height - low) / (high - low), 0, 1)[..., None]
Image.fromarray((np.clip(np.dstack([rgb, h]), 0, 1) * 255).astype("uint8")).save(TEX / "gravel_stones.png", optimize=True)
dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * .4
dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * .4
n = np.dstack([-dx, dy, np.ones_like(dx)])
n /= np.linalg.norm(n, axis=2, keepdims=True)
Image.fromarray(((n * .5 + .5) * 255).astype("uint8")).save(TEX / "gravel_stones_n.png", optimize=True)
