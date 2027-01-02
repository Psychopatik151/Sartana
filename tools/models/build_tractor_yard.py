#!/usr/bin/env python3
"""Двор с тракторами: МТЗ-80, бетонный забор ПО-2 и ворота -> assets/models/yard/*.glb, текстуры и материалы к ним.

Запуск из корня проекта: python3 tools/models/build_tractor_yard.py [имя ...]   (нужны bpy, numpy, pillow)
Форма снята с фото, размеры МТЗ-80 по паспорту: база 2,37 м, высота с кабиной около 2,7 м.
Трактор смотрит в +Z, начало координат на земле посередине. Расставляет всё tools/build_tractor_yard.gd.
"""
import math
import random
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector as V
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_props as bp  # noqa: E402

ASSETS = bp.ROOT.parent
N = 512
TAU = math.tau


# ---------------------------------------------------------------- текстуры и материалы

def noise(rng, low, high, power=1.0, sx=1.0, sy=1.0):
    fx, fy = np.meshgrid(np.fft.fftfreq(N, 1 / N) * sx, np.fft.fftfreq(N, 1 / N) * sy)
    f = np.hypot(fx, fy)
    out = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * ((f >= low) & (f <= high)) / np.maximum(f, 1) ** power).real
    return out / out.std()


def write_materials():
    """Крашеный металл со ржавчиной, ржавый металл, пыльная резина и старый бетон."""
    def ramp(a, lo, hi):
        return np.clip((a - lo) / (hi - lo), 0, 1)[..., None]

    def save(name, rgb, size, rough, metal, normal=None):
        Image.fromarray((np.clip(rgb, 0, 1) * 255).astype("uint8")).save(ASSETS / f"textures/{name}.png", optimize=True)
        extra = ('[ext_resource type="Texture2D" path="res://assets/textures/%s.png" id="2"]\n' % normal) if normal else ""
        on = 'normal_enabled = true\nnormal_texture = ExtResource("2")\n' if normal else ""
        (ASSETS / f"materials/{name}.tres").write_text(
            '[gd_resource type="StandardMaterial3D" format=3]\n\n'
            f'[ext_resource type="Texture2D" path="res://assets/textures/{name}.png" id="1"]\n{extra}\n[resource]\n'
            f'albedo_texture = ExtResource("1")\nroughness = {rough}\nmetallic = {metal}\n{on}'
            f'uv1_scale = Vector3({1 / size:.4g}, {1 / size:.4g}, {1 / size:.4g})\ntexture_filter = 5\n', encoding="utf-8")

    def rust(rng):
        t = noise(rng, 2, 60, .9)[..., None]
        return np.array([.34, .19, .11]) + t * np.array([.07, .04, .02]) + .02 * noise(rng, 40, 200, .3)[..., None]

    for seed, (name, color, amount) in enumerate((("worn_blue", (.22, .40, .48), 1.9), ("worn_blue_faded", (.38, .50, .53), 1.45),
                                                  ("worn_blue_rusty", (.24, .37, .43), .55), ("worn_green", (.27, .38, .30), 1.35))):
        rng = np.random.default_rng(40 + seed)
        paint = np.array(color) * (1 + .05 * noise(rng, 1, 8)[..., None] + .02 * noise(rng, 30, 200, .3)[..., None])
        streak = noise(rng, 3, 60, .8, 1, 3)      # потёки идут вниз, вдоль V
        paint = paint * (1 - .07 * ramp(streak, .6, 2.4))
        spots = noise(rng, 2, 90, 1.1) + .35 * streak
        edge = ramp(spots, amount - .35, amount)   # вокруг пятна краска темнеет
        rgb = paint * (1 - .25 * edge)
        k = ramp(spots, amount, amount + .15)
        save(name, rgb * (1 - k) + rust(rng) * k, 1.6, .75, .1)
    rng = np.random.default_rng(50)
    dark = ramp(noise(rng, 2, 50, .9), -.6, .9)
    save("worn_metal", rust(rng) * .8 * (1 - dark) + np.array([.13, .125, .12]) * (1 + .1 * noise(rng, 20, 150, .4)[..., None]) * dark, 1, .85, .25)
    dust = ramp(noise(rng, 2, 40, 1), -.5, 2.2)
    save("worn_tire", np.array([.085, .083, .08]) * (1 - dust) + np.array([.25, .225, .19]) * dust, .8, .97, 0)
    gray = .60 + .025 * noise(rng, 2, 14) + .02 * noise(rng, 40, 200, .3)
    gray -= .10 * np.clip(noise(rng, 3, 60, .7, 1, 8) - .6, 0, 2) + .25 * (noise(rng, 60, 160, .2) > 3.1)
    save("concrete_old", gray[..., None] * np.array([1, .985, .94]), 2, .95, 0, "concrete_n")
    shed_wall(save)
    bp.COLORS.update({"shed_wall": (.5, .47, .42), "worn_blue": (.06, .18, .26), "worn_blue_faded": (.16, .28, .32), "worn_blue_rusty": (.07, .15, .2),
                      "worn_green": (.06, .12, .07), "worn_metal": (.03, .02, .015), "worn_tire": (.01, .01, .01),
                      "concrete_old": (.3, .29, .26), "car_glass": (.05, .07, .06), "car_lens": (.7, .7, .7), "car_tail": (.5, .03, .02)})


