"""Шаг 2 рельефа: считает новую землю всей карты 4096 x 4096 м, шаг 1 м.

Настоящее: высоты Copernicus DEM GLO-30 (raw_data/dem.tif), места дорог, домов и воды по OpenStreetMap
(берутся из раскраски земли). Додумано: всё мельче 30 м, то есть бугры, ямы, канавы, волны на дорогах.

Порядок запуска в README.md, раздел «Рельеф». Результат в raw_data/relief:
    after.f32   новые высоты        delta.f32   насколько поднялась земля
    after.png   раскраска земли     water.json  поверхность реки и прудов
"""
import json
from pathlib import Path

import numpy as np
import rasterio
from PIL import Image, ImageDraw
from rasterio.crs import CRS
from rasterio.transform import from_origin
from rasterio.warp import Resampling, reproject
from scipy.ndimage import (binary_closing, binary_dilation, binary_fill_holes, distance_transform_edt, gaussian_filter,
                           label, map_coordinates, percentile_filter, zoom)

OUT = Path("raw_data/relief")
SIZE, HALF = 4096, 2048
E0, N0 = 400680, 5225730  # как в tools/build_maps.py
RNG = np.random.default_rng(1780)  # год основания Сартаны

# Сила придуманного мелкого рельефа, метры.
STREET_WAVE = 0.55  # подъёмы и спуски улиц в квартале у школы
YARD_WAVE = 0.28  # неровности дворов там же
WILD_WAVE = 0.55  # бугры на лугах и пустырях
FIELD_WAVE = 0.25  # на пашне
ROAD_WAVE = 0.22  # волны на остальных дорогах
DITCH = 0.45  # глубина канав у дорог
RIVER_DEPTH = 1.3
STREAM_DEPTH = 1.1

# Места у школы, где земля остаётся как была: x и z углов. Здесь стоят здания и площадки, которые собирают другие скрипты.
FLAT = {
    "школа и асфальт вокруг": [(371, 262), (404, 232), (436, 244), (440, 300), (415, 318), (384, 316)],
    "стадион": [(424, 314), (502, 314), (502, 374), (424, 374)],
    "футбольная площадка": [(491, 309), (529, 303), (540, 358), (500, 364)],
    "баскетбол и волейбол": [(386, 338), (432, 328), (434, 372), (396, 384)],
    "магазин": [(341, 283), (363, 306), (331, 318), (281, 318), (276, 300), (318, 282)],
    "пустырь": [(278, 322), (322, 300), (348, 312), (342, 362), (318, 380), (278, 372)],
    "Спарта": [(288, 366), (350, 336), (357, 339), (369, 387), (362, 399), (317, 411), (298, 415)],
}

# Перекрёсток с памятником: здесь улицу строит tools/build_memorial.gd, поэтому без канав и бугров, а у памятника ровный склон.
MEMORIAL = (90, 240, -215, -95)  # x от и до, z от и до
ENTRANCE = (-1964, -1936, 644, 682)  # въездной знак с деревьями: земля поднимается вся сразу
MEMORIAL_FLAT = (125, 185, -170, -125)


def smooth(a):
    a = np.clip(a, 0, 1)
    return a * a * (3 - 2 * a)


def noise(wave, seed, octaves=1):
    """Плавный шум с волной wave метров, разброс около 1."""
    rng, total = np.random.default_rng(seed), np.zeros((SIZE, SIZE), "float32")
    for k in range(octaves):
        step = wave / 2 ** (k + 1)
        n = int(SIZE / step) + 6
        knots = rng.standard_normal((n, n)).astype("float32")
        axis = np.arange(SIZE, dtype="float32") / step + 2
        rows = bspline(knots, axis, 0)
        total += bspline(rows, axis, 1) * 0.55 ** k
    return total / total.std()


def bspline(a, at, axis):
    """Кубический B-сплайн вдоль одной оси."""
    i = at.astype(int)
    t = at - i
    weights = [(1 - t) ** 3 / 6, (3 * t ** 3 - 6 * t ** 2 + 4) / 6, (-3 * t ** 3 + 3 * t ** 2 + 3 * t + 1) / 6, t ** 3 / 6]
    out = 0
    for k, w in enumerate(weights):
        w = w[:, None] if axis == 0 else w[None]
        out = out + np.take(a, i - 1 + k, axis=axis) * w
    return out.astype("float32")


