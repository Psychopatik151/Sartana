#!/usr/bin/env python3
"""Разбитый асфальт беговой дорожки у школы №8 -> assets/textures/{track_wear,track_cracks}.png.

Запуск из корня проекта: python tools/models/make_track_textures.py   (нужны numpy pillow scipy shapely)
track_wear: карта износа на всю дорожку, 5 см на точку, форма из tools/street_vectors.json.
  R расстояние до рваного края, G до края ямы (0.5 это сам край, шаг 1 это 2 м), B растрескивание, A трава.
track_cracks: плитка 4 м. R широкие трещины, G мелкая сетка, B зерно.
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter, zoom
from scipy.spatial import cKDTree
from shapely.geometry import Polygon

TEX = Path("assets/textures")
X0, Z0, W, H, PX = 426, 316, 76, 57, .05  # те же числа в tools/build_stadium.gd
WIDTH = 5.0  # как у рыжей полосы на земле
HOLES = 12  # дорожка старая, но ухоженная: выбоин немного
rng = np.random.default_rng(1986)
nx, nz = round(W / PX), round(H / PX)


def field(size):
    """Плавный шум с пятнами около size метров."""
    step = size / PX / 4
    small = gaussian_filter(rng.standard_normal((int(nz / step) + 3, int(nx / step) + 3)), 1.6)
    out = zoom(small, step * 1.05, order=3)[:nz, :nx]
    return out / out.std()


def signed(mask):
    return (distance_transform_edt(mask) - distance_transform_edt(~mask)) * PX


def draw(polygon):
    im = Image.new("1", (nx, nz))
    ImageDraw.Draw(im).polygon([((x - X0) / PX, (z - Z0) / PX) for x, z in polygon.exterior.coords], fill=1)
    return np.asarray(im)


track = Polygon(next(a["points"] for a in json.load(open("tools/street_vectors.json", encoding="utf-8"))["areas"] if a["class"] == "track"))
ring = signed(draw(track) & ~draw(track.buffer(-WIDTH)))

# Край почти целый, по нему стоит бордюр: мелкие сколы, изредка откусан кусок
bite = np.clip(field(5) - 1.7, 0, 1) * .5
edge = signed(ring - .02 - .03 * np.abs(field(.7)) - .02 * np.abs(field(.25)) - bite > 0)

# Ямы: неровные пятна, часть кучками
yy, xx = np.mgrid[0:nz, 0:nx] * PX
rough, rim = field(.8), field(.25)
holes = np.zeros((nz, nx), bool)
inside = np.argwhere(ring > .9)
spots = []
while len(spots) < HOLES:
    z, x = inside[rng.integers(len(inside))] * PX
    if spots and rng.random() < .35:  # рядом с прошлой
        x, z = spots[-1][0] + rng.uniform(-1.6, 1.6), spots[-1][1] + rng.uniform(-1.6, 1.6)
    i, j = int(z / PX), int(x / PX)
    if not (0 <= i < nz and 0 <= j < nx) or ring[i, j] < .5:
        continue
    spots.append((x, z))
    r, turn, long = rng.choice([.2, .3, .42], p=[.45, .35, .2]), rng.uniform(0, np.pi), rng.uniform(1, 1.7)
    dx, dz = xx - x, yy - z
    u, v = dx * np.cos(turn) + dz * np.sin(turn), dz * np.cos(turn) - dx * np.sin(turn)
    holes |= np.hypot(u / long, v) + .2 * rough * r + .05 * rim < r
pit = signed(holes)

near = np.exp(-np.clip(-pit, 0, None) / .8)  # вокруг ям асфальт рассыпается
damage = np.clip(.2 + .17 * field(4) + .5 * near + .12 * np.exp(-np.clip(edge, 0, None) / .5), 0, 1)
grass = np.clip(.08 + .2 * field(2.5) + .4 * np.exp(-np.clip(edge, 0, None) / .45) - .5 * (pit > -.1), 0, 1)
far = lambda d: np.clip(.5 + d / 2, 0, 1)
Image.fromarray((np.dstack([far(edge), far(pit), damage, grass]) * 255 + .5).astype("uint8")).save(TEX / "track_wear.png", optimize=True)

N = 1024


def noise(low, high, power=1.0):
    f = np.hypot(*np.meshgrid(np.fft.fftfreq(N, 1 / N), np.fft.fftfreq(N, 1 / N)))
    out = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * ((f >= low) & (f <= high)) / np.maximum(f, 1) ** power).real
    return out / out.std()


def cracks(cells, width, shake):
    v, u = np.mgrid[0:N, 0:N] / N
    u, v = (u + shake * noise(3, 60, .8)) % 1, (v + shake * noise(3, 60, .8)) % 1
    d = cKDTree(rng.uniform(0, 1, (cells, 2)), boxsize=1).query(np.dstack([u, v]), k=2, workers=-1)[0]
    return np.clip(1.4 - (d[..., 1] - d[..., 0]) * N / width, 0, 1)


wide = cracks(10, 3, .005)
wide = np.maximum(wide, cracks(7, 10, .005) * np.clip(noise(1, 6) * .6 + .7, 0, 1))
net = cracks(420, 5, .005)
grain = np.clip(.72 + .07 * noise(1, 10) + .09 * noise(90, 420, .2), 0, 1)
Image.fromarray((np.dstack([gaussian_filter(wide, .7, mode="wrap"), gaussian_filter(net, .6, mode="wrap"), grain]) * 255).astype("uint8")).save(
    TEX / "track_cracks.png", optimize=True)
