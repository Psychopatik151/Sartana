shader_type spatial;
render_mode cull_back, diffuse_burley;
// Щебёночная дорога, сквозь которую проросла трава.
// UV: метры на карте. UV2.x: метры от середины дороги, UV2.y: 1 на развилке. COLOR.a: 0 там, где дорога заканчивается.

uniform sampler2D stones : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stones_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 stone_tint : source_color = vec3(0.93, 0.92, 0.89);
uniform vec3 grass_tint : source_color = vec3(0.34, 0.37, 0.17);
uniform vec3 dirt_tint : source_color = vec3(0.44, 0.37, 0.27);
uniform float half_width = 2.35;
uniform float track = 0.85; // от середины до колеи
uniform float grass : hint_range(0.0, 1.0) = 0.5;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float value(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void fragment() {
	float wide = value(UV * 0.23 + 7.0);
	float patches = value(UV * 0.75) * 0.6 + value(UV * 2.3 + 31.0) * 0.4;
	float fine = value(UV * 7.0);
	float d = mix(UV2.x, max(UV2.x, track), UV2.y);
	vec4 stone = texture(stones, UV * 0.5);
	vec3 bump = texture(stones_normal, UV * 0.5).xyz;

	float rut = 1.0 - smoothstep(0.15, 0.6, abs(d - track));
	float middle = 1.0 - smoothstep(0.2, 0.65, d);
	float side = smoothstep(half_width - 1.0, half_width + 0.1, d);
	// сколько травы: больше посередине и по краям, в колеях почти нет
	float lush = patches * 0.95 + wide * 0.3 + fine * 0.12 + middle * 0.32 + side * 0.3 - rut * 0.5 + (grass - 0.5);
	lush = smoothstep(0.78, 1.0, lush - (stone.a - 0.4) * 0.3);
	float packed = rut * smoothstep(0.35, 0.75, wide * 0.5 + patches * 0.5) * 0.55;

	vec3 soil = texture(ground, UV * 0.35).rgb;
	float light = dot(soil, vec3(0.333)) * 1.5;
	vec3 green = mix(dirt_tint, grass_tint, 0.45 + 0.55 * fine) * (0.55 + light * 0.6);
	vec3 gravel = stone.rgb * stone_tint * (0.86 + 0.24 * wide);
	gravel = mix(gravel, dirt_tint * (0.5 + 0.7 * stone.a), packed * (1.0 - stone.a * 0.6));
	ALBEDO = mix(gravel, green, lush);
	NORMAL_MAP = mix(bump, vec3(0.5, 0.5, 1.0), lush * 0.85);
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = 0.97;
	SPECULAR = 0.15;
	// рваный край: крайние камни лежат по одному
	float edge = half_width + (patches - 0.5) * 1.3 + (stone.a - 0.5) * 0.5;
	ALPHA = (1.0 - smoothstep(-0.12, 0.3, d - edge)) * smoothstep(0.25, 0.65, COLOR.a + (patches - 0.5) * 1.1 + (stone.a - 0.5) * 0.3);
}