def shed_wall(save):
    """Стена старой постройки по фото: низ побелен, верх из голого камня. Плитка текстуры 8 x 4 м, низ картинки это земля."""
    rng = np.random.default_rng(61)
    y = (1 - (np.arange(N) + .5) / N)[:, None] * 4
    x = (np.arange(N) + .5)[None, :] / N * 8
    soft, mid, fine = noise(rng, 1, 7, .8), noise(rng, 6, 60, .6), noise(rng, 40, 250, .2)
    row = np.floor(y / .2)                                       # ракушечник: блоки 0,4 x 0,2 м
    u = x / .4 + .5 * (row % 2)
    seam = (np.abs(u % 1 - .5) > .475) | (np.abs(y / .2 % 1 - .5) > .45)
    tone = rng.uniform(.96, 1.04, (20, 20))[row.astype(int) % 20, np.floor(u).astype(int) % 20]
    stone = np.array([.62, .56, .48]) * (tone + .04 * soft + .05 * mid + .03 * fine)[..., None]
    stone *= 1 - .07 * seam[..., None]
    drip = np.clip(noise(rng, 3, 70, .7, 1, 9) - .3, 0, 2) * np.clip((y - 2.3) / 1.2, 0, 1)   # потёки из-под крыши
    stone *= 1 - .2 * drip[..., None]
    white = np.array([.84, .84, .82]) * (1 + .018 * soft + .02 * mid + .012 * fine - .035 * seam)[..., None]
    edge = 2.2 + .025 * soft + .012 * mid
    painted = np.clip((edge - y) / .03, 0, 1) * (1 - np.clip((mid + .5 * soft - 2.7) / .15, 0, 1))   # местами облезла
    rgb = stone * (1 - painted[..., None]) + white * painted[..., None]
    dirt = np.clip(1 - y / (.38 + .12 * soft), 0, 1)[..., None] ** 1.3
    save("shed_wall", rgb * (1 - .6 * dirt) + np.array([.33, .29, .22]) * .6 * dirt, 1, .95, 0)


# ---------------------------------------------------------------- вспомогательные формы

