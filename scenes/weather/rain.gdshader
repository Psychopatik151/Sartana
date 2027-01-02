shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, world_vertex_coords;
// Дождь вокруг камеры. INSTANCE_CUSTOM: случайное место капли в коробке и её скорость.

uniform vec3 box = vec3(22.0, 12.0, 22.0); // м, коробка с каплями вокруг камеры
uniform float speed = 13.0; // м/с
uniform vec2 wind = vec2(0.0);
uniform float gap = 0.5; // м, ближе капель нет
uniform vec4 tint : source_color = vec4(0.7, 0.75, 0.8, 1.0);
uniform float strength = 0.62;

varying float fade;

void vertex() {
	vec3 fall = vec3(wind.x, -speed * (0.85 + 0.3 * INSTANCE_CUSTOM.w), wind.y);
	vec3 at = mod(INSTANCE_CUSTOM.xyz * box + fall * TIME - CAMERA_POSITION_WORLD, box) - box * 0.5;
	vec3 along = normalize(fall);
	vec3 side = normalize(cross(along, at));
	float far = length(at);
	float width = 0.006 + far * 0.0011; // вдали капля не тоньше точки экрана
	VERTEX = CAMERA_POSITION_WORLD + at + side * (UV.x - 0.5) * width - along * (UV.y - 0.5) * 0.6;
	fade = smoothstep(gap, gap + 1.2, far) * (1.0 - smoothstep(box.x * 0.36, box.x * 0.5, far));
}

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = strength * fade * (1.0 - abs(UV.y - 0.5) * 2.0);
}
