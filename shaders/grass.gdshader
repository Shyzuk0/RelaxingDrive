shader_type spatial;
// Tráva a květiny kolem kamery (MultiMesh). Instance leží v čtverci
// 0..patch_size a shader je přesouvá ke kameře s přetékáním (nekonečný koberec).
// Výška terénu a vzdálenost od silnice se čtou z textur mřížky světa.
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, world_vertex_coords;

uniform sampler2D height_map : filter_linear, repeat_disable;
uniform sampler2D road_map : filter_linear, repeat_disable;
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

uniform float blade_height = 0.5;
uniform float wind_strength = 0.08;
uniform bool use_instance_color = false;
uniform vec3 color_a : source_color = vec3(0.30, 0.55, 0.26);
uniform vec3 color_b : source_color = vec3(0.62, 0.78, 0.38);
uniform float night_glow = 0.0;
uniform float night : hint_range(0.0, 1.0) = 0.0;

varying float h;
varying vec3 tint;

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 0.001), 0.0, 1.0);
	return distance(p, a + ab * t);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 grid_uv(vec2 w) {
	return ((w + terrain_half_size) / (2.0 * terrain_half_size) * (grid_side - 1.0) + 0.5) / grid_side;
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec2 start = camera_center.xz - patch_size * 0.5;
	vec2 w = start + mod(root.xz - start, patch_size);
	vec2 uv = grid_uv(w);
	float ground = texture(height_map, uv).r;
	float road = texture(road_map, uv).r;

	float scale = smoothstep(road_clear, road_clear + 1.5, road);
	scale *= smoothstep(5.0, 7.0, distance(w, house_pos));
	scale *= smoothstep(lake_radius * 0.95, lake_radius * 1.1, distance(w, lake_pos));
	scale *= 1.0 - smoothstep(patch_size * 0.32, patch_size * 0.5, distance(w, camera_center.xz));
	scale *= smoothstep(1.7, 2.4, segment_distance(w, drive_a, drive_b));
	scale *= step(ground, 26.0);

	vec3 local = VERTEX - root;
	h = clamp(local.y / blade_height, 0.0, 1.0);
	float sway = sin(TIME * 1.6 + w.x * 0.35 + w.y * 0.27) * wind_strength
			+ sin(TIME * 3.3 + w.x * 0.9) * wind_strength * 0.25;
	local.x += sway * h * h;
	local.z += sway * 0.5 * h * h;
	VERTEX = vec3(w.x, ground - 0.02, w.y) + local * scale;
	NORMAL = vec3(0.0, 1.0, 0.0);

	float n = hash(floor(w * 0.12)) * 0.6 + hash(w) * 0.4;
	tint = use_instance_color ? pow(COLOR.rgb, vec3(2.2)) : mix(color_a, color_b, n);
}

void fragment() {
	ALBEDO = tint * mix(0.5, 1.1, h);
	ROUGHNESS = 1.0;
	EMISSION = tint * night * night_glow * h;
}