class Mesh(bp.Mesh):
    """Как в build_props, но каждая деталь берёт свой кусок текстуры, чтобы ржавчина не повторялась."""
    def __init__(self, seed):
        super().__init__()
        self.rng, self.off = random.Random(seed), (0, 0)

    def face(self, pts, uvs, mat, normals=None):
        super().face(pts, [(u + self.off[0], v + self.off[1]) for u, v in uvs], mat, normals)

    def shift(self):
        self.off = (self.rng.random() * 3, self.rng.random() * 3)

    def box(self, *a, **k):
        self.shift()
        super().box(*a, **k)

    def tube(self, *a, **k):
        self.shift()
        super().tube(*a, **k)

    def plate(self, pts, z0, z1, front, back=None):
        self.shift()
        area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1]))
        super().plate(pts if area > 0 else pts[::-1], z0, z1, front, back or front)

    def side(self, pts, x0, x1, mat):
        """Пластина с контуром (z, y) толщиной от x0 до x1."""
        with self.at(ry=90):
            self.plate([(-z, y) for z, y in pts], x0, x1, mat)

    def quad(self, pts, mat, out):
        """Четырёхугольник лицом в сторону out."""
        p = [V(q) for q in pts]
        if (p[1] - p[0]).cross(p[2] - p[0]).dot(V(out)) < 0:
            p.reverse()
        u = (p[1] - p[0]).normalized()
        w = (p[1] - p[0]).cross(p[2] - p[0]).normalized().cross(u)
        self.face(p, [((q - p[0]).dot(u), (q - p[0]).dot(w)) for q in p], mat)

    def lathe(self, prof, mat, n=28):
        """Тело вращения вокруг оси X; prof: точки (x, r), наружная сторона слева по ходу."""
        self.shift()
        nrm = []
        for (x0, r0), (x1, r1) in zip(prof, prof[1:]):
            d = math.hypot(x1 - x0, r1 - r0) or 1
            nrm.append(((r0 - r1) / d, (x1 - x0) / d))
        L = 0
        for i, ((x0, r0), (x1, r1)) in enumerate(zip(prof, prof[1:])):
            ends = []
            for j in (i - 1, i + 1):   # гладко, если излом меньше 50 градусов
                a = nrm[i]
                if 0 <= j < len(nrm) and a[0] * nrm[j][0] + a[1] * nrm[j][1] > .64:
                    a = (a[0] + nrm[j][0], a[1] + nrm[j][1])
                ends.append(a)
            L1 = L + math.hypot(x1 - x0, r1 - r0)
            for k in range(n):
                a, b = TAU * k / n, TAU * (k + 1) / n
                P = lambda x, r, t: (x, r * math.cos(t), r * math.sin(t))   # noqa: E731
                pts = [P(x0, r0, a), P(x1, r1, a), P(x1, r1, b), P(x0, r0, b)]
                ns = [P(*ends[0], a), P(*ends[1], a), P(*ends[1], b), P(*ends[0], b)]
                R = max(r0, r1)
                uv = [(a * R, L), (a * R, L1), (b * R, L1), (b * R, L)]
                if r0 < 1e-6:
                    pts, ns, uv = pts[:3], ns[:3], uv[:3]
                elif r1 < 1e-6:
                    pts, ns, uv = [pts[0], pts[1], pts[3]], [ns[0], ns[1], ns[3]], [uv[0], uv[1], uv[3]]
                v = [V(p) for p in pts]
                mid = nrm[i]
                if (v[1] - v[0]).cross(v[2] - v[0]).dot(V(P(*mid, (a + b) / 2))) < 0:
                    pts, ns, uv = pts[::-1], ns[::-1], uv[::-1]
                self.face(pts, uv, mat, ns)
            L = L1


def arc(cz, cy, r, a0, a1, n):
    return [(cz + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n)))
            for i in range(n + 1)]


def rounded(w, y0, y1, r, n=4):
    """Контур капота: прямоугольник со скруглёнными верхними углами."""
    return [(-w, y0), (w, y0)] + arc(w - r, y1 - r, r, 0, 90, n) + arc(-w + r, y1 - r, r, 90, 180, n)


# ---------------------------------------------------------------- трактор

