shader_type spatial;
render_mode cull_back, diffuse_burley;
// Очень старый асфальт беговой дорожки: выкрошенный край, ямы до земли, сетка трещин, трава в них.
// UV: метры на карте (X, Z). Где что разбито, нарисовано в assets/textures/track_wear.png.

uniform sampler2D wear : filter_linear, repeat_disable;
uniform sampler2D cracks : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stones : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stones_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 area = vec4(426.0, 316.0, 76.0, 57.0); // угол карты износа и её размер в метрах
uniform vec3 asphalt_tint : source_color = vec3(0.54, 0.52, 0.48);
uniform vec3 dirt_tint : source_color = vec3(0.45, 0.35, 0.27);
uniform vec3 grass_tint : source_color = vec3(0.34, 0.39, 0.17);
uniform float crack_strength : hint_range(0.0, 1.0) = 0.8;
uniform float grass : hint_range(0.0, 1.0) = 0.5;

void fragment() {
	vec4 w = texture(wear, (UV - area.xy) / area.zw);
	vec3 c = texture(cracks, UV * 0.25).rgb;
	vec3 broad = texture(cracks, UV.yx * 0.043).rgb;
	vec3 g = texture(grain, UV * 0.7).rgb;
	// метры до края асфальта и до края ямы
	float edge = (w.r - 0.5) * 2.0 + (g.r - 0.8) * 0.12 - c.g * 0.05;
	float pit = (w.g - 0.5) * 2.0 + (0.8 - g.r) * 0.12 + c.g * 0.04;
	if (edge < 0.0) {
		discard; // дальше видна рыжая земля старой дорожки
	}
	float hole = smoothstep(-0.02, 0.02, pit);

	float net = c.g * smoothstep(0.3, 0.6, w.b);
	float line = clamp(max(c.r, net * 0.85), 0.0, 1.0);
	float tone = 0.3 + 0.9 * broad.b + 0.3 * (c.b - 0.7) - 0.16 * smoothstep(0.45, 0.9, w.b);
	float dusty = smoothstep(0.55, 1.0, w.b + (c.b - 0.7)) * 0.45; // земля, натасканная из ям
	vec3 top = asphalt_tint * g * tone * 1.25;
	top = mix(top, dirt_tint * 0.95, dusty);
	top = mix(top, dirt_tint * 0.35, line * crack_strength);

	// зелень растёт из трещин и от краёв
	float soil_light = dot(texture(ground, UV * 0.35).rgb, vec3(0.333)) * 1.5;
	vec3 green = grass_tint * (0.5 + 0.7 * soil_light);
	float lush = smoothstep(0.35, 0.75, w.a + (grass - 0.5) + (soil_light - 0.9) * 0.5);
	float moss = lush * max(line, 1.0 - smoothstep(0.03, 0.3, edge));
	top = mix(top, green, clamp(moss, 0.0, 1.0) * 0.9);

	// на дне ямы земля и щебень, у стенки тень
	vec4 stone = texture(stones, UV * 0.6);
	vec3 bottom = mix(dirt_tint * (0.55 + 0.5 * soil_light), stone.rgb * dirt_tint * 1.35, smoothstep(0.5, 0.75, stone.a) * 0.75);
	bottom *= mix(0.45, 1.0, smoothstep(0.0, 0.14, pit));
	top *= mix(0.72, 1.0, smoothstep(0.0, 0.05, -pit)) * mix(0.7, 1.0, smoothstep(0.0, 0.05, edge));

	ALBEDO = mix(top, bottom, hole);
	vec3 rough_top = mix(texture(grain_normal, UV * 0.7).xyz, vec3(0.5, 0.5, 1.0), line * 0.6);
	NORMAL_MAP = mix(rough_top, texture(stones_normal, UV * 0.6).xyz, hole);
	NORMAL_MAP_DEPTH = 1.3;
	// чистый накатанный асфальт чуть блестит против солнца, пыль и ямы нет
	float clean = (1.0 - hole) * (1.0 - clamp(dusty * 2.0, 0.0, 1.0)) * smoothstep(0.95, 0.6, broad.b);
	ROUGHNESS = mix(0.96, 0.62, clean);
	SPECULAR = mix(0.2, 0.45, clean);
}