def polygon(ring, grow=0.0):
    c = np.mean(ring, axis=0)
    if grow:
        ring = [(x + np.sign(x - c[0]) * grow, z + np.sign(z - c[1]) * grow) for x, z in ring]
    img = Image.new("1", (SIZE, SIZE))
    ImageDraw.Draw(img).polygon([(x + HALF, z + HALF) for x, z in ring], fill=1, outline=1)
    return np.asarray(img)


def area(box, soft):
    """1 внутри прямоугольника, плавно до 0 за soft метров снаружи."""
    at = np.arange(SIZE, dtype="float32") - HALF
    dx = np.maximum(np.maximum(box[0] - at, at - box[1]), 0)
    dz = np.maximum(np.maximum(box[2] - at, at - box[3]), 0)
    return smooth(1 - np.hypot(dx[None], dz[:, None]) / soft)


def masked_blur(a, m, sigma):
    """Среднее вокруг точки только по пикселям маски."""
    m = m.astype("float32")
    return gaussian_filter(a * m, sigma) / np.maximum(gaussian_filter(m, sigma), 1e-6)


if Path("tools/relief/applied.txt").exists():
    raise SystemExit("Рельеф уже наложен на эту карту, второй раз нельзя: неровности сложатся. Как собрать заново, написано в README.md, раздел «Рельеф».")

# ---------- исходные данные ----------
before = np.fromfile(OUT / "before.f32", "<f4").reshape(SIZE, SIZE)
paint = np.asarray(Image.open(OUT / "before.png").convert("RGBA")).copy()
rgb = paint[..., :3].astype(int)


def painted(r, g, b):
    return (np.abs(rgb - (r, g, b)).max(-1) <= 1)


road, water, building = painted(92, 92, 94), painted(62, 98, 116), painted(196, 176, 156)
path, forest, field = painted(140, 116, 84), painted(72, 96, 54), painted(176, 152, 92)
town = painted(146, 140, 104)

grid = from_origin(E0 - HALF - .5, N0 + HALF + .5, 1, 1)
dem = np.zeros((SIZE, SIZE), "float32")
raw = np.zeros((SIZE, SIZE), "float32")
with rasterio.open("raw_data/dem.tif") as src:
    for out, how in ((raw, Resampling.bilinear), (dem, Resampling.cubic_spline)):
        reproject(src.read(1), out, src_transform=src.transform, src_crs=src.crs, dst_transform=grid,
                  dst_crs=CRS.from_epsg(32637), resampling=how)

# ---------- настоящая земля без крыш и деревьев ----------
small = dem[2::4, 2::4]
cover = gaussian_filter((building * 1.0 + forest * 1.0).astype("float32"), 14)[2::4, 2::4]  # доля крыш и леса вокруг
trend = gaussian_filter(small, 11)
rough = small - trend
low = gaussian_filter(percentile_filter(rough, 30, size=19), 5) + trend  # нижняя огибающая: земля между домами
calm = gaussian_filter(small, 3.5)
near_town = smooth(gaussian_filter((cover > .04).astype("float32"), 8) * 1.6)
bare = low * near_town + calm * (1 - near_town)
ground = zoom(bare, 4, order=3, mode="nearest", grid_mode=True).astype("float32")

# ---------- квартал у школы, собранный вручную ----------
edited = binary_fill_holes(binary_closing(np.abs(before - raw)[::2, ::2] > .04, iterations=5))
parts, _ = label(edited)
edited = parts == np.bincount(parts[parts > 0]).argmax()
edited = binary_dilation(np.repeat(np.repeat(edited, 2, 0), 2, 1), iterations=4)
inside = smooth(distance_transform_edt(edited) / 45)

objects = json.loads((OUT / "objects.json").read_text())
surface = np.zeros((SIZE, SIZE), bool)
flat_list = np.array(objects["surfaces"]).reshape(-1, 2) + HALF
surface[flat_list[:, 1].clip(0, SIZE - 1), flat_list[:, 0].clip(0, SIZE - 1)] = True
surface = binary_dilation(binary_closing(surface, iterations=3), iterations=1)
made = smooth(1 - distance_transform_edt(~surface) / 14)  # 1 там, где лежат готовые дороги и тротуары
quarter = np.maximum(inside, made)

