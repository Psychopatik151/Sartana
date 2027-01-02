"""Украинский номер для моделей машин. Все номера вымышленные."""
from PIL import Image, ImageDraw, ImageFont


def draw_plate(path, text):
    """Номер 520 x 112 мм образца 2015 года: синяя полоса с флагом слева, чёрные знаки."""
    s = 4  # пикселей на миллиметр
    image = Image.new("RGB", (520 * s, 112 * s), (238, 239, 236))
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle((3 * s, 3 * s, 517 * s, 109 * s), 8 * s, outline=(15, 15, 15), width=3 * s)
    draw.rounded_rectangle((6 * s, 6 * s, 50 * s, 106 * s), 5 * s, fill=(0, 71, 171))
    draw.rectangle((40 * s, 6 * s, 50 * s, 106 * s), fill=(0, 71, 171))
    draw.rectangle((13 * s, 18 * s, 43 * s, 28 * s), fill=(0, 91, 187))
    draw.rectangle((13 * s, 28 * s, 43 * s, 38 * s), fill=(255, 213, 0))
    draw.rectangle((13 * s, 18 * s, 43 * s, 38 * s), outline=(225, 230, 240), width=s // 2)
    font = "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"
    draw.text((28 * s, 80 * s), "UA", fill="white", font=ImageFont.truetype(font, 24 * s), anchor="mm")

    def sign(text, left, right):
        big = ImageFont.truetype(font, 130 * s)
        box = big.getbbox(text)
        tile = Image.new("L", (box[2] - box[0], box[3] - box[1]), 0)
        ImageDraw.Draw(tile).text((-box[0], -box[1]), text, fill=255, font=big)
        tile = tile.resize(((right - left) * s, 76 * s), Image.LANCZOS)
        image.paste((15, 15, 15), (left * s, 18 * s), tile)

    first, digits, last = text.split()
    x = 62
    for part in (first, digits, last):
        for letter in part:
            sign(letter, x + (8 if letter == "1" else 0), x + (30 if letter == "1" else 42))
            x += 50
        x += 21
    path.parent.mkdir(parents=True, exist_ok=True)
    image.resize((1040, 224), Image.LANCZOS).save(path)
