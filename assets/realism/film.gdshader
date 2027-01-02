shader_type canvas_item;
// Виньетка и зерно плёнки: одна полупрозрачная плоскость поверх мира, под надписями. Сам кадр не читается, поэтому почти бесплатно.
uniform float vignette = 0.0;
uniform float grain = 0.0;

void fragment() {
	vec2 c = UV - 0.5;
	float dark = smoothstep(0.22, 0.85, dot(c, c) * 2.0) * vignette;
	float n = fract(sin(dot(floor(FRAGCOORD.xy / 1.5) + fract(TIME) * 61.0, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	float g = n * grain;
	COLOR = vec4(vec3(step(0.0, g)), abs(g));
	COLOR = mix(COLOR, vec4(0.0, 0.0, 0.0, 1.0), dark);
}
