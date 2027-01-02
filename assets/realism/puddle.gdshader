shader_type spatial;
render_mode blend_mix, depth_draw_never, ambient_light_disabled, diffuse_lambert, specular_schlick_ggx;
// Второй проход поверх мокрой дороги: лужи и влажная плёнка. Отражение снимает вторая камера (planar_reflection.gd).
// Чем ниже взгляд, тем сильнее отражение (закон Френеля), чем шершавее место, тем оно размытее.

uniform sampler2D mirror : repeat_disable, filter_linear;
uniform sampler2D puddles : repeat_enable, filter_linear_mipmap;
uniform float wetness = 0.0;
uniform float rain = 0.0;
uniform float has_mirror = 1.0;
uniform vec3 sky_color = vec3(0.4);

varying vec3 place;
varying vec3 up;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float flat_place = smoothstep(0.93, 0.985, up.y);
	float pool = texture(puddles, place.xz / 15.0).r * 0.72 + texture(puddles, place.zx / 4.3).r * 0.28;
	float level = mix(0.95, 0.5, wetness);
	float water = smoothstep(level, level + 0.045, pool) * flat_place;
	float film = wetness * flat_place * 0.55;
	// рябь: в лужах от капель, на плёнке от зерна асфальта
	vec2 a = place.xz * 1.7 + vec2(TIME * 0.21, TIME * 0.13);
	vec2 tilt = vec2(texture(puddles, a).r - texture(puddles, a + vec2(0.02, 0.0)).r, texture(puddles, a).r - texture(puddles, a + vec2(0.0, 0.02)).r);
	tilt *= mix(0.12, 0.45, rain);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = 0.03 + 0.97 * pow(1.0 - facing, mix(5.0, 3.4, water));
	float rough = mix(0.55, 0.06, water);
	vec2 at = vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y) + tilt * 0.25;
	vec2 spread = vec2(0.006, 0.022) * rough; // вниз отражение тянется сильнее, чем вбок
	vec3 seen = texture(mirror, at).rgb * 2.0;
	seen += texture(mirror, at + spread * vec2(1.0, 0.6)).rgb + texture(mirror, at + spread * vec2(-1.0, 1.0)).rgb;
	seen += texture(mirror, at + spread * vec2(0.5, -1.0)).rgb + texture(mirror, at + spread * vec2(-0.6, -0.5)).rgb;
	seen = mix(sky_color, seen / 6.0, has_mirror);
	float shine = clamp(fresnel * mix(film * 0.55, 0.95, water), 0.0, 1.0);
	float body = water * 0.26;
	ALPHA = clamp(body + shine, 0.0, 0.97);
	ALBEDO = vec3(0.035, 0.034, 0.03);
	EMISSION = seen * shine / max(ALPHA, 0.001);
	ROUGHNESS = mix(0.42, 0.07, water);
	SPECULAR = 0.5;
}
