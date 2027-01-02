#!/usr/bin/env python3
"""Карта износа разбитой Жовтневої за школой №8 -> assets/textures/street_wear.png.

Запуск из корня проекта после tools/build_street.py: python tools/models/make_street_wear.py   (numpy pillow scipy shapely)
Каналы те же, что у track_wear.png из make_track_textures.py: R до рваного края, G до края ямы, B трещины, A трава.
Рисует их assets/materials/track_broken.gdshader через материал asphalt_street.tres.
"""
import json

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter, zoom
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

X0, Z0, W, H, PX = 336, 156, 246, 76, .1  # угол и размер карты, те же числа в asphalt_street.tres (Z на метр больше)
HOLES = 75  # сколько ям на всю улицу
rng = np.random.default_rng(1974)
nx, nz = round(W / PX), round(H / PX)


def field(size):
    """Плавный шум с пятнами около size метров."""
    step = max(size / PX / 4, 1)
    small = gaussian_filter(rng.standard_normal((int(nz / step) + 3, int(nx / step) + 3)), 1.6)
    out = zoom(small, step * 1.05, order=1)[:nz, :nx]
    return out / out.std()


def signed(mask):
    return (distance_transform_edt(mask) - distance_transform_edt(~mask)) * PX


data = json.load(open("tools/broken_street.json"))
line = LineString(data["line"])
# торцы дороги не крошатся: там она переходит в Куркчі и уходит вдаль
xs = [p[0] for p in data["road"]]
ends = [Point(line.coords[0]).buffer(17), line.intersection(Point(max(xs), line.interpolate(line.project(Point(max(xs), 160))).y).buffer(6)).buffer(3)]
im = Image.new("1", (nx, nz))
for p in [Polygon(data["road"]), *ends]:
    ImageDraw.Draw(im).polygon([((x - X0) / PX, (z - Z0) / PX) for x, z in p.exterior.coords], fill=1)
road = signed(np.asarray(im))
edge = signed(road - .05 - .07 * np.abs(field(.8)) - .45 * np.clip(field(5) - .9, 0, 1.2) > 0)

yy, xx = np.mgrid[0:nz, 0:nx] * PX
rough, rim = field(.9), field(.45)
holes = np.zeros((nz, nx), bool)
spots = []
while len(spots) < HOLES:
    if spots and rng.random() < .4:  # кучкой рядом с прошлой
        x, z = spots[-1][0] + rng.uniform(-1.8, 1.8), spots[-1][1] + rng.uniform(-1.5, 1.5)
    else:
        q = line.interpolate(rng.uniform(22, line.project(Point(max(xs), 160))))
        o = rng.choice([-1, 1]) * rng.normal(1.6, .8)  # чаще по колее
        x, z = q.x - X0 + o * .25, q.y - Z0 + o
    i, j = int(z / PX), int(x / PX)
    if not (0 <= i < nz and 0 <= j < nx) or road[i, j] < .5:
        continue
    spots.append((x, z))
    r, turn, long = rng.choice([.25, .4, .6, .85], p=[.35, .35, .2, .1]), rng.uniform(0, np.pi), rng.uniform(1, 1.7)
    dx, dz = xx - x, yy - z
    u, v = dx * np.cos(turn) + dz * np.sin(turn), dz * np.cos(turn) - dx * np.sin(turn)
    holes |= np.hypot(u / long, v) + .2 * rough * r + .05 * rim < r
pit = signed(holes)

near = np.exp(-np.clip(-pit, 0, None) / .7)
damage = np.clip(.34 + .2 * field(5) + .6 * near + .3 * np.exp(-np.clip(edge, 0, None) / .5), 0, 1)
grass = np.clip(.12 + .2 * field(2.5) + .6 * np.exp(-np.clip(edge, 0, None) / .35) - .5 * (pit > -.1), 0, 1)
far = lambda d: np.clip(.5 + d / 2, 0, 1)
Image.fromarray((np.dstack([far(edge), far(pit), damage, grass]) * 255 + .5).astype("uint8")).save("assets/textures/street_wear.png", optimize=True)
