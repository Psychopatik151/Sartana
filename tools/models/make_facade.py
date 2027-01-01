"""Рисует узор главного фасада школы №8 по фото: assets/textures/facade_school.png.

Запуск из корня проекта: python tools/models/make_facade.py
Картинка закрывает всю стену 60,7 x 11,9 м, левый край это север.
"""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

LENGTH, TOP, S = 60.68, 11.9, 64  # метры, метры, пикселей на метр
BEIGE, MAROON, SALMON = (186, 168, 148), (112, 50, 38), (186, 118, 92)


def curve(p0, p1, p2, p3, n=16):
    t = np.linspace(0, 1, n)[:, None]
    p = [np.array(q, float) for q in (p0, p1, p2, p3)]
    return [tuple(q) for q in (1 - t) ** 3 * p[0] + 3 * (1 - t) ** 2 * t * p[1] + 3 * (1 - t) * t ** 2 * p[2] + t ** 3 * p[3]]


def ess(top, x0, x1, x2, x3):
    """Граница сверху вниз: дуга к вертикали, вертикаль, дуга к середине, ниже до клина над входом."""
    return (curve((x0, top), (x0 - .7, top), (x1, 11.5), (x1, 10.6)) + curve((x1, 8.9), (x1, 8.1), (x2 + .7, 7.7), (x2, 7.6))
            + curve((x3[0], 5.55), (x3[0] - .9, 5.5), (x3[1] + .2, 5.1), (x3[1], x3[2])))


outer = ess(TOP, 7.6, 6.0, 4.9, (3.3, 1.7, 4.2))     # бордовый / лососевый
inner = ess(TOP, 5.8, 4.5, 2.7, (1.6, 0, 4.95))      # лососевый / бежевый
edge = (curve((11.4, 4.2), (12.2, 4.2), (12.65, 4.7), (12.65, 5.6)) + [(12.65, 10.5)]
        + curve((12.65, 10.2), (12.65, 10.95), (13.1, 11.35), (13.9, 11.35)) + [(13.9, TOP)])
maroon = [(0, 4.2)] + [(0, TOP)] + [(13.9, TOP)] + edge[::-1][1:]
leg = [(5.0, 0), (5.0, 4.3), (7.0, 4.3)] + curve((7.0, 4.2), (6.2, 4.2), (5.75, 3.8), (5.75, 3.0)) + [(5.75, 0)]
size = (round(LENGTH * S), round(TOP * S))
img = Image.new("RGB", size, BEIGE)
draw = ImageDraw.Draw(img)
for side in (-1, 1):
    def put(points, color):
        draw.polygon([((LENGTH / 2 + side * u) * S, (TOP - v) * S) for u, v in points], fill=color)
    put([(13, TOP), (31, TOP), (31, 11.35), (13, 11.35)], SALMON)  # полоса под карнизом
    put(maroon, MAROON)
    put([(0, TOP), *outer, (0, 4.2)], SALMON)
    put([(0, TOP), *inner], BEIGE)
    put(leg, MAROON)
rng = np.random.default_rng(8)
a = np.asarray(img.filter(ImageFilter.GaussianBlur(.8)), "float32")
small = Image.fromarray((rng.random((size[1] // 40, size[0] // 40)) * 255).astype("uint8")).resize(size, Image.BICUBIC)
stain = (np.asarray(small, "float32") / 255 - .5) * .035
fine = rng.normal(0, .012, size[::-1])
streak = np.clip(1 - np.arange(size[1])[:, None] / (1.2 * S), 0, 1) * np.repeat(rng.random(size[0] // 12 + 1), 12)[:size[0]][None] * -.03  # потёки сверху
a *= (1 + stain + fine + streak)[..., None]
Image.fromarray(np.clip(a, 0, 255).astype("uint8")).save("assets/textures/facade_school.png", optimize=True)
