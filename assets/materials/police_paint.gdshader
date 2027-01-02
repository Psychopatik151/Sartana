shader_type spatial;
render_mode cull_disabled;
// Краска патрульной машины: белый кузов и полоса по бортам. Цвета и высота полосы меняются в police_paint.tres.

uniform vec3 body : source_color = vec3(0.86, 0.87, 0.88);
uniform vec3 stripe : source_color = vec3(0.03, 0.12, 0.42);
uniform vec3 edge : source_color = vec3(0.9, 0.68, 0.08);
uniform float low = 0.5; // м от земли, нижний край полосы
uniform float high = 0.66;
uniform float line = 0.03; // толщина тонкой полосы над основной

varying vec3 place;

void vertex() {
	place = VERTEX;
}

void fragment() {
	float soft = max(fwidth(place.y), 0.0005);
	float band = smoothstep(low - soft, low + soft, place.y) * (1.0 - smoothstep(high - soft, high + soft, place.y));
	float thin = smoothstep(high + line - soft, high + line + soft, place.y)
			* (1.0 - smoothstep(high + 2.0 * line - soft, high + 2.0 * line + soft, place.y));
	ALBEDO = mix(mix(body, stripe, band), edge, thin);
	METALLIC = 0.0;
	ROUGHNESS = 0.3;
	CLEARCOAT = 0.7;
	CLEARCOAT_ROUGHNESS = 0.05;
}
