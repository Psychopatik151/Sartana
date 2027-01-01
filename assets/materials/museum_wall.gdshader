shader_type spatial;
render_mode cull_back, diffuse_burley;
// Оштукатуренная крашеная стена музея, краска чуть облезла и выгорела.
// UV: метры вдоль стены. Высота берётся из самой модели, 0 это земля.

uniform sampler2D plaster : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.6, 0.51, 0.385);
uniform vec3 bare_tint : source_color = vec3(0.68, 0.64, 0.57); // штукатурка под краской
uniform vec3 dirt_tint : source_color = vec3(0.30, 0.25, 0.18);
uniform float wear : hint_range(0.0, 1.0) = 0.43; // 0 свежая краска, 1 совсем облезлая
uniform float eaves = 6.5; // высота карниза двухэтажной части, м
uniform float eaves_low = 4.3; // и одноэтажной
uniform float wing = -0.45; // левее этого места один этаж

varying vec2 wall;
varying float top;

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

void vertex() {
	top = VERTEX.x < wing ? eaves_low : eaves;
	// сдвиг по направлению стены, чтобы пятна на разных стенах не повторялись
	wall = vec2(UV.x + 40.0 + floor(NORMAL.x * 2.0 + 0.5) * 17.0 + floor(NORMAL.z * 2.0 + 0.5) * 29.0, VERTEX.y + 10.0);
}

void fragment() {
	float h = wall.y - 10.0;
	float wide = value(wall * 0.45);
	float mid = value(wall * 1.7 + 11.0);
	float small = value(wall * 6.0 + 23.0);
	float fine = value(wall * 24.0 + 5.0);
	vec3 tex = texture(plaster, UV / 3.0).rgb;

	vec3 color = tex * tint * (0.86 + 0.2 * wide + 0.08 * mid);
	// краска слезла пятнами, чаще внизу и под карнизом
	float low = 1.0 - smoothstep(0.5, 2.0, h);
	float high = smoothstep(top - 1.0, top, h);
	float peel = wide * 0.35 + mid * 0.4 + small * 0.2 + fine * 0.12 + low * 0.1 + high * 0.06;
	float limit = 1.0 - wear * 0.6;
	float bare = smoothstep(limit, limit + 0.03, peel);
	float rim = smoothstep(limit - 0.03, limit, peel) - bare;
	color = mix(color, tex * bare_tint, bare * 0.8);
	color *= 1.0 - rim * 0.25;
	// потёки от карниза и грязь от земли
	float runs = smoothstep(0.5, 0.95, value(vec2(wall.x * 4.5, wall.y * 0.25))) * smoothstep(top - 2.6, top, h);
	color = mix(color, dirt_tint, runs * wear * 0.8);
	float dirt = 1.0 - smoothstep(0.55, 1.5, h + (mid - 0.5) * 0.7);
	color = mix(color, dirt_tint, dirt * wear * 0.9);

	ALBEDO = color;
	NORMAL_MAP = texture(plaster_normal, UV / 3.0).xyz;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