def wheel(b, R, W, rim, lugs, lug_h, paint):
    """Колесо вокруг оси X, наружная сторона в +X."""
    h = W / 2
    b.lathe([(-h * .72, rim), (-h * .98, rim + (R - rim) * .35), (-h, rim + (R - rim) * .6), (-h * .84, R - .03), (-h * .45, R),
             (h * .45, R), (h * .84, R - .03), (h, rim + (R - rim) * .6), (h * .98, rim + (R - rim) * .35), (h * .72, rim)], "worn_tire")
    for i in range(lugs):           # грунтозацепы «ёлочкой»
        for s in (-1, 1):
            with b.at(rx=360 * (i + (.5 if s > 0 else 0)) / lugs):
                with b.at(x=s * h * .46, y=R - .008, ry=s * 38):
                    b.box(-h * .62, h * .62, -.02, lug_h, -.05 * R, .05 * R, "worn_tire", skip="y")
    f = h * .72                     # обод и диск с обеих сторон
    b.lathe([(f, rim), (f + .012, rim), (f + .012, rim - .035), (f - .05, rim - .05), (h * .1, rim * .8), (h * .1, rim * .42),
             (h * .3, rim * .36), (h * .3, rim * .2), (h * .75, rim * .17), (h * .75, 0)], paint, 24)
    b.lathe([(-h * .1, 0), (-h * .1, rim * .8), (-f + .05, rim - .05), (-f - .012, rim - .035), (-f - .012, rim), (-f, rim)], paint, 24)
    for k in range(8):
        a = TAU * k / 8
        y, z = rim * .58 * math.cos(a), rim * .58 * math.sin(a)
        b.box(h * .1, h * .1 + .025, y - .016, y + .016, z - .016, z + .016, "worn_metal", skip="x")


REAR, FRONT = (-.95, .775, .79, .40), (1.42, .465, .475, .22)   # ось z, высота оси, радиус, ширина


