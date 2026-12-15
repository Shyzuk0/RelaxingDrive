// Sdílené barvy krajiny pro terén, trávu a stromy. Jeden zdroj pravdy:
// roční období a počasí nastavuje world/weather_fx.gd přes globální parametry
// (Projekt > Nastavení > Shader Globals).

global uniform float snow_cover;   // 0 = bez sněhu, 1 = zasněženo
global uniform float wetness;      // mokrá zem a silnice
global uniform float wind;         // síla větru (1 = klidný vánek)
global uniform float autumn;       // podzimní barvy listí
global uniform float blossom;      // jarní květy na stromech
global uniform vec4 leaf_tint;     // rgb = barva listí podle období, a = síla
global uniform vec4 ground_tint;   // rgb = barva trávy podle období, a = síla
global uniform float night_amount; // 0 den, 1 noc

float pal_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec3 srgb(vec3 c) {
	return pow(c, vec3(2.2));
}

// Barva povrchu krajiny. biome = (les, pole, vrchovina, louka), n1 = velký šum,
// n2 = drobný šum (0..1), up = normála.y, road = vzdálenost od silnice.
vec3 ground_color(vec4 biome, float n1, float n2, float height, float up, float road) {
	vec3 meadow = mix(srgb(vec3(0.46, 0.66, 0.38)), srgb(vec3(0.64, 0.76, 0.44)), n1);
	vec3 forest = mix(srgb(vec3(0.30, 0.52, 0.32)), srgb(vec3(0.43, 0.60, 0.34)), n1);
	forest = mix(forest, srgb(vec3(0.50, 0.45, 0.31)), smoothstep(0.62, 0.8, n2) * 0.6);
	vec3 field = mix(srgb(vec3(0.62, 0.74, 0.40)), srgb(vec3(0.84, 0.78, 0.46)), n1);
	vec3 high = mix(srgb(vec3(0.53, 0.63, 0.40)), srgb(vec3(0.62, 0.55, 0.62)), smoothstep(0.55, 0.8, n2));
	vec3 c = meadow * biome.a + forest * biome.r + field * biome.g + high * biome.b;
	c /= max(biome.r + biome.g + biome.b + biome.a, 0.001);
	// Období (jarní svěží zelená, podzimní zlatá).
	c = mix(c, c * 0.35 + ground_tint.rgb * 0.75, ground_tint.a);
	// Jemné skvrny, ať plochy nejsou jednolité.
	c *= mix(0.9, 1.07, n2);
	// Vyšší místa sušší a světlejší.
	c = mix(c, srgb(vec3(0.82, 0.84, 0.58)), clamp(height / 40.0, 0.0, 1.0) * 0.25);
	// Strmé svahy: skála.
	float rock = smoothstep(0.8, 0.62, up);
	c = mix(c, srgb(vec3(0.56, 0.55, 0.53)) * mix(0.85, 1.1, n2), rock);
	// Vyšlapaný okraj u silnice.
	c = mix(c, srgb(vec3(0.70, 0.64, 0.48)), (1.0 - smoothstep(4.8, 6.5, road)) * 0.55);
	// Břeh jezera: písek.
	c = mix(c, srgb(vec3(0.85, 0.79, 0.60)), clamp((-0.15 - height) * 1.5, 0.0, 1.0));
	// Hory na okraji do namodralé.
	c = mix(c, srgb(vec3(0.58, 0.63, 0.74)), smoothstep(38.0, 60.0, height));
	// Mokro: tmavší.
	c *= 1.0 - wetness * 0.25;
	// Sníh (na rovině víc, na strmém méně).
	float snow = snow_cover * smoothstep(0.55, 0.85, up + (n2 - 0.5) * 0.25);
	c = mix(c, srgb(vec3(0.93, 0.95, 0.99)), snow);
	return c;
}

// Mapa světa -> UV textur mřížky.
vec2 world_grid_uv(vec2 w, float half_size, float side) {
	return ((w + half_size) / (2.0 * half_size) * (side - 1.0) + 0.5) / side;
}
