shader_type spatial;
// Stromy, keře, kameny a rostliny na polích (MultiMesh).
// UV.x: 0 = kmen/dřevo (barva trunk_color), 1 = listí/povrch (barva instance).
// UV.y: 0..1 = výška v koruně – spodek tmavší (měkký "ambient occlusion").
// Listnaté stromy mění barvu podle ročního období, všude ulpí sníh,
// v noci mají jemně prosvícené okraje (rim light jako na referenci).
render_mode diffuse_lambert_wrap, specular_disabled;

#include "res://shaders/palette.gdshaderinc"

uniform vec3 trunk_color : source_color = vec3(0.45, 0.31, 0.22);
// Mění se s obdobím (listnaté stromy, keře)?
uniform bool seasonal = true;
// Ohýbá se ve větru (stromy ano, kameny ne)?
uniform float sway = 1.0;
uniform float rim_strength = 0.35;
// Může na jaře rozkvést?
uniform bool can_bloom = false;

varying float part;
varying float shade;
varying vec3 leaf;
varying float seed;
varying vec3 wnormal;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	seed = pal_hash(origin.xz * 0.731);
	part = UV.x;
	shade = UV.y;
	leaf = srgb(COLOR.rgb);
	// Vítr: koruna se pomalu kývá, víc nahoře.
	float hh = max(VERTEX.y, 0.0);
	float t = TIME * (0.9 + seed * 0.4) + seed * 6.28;
	float k = sway * wind * 0.012 * hh * hh * (0.4 + part * 0.6);
	VERTEX.x += sin(t) * k + sin(t * 2.7 + VERTEX.z) * k * 0.25;
	VERTEX.z += cos(t * 0.8) * k * 0.6;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 season_leaf(vec3 c) {
	// Jaro / léto: odstín listí podle období.
	c = mix(c, leaf_tint.rgb * mix(0.85, 1.1, seed), leaf_tint.a);
	// Podzim: každý strom jinak – oranžová, červená, zlatá, občas ještě zelený.
	vec3 fall = seed < 0.33 ? srgb(vec3(0.91, 0.55, 0.22))
			: (seed < 0.6 ? srgb(vec3(0.80, 0.33, 0.24))
			: (seed < 0.88 ? srgb(vec3(0.93, 0.76, 0.30)) : c));
	c = mix(c, fall, autumn);
	// Jaro: některé stromy rozkvetou růžově nebo bíle.
	float bloom = can_bloom ? blossom * step(seed, 0.3) : 0.0;
	c = mix(c, seed < 0.15 ? srgb(vec3(0.97, 0.75, 0.83)) : srgb(vec3(0.98, 0.95, 0.93)), bloom);
	return c;
}

void fragment() {
	vec3 c;
	if (part < 0.5) {
		c = trunk_color * mix(0.65, 1.05, shade);
	} else {
		c = seasonal ? season_leaf(leaf) : leaf;
		c *= mix(0.55, 1.08, shade);
	}
	// Sníh na horních plochách.
	float snow = snow_cover * smoothstep(0.15, 0.6, wnormal.y);
	c = mix(c, srgb(vec3(0.92, 0.95, 1.0)), snow);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	RIM = rim_strength * (0.5 + night_amount);
	RIM_TINT = 0.6;
}