def tractor(b, paint, glass=True, door=True, jacked=False, label=True):
    M = "worn_metal"
    for s in (-1, 1):
        for (z, y, R, W), x, rim, lugs, lh in ((REAR, .74, .49, 18, .035), (FRONT, .68, .27, 16, .018)):
            if jacked and s > 0 and z > 0:
                b.box(.5, .88, -.1, .2, z - .2, z + .2, "concrete_old", skip="y")     # вместо колеса блоки
                b.box(.53, .8, .2, .41, z - .16, z + .13, "wood_dark", skip="y")
                continue
            turn = 9 if z > 0 and not jacked else 0
            with b.at(x * s, y, z, ry=turn + (180 if s < 0 else 0)):
                with b.at(rx=b.rng.uniform(0, 30)):
                    wheel(b, R - lh, W, rim, lugs, lh, paint)
    # остов
    b.box(-.24, .24, .52, 1.02, -1.3, -.55, M)
    b.box(-.19, .19, .6, 1.0, -.55, .25, M)
    for s in (-1, 1):
        with b.at(s * .24, REAR[1], REAR[0], ry=90 * s):
            b.tube([(0, 0, 0), (0, 0, .34)], [.15, .1], M, 12)
        b.box(s * .25 - .035, s * .25 + .035, .6, .74, .1, 1.85, M)
        b.tube([(s * .58, .44, 1.42), (s * .58, .82, 1.42)], .045, M, 8, cap=True)
    b.tube([(-.6, .5, 1.42), (.6, .5, 1.42)], .055, M, 8)
    b.tube([(-.56, .56, 1.25), (.56, .56, 1.25)], .02, M, 6)
    b.box(-.3, .3, .6, .8, 1.83, 1.9, M)
    # двигатель, открытый с боков
    b.box(-.17, .17, .55, .82, .25, 1.3, M)
    b.box(-.2, .2, .82, 1.1, .25, 1.25, M)
    for i in range(4):
        b.box(-.25, .25, .9, 1.06, .32 + i * .23, .45 + i * .23, M)
        b.tube([(-.25, 1.02, .38 + i * .23), (-.31, .95, .42 + i * .1), (-.3, .86, .5 + i * .06)], .009, M, 5)
    b.box(-.36, -.2, .7, .87, .4, .8, M)
    for z in (.95, 1.1):
        b.tube([(-.28, .74, z), (-.28, 1.04, z)], .055, M, 10, cap=True)
    b.tube([(.29, 1.05, .35), (.29, 1.05, 1.15)], .045, M, 8, cap=True)
    b.tube([(.28, .78, .4), (.28, .78, .75)], .065, M, 10, cap=True)
    for z, r in ((1.33, .11), (1.38, .24)):
        b.tube([(0, .95, z), (0, .95, z + .03)], r, M, 12, cap=True)
    # капот, облицовка радиатора, фары
    b.plate(rounded(.32, 1.12, 1.56, .1), .12, 1.5, paint)
    b.plate(rounded(.345, .76, 1.59, .11), 1.46, 1.8, paint)
    b.plate([(-.27, .84), (.27, .84), (.27, 1.44), (-.27, 1.44)], 1.8, 1.806, "paint_black")
    for i in range(9):
        x = -.24 + i * .06
        b.box(x - .009, x + .009, .84, 1.44, 1.8, 1.825, M, skip="z")
    for y in (.82, 1.13, 1.44):
        b.box(-.28, .28, y, y + .025, 1.8, 1.83, paint, skip="z")
    for s in (-1, 1):
        for i in range(5):          # жалюзи на боковине
            b.box(*sorted((s * .344, s * .353)), .9 + i * .09, .93 + i * .09, 1.52, 1.74, "paint_black")
        b.box(*sorted((s * .34, s * .42)), 1.2, 1.24, 1.6, 1.64, M)
        with b.at(s * .46, 1.24, 1.56):
            b.tube([(0, 0, -.05), (0, 0, 0), (0, 0, .1), (0, 0, .13)], [.04, .09, .105, .105], paint, 14, cap=True)
            b.tube([(0, 0, .13), (0, 0, .137)], .09, "car_lens", 14, cap=True)
        if label:
            with b.at(s * .322, 1.34, .95, ry=90 * s):
                b.text("БЕЛАРУСЬ", 0, 0, .003, .1, "paint_white")
    # труба и воздухоочиститель
    b.tube([(.2, 1.5, .95), (.2, 1.68, .95)], .03, M, 10)
    b.tube([(.2, 1.68, .95), (.2, 1.72, .95), (.2, 2.15, .95), (.2, 2.19, .95)], [.03, .065, .065, .03], M, 12)
    b.tube([(.2, 2.19, .95), (.2, 2.56, .95), (.2, 2.62, .91)], .03, M, 10)
    b.tube([(-.2, 1.5, .45), (-.2, 1.86, .45)], .035, M, 10)
    b.tube([(-.2, 1.84, .45), (-.2, 1.96, .45), (-.2, 2.0, .45)], [.08, .08, .03], M, 12, cap=True)
    # кабина
    zf, zr, zm, w, y0, yt = .16, -1.36, -.42, .68, .98, 2.52
    b.box(-w, w, y0 - .05, y0, zr, zf, M)
    for s in (-1, 1):
        for z in (zf - .05, zm, zr):
            b.box(*sorted((s * w, s * (w - .05))), y0, yt, z, z + .05, paint, skip="yY")
        panel = [(zr + .05, 1.5), (zm, 1.5)] + [(zm, y0), (zr + .05, y0)]
        b.side(panel, *sorted((s * (w - .005), s * (w - .03))), paint)
        if door or s > 0:
            b.box(*sorted((s * (w + .005), s * (w - .025))), y0, 1.4, zm + .05, zf - .05, paint)
            b.box(*sorted((s * (w + .005), s * (w + .03))), 1.3, 1.33, zm + .08, zm + .2, "metal_grey")
        b.box(*sorted((s * w, s * (w - .03))), yt - .08, yt, zr, zf, paint)
        # подножка и ящик под дверью
        b.box(*sorted((s * .42, s * .72)), .62, .9, -.12, .16, paint)
        b.box(*sorted((s * .5, s * .8)), .42, .45, -.1, .14, M)
        for z in (-.1, .12):
            b.box(*sorted((s * .74, s * .76)), .45, .64, z, z + .02, M)
    b.box(-w + .05, w - .05, y0, 1.56, zf - .03, zf, paint)
    b.box(-w + .05, w - .05, yt - .1, yt, zf - .03, zf, paint)
    b.box(-.02, .02, 1.56, yt - .1, zf - .03, zf, paint)
    b.box(-w + .05, w - .05, y0, 1.55, zr, zr + .03, paint)
    b.box(-w + .05, w - .05, yt - .1, yt, zr, zr + .03, paint)
    b.side([(.3, yt), (.33, yt + .05), (.2, yt + .12), (-1.38, yt + .12), (-1.5, yt + .06), (-1.48, yt)], -.76, .76, paint)
    if glass:
        g = "car_glass"
        for s in (-1, 1):
            b.box(*sorted((s * (w - .02), s * (w - .026))), 1.5, yt - .08, zr + .05, zm, g)
            if door or s > 0:
                b.box(*sorted((s * (w - .01), s * (w - .016))), 1.4, yt - .08, zm + .05, zf - .05, g)
        b.box(-w + .05, w - .05, 1.56, yt - .1, zf - .02, zf - .014, g)
        b.box(-w + .05, w - .05, 1.55, yt - .1, zr + .014, zr + .02, g)
    # место водителя
    b.box(-.24, .24, 1.16, 1.3, -1.0, -.56, "paint_black")
    b.box(-.24, .24, 1.3, 1.68, -1.06, -.96, "paint_black")
    b.box(-.06, .06, y0, 1.16, -.85, -.72, M)
    b.box(-.3, .3, 1.3, 1.6, -.02, .12, M)
    b.tube([(0, 1.35, -.02), (0, 1.62, -.26)], .025, M, 8)
    with b.at(0, 1.64, -.28, rx=-48):
        ring = [(.2 * math.cos(TAU * i / 16), 0, .2 * math.sin(TAU * i / 16)) for i in range(17)]
        b.tube(ring, .014, "paint_black", 6)
        b.box(-.19, .19, -.01, .01, -.015, .015, "paint_black")
    for x in (.13, .2):
        b.tube([(x, y0, -.3), (x + .03, 1.38, -.36)], .01, M, 6, cap=True)
    # крылья задних колёс
    z, y, R = REAR[0], REAR[1], REAR[2] + .07
    a0, a1, n = 20, 158, 12
    for s in (-1, 1):
        b.side(arc(z, y, R, a0, a1, n) + arc(z, y, R - .022, a1, a0, n), *sorted((s * .5, s * 1.0)), paint)
        b.side(arc(z, y, R - .01, a0, a1, n) + arc(z, y, R - .07, a1, a0, n), *sorted((s * .985, s * 1.0)), paint)
        zl, yl = arc(z, y, R + .01, 148, 148, 1)[0]
        b.box(*sorted((s * .78, s * .92)), yl - .03, yl + .06, zl - .05, zl + .05, "car_tail")
    # навеска
    for s in (-1, 1):
        b.tube([(s * .2, .58, -1.2), (s * .36, .46, -1.95)], .03, M, 8, cap=True)
        b.tube([(s * .3, .5, -1.68), (s * .26, 1.02, -1.5)], .018, M, 6)
    b.tube([(-.3, 1.03, -1.48), (.3, 1.03, -1.48)], .03, M, 8, cap=True)
    b.tube([(0, .95, -1.28), (0, .8, -1.9)], .022, M, 8, cap=True)
    b.box(-.34, .34, .4, .46, -1.62, -1.52, M)
    # столкновения
    b.solid(-.98, .98, 0, 1.6, -1.74, -.16)
    b.solid(-.72, .72, .5, 2.64, -1.45, .25)
    b.solid(-.36, .36, .4, 1.58, .2, 1.85)
    b.solid(-.82, .82, 0, .94, .95, 1.9)


