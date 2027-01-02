#!/usr/bin/env python3
"""Материалы асфальта и земли на общем шейдере assets/materials/ground_dusty.gdshader.

Запуск из корня проекта: python tools/models/make_ground_materials.py
Имена файлов не меняйте: по ним мини-карта узнаёт дороги, а звук шагов поверхность.
"""
from pathlib import Path

MAT = Path("assets/materials")
# крупный рисунок, его размер и размер зерна в метрах, цвет, пыль, пятна, шероховатость, матовость накатанных мест, сила блеска
GROUND = {
    "asphalt":       ("asphalt", 2.0, 0.9, (0.53, 0.535, 0.53), 0.3, 0.45, 1.0, 0.66, 0.45),
    "asphalt_worn":  ("asphalt_worn", 9.0, 2.0, (0.49, 0.495, 0.49), 0.28, 0.45, 1.0, 0.58, 0.5),
    "asphalt_walk":  ("asphalt_walk", 5.0, 2.0, (0.58, 0.58, 0.565), 0.35, 0.35, 0.9, 0.68, 0.4),
    "asphalt_patch": ("asphalt", 1.6, 0.8, (0.38, 0.385, 0.385), 0.25, 0.3, 1.0, 0.55, 0.5),
    "soil":          ("soil", 2.0, 1.5, (1.05, 1.0, 0.95), 0.25, 0.3, 0.8, 0.9, 0.15),
}

for name, (base, base_size, grain_size, tint, dust, contrast, bump, polish, shine) in GROUND.items():
    textures = [base, "asphalt", "asphalt_n", "track_cracks"]
    lines = ['[gd_resource type="ShaderMaterial" format=3]\n',
             '[ext_resource type="Shader" path="res://assets/materials/ground_dusty.gdshader" id="1"]']
    lines += [f'[ext_resource type="Texture2D" path="res://assets/textures/{t}.png" id="{i + 2}"]' for i, t in enumerate(textures)]
    lines += ["\n[resource]", 'shader = ExtResource("1")']
    lines += [f'shader_parameter/{key} = ExtResource("{i + 2}")' for i, key in enumerate(["base", "grain", "grain_normal", "spots"])]
    lines += ["shader_parameter/tint = Color(%g, %g, %g, 1)" % tint, f"shader_parameter/base_size = {base_size}",
              f"shader_parameter/grain_size = {grain_size}", f"shader_parameter/dust = {dust}", f"shader_parameter/contrast = {contrast}",
              f"shader_parameter/bump = {bump}", f"shader_parameter/polish = {polish}", f"shader_parameter/shine = {shine}", ""]
    (MAT / f"{name}.tres").write_text("\n".join(lines), encoding="utf-8")
