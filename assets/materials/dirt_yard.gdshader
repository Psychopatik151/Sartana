shader_type spatial;
render_mode cull_back, diffuse_burley;
// Укатанная земля со старым щебнем и остатками асфальта, край рваный, местами пробивается трава.
// UV: метры на карте (X, Z). COLOR.r: метры до края, делённые на 4. UV2.x: метры до середины проезда, UV2.y: метры до забора.

uniform sampler2D soil : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stones : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stones_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
uniform vec3 dust_tint : source_color = vec3(0.69, 0.63, 0.57);
uniform vec3 damp_tint : source_color = vec3(0.5, 0.445, 0.39);
uniform vec3 old_asphalt_tint : source_color = vec3(0.56, 0.54, 0.51);
uniform vec3 grass_tint : source_color = vec3(0.35, 0.42, 0.16);

void fragment() {
	// одна и та же мягкая картинка в трёх масштабах, чтобы пятна не повторялись
	float wide = clamp((texture(clouds, UV * 0.021).r - 0.9) * 8.0 + 0.5, 0.0, 1.0);
	float patches = clamp((texture(clouds, UV.yx * 0.083 + 0.37).r - 0.9) * 8.0 + 0.5, 0.0, 1.0);
	float near = clamp((texture(clouds, UV * 0.31 + 0.71).r - 0.9) * 8.0 + 0.5, 0.0, 1.0);
	vec4 stone = texture(stones, UV * 0.55);
	float grain = dot(texture(soil, UV * 0.45).rgb, vec3(0.333)) * 5.0;

	float edge = COLOR.r * 4.0 - 0.9 + (patches - 0.5) * 0.9 + (near - 0.5) * 0.7 + (stone.a - 0.5) * 0.35;
	if (edge < 0.0) {
		discard; // дальше земля самой карты
	}
	float lane = UV2.x + (near - 0.5) * 1.6 + (patches - 0.5) * 1.4;
	float packed = clamp(smoothstep(4.0, 1.0, lane) + (patches - 0.5) * 0.5, 0.0, 1.0);
	vec3 dirt = mix(damp_tint, dust_tint, clamp(wide * 0.45 + patches * 0.35 + packed * 0.35, 0.0, 1.0));
	dirt *= 0.78 + 0.24 * clamp(grain, 0.0, 1.6);
	// серые остатки старого асфальта
	float old = smoothstep(0.56, 0.68, wide * 0.55 + near * 0.3 + (1.0 - patches) * 0.25);
	dirt = mix(dirt, old_asphalt_tint * (0.8 + 0.22 * grain), old * 0.55);
	// мелкий щебень, втоптанный в землю
	float loose = smoothstep(0.55, 0.95, stone.a * 0.6 + near * 0.3 + patches * 0.3 + (1.0 - packed) * 0.1) * 0.45;
	dirt = mix(dirt, stone.rgb * dust_tint * 1.15, loose);

	// полосы травы вдоль проезда, местами вытоптаны, и бурьян под забором
	float strip = (1.0 - smoothstep(0.15, 0.95, abs(lane - 4.6))) * smoothstep(0.3, 0.6, wide * 0.6 + patches * 0.4 + COLOR.g - 0.5);
	strip = max(strip, (1.0 - smoothstep(0.2, 1.1, UV2.y)) * 0.9);
	float lush = strip * 0.95 + (near - 0.5) * 0.3 + (grain - 1.0) * 0.3;
	lush = max(smoothstep(0.35, 0.75, lush), (1.0 - smoothstep(0.0, 0.7, edge)) * 0.45);
	vec3 green = grass_tint * (0.55 + 0.5 * grain);

	ALBEDO = mix(dirt, green, lush * 0.85);
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), texture(stones_normal, UV * 0.55).xyz, 0.15 + 0.55 * loose);
	ROUGHNESS = 0.97;
	SPECULAR = 0.15;
}