# ---------------------------------------------------------------- забор и ворота

def panel(b, y1=2.5, rows=4):
    """Плита ПО-2, 4 м: рёбра и ромбы с обеих сторон, низ утоплен в землю."""
    C, t, rim = "concrete_old", .05, .085
    y0, rib, L = -.55, .68, 4.0
    b.box(0, L, y0, y1, -t, t, C, skip="zZ")
    for ry in (0, 180):
        with b.at(x=L if ry else 0, ry=ry):
            fields = ((.1, L - .1, rib + .1, y1 - .12, 10, rows), (.1, L - .1, y0, rib, 1, 1))
            b.box(0, .1, y0, y1, t, rim, C, skip="z")
            b.box(L - .1, L, y0, y1, t, rim, C, skip="z")
            b.box(.1, L - .1, y1 - .12, y1, t, rim, C, skip="zxX")
            b.box(.1, L - .1, rib, rib + .1, t, rim, C, skip="zxX")
            for x0, x1, q0, q1, nx, ny in fields:
                b.off = (b.rng.random(), 0)
                dx, dy = (x1 - x0) / nx, (q1 - q0) / ny
                for i in range(nx):
                    for j in range(ny):
                        a, c, d, e = x0 + i * dx, x0 + (i + 1) * dx, q0 + j * dy, q0 + (j + 1) * dy
                        if nx == 1:
                            b.face([(a, d, t), (c, d, t), (c, e, t), (a, e, t)], [(a, d), (c, d), (c, e), (a, e)], C)
                            continue
                        m, h, k = (a + c) / 2, d + dy * .42, .035
                        o = [(a, d, t), (c, d, t), (c, e, t), (a, e, t)]
                        if rows > 4:
                            for v in range(4):
                                f = [o[v], o[(v + 1) % 4], (m, h, t + .065)]
                                b.face(f, [q[:2] for q in f], C)
                            continue
                        p = [(m - k, h - k, t + .06), (m + k, h - k, t + .06), (m + k, h + k, t + .06), (m - k, h + k, t + .06)]
                        b.face(p, [q[:2] for q in p], C)
                        for v in range(4):
                            f = [o[v], o[(v + 1) % 4], p[(v + 1) % 4], p[v]]
                            b.face(f, [q[:2] for q in f], C)
    b.solid(0, L, y0, y1, -rim, rim)


