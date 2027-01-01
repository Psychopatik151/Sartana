shader_type canvas_item;
// Окошко неба под часами: днём по нему идёт солнце, ночью месяц среди звёзд.

uniform vec3 top : source_color;
uniform vec3 horizon : source_color;
uniform vec2 light_at = vec2(0.5);  // где светило, точки
uniform float night = 0.0;
uniform vec2 size = vec2(280.0, 64.0);

float random(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = UV * size;
	vec3 c = mix(top, horizon, smoothstep(0.1, 1.1, UV.y));
	vec2 cell = floor(p / 9.0);
	vec2 star = (cell + 0.2 + 0.6 * vec2(random(cell), random(cell + 7.0))) * 9.0;
	float shine = 0.5 + 0.5 * sin(TIME * 1.5 + random(cell + 3.0) * 30.0);
	c += night * step(0.72, random(cell + 5.0)) * (1.0 - smoothstep(0.4, 1.3, distance(p, star))) * (0.35 + 0.4 * shine);
	float far = distance(p, light_at);
	vec3 glow = mix(vec3(1.0, 0.78, 0.42), vec3(0.45, 0.55, 0.85), night);
	c += glow * exp(-far / 16.0) * mix(0.6, 0.35, night);
	float disc = 1.0 - smoothstep(8.5, 9.8, far);
	disc *= mix(1.0, smoothstep(7.8, 9.2, distance(p, light_at + vec2(5.0, -3.0))), night);
	c = mix(c, mix(vec3(1.0, 0.93, 0.70), vec3(0.93, 0.95, 1.0), night), disc);
	// за текстом темнее, чтобы цифры читались и на светлом небе
	c *= 1.0 - 0.30 * smoothstep(0.0, 1.0, UV.y);
	vec2 corner = abs(p - size * 0.5) - size * 0.5 + 14.0;
	float edge = length(max(corner, 0.0)) + min(max(corner.x, corner.y), 0.0) - 14.0;
	c = mix(c, vec3(0.93, 0.80, 0.52), 0.8 * smoothstep(-2.2, -1.2, edge));
	COLOR = vec4(c, 1.0 - smoothstep(-1.0, 0.0, edge));
}