# ---------- перекрёсток с памятником ----------
calm_here = area(MEMORIAL, 20)
x0, x1, z0, z1 = (v + HALF for v in MEMORIAL_FLAT)
zz, xx = np.mgrid[z0:z1, x0:x1]
plane = np.linalg.lstsq(np.c_[xx.ravel(), zz.ravel(), np.ones(xx.size)], ground[z0:z1, x0:x1].ravel(), rcond=None)[0]
zz, xx = np.mgrid[0:SIZE, 0:SIZE]
ground += (gaussian_filter(ground, 12) - ground) * calm_here
ground += (plane[0] * xx + plane[1] * zz + plane[2] - ground) * area(MEMORIAL_FLAT, 30)
print("склон у памятника: %.1f%%" % (np.hypot(plane[0], plane[1]) * 100))

# ---------- дороги: ровно вдоль, волны и канавы ----------
road &= quarter < .5
off_road = distance_transform_edt(~(road | (surface & ~edited))).astype("float32")
level = masked_blur(ground, road, 9)
on_road = smooth(1 - (off_road - 1) / 5)
ground += (level - ground) * on_road
wild = ~(town | road | building | field | water | forest)
town_soft = gaussian_filter((town | building).astype("float32"), 6)
field_soft = gaussian_filter(field.astype("float32"), 6)
wild_soft = np.clip(1 - town_soft - field_soft, 0, 1)
waves = noise(70, 1, 2) * .55 + noise(28, 2, 2) * .3
spots = smooth(noise(90, 8) * .6 + .1)  # кочки и ямы идут местами, а не сплошь
hummocks = np.maximum(noise(21, 3, 2) - 1.0, 0) * (.25 + spots)  # отдельные кочки и холмики
hollows = np.maximum(noise(26, 4, 2) - 1.15, 0) * (.35 + spots)  # ямы и промоины
small_relief = waves * (wild_soft * WILD_WAVE + field_soft * FIELD_WAVE + town_soft * YARD_WAVE)
small_relief += hummocks * (.6 * wild_soft + .14 * town_soft) - hollows * (.8 * wild_soft + .2 * town_soft)
ground += small_relief * smooth((off_road - 1.5) / 7) * (1 - calm_here)
ground += noise(48, 5, 2) * ROAD_WAVE * on_road * (1 - calm_here)
ground -= np.maximum(noise(7, 6) - 1.5, 0) * .07 * (off_road < 1) * (1 - calm_here)  # просевший асфальт
ditch = np.exp(-((off_road - 3.4) / 1.3) ** 2) * (off_road > .5)
ground -= ditch * DITCH * np.clip(.55 + .45 * noise(60, 7), 0, 1.2) * (.55 + .45 * (1 - town_soft)) * (1 - quarter) * (1 - calm_here)
ground -= gaussian_filter(path.astype("float32"), .8) * .14  # набитые колеи и тропы

# ---------- дома на ровных площадках чуть выше улицы ----------
pads, count = label(building & (quarter < .5))
index = np.arange(1, count + 1)
sums = np.bincount(pads.ravel(), ground.ravel())[1:] / np.bincount(pads.ravel())[1:]
distance, nearest = distance_transform_edt(pads == 0, return_indices=True)
pad_level = np.r_[0, sums + .12][pads[nearest[0], nearest[1]]]
ground += (pad_level - ground) * smooth(1 - (distance - .5) / 6) * (off_road > .5) * smooth(off_road / 3)

# ---------- вода ----------
blobs, count = label(binary_closing(water, iterations=2))
thick = distance_transform_edt(water)
wide = np.zeros(count + 1, bool)
wide[np.unique(blobs[thick > 4.5])] = True
river = water & (thick > 0) & wide[blobs]
core = binary_dilation(distance_transform_edt(river) > 4.5, iterations=6) & river  # без ручьёв, которые впадают в реку
streams = water & ~core
parts, count = label(binary_dilation(core, iterations=10))
surface_level = np.full((SIZE, SIZE), np.nan, "float32")
mirror = []
for i in range(1, count + 1):
    m = core & (parts == i)
    if m.sum() < 250:
        streams |= m
        core &= ~m
        continue
    spread = binary_dilation(m, iterations=40)
    values = np.minimum(raw, calm.repeat(4, 0).repeat(4, 1))
    if np.ptp(np.nonzero(m)[0]) + np.ptp(np.nonzero(m)[1]) > 900 and m.sum() > 90000:  # река: уровень падает вдоль русла
        lv = masked_blur(values, m, 60)
    else:  # пруд: вода стоит ровно
        lv = np.full_like(ground, np.percentile(values[m], 20))
    surface_level[spread] = (lv - .35)[spread]
    mirror.append(spread)
