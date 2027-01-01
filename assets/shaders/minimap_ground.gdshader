shader_type spatial;
render_mode unshaded, cull_disabled;
// Земля на мини-карте: цвет берётся прямо с рельефа, поэтому правки карты видны сразу.
// Дороги и дома, нарисованные на земле, перекрашиваются в цвета мини-карты.

const int REGION_MAP_SIZE = 32;

uniform sampler2DArray colors : repeat_disable, filter_linear_mipmap;
uniform int region_map[1024];  // номер слоя + 1 для каждого куска рельефа, 0 если куска нет
uniform float region_size = 512.0;
uniform vec3 road : source_color;
uniform vec3 building : source_color;
uniform vec3 outside : source_color;
uniform vec3 shade : source_color;

varying vec2 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

vec3 linear(vec3 c) {
	return pow(c, vec3(2.2));
}

float paved(vec3 uv) {
	return 1.0 - smoothstep(0.05, 0.13, distance(textureLod(colors, uv, 0.0).rgb, vec3(0.361, 0.361, 0.369)));
}

float built(vec3 c) {
	return 1.0 - smoothstep(0.08, 0.12, distance(c, vec3(0.769, 0.690, 0.612)));
}

void fragment() {
	vec2 at = place / region_size;
	ivec2 region = ivec2(floor(at)) + REGION_MAP_SIZE / 2;
	int layer = -1;
	if (all(greaterThanEqual(region, ivec2(0))) && all(lessThan(region, ivec2(REGION_MAP_SIZE)))) {
		layer = region_map[region.y * REGION_MAP_SIZE + region.x] - 1;
	}
	if (layer < 0) {
		ALBEDO = outside;
	} else {
		vec3 uv = vec3(fract(at), float(layer));
		vec3 sharp = textureLod(colors, uv, 0.0).rgb;
		vec3 soft = textureLod(colors, uv, 1.5).rgb;
		// рисунок на земле с шагом в метр, среднее по соседям сглаживает ступеньки на краях дорог
		float is_road = paved(uv) * 2.0;
		for (int i = 0; i < 8; i++) {
			float turn = float(i) * 0.7854;
			vec2 near = clamp(uv.xy + 1.1 * vec2(cos(turn), sin(turn)) / region_size, 0.0, 1.0);
			is_road += paved(vec3(near, uv.z));
		}
		is_road = smoothstep(0.30, 0.60, is_road / 10.0);
		// тень дома: есть ли дом чуть северо-западнее. Крайние метры куска берут свой же край
		vec2 beside = clamp(uv.xy - vec2(1.3, 1.6) / region_size, 0.0, 1.0);
		float is_shaded = built(textureLod(colors, vec3(beside, uv.z), 0.0).rgb);
		soft = min(sharp, soft);  // светлые дома не засвечивают землю вокруг себя
		vec3 land = mix(vec3(dot(soft, vec3(0.3, 0.6, 0.1))), soft, 1.15) * 0.95 + 0.05;
		ALBEDO = mix(mix(mix(linear(land), shade, is_shaded), building, built(sharp)), road, is_road);
	}
}
