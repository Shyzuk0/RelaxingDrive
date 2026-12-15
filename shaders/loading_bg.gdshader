shader_type canvas_item;
// Pozadí loading screenu: soumrak, hvězdy, slunce nízko nad obzorem
// a tři vrstvy kopců, které se pomalu posouvají (jako z okna auta).
// Levné: jen pár sinusů na pixel, žádné textury.

uniform vec4 sky_top : source_color = vec4(0.13, 0.12, 0.32, 1.0);
uniform vec4 sky_mid : source_color = vec4(0.55, 0.36, 0.55, 1.0);
uniform vec4 sky_low : source_color = vec4(1.0, 0.72, 0.5, 1.0);
uniform vec4 hill_far : source_color = vec4(0.36, 0.3, 0.5, 1.0);
uniform vec4 hill_mid : source_color = vec4(0.22, 0.22, 0.4, 1.0);
uniform vec4 hill_near : source_color = vec4(0.1, 0.12, 0.25, 1.0);
uniform float aspect = 1.78;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float ridge(float x, float seed, float t) {
	x += t;
	return sin(x * 1.3 + seed) * 0.5 + sin(x * 2.9 + seed * 1.7) * 0.25 + sin(x * 6.1 + seed * 3.1) * 0.08;
}

void fragment() {
	vec2 uv = UV;
	float y = 1.0 - uv.y; // 0 dole, 1 nahoře
	float x = uv.x * aspect;
	float t = TIME;

	vec3 col = mix(sky_low.rgb, sky_mid.rgb, smoothstep(0.25, 0.55, y));
	col = mix(col, sky_top.rgb, smoothstep(0.5, 1.0, y));

	// Slunce a jeho záře.
	vec2 sun = vec2(aspect * 0.68, 0.36);
	float d = length(vec2(x, y) - sun);
	col += vec3(1.0, 0.75, 0.5) * 0.35 * exp(-d * 5.0);
	col = mix(col, vec3(1.0, 0.9, 0.72), smoothstep(0.075, 0.068, d));

	// Hvězdy nahoře, jemně blikají.
	vec2 g = floor(vec2(x, y) * 90.0);
	float s = hash(g);
	float star = step(0.992, s) * smoothstep(0.5, 0.9, y);
	star *= 0.6 + 0.4 * sin(t * 2.0 + s * 50.0);
	col += vec3(star);

	// Kopce: vzdálené pomalu, bližší rychleji.
	float h1 = 0.36 + ridge(x * 1.4, 1.0, t * 0.015) * 0.06;
	float h2 = 0.27 + ridge(x * 2.0, 4.0, t * 0.04) * 0.07;
	float h3 = 0.16 + ridge(x * 2.8, 9.0, t * 0.09) * 0.06;
	float aa = 0.003;
	col = mix(col, mix(hill_far.rgb, sky_low.rgb, 0.25), smoothstep(h1 + aa, h1 - aa, y));
	col = mix(col, hill_mid.rgb, smoothstep(h2 + aa, h2 - aa, y));
	col = mix(col, hill_near.rgb, smoothstep(h3 + aa, h3 - aa, y));

	// Jemná vinětace.
	vec2 c = uv - 0.5;
	col *= 1.0 - dot(c, c) * 0.6;
	COLOR = vec4(col, 1.0);
}