def foot(b):
    """Фундамент-стакан под стыком плит."""
    b.box(-.5, .5, -.6, .05, -.42, .42, "concrete_old", skip="y")
    lo = [(-.34, .05, .33), (.34, .05, .33), (.34, .05, -.33), (-.34, .05, -.33)]
    hi = [(x * .66, .48, z * .66) for x, _, z in lo]
    b.shift()
    for i in range(4):
        j = (i + 1) % 4
        n = (lo[i][0] + lo[j][0], .2, lo[i][2] + lo[j][2])
        b.quad([lo[i], lo[j], hi[j], hi[i]], "concrete_old", n)
    b.quad(hi, "concrete_old", (0, 1, 0))
    b.solid(-.4, .4, -.5, .46, -.34, .34)


def high_panel(b):
    """Плита повыше, со стороны школы: пять рядов ромбов. Ромбы с острой вершиной: треугольников вдвое меньше."""
    panel(b, 2.95, 5)


def buttress(b):
    """Бетонный упор у стыка высоких плит, выступает в сторону +Z, сверху шапка."""
    b.side([(.06, -.5), (.75, -.5), (.75, .35), (.3, 2.2), (.3, 3.0), (.06, 3.0)], -.2, .2, "concrete_old")
    b.box(-.27, .27, 3.0, 3.15, -.3, .38, "concrete_old")


def coping(b):
    """Карниз по верху плиты, 4 м."""
    b.box(0, 4, 2.94, 3.04, -.15, .15, "concrete_old", skip="xX")


SHED = (30.9, 6.5, 3.55)     # длина, глубина, высота стены


def old_shed(b):
    """Длинная постройка за футбольным полем по фото. Лицо в +Z, левый передний угол в начале координат."""
    L, D, H = SHED
    b.off = (0, 0)
    for a, c in (((0, 0), (L, 0)), ((L, 0), (L, -D)), ((L, -D), (0, -D)), ((0, -D), (0, 0))):
        d = math.dist(a, c)
        n = math.ceil(d / 4)
        for i in range(n):
            (x0, z0), (x1, z1) = ((a[0] + (c[0] - a[0]) * t, a[1] + (c[1] - a[1]) * t) for t in (i / n, (i + 1) / n))
            u0, u1 = d * i / n / 8, d * (i + 1) / n / 8
            b.face([(x0, 0, z0), (x1, 0, z1), (x1, H, z1), (x0, H, z0)], [(u0, .004), (u1, .004), (u1, H / 4), (u0, H / 4)], "shed_wall")
    b.box(-.04, L + .04, -.7, .06, -D - .04, .04, "concrete_old", skip="y")      # цоколь
    n = round(L / 3.09)                     # ребристые плиты: у стыков край толще, между ними тонкий
    w = (L + .7) / n
    for i in range(n):
        x, dy = -.35 + i * w + .012, b.rng.uniform(-.015, .015)
        out = .55 + b.rng.uniform(-.03, .03)
        e = w - .024
        low = [(0, 0), (.2, 0), (.5, .2), (e - .5, .2), (e - .2, 0), (e, 0)]
        b.plate([(x + p, H + q + dy) for p, q in low] + [(x + e, H + .32 + dy), (x, H + .32 + dy)], -D - .45, out, "concrete_old")
    b.box(-.3, L + .3, H + .3, H + .36, -D - .4, .42, "roof_bitumen", skip="y")   # рубероид
    b.box(.02, L - .02, H - .02, H + .25, -D + .02, -.02, "concrete_old", skip="yY")   # щель над стеной
    b.tube([(9, -.8, -8.2), (9, 8, -8.2)], [.16, .1], "concrete_old", 8, cap=True)      # голый столб позади
    b.solid(0, L, -.6, H + .3, -D, 0)
    b.solid(8.86, 9.14, -.6, 8, -8.34, -8.06)


