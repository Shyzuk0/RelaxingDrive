shader_type spatial;
// Ranní mlha v údolích: vodorovná průsvitná vrstva nízko nad terénem.
// Kde je terén vysoko (kopce), mlha mizí; u země se měkce prolíná přes hloubku
// (mizí dřív, než se vrstva protne s terénem – žádné ostré hrany) a těsně u kamery
// se rozplyne, ať v ní nejedeš "pod deskou". Hloubkovou texturu Compatibility
// v průhledném průchodu nedává, proto jen podle výškové mapy.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://shaders/palette.gdshaderinc"

uniform sampler2D height_map : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float terrain_half_size = 704.0;
uniform float grid_side = 177.0;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 mist_color : source_color = vec3(0.9, 0.9, 0.92);
uniform float layer_y = 2.0;
uniform float softness = 3.0;
uniform vec2 drift = vec2(0.0);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_grid_uv(wpos.xz, terrain_half_size, grid_side);
	float ground = texture(height_map, uv).r;
	// Jen v údolích: terén musí být pod vrstvou.
	float valley = smoothstep(layer_y - 0.3, layer_y - 0.3 - softness, ground);
	float n = texture(noise_tex, wpos.xz * 0.0035 + drift).r;
	float n2 = texture(noise_tex, wpos.xz * 0.012 - drift * 1.7).r;
	float cloud = smoothstep(0.3, 0.7, n * 0.65 + n2 * 0.35);
	float frag_dist = -VERTEX.z;
	float cam_fade = smoothstep(12.0, 70.0, frag_dist);
	ALBEDO = mist_color;
	ALPHA = amount * valley * mix(0.3, 1.0, cloud) * cam_fade * 0.45;
}
