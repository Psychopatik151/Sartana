shader_type spatial;
render_mode cull_back, diffuse_burley;
// Крашеная штукатурка школы №8: выгорела, потёки под крышей, сырость и облезшая краска у земли.
// Сзади и по бокам стены старше, к главному фасаду износ сходит почти на нет.
// UV: метры вдоль стены. Высота берётся из самой модели, 0 это земля.

uniform sampler2D plaster : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grime : filter_linear_mipmap_anisotropic, repeat_enable; // tools/models/make_school_wear.py
uniform vec3 tint : source_color = vec3(0.741, 0.663, 0.573);
uniform vec3 bare_tint : source_color = vec3(0.66, 0.64, 0.6); // штукатурка под краской
uniform vec3 dirt_tint : source_color = vec3(0.34, 0.3, 0.24);
uniform float wear : hint_range(0.0, 1.0) = 0.5; // 0 свежая краска, 1 совсем облезлая
uniform float front_wear : hint_range(0.0, 1.0) = 0.3; // какая доля износа остаётся у главного фасада
uniform float eaves = 11.9; // верх стен, м
uniform float foot = 0.75; // от какой высоты считать сырость и брызги, м

const vec2 TO_STREET = vec2(-0.949, 0.3153); // куда смотрит главный фасад: X и Z модели

varying float height;
varying float age;
varying float shift;

void vertex() {
	height = VERTEX.y;
	age = wear * mix(1.0, front_wear, smoothstep(4.0, 21.0, dot(VERTEX.xz, TO_STREET)));
	shift = floor(NORMAL.x * 2.0 + 0.5) * 0.37 + floor(NORMAL.z * 2.0 + 0.5) * 0.23; // на разных стенах разные пятна
}

void fragment() {
	vec3 tex = texture(plaster, UV / 3.0).rgb;
	vec2 at = vec2(UV.x, height);
	vec3 wide = texture(grime, at / vec2(13.0, 11.0) + shift).rgb;
	vec3 fine = texture(grime, at / 3.7 + shift * 1.7).rgb;

	// краска выгорела неровно
	vec3 color = tex * tint * (1.0 + (wide.r - 0.5) * 0.5 * age);
	color = mix(color, vec3(dot(color, vec3(0.33))) * 1.08, clamp(wide.b - 0.3, 0.0, 1.0) * 0.5 * age);
	// облезла пятнами, чаще у земли и под крышей
	float low = 1.0 - smoothstep(0.0, 1.5, height - foot);
	float high = smoothstep(eaves - 1.4, eaves, height);
	float peel = wide.b * 0.55 + fine.b * 0.45 + low * 0.12 + high * 0.08;
	float limit = 0.95 - age * 0.42;
	float bare = smoothstep(limit, limit + 0.025, peel);
	float rim = smoothstep(limit - 0.03, limit, peel) - bare;
	color = mix(color, tex * bare_tint, bare * 0.85) * (1.0 - rim * 0.22);
	// потёки от карниза, сырость и брызги от земли
	float runs = wide.g * smoothstep(eaves - 4.0, eaves, height) + fine.g * high * 0.6;
	float damp = 1.0 - smoothstep(0.1, 1.0, height - foot + (fine.r - 0.5) * 1.3);
	color = mix(color, dirt_tint * tex, clamp(runs * 1.1 + damp * 0.75, 0.0, 0.85) * age);

	ALBEDO = color;
	NORMAL_MAP = texture(plaster_normal, UV / 3.0).xyz;
	ROUGHNESS = 0.95;
	SPECULAR = 0.3;
}
