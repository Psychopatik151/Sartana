shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
// Лучи солнца сквозь листву и между домами. Дешёвая замена объёмному туману: 14 чтений глубины, где небо открыто, там свет.

uniform sampler2D depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec2 sun_at = vec2(0.5);
uniform vec3 sun_color = vec3(1.0, 0.8, 0.55);
uniform float strength = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec2 way = (sun_at - SCREEN_UV) * 0.75;
	float shift = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	float light = 0.0;
	float weight = 0.0;
	for (int i = 0; i < 14; i++) {
		float k = (float(i) + shift) / 14.0;
		vec2 p = SCREEN_UV + way * k;
		float w = 1.0 - k * 0.5;
		float inside = step(0.0, p.x) * step(p.x, 1.0) * step(0.0, p.y) * step(p.y, 1.0);
		light += (texture(depth, p).r < 0.00002 ? w : 0.0) * inside;
		weight += w;
	}
	vec2 far = (sun_at - SCREEN_UV) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
	float near_sun = exp(-dot(far, far) * 2.6);
	float solid = texture(depth, SCREEN_UV).r < 0.00002 ? 0.25 : 1.0; // само небо почти не трогаем
	ALBEDO = sun_color * strength * near_sun * solid * light / weight;
}
