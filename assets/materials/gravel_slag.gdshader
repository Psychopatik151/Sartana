shader_type spatial;
render_mode cull_back, diffuse_burley;
// Шлак на волейбольной площадке: тёмные пористые камешки, местами ржавые, между ними утоптанная пыль.
// UV в метрах. Прозрачность вершин показывает, где шлак сходит на нет: край рвётся по камням.

uniform sampler2D stones : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stones_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D broad : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 slag_tint : source_color = vec3(0.42, 0.41, 0.42);
uniform vec3 rust_tint : source_color = vec3(0.46, 0.33, 0.27);
uniform vec3 dust_tint : source_color = vec3(0.34, 0.32, 0.31);
uniform float dust : hint_range(0.0, 1.0) = 0.5;

void fragment() {
	vec4 s = texture(stones, UV * 1.15);
	float patches = dot(texture(broad, UV * 0.06).rgb, vec3(0.333));
	float spots = dot(texture(broad, UV.yx * 0.21).rgb, vec3(0.333));
	if (COLOR.a + (s.a - 0.5) * 0.5 < 0.35) {
		discard;
	}
	vec3 rock = s.rgb * mix(slag_tint, rust_tint, smoothstep(0.35, 0.75, spots));
	float flat_part = smoothstep(0.75, 0.25, s.a + (patches - 0.5) * 0.8 + 0.5 - dust);
	ALBEDO = mix(rock, dust_tint * (0.5 + 0.5 * spots), flat_part * 0.75);
	NORMAL_MAP = mix(texture(stones_normal, UV * 1.15).xyz, vec3(0.5, 0.5, 1.0), flat_part * 0.6);
	ROUGHNESS = 1.0;
	SPECULAR = 0.15;
}