def wall_post(b):
    """Столб на углу высокого забора."""
    b.box(-.15, .15, -.6, 3.02, -.15, .15, "concrete_old", skip="y")


def gate_post(b):
    b.box(-.15, .15, -.6, 2.6, -.15, .15, "concrete_old", skip="y")
    for y in (.5, 1.9):
        b.box(-.158, .158, y, y + .06, -.158, .158, "worn_metal")
    b.solid(-.15, .15, -.5, 2.6, -.15, .15)


def gate_leaf(b):
    """Створка 2,82 м: рама из трубы, лист и раскосы. Петли на x = 0, лицо в +Z."""
    G, W, y0, y1 = "worn_green", 2.82, .14, 2.3
    for x in (.04, W / 2, W - .06):
        b.box(x, x + .06, y0, y1, -.03, .03, G)
    for y in (y0, 1.15, y1 - .06):
        b.box(.04, W, y, y + .06, -.03, .03, G)
    for i in range(2):                          # два листа железа
        b.box(.05 + i * 1.385, 1.43 + i * 1.385, y0 + .02, y1 - .02, .03, .034, G)
    d = math.hypot(W - .1, y1 - y0 - .1)
    with b.at(.05, y0 + .03, -.04, rz=math.degrees(math.atan2(y1 - y0 - .1, W - .1))):
        b.box(0, d, -.025, .025, -.012, .012, G)
    for y in (.5, 1.9):
        b.tube([(0, y - .05, 0), (0, y + .11, 0)], .022, "worn_metal", 8, cap=True)
        b.box(0, .5, y, y + .05, .034, .042, "worn_metal")
    b.box(W - .16, W - .06, 1.12, 1.24, .034, .06, "worn_metal")
    b.tube([(W - .11, 1.3, .05), (W - .05, 1.34, .08), (W - .05, 1.44, .08), (W - .11, 1.48, .05)], .01, "worn_metal", 6)
    b.solid(.03, W, y0, y1, -.05, .05)


ITEMS = {
    "mtz80_blue": lambda b: tractor(b, "worn_blue"),
    "mtz80_faded": lambda b: tractor(b, "worn_blue_faded", door=False, jacked=True, label=False),
    "mtz80_rusty": lambda b: tractor(b, "worn_blue_rusty", glass=False, label=False),
    "fence_concrete": panel, "fence_concrete_foot": foot, "gate_yard_post": gate_post, "gate_yard_leaf": gate_leaf,
    "fence_concrete_high": high_panel, "fence_concrete_post": wall_post,
    "fence_buttress": buttress, "fence_coping": coping, "old_shed": old_shed,
}


def main():
    write_materials()
    bp.FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
    (bp.ROOT / "yard").mkdir(exist_ok=True)
    for seed, name in enumerate(ITEMS):
        if sys.argv[1:] and name not in sys.argv[1:]:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        b = Mesh(seed)
        ITEMS[name](b)
        b.build(name)
        bpy.ops.export_scene.gltf(filepath=str(bp.ROOT / f"yard/{name}.glb"), export_format="GLB", export_yup=True, export_apply=True,
                                  export_cameras=False, export_lights=False, export_animations=False, export_image_format="NONE")


if __name__ == "__main__":
    main()
