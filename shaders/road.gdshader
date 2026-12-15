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

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = texture(noise_tex, wpos.xz * 0.08).r;
	float n2 = texture(noise_tex, wpos.xz * 0.6 + 0.5).r;
	vec3 c = base_color * mix(0.9, 1.08, n) * mix(0.96, 1.03, n2);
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
