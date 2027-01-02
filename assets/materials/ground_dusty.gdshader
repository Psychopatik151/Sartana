shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// Один шейдер для асфальта, тротуаров и голой земли: зерно, пыль, выгоревшие и накатанные места, блеск на солнце.
// Отражений нет: блестит только прямой свет солнца и фонарей. Всего 5 чтений текстур, шума и циклов нет.
// UV: метры на карте. Каждый материал из assets/materials задаёт свои картинки и числа.

uniform sampler2D base : source_color, filter_linear_mipmap_anisotropic, repeat_enable; // крупный рисунок: заплаты, трещины
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable; // мелкое зерно вблизи
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D spots : filter_linear_mipmap, repeat_enable; // мягкие пятна, берётся синий канал

uniform vec3 tint : source_color = vec3(0.6, 0.59, 0.57);
uniform vec3 dust_tint : source_color = vec3(0.58, 0.53, 0.45);
uniform float base_size = 9.0; // м, через сколько повторяется крупный рисунок
uniform float grain_size = 2.0; // м, через сколько повторяется зерно
uniform float dust : hint_range(0.0, 1.0) = 0.35; // сколько пыли
uniform float contrast : hint_range(0.0, 1.0) = 0.35; // насколько заметны светлые и тёмные пятна
uniform float bump : hint_range(0.0, 2.0) = 1.0; // шероховатость на вид
uniform float dull : hint_range(0.0, 1.0) = 0.9; // матовость запылённых мест
uniform float polish : hint_range(0.0, 1.0) = 0.62; // матовость накатанных мест, меньше число, сильнее блеск
uniform float shine : hint_range(0.0, 1.0) = 0.5; // сила блеска
uniform float detail_range = 45.0; // м, дальше зерно гаснет и не рябит

void fragment() {
	float near = 1.0 - smoothstep(detail_range * 0.35, detail_range, -VERTEX.z);
	vec3 color = texture(base, UV / base_size).rgb;
	vec3 fine = texture(grain, UV / grain_size).rgb;
	// два масштаба с поворотом, чтобы пятна не повторялись рядами
	float wide = texture(spots, UV * 0.021).b;
	float small = texture(spots, UV.yx * 0.093 + 0.37).b;
	float patches = clamp((wide * 0.6 + small * 0.4 - 0.72) * 2.4 + 0.5, 0.0, 1.0);

	color *= tint * mix(vec3(0.84), fine, near) * 1.15;
	color *= 1.0 + (patches - 0.5) * contrast;
	// пыль ложится пятнами и забивается между камешками
	float dusty = dust * smoothstep(0.35, 0.95, small * 0.4 + patches * 0.5 + (0.6 - fine.r) * 0.5 * near);
	color = mix(color, dust_tint * (0.72 + 0.28 * fine.r), dusty);

	ALBEDO = color;
	NORMAL_MAP = texture(grain_normal, UV / grain_size).xyz;
	NORMAL_MAP_DEPTH = bump * near;
	// чистые накатанные места блестят против солнца, пыльные нет
	ROUGHNESS = mix(polish, dull, clamp(dusty * 1.6 + patches * 0.45, 0.0, 1.0));
	SPECULAR = shine * (1.0 - dusty);
}
