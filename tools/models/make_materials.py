"""Создаёт общие текстуры и материалы улицы: assets/textures/*.png и assets/materials/*.tres.

Запуск из корня проекта: python tools/models/make_materials.py
Цвет материала задан в .tres (albedo_color), его можно менять прямо в редакторе Godot.
"""
from pathlib import Path

import numpy as np
from PIL import Image

TEX, MAT = Path("assets/textures"), Path("assets/materials")
N = 512
rng = np.random.default_rng(8)
V, U = np.mgrid[0:N, 0:N] / N


def noise(low, high, power=1.0):
    """Бесшовный шум: оставляет частоты от low до high периодов на плитку."""
    f = np.hypot(*np.meshgrid(np.fft.fftfreq(N, 1 / N), np.fft.fftfreq(N, 1 / N)))
    spectrum = np.fft.fft2(rng.standard_normal((N, N))) * ((f >= low) & (f <= high)) / np.maximum(f, 1) ** power
    out = np.fft.ifft2(spectrum).real
    return out / out.std()


def save(name, gray, height=None, strength=2.0, tint=None):
    rgb = np.repeat(gray[..., None], 3, 2) if tint is None else gray[..., None] * np.array(tint)
    Image.fromarray((np.clip(rgb, 0, 1) * 255).astype("uint8")).save(TEX / f"{name}.png", optimize=True)
    if height is not None:
        dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
        dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
        n = np.dstack([-dx, dy, np.ones_like(dx)])
        n /= np.linalg.norm(n, axis=2, keepdims=True)
        Image.fromarray(((n * 0.5 + 0.5) * 255).astype("uint8")).save(TEX / f"{name}_n.png", optimize=True)


soft, fine = noise(2, 12), noise(40, 200, 0.3)
save("plaster", 0.92 + 0.012 * soft + 0.015 * fine, fine * 0.08, 1.0)
save("concrete", 0.86 + 0.02 * soft + 0.03 * fine, fine * 0.06, 1.0)
save("plain", 0.94 + 0.02 * soft + 0.01 * fine)
chips = np.clip(fine, -1, 3)
save("asphalt", 0.8 + 0.02 * noise(1, 6) + 0.07 * chips, chips * 0.25, 1.5)
rows, cols = 12, 4  # кирпич: 1 x 1 м на плитку
r = np.floor(V * rows)
u = U * cols + 0.5 * (r % 2)
seam = (np.minimum(u % 1, 1 - u % 1) < 0.022) | (np.minimum(V * rows % 1, 1 - V * rows % 1) < 0.07)
shade = rng.uniform(0.78, 1.0, (rows, cols))[r.astype(int), np.floor(u).astype(int) % cols]
save("brick", np.where(seam, 0.68, shade) + 0.03 * fine, np.where(seam, 0.0, 1.0) + 0.08 * fine, 0.7)
wave = np.cos(U * 2 * np.pi * 8)  # шифер: 8 волн на плитку 1.2 м, нахлёст листов по V
lap = V * 1 % 1
save("slate", 0.74 + 0.1 * wave + 0.05 * soft + 0.03 * fine - 0.25 * (lap > 0.985), wave * 2.2 + fine * 0.05, 1.0)
rib = np.clip((np.abs((U * 5) % 1 - 0.5) - 0.38) * 20, 0, 1)
save("ribs", 0.9 + 0.02 * soft - 0.1 * (np.abs(rib - 0.5) < 0.4), rib * 2, 1.0)
grain = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * np.exp(-(np.fft.fftfreq(N, 1 / N)[:, None] / 3) ** 2)).real
grain /= grain.std()
board = np.minimum(U * 8 % 1, 1 - U * 8 % 1) < 0.03
save("wood", np.where(board, 0.45, 0.85 + 0.06 * grain), np.where(board, 0, 1) + 0.05 * grain, 0.8)
tile = (np.minimum(U * 4 % 1, 1 - U * 4 % 1) < 0.02) | (np.minimum(V * 4 % 1, 1 - V * 4 % 1) < 0.02)
save("tiles", np.where(tile, 0.55, 0.88) + 0.03 * soft, np.where(tile, 0.0, 1.0), 0.6)
# Двор школы: шестигранная плитка с розоватым узором по фото, текстура 2 x 2.286 м.
# Рядов чётное число: соседние сдвинуты на полплитки, и при нечётном узор рвётся на стыке.
gx, gy = U * 6, V * 8
best = np.full((N, N), 9.0); second = best.copy(); idx = np.zeros((N, N), int)
for r_ in range(-1, 9):
    for c_ in range(-1, 7):
        dist = np.hypot(gx - c_ - .5 * (r_ % 2), (gy - r_) * .857)
        k_ = (r_ % 8) * 6 + c_ % 6
        closer = dist < best
        second = np.where(closer, best, np.minimum(second, dist))
        idx = np.where(closer, k_, idx)
        best = np.minimum(best, dist)
