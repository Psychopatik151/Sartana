shader_type spatial;
// Искусственный газон с разметкой мини-футбола. Линии считаются по координатам площадки в метрах:
// X поперёк поля, Z вдоль, ноль в центре. Размеры и цвета меняются в assets/materials/turf.tres.

uniform vec3 grass_color : source_color = vec3(0.285, 0.455, 0.265);
uniform vec3 line_color : source_color = vec3(0.87, 0.88, 0.85);
uniform vec2 field = vec2(20.0, 40.0);
uniform float line_width = 0.12;
uniform float circle_radius = 3.0;
uniform float area_radius = 6.0;
uniform float goal_width = 3.0;
uniform float tile = 0.9;
uniform sampler2D blades : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D blades_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D patches : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec2 spot;

void vertex() {
	spot = VERTEX.xz;
	UV = spot / tile;
}

// Расстояние до ближайшей линии разметки
float marking(vec2 p) {
	vec2 half_field = field * 0.5;
	vec2 q = abs(p);
	float d = min(
			length(vec2(q.x - half_field.x, max(q.y - half_field.y, 0.0))),
			length(vec2(max(q.x - half_field.x, 0.0), q.y - half_field.y)));
	if (q.x < half_field.x) {
		d = min(d, q.y); // середина поля
	}
	d = min(d, abs(length(p) - circle_radius));
	d = min(d, max(length(p) - 0.1 + line_width * 0.5, 0.0)); // точка в центре
	// Штрафная: четверти круга от штанг и прямая между ними
	vec2 a = vec2(max(q.x - goal_width * 0.5, 0.0), half_field.y - q.y);
	if (a.y >= 0.0) {
		d = min(d, abs(length(a) - area_radius));
	}
	d = min(d, max(length(vec2(q.x, a.y - area_radius)) - 0.1 + line_width * 0.5, 0.0)); // отметка пенальти
	return d;
}

void fragment() {
	vec3 fibre = texture(blades, UV).rgb;
	// Вытертые и более свежие места, чтобы газон не был ровной заливкой
	float patchy = texture(patches, spot / 23.0).r + texture(patches, spot.yx / 7.0).r;
	float wear = mix(0.82, 1.12, smoothstep(1.55, 1.9, patchy));
	float d = marking(spot);
	float soft = max(fwidth(d), 0.004);
	// Тонкие линии вдали бледнеют, а не мерцают
	float line = clamp((line_width * 0.5 - d) / soft + 0.5, 0.0, 1.0) * min(1.0, line_width / soft);
	line *= mix(0.85, 1.0, fibre.r);
	ALBEDO = mix(grass_color * wear, line_color, line) * mix(0.45, 1.3, fibre.r);
	NORMAL_MAP = texture(blades_normal, UV).rgb;
	NORMAL_MAP_DEPTH = 0.8;
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
}
