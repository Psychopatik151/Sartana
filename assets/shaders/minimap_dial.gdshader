shader_type canvas_item;
// Круглое стекло мини-карты: поворачивает снимок, скругляет, затемняет края, ночью уводит в синий.

uniform sampler2D map : filter_linear, repeat_disable;
uniform vec2 centre;  // середина снимка на экране, доли снимка
uniform vec2 right_axis = vec2(1.0, 0.0);  // куда на снимке смотрит правая сторона экрана
uniform float reach = 0.25;  // радиус круга, доли снимка
uniform float night = 0.0;
uniform vec3 tint : source_color = vec3(1.0);  // цвет неба, едва заметен на стекле
uniform float size = 280.0;  // точек

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float far = length(p);
	float pixel = 2.0 / size;
	vec2 down_axis = vec2(-right_axis.y, right_axis.x);
	vec3 c = texture(map, centre + (p.x * right_axis + p.y * down_axis) * reach).rgb;
	float bright = dot(c, vec3(0.3, 0.6, 0.1));
	c = mix(c, mix(vec3(0.07, 0.10, 0.21), vec3(0.80, 0.87, 1.05), pow(bright, 1.6)), night * 0.85);
	c *= 1.0 - 0.5 * smoothstep(0.55, 1.0, far);
	c = mix(c, tint, 0.16 * smoothstep(0.35, 1.0, length(p - vec2(0.25, 0.35))));
	float rim = smoothstep(0.945 - pixel, 0.945, far);
	vec3 metal = mix(vec3(0.07, 0.08, 0.10), vec3(0.20, 0.21, 0.24), smoothstep(-1.0, 1.0, -p.y - p.x));
	float line = 1.0 - smoothstep(pixel, 2.0 * pixel, abs(far - 0.95));
	c = mix(c, metal, rim);
	c = mix(c, vec3(0.93, 0.80, 0.52), line * 0.9);
	COLOR = vec4(c, 1.0 - smoothstep(1.0 - 1.5 * pixel, 1.0, far));
}