joint = second - best < .05
pink = np.isin(idx, [0, 1, 6, 7, 21, 22, 27, 28, 33, 34]) * 1.0
tone = np.random.default_rng(4).uniform(.9, 1.03, 48)[idx] + .025 * fine
rgb = np.stack([tone * (.78 + .02 * pink), tone * (.72 - .07 * pink), tone * (.66 - .07 * pink)], 2)
rgb[joint] = (.5, .46, .42)
Image.fromarray((np.clip(rgb, 0, 1) * 255).astype("uint8")).save(TEX / "paving_hex.png", optimize=True)
save("bark", 0.7 + 0.14 * grain + 0.05 * fine, grain * 0.5, 1.5)
# Земля и трава: почти белая текстура, цвет даёт карта цвета Terrain3D. Альфа: высота для смешивания.
blades = noise(20, 120, 0.4)
g = np.clip(0.80 + 0.10 * blades + 0.05 * noise(3, 12), 0.35, 1)
rgba = np.dstack([g, g, g * 0.94, np.clip(0.5 + blades * 0.15, 0, 1)])
Image.fromarray((rgba * 255).astype("uint8")).save(TEX / "ground_albedo_height.png", optimize=True)
dx, dy = np.roll(blades, -1, 1) - blades, np.roll(blades, -1, 0) - blades
n = np.dstack([-dx * 0.5, dy * 0.5, np.ones_like(dx)])
n /= np.linalg.norm(n, axis=2, keepdims=True)
Image.fromarray((np.dstack([n * 0.5 + 0.5, np.full_like(dx, 0.95)]) * 255).astype("uint8")).save(
    TEX / "ground_normal_roughness.png", optimize=True)

