shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// Светлый конус в пыльном воздухе под фонарём и перед фарой. UV.y: 0 у лампы, 0.5 на конце.

uniform vec3 tint : source_color = vec3(1.0, 0.78, 0.45);
uniform float strength = 0.0;

varying float far;

void vertex() {
	far = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float side = abs(dot(normalize(NORMAL), VIEW));
	float along = pow(clamp(1.0 - UV.y * 2.0, 0.0, 1.0), 2.2);
	ALBEDO = tint * strength * along * side * side * smoothstep(1.0, 6.0, far) * (1.0 - smoothstep(70.0, 110.0, far));
}
