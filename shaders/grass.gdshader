shader_type spatial;
// Tráva a květiny kolem kamery (MultiMesh). Instance leží v čtverci
// 0..patch_size a shader je přesouvá ke kameře s přetékáním (nekonečný koberec).
// Výška terénu, vzdálenost od silnice a biom se čtou z textur mřížky světa.
// Barva trávy = barva terénu pod ní (palette.gdshaderinc), špičky světlejší.
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, world_vertex_coords;

#include "res://shaders/palette.gdshaderinc"

uniform sampler2D height_map : filter_linear, repeat_disable;
uniform sampler2D road_map : filter_linear, repeat_disable;
uniform sampler2D biome_map : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float terrain_half_size = 704.0;
uniform float grid_side = 177.0;
uniform float patch_size = 70.0;
uniform vec3 camera_center = vec3(0.0);
uniform float road_clear = 5.0;
uniform vec2 house_pos = vec2(0.0);
uniform vec2 lake_pos = vec2(0.0);
uniform float lake_radius = 40.0;
// Příjezdová cesta jako úsečka a..b.
uniform vec2 drive_a = vec2(0.0);
uniform vec2 drive_b = vec2(0.0);
// Další stavby bez trávy (benzínka…): xy = střed, z = poloměr.
uniform vec3 clear_sites[4];

uniform float blade_height = 0.5;
uniform float wind_strength = 0.08;
uniform bool use_instance_color = false;
// Hustota podle biomu: (les, pole, vrchovina, louka).
uniform vec4 biome_density = vec4(0.6, 1.0, 0.7, 1.0);
uniform float night_glow = 0.0;
uniform float night : hint_range(0.0, 1.0) = 0.0;

varying float h;
varying vec3 tint;

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 0.001), 0.0, 1.0);
	return distance(p, a + ab * t);
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec2 start = camera_center.xz - patch_size * 0.5;
	vec2 w = start + mod(root.xz - start, patch_size);
	vec2 uv = world_grid_uv(w, terrain_half_size, grid_side);
	float ground = texture(height_map, uv).r;
	float road = texture(road_map, uv).r;
	vec4 biome = texture(biome_map, uv);
	float n1 = texture(noise_tex, w * 0.004).r;
	float n2 = texture(noise_tex, w * 0.045 + 0.37).r;

	float scale = smoothstep(road_clear, road_clear + 1.5, road);
	scale *= smoothstep(5.0, 7.0, distance(w, house_pos));
	scale *= smoothstep(lake_radius * 0.95, lake_radius * 1.1, distance(w, lake_pos));
	scale *= 1.0 - smoothstep(patch_size * 0.32, patch_size * 0.5, distance(w, camera_center.xz));
	scale *= smoothstep(1.7, 2.4, segment_distance(w, drive_a, drive_b));
	for (int k = 0; k < 4; k++) {
		scale *= smoothstep(clear_sites[k].z, clear_sites[k].z + 2.0, distance(w, clear_sites[k].xy));
	}
	scale *= step(ground, 34.0);
	// Hustota podle biomu: instance s vyšším "losem" než hustota zmizí.
	float density = dot(biome, biome_density) / max(dot(biome, vec4(1.0)), 0.001);
	density *= mix(0.6, 1.25, n2);
	scale *= step(pal_hash(root.xz * 1.37), density);
	// Pod sněhem tráva skoro mizí.
	scale *= 1.0 - snow_cover * 0.85;

	vec3 local = VERTEX - root;
	h = clamp(local.y / blade_height, 0.0, 1.0);
	float wnd = wind_strength * wind;
	float sway = sin(TIME * 1.6 + w.x * 0.35 + w.y * 0.27) * wnd
			+ sin(TIME * 3.3 + w.x * 0.9) * wnd * 0.25;
	local.x += sway * h * h;
	local.z += sway * 0.5 * h * h;
	// Na poli vyšší a hustší tráva, na vrchovině nižší.
	local.y *= 1.0 + biome.g * 0.6 - biome.b * 0.3;
	VERTEX = vec3(w.x, ground - 0.02, w.y) + local * scale;
	NORMAL = vec3(0.0, 1.0, 0.0);

	if (use_instance_color) {
		tint = srgb(COLOR.rgb);
	} else {
		tint = ground_color(biome, n1, n2, ground, 1.0, road) * 1.05;
	}
}

void fragment() {
	ALBEDO = tint * mix(0.7, 1.15, h);
	ROUGHNESS = 1.0;
	EMISSION = tint * night * night_glow * h;
}
