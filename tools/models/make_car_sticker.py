"""Делает наклейку «Боевая Классика» на заднее стекло копейки из чёрно-белой картинки.

Запуск из корня проекта: python tools/models/make_car_sticker.py raw_data/combat_classic.png
Чёрное на картинке становится непрозрачным, белое прозрачным. Цвет самой наклейки задаёт
albedo_color в assets/materials/car_sticker.tres. Размер на стекле: STICKER_WIDTH в build_car_2101.py.
Результат: assets/textures/car_sticker.png.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

OUT = Path("assets/textures/car_sticker.png")
WIDTH, BIG = 1024, 12  # ширина результата и во сколько раз увеличить перед обводкой

ink = 255 - np.asarray(Image.open(sys.argv[1]).convert("L"), dtype=float)
rows, cols = np.where(ink > 128)
ink = ink[rows.min() - 4:rows.max() + 5, cols.min() - 4:cols.max() + 5]
large = Image.fromarray(ink.astype(np.uint8)).resize((ink.shape[1] * BIG, ink.shape[0] * BIG), Image.BICUBIC)
smooth = gaussian_filter(np.asarray(large, dtype=float), BIG * 0.45)  # убирает ступеньки и шум JPEG
solid = Image.fromarray(((smooth > 127) * 255).astype(np.uint8))
mask = solid.resize((WIDTH, round(WIDTH * ink.shape[0] / ink.shape[1] / 4) * 4), Image.LANCZOS)
white = Image.new("L", mask.size, 255)
Image.merge("RGBA", (white, white, white, mask)).save(OUT)
print(OUT, mask.size)
