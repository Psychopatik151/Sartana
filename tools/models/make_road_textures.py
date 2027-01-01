"""Текстуры и материалы дорог и тротуаров: потёртый асфальт, заплаты, белёный бордюр, земля клумб.

Запуск из корня проекта: python tools/models/make_road_textures.py
Оттенок задан в .tres (albedo_color), его можно менять прямо в редакторе Godot.
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

TEX, MAT = Path("assets/textures"), Path("assets/materials")
rng = np.random.default_rng(77)


def noise(n, low, high, power=1.0):
    """Бесшовный шум: частоты от low до high периодов на плитку."""
    f = np.hypot(*np.meshgrid(np.fft.fftfreq(n, 1 / n), np.fft.fftfreq(n, 1 / n)))
    out = np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * ((f >= low) & (f <= high)) / np.maximum(f, 1) ** power).real
    return out / out.std()


def cracks(n, cells, width):
    """Сетка трещин: границы ячеек Вороного с дрожащим краем, плитка бесшовная."""
    v, u = np.mgrid[0:n, 0:n] / n
    u = (u + .006 * noise(n, 3, 60, .8)) % 1
    v = (v + .006 * noise(n, 3, 60, .8)) % 1
    near = cKDTree(rng.uniform(0, 1, (cells, 2)), boxsize=1).query(np.dstack([u % 1, v % 1]), k=2, workers=-1)[0]
    return np.clip(1 - (near[..., 1] - near[..., 0]) * n / width, 0, 1)


def save(name, rgb):
    Image.fromarray((np.clip(rgb, 0, 1) * 255 + .5).astype("uint8")).save(TEX / f"{name}.png", optimize=True)


def worn(name, n, big, small, amount, grass=0.0):
    """Асфальт средней изношенности: выцвел пятнами, местами сетка трещин и выкрошенное зерно."""
    tired = np.clip((noise(n, 1, 5) - .35) * 1.3, 0, 1)  # где покрытие устало
    line = np.maximum(cracks(n, big, 3.5) * np.clip(noise(n, 1, 6) * 1.2 + .5, 0, 1), cracks(n, small, 3) * tired)
    gray = .8 + .035 * noise(n, 1, 7) + .018 * noise(n, 10, 60) + .02 * noise(n, 80, 400, .3)
    gray += .035 * tired - .06 * np.clip(noise(n, 2, 14) - 1.3, 0, 1)
    gray *= 1 - amount * gaussian_filter(line, .6, mode="wrap")
    rgb = gray[..., None] * np.array([1, .985, .955])
    if grass:  # мох и пыль в трещинах
        m = (gaussian_filter(line, 3, mode="wrap") * grass * np.clip(noise(n, 2, 9), 0, 1))[..., None]
        rgb = rgb * (1 - m) + np.array([.42, .46, .26]) * m
    save(name, rgb)


def material(name, lines, textures):
    head = ['[gd_resource type="StandardMaterial3D" format=3]\n'] + [
        f'[ext_resource type="Texture2D" path="res://assets/textures/{t}.png" id="{i + 1}"]' for i, t in enumerate(textures)]
    (MAT / f"{name}.tres").write_text("\n".join(head + ["\n[resource]", 'albedo_texture = ExtResource("1")', *lines, "texture_filter = 5", ""]),
                                      encoding="utf-8")


def tiled(size):
    return "uv1_scale = Vector3({0:.4g}, {0:.4g}, {0:.4g})".format(1 / size)


GRAIN = ["normal_enabled = true", 'normal_texture = ExtResource("3")', "detail_enabled = true", "detail_blend_mode = 3",
         "detail_uv_layer = 1", 'detail_albedo = ExtResource("2")', 'detail_normal = ExtResource("3")',
         "uv2_scale = Vector3(0.5, 0.5, 0.5)", "roughness = 0.95"]

worn("asphalt_worn", 2048, 34, 1100, .45)
worn("asphalt_walk", 1024, 14, 320, .4, .8)
material("asphalt_worn", ["albedo_color = Color(0.72, 0.71, 0.69, 1)", *GRAIN, tiled(9)], ["asphalt_worn", "asphalt", "asphalt_n"])
material("asphalt_walk", ["albedo_color = Color(0.78, 0.765, 0.74, 1)", *GRAIN, tiled(5)], ["asphalt_walk", "asphalt", "asphalt_n"])
material("asphalt_patch", ["albedo_color = Color(0.43, 0.425, 0.42, 1)", "roughness = 0.9", "normal_enabled = true",
                           'normal_texture = ExtResource("2")', tiled(1.6)], ["asphalt", "asphalt_n"])

N = 1024
# Белёный бордюр: известь по бетону, сколы и грязь. Плитка 2 x 2 м.
chip = np.clip((.7 * noise(N, 6, 70, .9) + .5 * noise(N, 1, 6) - 1.0) * 4, 0, 1)[..., None]
lime = (.93 + .02 * noise(N, 2, 20) + .012 * noise(N, 60, 300, .3))[..., None] * np.array([1, .99, .955])
bare = (.6 + .05 * noise(N, 3, 40) + .04 * noise(N, 80, 400, .3))[..., None] * np.array([1, .96, .88])
dirt = np.clip(noise(N, 2, 24) * .16 + .07, 0, .4)[..., None]
rgb = (lime * (1 - chip) + bare * chip) * (1 - dirt) + np.array([.5, .46, .36]) * dirt
save("kerb_white", rgb)
material("kerb_white", ["roughness = 0.95", "metallic_specular = 0.2", tiled(2)], ["kerb_white"])
material("kerb_grey", ["albedo_color = Color(0.86, 0.84, 0.79, 1)", "roughness = 1.0", tiled(2)], ["concrete_old"])
# Земля в клумбе
clod = noise(N, 12, 120, .7)
rgb = (.36 + .05 * clod + .03 * noise(N, 2, 9))[..., None] * np.array([1, .8, .59])
leaf = np.clip((noise(N, 20, 90, .5) - 1.7) * 3, 0, 1)[..., None]
save("soil", rgb * (1 - leaf) + np.array([.38, .42, .2]) * leaf)
material("soil", ["roughness = 1.0", "metallic_specular = 0.1", tiled(2)], ["soil"])
# Стёртая разметка
wear = np.clip((.6 * noise(N, 4, 60, .8) + .7 * noise(N, 60, 260, .2) + 1.05) * 2.2, 0, 1)
rgb = np.repeat((.86 + .03 * noise(N, 3, 30))[..., None], 3, 2)
save("paint_worn", np.dstack([rgb, wear]))
material("paint_worn", ["transparency = 1", "albedo_color = Color(1, 1, 0.97, 0.88)", "roughness = 0.85", tiled(2)], ["paint_worn"])
material("iris", ["transparency = 2", "alpha_scissor_threshold = 0.4", "cull_mode = 2", "roughness = 0.95", "metallic_specular = 0.1",
                  "backlight_enabled = true", "backlight = Color(0.25, 0.28, 0.12, 1)"], ["iris"])
# Лежачий полицейский: потёртая резина
material("bump_yellow", ["albedo_color = Color(0.95, 0.72, 0.1, 1)", "roughness = 0.85", tiled(1.3)], ["kerb_white"])
material("bump_black", ["albedo_color = Color(0.2, 0.2, 0.2, 1)", "roughness = 0.9", tiled(1)], ["asphalt"])