# имя: (текстура, размер плитки в метрах, цвет sRGB, шероховатость, металличность)
SOLID = {
    "plaster_white": ("plaster", 3, "#f3efe4", .95, 0), "plaster_cream": ("plaster", 3, "#ecdfb9", .95, 0),
    "plaster_yellow": ("plaster", 3, "#e3c374", .95, 0), "plaster_blue": ("plaster", 3, "#a9c6d6", .95, 0),
    "plaster_green": ("plaster", 3, "#b4c8a0", .95, 0), "plaster_pink": ("plaster", 3, "#e0b6a2", .95, 0),
    "brick_red": ("brick", 1, "#a4573f", .95, 0), "brick_white": ("brick", 1, "#dcd8cc", .95, 0),
    "plinth_grey": ("concrete", 2, "#8f8c86", .95, 0), "concrete": ("concrete", 2, "#b8b5ad", .95, 0),
    "slate": ("slate", 1.2, "#b9b5ab", .95, 0), "slate_plain": ("concrete", 2, "#a3a5a2", .95, 0),
    "roof_metal_red": ("ribs", 1, "#8e3b31", .5, .2), "roof_metal_green": ("ribs", 1, "#3e6249", .5, .2),
    "roof_metal_brown": ("ribs", 1, "#5f4234", .5, .2), "roof_bitumen": ("concrete", 3, "#4c4b4a", 1, 0),
    "wood_dark": ("wood", 1, "#6a4a33", .85, 0), "wood_light": ("wood", 1, "#b08c60", .85, 0),
    "wood_green": ("wood", 1, "#4f7d5b", .7, 0), "wood_blue": ("wood", 1, "#4d84ab", .7, 0),
    "paint_white": ("plain", 2, "#eeeeea", .6, 0), "paint_blue": ("plain", 2, "#2f6ea8", .55, 0),
    "paint_green": ("plain", 2, "#3f7a55", .55, 0), "paint_yellow": ("plain", 2, "#e3b42c", .5, 0),
    "paint_red": ("plain", 2, "#c63a30", .5, 0), "paint_black": ("plain", 2, "#242424", .5, 0),
    "grape_berries": ("plain", 2, "#4a3560", .5, 0), "metal_grey": ("plain", 2, "#a5a9ab", .45, .5),
    "metal_dark": ("plain", 2, "#3a3c3e", .5, .4), "metal_blue": ("plain", 2, "#3c6a94", .5, .2),
    "metal_green": ("plain", 2, "#3d6a4c", .5, .2), "metal_brown": ("plain", 2, "#6a4636", .5, .2),
    "glass": ("plain", 2, "#2c3b46", .08, .3), "tile_entrance": ("tiles", 1.2, "#a5644c", .7, 0),
    # asphalt.tres собирает make_ground_materials.py
    "curtain": ("plain", 2, "#aab4b8", .6, 0), "paving": ("paving_hex", 2, "#c9bfb5", .95, 0),
    "school_beige": ("plaster", 3, "#bda992", .95, 0), "school_plinth": ("plaster", 3, "#86372b", .95, 0),
    "school_maroon": ("plaster", 3, "#713527", .95, 0), "school_slate": ("slate", 1.2, "#aaa499", .95, 0),
    "school_roof_hall": ("slate", 1.2, "#85503f", .95, 0), "brick_yellow": ("brick", 1, "#c69a4c", .95, 0),
    "brick_cream": ("brick", 1, "#cfc1a3", .95, 0), "museum_roof": ("slate", 1.2, "#4d1218", .95, 0),
    "museum_metal": ("ribs", 1, "#4d1218", .6, .1), "museum_plinth": ("plaster", 3, "#87594d", .95, 0),
    "flag_blue": ("plain", 2, "#2c62b5", .8, 0), "flag_yellow": ("plain", 2, "#f0c52e", .8, 0),
    "gravel": ("asphalt", 1.5, "#9b9180", 1, 0), "bark": ("bark", 1, "#6e5b49", 1, 0),
    "paint_teal": ("plain", 2, "#2f9489", .55, 0), "sand": ("asphalt", 1.5, "#d3bb8a", 1, 0),
}
CUTOUT = ["leaves_apricot", "leaves_walnut", "leaves_acacia", "leaves_poplar", "leaves_cherry", "leaves_spruce",
          "leaves_bush", "leaves_lilac", "leaves_grape", "grass_clump", "weeds", "flowers", "chainlink"]


def material(name, texture, scale, body, normal=False):
    lines = [f'[gd_resource type="StandardMaterial3D" format=3]\n',
             f'[ext_resource type="Texture2D" path="res://assets/textures/{texture}.png" id="1"]']
    if normal:
        lines.append(f'[ext_resource type="Texture2D" path="res://assets/textures/{texture}_n.png" id="2"]')
        body += ['normal_enabled = true', 'normal_texture = ExtResource("2")']
    lines += ["\n[resource]", 'albedo_texture = ExtResource("1")', *body]
    if scale != 1:
        lines.append(f"uv1_scale = Vector3({scale:.4g}, {scale:.4g}, {scale:.4g})")
    (MAT / f"{name}.tres").write_text("\n".join(lines + ["texture_filter = 5", ""]), encoding="utf-8")


