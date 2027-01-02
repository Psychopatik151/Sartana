shader_type spatial;
// Вода Кальмиуса и прудов: непрозрачная, мутная, с мелкой рябью. Одна текстура нормалей, читается дважды.
render_mode cull_disabled, specular_schlick_ggx;

uniform sampler2D ripples : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec3 shallow : source_color = vec3(0.24, 0.31, 0.25);
uniform vec3 deep : source_color = vec3(0.09, 0.17, 0.18);
uniform float flow = 0.12;
uniform float ripple_size = 7.0;
uniform float ripple_force = 0.35;
uniform float rough = 0.16;

varying vec2 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz / ripple_size;
}

void fragment() {
	vec2 drift = vec2(0.7, 0.4) * TIME * flow / ripple_size;
	vec2 a = texture(ripples, place + drift).xy;
	vec2 b = texture(ripples, place.yx * 0.63 - drift * 1.3).yx;
	vec2 bump = (a + b - 1.0) * ripple_force;
	vec3 up = normalize((VIEW_MATRIX * vec4(bump.x, 1.0, bump.y, 0.0)).xyz);
	NORMAL = up;
	float across = pow(1.0 - clamp(dot(up, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(deep, shallow, 0.35 + 0.4 * across);
	ROUGHNESS = rough;
	SPECULAR = 0.5;
}
