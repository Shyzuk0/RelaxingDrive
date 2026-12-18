shader_type spatial;
// Terén: hladké stínování, barva se počítá v shaderu podle biomu, šumu,
// sklonu a výšky (palette.gdshaderinc), takže tráva má přesně stejný odstín.
render_mode diffuse_lambert_wrap, specular_disabled;

#include "res://shaders/palette.gdshaderinc"

uniform sampler2D biome_map : filter_linear, repeat_disable;
uniform sampler2D road_map : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float terrain_half_size = 704.0;
uniform float grid_side = 177.0;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = NORMAL;
}

void fragment() {
	vec2 uv = world_grid_uv(wpos.xz, terrain_half_size, grid_side);
	vec4 biome = texture(biome_map, uv);
	float road = texture(road_map, uv).r;
	float n1 = texture(noise_tex, wpos.xz * 0.004).r;
	float n2 = texture(noise_tex, wpos.xz * 0.045 + 0.37).r;
	ALBEDO = ground_color(biome, n1, n2, wpos.y, normalize(wnorm).y, road);
	ROUGHNESS = mix(1.0, 0.55, wetness);
}
