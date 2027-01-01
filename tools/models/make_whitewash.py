#!/usr/bin/env python3
"""Старая побелка: assets/textures/whitewash_old.png. Плитка 4 x 4 м, по горизонтали бесшовная, низ картинки это земля.

Запуск из корня проекта: python tools/models/make_whitewash.py
"""
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, gaussian_filter1d

N, M = 1024, 256  # пикселей на плитку и на метр
rng = np.random.default_rng(16)
y = (N - np.arange(N))[:, None] / M  # высота над землёй, м
step = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))


def noise(sy, sx=None):
    a = gaussian_filter(rng.standard_normal((N, N)), (sy, sx or sy), mode="wrap")
    return a / a.std()


big, mid, small, fine = noise(70), noise(18), noise(5), noise(1)
C = np.ones((N, N, 3)) * (.86, .845, .79)
C *= (1 + .025 * big + .018 * noise(3, 26) + .012 * fine)[..., None]  # мазки щёткой


def mix(mask, color, a=1.0):
    global C
    m = np.clip(mask * a, 0, 1)[..., None]
    C = C * (1 - m) + np.array(color) * m


mix(step(.3, 1.8, big + .6 * mid), (.66, .61, .52), .45)  # желтоватые разводы
runs = gaussian_filter1d(rng.standard_normal(N), 5, mode="wrap")
runs = step(.5, 2.2, runs / runs.std())[None] * step(1.1, 2.5, y + .25 * mid) * (.75 + .25 * small)
mix(runs, (.36, .34, .29), .65)  # потёки из-под крыши
peel = -.35 + mid + .55 * small + .35 * big + 1.7 * np.exp(-((y - .25) / .35) ** 2) + .5 * np.exp(-((y - 2.4) / .2) ** 2)
edge, bare = step(1.75, 1.95, peel), step(1.95, 2.05, peel)
mix(edge - bare, (.55, .53, .47), .8)
mix(bare, (.50, .47, .42))  # побелка отлетела, видна штукатурка
mix(step(2.75, 2.85, peel), (.47, .27, .19))  # а местами и кирпич
dirt = step(.75, .0, y + .13 * mid + .05 * small)
mix(dirt, (.30, .25, .18), .8)  # грязь от земли
mix(step(1.6, 2.6, noise(7)) * step(1.7, .9, y), (.42, .38, .32), .4)  # затёрто руками и мячом
Image.fromarray((np.clip(C * (1 + .02 * fine[..., None]), 0, 1) * 255).astype("uint8")).save("assets/textures/whitewash_old.png", optimize=True)
