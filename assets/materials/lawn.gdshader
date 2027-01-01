shader_type spatial;
render_mode cull_back, diffuse_burley;
// Живая трава поверх сухой земли. UV: метры на карте. COLOR.a: 0 там, где газон заканчивается.

uniform sampler2D ground : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 fresh_tint : source_color = vec3(0.33, 0.41, 0.17);
uniform vec3 dry_tint : source_color = vec3(0.47, 0.45, 0.25);
uniform float cover : hint_range(0.0, 1.0) = 0.85; // насколько трава закрывает землю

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
	float wide = value(UV * 0.17 + 5.0);
	float patches = value(UV * 0.8) * 0.6 + value(UV * 2.6 + 31.0) * 0.4;
	vec3 soil = texture(ground, UV * 0.35).rgb;
	float light = dot(soil, vec3(0.333)) * 1.5;
	ALBEDO = mix(dry_tint, fresh_tint, smoothstep(0.15, 0.7, wide * 0.5 + patches * 0.5)) * (0.5 + light * 0.7);
	NORMAL_MAP = vec3(texture(ground_normal, UV * 0.35).rg, 1.0);
	ROUGHNESS = 0.97;
	SPECULAR = 0.15;
	ALPHA = cover * smoothstep(0.3, 0.75, COLOR.a + (patches - 0.5) * 0.7) * (0.75 + 0.25 * patches);
}