edge = gaussian_filter((distance_transform_edt(~core) - distance_transform_edt(core)).astype("float32"), 2.5)  # без зубцов
shore, depth = np.maximum(edge, 0), np.maximum(-edge, 0)
core = edge < 0
known = ~np.isnan(surface_level)
lv = np.nan_to_num(surface_level)
bank = lv + .3 + np.clip(shore - 1.5, 0, 9) * .1  # берег поднимается от воды
ground = np.where(known & ~core, np.maximum(ground, np.minimum(bank, ground + 2.5)), ground)
slope = smooth(1 - shore / 7) * known
ground += (np.minimum(ground, lv + .25 + shore * .32) - ground) * slope  # срезаем уступ к воде
ground = np.where(core & known, lv + .2 - (RIVER_DEPTH + .2) * smooth(depth / 6), ground)
stream_soft = np.maximum(smooth(1 - distance_transform_edt(~streams) / 4.5), 0)
ground -= stream_soft * STREAM_DEPTH * (1 - quarter)
# дорога через воду идёт по насыпи: моста в игре ещё нет
crossing = road | path
over = distance_transform_edt(~(crossing & known & (shore < 25)))
dam = masked_blur(np.maximum(ground, lv + 1.0), crossing & known & (shore < 25), 8)
ground = np.where(over < 7, ground + (np.maximum(dam, ground) - ground) * smooth(1 - (over - 1.5) / 5), ground)
near_stream = binary_dilation(streams & (quarter < .5), iterations=6)
culvert = road & near_stream
over = distance_transform_edt(~culvert)
ground = np.where(over < 6, ground + (np.maximum(level, ground) - ground) * smooth(1 - (over - 1) / 4), ground)

# ---------- промоины на крутых склонах: вода стекает вниз ----------
step = 8
coarse = gaussian_filter(ground, 4)[step // 2::step, step // 2::step]
n = SIZE // step
flow = np.ones(n * n)
heights = coarse.ravel()
offsets = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]
padded = np.pad(coarse, 1, constant_values=1e9)
drops = np.stack([(coarse - padded[1 + a:1 + a + n, 1 + b:1 + b + n]) / np.hypot(a, b) for a, b in offsets])
way = drops.argmax(0).ravel()
falls = drops.max(0).ravel()
for cell in np.argsort(-heights):
    if falls[cell] > 0:
        a, b = offsets[way[cell]]
        flow[cell + a * n + b] += flow[cell]
steep = np.clip((falls.reshape(n, n) / step - .035) / .09, 0, 1)
gully = np.clip(np.log2(flow.reshape(n, n)) - 2.5, 0, 5) / 5 * steep
gully = np.maximum(zoom(gaussian_filter(gully, .7), step, order=3, mode="nearest", grid_mode=True), 0)
away = smooth((off_road - 4) / 8) * smooth((distance_transform_edt(~(building | core)) - 3) / 6)
ground -= gully * 2.6 * away * (1 - quarter) * (1 - .6 * town_soft) * (1 - calm_here)

# ---------- квартал у школы: старая земля плюс плавные волны, под предметами ровно ----------
x0, x1, z0, z1 = 60, 800, -120, 660
win = np.s_[z0 + HALF:z1 + HALF, x0 + HALF:x1 + HALF]
wish = STREET_WAVE * (noise(95, 21)[win] * .8 + noise(48, 22)[win] * .35) + YARD_WAVE * (
    noise(19, 23)[win] * .6) * smooth((distance_transform_edt(~surface[win]) - 1) / 5)
wish = np.clip(wish, -1.3, 1.3)
q = quarter[win]
outer = ground[win] - before[win]
target = outer * (1 - q) + wish * q
locks = np.zeros(target.shape, "int32")
values = [0.0]
still = np.zeros((SIZE, SIZE), bool)
for ring in FLAT.values():
    still |= polygon(ring)
