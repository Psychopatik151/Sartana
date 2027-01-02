"""Надпись и эмблема пивного шатра у «Спарты», нарисованы кодом: python tools/models/make_tent_logo.py

Лист 1024x512: сверху слово (1024x224), снизу слева эмблема (512x288). Фон прозрачный.
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "assets/textures/tent_logo.png"
S = 4  # рисуем крупнее и уменьшаем
W, H, WORD = 1024, 512, 224
WHITE, SHADE, GOLD, BROWN, RED = (250, 248, 238), (14, 52, 26), (226, 176, 58), (112, 70, 18), (186, 34, 36)

# буквы в клетке высотой 100: (ширина, тело, вырезы)
STEM = [(0, 8), (10, 0), (30, 6), (30, 92), (22, 100), (0, 94)]
def shift(shape, dx):
    return [(x + dx, y) for x, y in shape]
O = (78, [[(39, 0), (62, 10), (78, 32), (78, 68), (62, 90), (39, 100), (16, 90), (0, 68), (0, 32), (16, 10)]],
     [[(42, 20), (52, 34), (52, 70), (36, 80), (26, 66), (26, 30)]])
LETTERS = {
    "О": O,
    "Б": (72, [STEM, [(10, 0), (58, 4), (70, -6), (66, 24), (30, 22)], [(26, 40), (54, 38), (72, 54), (72, 80), (52, 100), (18, 100), (20, 80)]],
          [[(30, 54), (42, 52), (48, 60), (48, 76), (40, 84), (30, 82)]]),
    "Л": (80, [[(22, 10), (34, 0), (56, 2), (78, 8), (80, 92), (70, 100), (50, 94), (50, 24), (44, 22), (32, 84), (20, 100), (0, 96), (-2, 78), (12, 76)]], []),
    "Н": (80, [STEM, shift(STEM, 50), [(20, 56), (62, 36), (62, 54), (20, 74)]], []),
    "Ь": (70, [STEM, [(26, 42), (52, 40), (70, 56), (70, 80), (50, 100), (18, 100), (20, 80)]],
          [[(30, 56), (40, 54), (46, 62), (46, 76), (38, 84), (30, 82)]]),
}


def word():
    mask = Image.new("L", (W * S, WORD * S))
    d = ImageDraw.Draw(mask)
    text, gap = "ОБОЛОНЬ", 9
    wide = sum(LETTERS[c][0] + gap for c in text) - gap
    k = min((W - 60) * S / wide, (WORD - 64) * S / 100)
    sx = (W - 60) * S / wide
    x = 30 * S
    for c in text:
        w, body, holes = LETTERS[c]
        at = lambda shape: [(x + px * sx, 30 * S + py * k) for px, py in shape]
        for shape in body:
            d.polygon(at(shape), fill=255)
        for shape in holes:
            d.polygon(at(shape), fill=0)
        x += (w + gap) * sx
    edge = mask.filter(ImageFilter.MaxFilter(4 * S + 1))
    back = Image.new("L", mask.size)
    back.paste(edge, (5 * S, 6 * S))
    out = Image.new("RGBA", mask.size, SHADE + (0,))
    out.paste(SHADE + (255,), mask=back)
    out.paste(SHADE + (255,), mask=edge)
    out.paste(WHITE + (255,), mask=mask)
    return out


def beast():
    """Крылатый зверь на задних лапах, смотрит вправо."""
    return [[(60, 262), (66, 236), (58, 214), (62, 178), (84, 146), (88, 112), (104, 92), (128, 88), (146, 100), (160, 104), (150, 116), (132, 118),
             (126, 138), (134, 156), (166, 146), (176, 154), (164, 164), (138, 176), (168, 186), (174, 198), (134, 196), (122, 212), (140, 236), (160, 250), (158, 262), (128, 258), (104, 232), (92, 240), (98, 262)],
            [(84, 156), (58, 138), (30, 96), (24, 60), (48, 84), (46, 50), (68, 82), (72, 54), (88, 92), (100, 130)],  # крыло
            [(66, 236), (38, 236), (22, 210), (34, 186), (26, 172), (46, 178), (42, 204), (52, 220), (68, 220)]]  # хвост


def emblem():
    out = Image.new("RGBA", (512 * S, 288 * S), BROWN + (0,))
    d = ImageDraw.Draw(out)
    for turn in (False, True):
        for grow, tone in ((7, BROWN), (0, GOLD)):
            for shape in beast():
                p = [((512 - x if turn else x) * S, y * S) for x, y in shape]
                d.polygon(p, fill=tone + (255,))
                if grow:
                    d.line(p + p[:2], fill=tone + (255,), width=grow * S, joint="curve")
    disc = lambda x, y, r, tone: d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=tone + (255,))
    for r, tone in ((88, BROWN), (83, GOLD), (70, BROWN), (67, RED), (44, GOLD), (40, (24, 96, 48))):
        disc(256, 176, r, tone)
    d.polygon([(x * S, y * S) for x, y in ((256, 142), (268, 166), (290, 176), (268, 186), (256, 210), (244, 186), (222, 176), (244, 166))], fill=GOLD + (255,))
    crown = [(206, 92), (196, 40), (222, 62), (236, 26), (256, 54), (276, 26), (290, 62), (316, 40), (306, 92)]
    d.polygon([(x * S, y * S) for x, y in crown], fill=GOLD + (255,))
    d.line([(x * S, y * S) for x, y in crown + crown[:1]], fill=BROWN + (255,), width=4 * S, joint="curve")
    ribbon = [(100, 262), (412, 262), (430, 282), (82, 282)]
    d.polygon([(x * S, y * S) for x, y in ribbon], fill=GOLD + (255,))
    return out


sheet = Image.new("RGBA", (W, H), SHADE + (0,))
sheet.paste(word().resize((W, WORD), Image.LANCZOS), (0, 0))
sheet.paste(emblem().resize((512, 288), Image.LANCZOS), (0, WORD))
sheet.save(OUT, optimize=True)
print(OUT.name, OUT.stat().st_size // 1024, "КБ")