for name, (texture, size, color, rough, metal) in SOLID.items():
    rgb = [int(color[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    material(name, texture, 1 / size, [
        "albedo_color = Color(%.3f, %.3f, %.3f, 1)" % tuple(rgb), f"roughness = {rough}", f"metallic = {metal}"],
        (TEX / f"{texture}_n.png").exists())
paving = MAT / "paving.tres"  # 8 рядов вместо 7: плитка текстуры длиннее по V, шестиугольники остаются правильными
paving.write_text(paving.read_text(encoding="utf-8").replace("Vector3(0.5, 0.5, 0.5)", "Vector3(0.5, 0.4375, 0.5)"), encoding="utf-8")
for name in CUTOUT:
    body = ["transparency = 2", "alpha_scissor_threshold = 0.4", "cull_mode = 2", "roughness = 0.95",
            "metallic_specular = 0.1"]
    if name not in ("chainlink",):
        body += ["backlight_enabled = true", "backlight = Color(0.25, 0.28, 0.12, 1)"]
    material(name, name, 2 if name == "chainlink" else 1, body)
material("facade_school", "facade_school", 1, ["roughness = 0.95"])
material("leaves_spruce_blue", "leaves_spruce", 1, [
    "transparency = 2", "alpha_scissor_threshold = 0.4", "cull_mode = 2", "albedo_color = Color(1, 1.12, 1.4, 1)",
    "roughness = 0.95", "metallic_specular = 0.1"])
# Вытоптанная земля: прозрачность краёв задана в цвете вершин, см. tools/build_playground.gd
material("dirt_worn", "asphalt", 1 / 1.5, [
    "transparency = 1", "vertex_color_use_as_albedo = true", "albedo_color = Color(0.57, 0.47, 0.35, 1)",
    "roughness = 1.0", "metallic_specular = 0.1"], True)

# Потёртые скамейки: зелёная краска слезла до серого дерева, чёрная рама ржавеет. Свой генератор, чтобы не сдвинуть остальные текстуры.
rng = np.random.default_rng(21)
grain = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * np.exp(-(np.fft.fftfreq(N, 1 / N)[:, None] / 4) ** 2)).real
grain /= grain.std()
peel = .75 * noise(5, 60, 1.0) + .55 * grain + .5 * noise(1, 4)
peel = (peel - peel.mean()) / peel.std()
flake = np.clip((peel - .55) * 5, 0, 1)[..., None]
rim = np.clip(1 - np.abs(peel - .5) * 9, 0, 1)[..., None]
paint = np.array([.2, .41, .25]) * (1 + .05 * noise(2, 12) + .05 * grain)[..., None]
bare = np.array([.5, .44, .36]) * (1 + .13 * grain + .05 * noise(40, 200, .3))[..., None]
rgb = (paint * (1 - flake) + bare * flake) * (1 - .3 * rim)
Image.fromarray((np.clip(rgb, 0, 1) * 255).astype("uint8")).save(TEX / "wood_worn_green.png", optimize=True)
rust = np.clip((noise(3, 50, .9) - .6) * 3, 0, 1)[..., None]
rgb = np.array([.13, .13, .135]) * (1 - rust) + np.array([.4, .22, .13]) * (1 + .12 * noise(30, 150, .3))[..., None] * rust
Image.fromarray((np.clip(rgb, 0, 1) * 255).astype("uint8")).save(TEX / "metal_worn.png", optimize=True)
material("wood_worn_green", "wood_worn_green", 1, ["roughness = 0.9", "metallic_specular = 0.25"])
material("metal_worn", "metal_worn", 2, ["roughness = 0.8", "metallic_specular = 0.3"])
