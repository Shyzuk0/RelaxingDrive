shader_type spatial;
// Silnice, krajnice a čáry. V dešti tmavne a leskne se (lampy a světla aut
// se v ní odráží jako odlesk), v zimě se krajnice zasněží.
render_mode diffuse_lambert_wrap;

#include "res://shaders/palette.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.33, 0.34, 0.41);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
// Jak moc na povrchu ulpí sníh (asfalt málo, krajnice hodně).
uniform float snow_amount = 0.2;
uniform float wet_amount = 1.0;
// Čáry (krajní plné bílé, středová přerušovaná žlutá) kreslí shader,
// UV.x = boční offset v metrech, UV.y = vzdálenost podél silnice.
uniform bool lines = false;
uniform float half_width = 3.5;
uniform vec3 edge_color : source_color = vec3(0.92, 0.9, 0.84);
uniform vec3 center_color : source_color = vec3(0.94, 0.8, 0.45);

varying vec3 wpos;
varying vec2 road_uv;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	road_uv = UV;
}

// Měkký (antialiasovaný) pruh mezi a..b.
float band(float x, float a, float b) {
	float w = max(fwidth(x), 0.001);
	return smoothstep(a - w, a + w, x) * (1.0 - smoothstep(b - w, b + w, x));
}

void fragment() {
	float n = texture(noise_tex, wpos.xz * 0.08).r;
	float n2 = texture(noise_tex, wpos.xz * 0.6 + 0.5).r;
	vec3 c = base_color * mix(0.9, 1.08, n) * mix(0.96, 1.03, n2);
	float line_snow = 0.0;
	if (lines) {
		float ax = abs(road_uv.x);
		float edge = band(ax, half_width - 0.45, half_width - 0.3);
		float dash = step(fract(road_uv.y / 8.0), 0.5);
		float center = band(road_uv.x, -0.08, 0.08) * dash;
		c = mix(c, edge_color, edge * 0.95);
		c = mix(c, center_color, center * 0.95);
		line_snow = max(edge, center);
	}
	float wet = wetness * wet_amount;
	// Kaluže: mokré skvrny jsou ještě tmavší a hladší.
	float puddle = smoothstep(0.55, 0.7, n) * wet;
	c *= 1.0 - wet * 0.3 - puddle * 0.12;
	float snow = snow_cover * snow_amount * smoothstep(0.25, 0.45, n2 + 0.15 * snow_amount);
	c = mix(c, srgb(vec3(0.9, 0.93, 0.97)), snow);
	ALBEDO = c;
	ROUGHNESS = mix(0.92, 0.12, clamp(wet + puddle, 0.0, 1.0));
	SPECULAR = mix(0.2, 0.7, wet);
}
