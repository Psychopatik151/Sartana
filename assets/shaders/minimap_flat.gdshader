shader_type spatial;
render_mode unshaded, cull_disabled;
// Предмет на мини-карте одним цветом. Что выше, решает слой, а не настоящая высота.

uniform vec3 color : source_color = vec3(1.0);
uniform float layer = 1.0;
uniform vec2 shift = vec2(0.0);  // м, сдвиг тени
uniform float relief = 0.0;  // насколько видны скаты крыш

varying vec3 normal;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	at.xz += shift;
	at.y = layer * 100.0 + clamp(at.y, -200.0, 200.0) * 0.2;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	float light = dot(normalize(normal), normalize(vec3(-0.6, 0.6, -0.5))) - 0.6;
	ALBEDO = color * clamp(1.0 + relief * light, 0.5, 1.5);
}
