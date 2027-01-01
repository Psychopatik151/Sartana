"""Рисует assets/textures/shop_window.png: что видно за витринами магазина у школы.

Запуск из корня проекта: python tools/models/make_shop_window.py
Слева тёплая тусклая витрина с зеленью и плакатом, справа яркий холодильник с товаром. Этикетки выдуманные.
"""
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "assets/textures/shop_window.png"
W, H, K = 512, 384, 3  # одна витрина 2.0 x 1.5 м, рисуем втрое крупнее
rnd = random.Random(8)


def shade(c, k):
    return tuple(max(0, min(255, int(v * k))) for v in c)


def bottle(d, x, y, w, h, body, cap):
    d.rounded_rectangle([x, y - h * .68, x + w, y], w * .25, fill=body)
    d.polygon([(x + w * .1, y - h * .64), (x + w * .9, y - h * .64), (x + w * .66, y - h * .86), (x + w * .34, y - h * .86)], fill=body)
    d.rectangle([x + w * .32, y - h, x + w * .68, y - h * .86], fill=cap)
    d.rectangle([x, y - h * .48, x + w, y - h * .24], fill=(246, 243, 236))
    d.rectangle([x + w * .72, y - h * .66, x + w * .86, y], fill=shade(body, .8))


def box(d, x, y, w, h, body):
    d.rectangle([x, y - h, x + w, y], fill=body)
    d.rectangle([x + w * .15, y - h * .75, x + w * .85, y - h * .4], fill=(250, 246, 236))
    d.rectangle([x + w * .88, y - h, x + w, y], fill=shade(body, .8))


def shelves(d, x0, x1, levels, plan, board):
    for y, (kind, colors, w, h) in zip(levels, plan):
        x = x0 + 8
        while x + w < x1 - 4:
            c = colors[int((x - x0) // (w * 4.2)) % len(colors)]
            hh = h * rnd.uniform(.94, 1)
            if kind == "bottle":
                bottle(d, x, y, w, hh, c, (235, 235, 235) if c[0] > 150 else (200, 40, 40))
            else:
                box(d, x, y, w, hh, c)
            x += w + 5
        d.rectangle([x0, y, x1, y + 11], fill=board)
        for t in range(int(x0) + 30, int(x1) - 40, 96):  # ценники
            d.rectangle([t, y + 1, t + 34, y + 10], fill=(255, 244, 120))


def leaves(d, x0, x1, y0, y1, n):
    for _ in range(n):
        x, y, s = rnd.uniform(x0, x1), rnd.uniform(y0, y1), rnd.uniform(30, 64)
        c = rnd.choice([(70, 108, 52), (96, 136, 62), (130, 160, 84), (54, 84, 44), (160, 178, 104)])
        a = rnd.uniform(-1, 1)
        d.polygon([(x, y), (x + s * .5 + a * 8, y - s * .5), (x + a * s, y - s * 1.7), (x - s * .5 + a * 8, y - s * .5)], fill=c)


def left():
    im = Image.new("RGB", (W * K, H * K), (150, 138, 100))
    d = ImageDraw.Draw(im)
    w, h = im.size
    d.rectangle([0, 0, w * .33, h], fill=(96, 84, 74))
    shelves(d, 0, w * .33, [h * .62, h * .97], [("box", [(120, 70, 50), (70, 90, 110)], 70, 150), ("box", [(60, 60, 70), (140, 100, 60)], 90, 230)], (70, 52, 38))
    d.rectangle([40, 50, w * .3, h * .33], fill=(226, 158, 160))  # плакат
    d.ellipse([90, 90, 270, 270], fill=(200, 62, 78))
    d.rectangle([300, 120, 450, 150], fill=(250, 236, 226))
    d.rectangle([300, 180, 420, 205], fill=(250, 236, 226))
    leaves(d, w * .35, w, h * .22, h * .9, 1300)
    for x in (w * .42, w * .6, w * .8, w * .95):  # горшки
        d.polygon([(x - 75, h * .84), (x + 75, h * .84), (x + 55, h), (x - 55, h)], fill=(168, 92, 58))
        d.rectangle([x - 84, h * .82, x + 84, h * .855], fill=(186, 106, 68))
    return im.point(lambda v: int(v * .62))


def right():
    im = Image.new("RGB", (W * K, H * K), (236, 244, 250))
    d = ImageDraw.Draw(im)
    w, h = im.size
    d.rectangle([0, 0, w, h * .07], fill=(255, 255, 255))  # лампа
    red, dark, white, blue = (206, 34, 40), (92, 30, 26), (244, 248, 252), (150, 196, 232)
    shelves(d, 0, w * .68, [h * .36, h * .665, h * .96], [
        ("box", [white, (214, 232, 244), (250, 226, 190)], 74, 190), ("bottle", [red, red, dark, red], 54, 300),
        ("bottle", [white, blue, white, red], 62, 290)], (205, 214, 220))
    d.rectangle([w * .68, 0, w * .71, h], fill=(120, 134, 142))
    d.rectangle([w * .71, 0, w, h], fill=(206, 236, 242))
    shelves(d, w * .71, w, [h * .4], [("box", [(120, 190, 210), (240, 244, 240)], 84, 210)], (190, 206, 212))
    leaves(d, w * .74, w * .98, h * .66, h * .98, 90)
    return im


sheet = Image.new("RGB", (W * 2, H))
for i, side in enumerate((left(), right())):
    sheet.paste(side.resize((W, H), Image.LANCZOS).filter(ImageFilter.GaussianBlur(.5)), (W * i, 0))
sheet.save(OUT, optimize=True)