locks[still[win]] = 1
values.append(0.0)
busy = binary_dilation(still[win], iterations=1)
for pad in objects["pads"]:
    shape = polygon(pad["ring"], .8)[win]
    if not shape.any():
        continue
    touching = np.unique(locks[shape])
    touching = touching[touching > 0]
    if len(touching):  # соседние предметы стоят на одной площадке
        for t in touching[touching != touching[0]]:
            if values[t] == 0.0 and t == 1:
                locks[locks == touching[0]] = 1
            else:
                locks[locks == t] = touching[0]
        locks[shape] = 1 if 1 in touching else touching[0]
    else:
        locks[shape] = len(values)
        values.append(0.0)
fixed = locks > 0
size = np.maximum(np.bincount(locks.ravel(), minlength=len(values)), 1)
mean = np.bincount(locks.ravel(), target.ravel(), minlength=len(values)) / size
mean[1] = 0
delta = np.where(fixed, mean[locks], target)
goal = delta.copy()
soft = np.maximum(made[win], smooth(distance_transform_edt(quarter[win] > .02) / 10)) > .02
for turn in range(90):  # сглаживаем стыки, не трогая площадки
    blurred = gaussian_filter(delta, 2.2)
    delta = np.where(soft, blurred + (goal - blurred) * .035, delta)
    delta = np.where(fixed, mean[locks], delta)
after = ground.copy()
after[win] = before[win] + delta
here = area(ENTRANCE, 14)
after += (before + (after - before)[here == 1].mean() - after) * here
after = np.round(after * 512) / 512  # круглые числа вдвое лучше сжимаются

# ---------- раскраска: глина на обрывах, темнее в ямах ----------
gz, gx = np.gradient(gaussian_filter(after, 1))
steepness = np.hypot(gx, gz)
clay = smooth((steepness - .32) / .35)[..., None] * (1 - quarter[..., None]) * (~(road | building | water))[..., None]
hollow = np.clip((after - gaussian_filter(after, 5)) * .55, -.14, .10) * (1 - .6 * quarter)
new = paint[..., :3] * (1 - clay * .6) + np.array((158, 128, 84)) * clay * .6
new *= 1 + hollow[..., None] * (~(building | water | road))[..., None]  # цвет дорог не трогаем: по нему ездят машины и рисуется мини-карта
dry = smooth((after - lv + .1) / .25) * known * water  # берег и насыпь были закрашены как вода
new += (np.array((134, 122, 84)) - new) * dry[..., None]
paint[..., :3] = np.clip(new, 0, 255)

after.astype("<f4").tofile(OUT / "after.f32")
(after - before).astype("<f4").tofile(OUT / "delta.f32")
Image.fromarray(paint).save(OUT / "after.png")

# ---------- поверхность воды: сетка 4 м, куски по 512 м ----------
cell = 4
cover = binary_dilation(core & known, iterations=3)
tiles = {}
for j, i in np.argwhere(cover.reshape(SIZE // cell, cell, SIZE // cell, cell).any((1, 3))):
    x, z = int(i * cell - HALF), int(j * cell - HALF)
    ys = []
    for a, b in ((0, 0), (cell, 0), (cell, cell), (0, cell)):
        v = lv[min(j * cell + b, SIZE - 1), min(i * cell + a, SIZE - 1)]
        ys.append(round(float(v), 3))
    if min(ys) == 0:
        ys = [max(ys)] * 4
    tiles.setdefault(f"{x // 512}_{z // 512}", []).append([x, z, *ys])
(OUT / "water.json").write_text(json.dumps({"cell": cell, "tiles": tiles}))

core_d = delta[fixed | (q > .95)]
print(f"высоты {after.min():.1f}..{after.max():.1f} м; правка: вся карта до {np.abs(after - before).max():.1f} м, "
      f"квартал {core_d.min():.2f}..{core_d.max():.2f} м; воды {core.sum() / 1e4:.1f} га, клеток {sum(map(len, tiles.values()))}")
slope_q = np.hypot(*np.gradient(delta))[surface[win] & (q > .5)]
print(f"добавленный уклон на улицах квартала: в среднем {slope_q.mean() * 100:.1f}%, 99% точек до {np.percentile(slope_q, 99) * 100:.0f}%, наибольший {slope_q.max() * 100:.0f}%")
