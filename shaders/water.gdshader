shader_type spatial;
// Jezírko: ve dne zrcadlí oblohu (fresnel), v noci jemně modře svítí
// a po hladině běží světélkující vlnky.
render_mode specular_schlick_ggx, cull_disabled;

uniform vec3 deep_color : source_color = vec3(0.16, 0.38, 0.52);
uniform vec3 shallow_color : source_color = vec3(0.45, 0.72, 0.78);
uniform vec3 glow_color : source_color = vec3(0.25, 0.65, 1.0);
uniform float night : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(world_pos.x * 0.35 + TIME * 0.9) * 0.04
			+ cos(world_pos.z * 0.28 + TIME * 0.7) * 0.04;
	VERTEX.y += w;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 col = mix(deep_color, shallow_color, fres);
	// Několik vln v různých směrech = organické vlnky bez mřížky.
	vec2 p = world_pos.xz;
	float ripple = sin(dot(p, vec2(0.83, 0.31)) + TIME * 1.1)
			+ sin(dot(p, vec2(-0.42, 0.77)) * 1.3 - TIME * 0.9)
			+ sin(dot(p, vec2(0.18, -0.95)) * 0.7 + TIME * 0.6);
	ripple /= 3.0;
	float sparkle = smoothstep(0.7, 0.95, ripple);
	ALBEDO = col * (1.0 - night * 0.6);
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.7;
	EMISSION = glow_color * night * (0.4 + 0.2 * ripple + sparkle * 0.6);
}
