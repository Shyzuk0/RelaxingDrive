shader_type spatial;
// Jezírko: ve dne zrcadlí oblohu (fresnel), v noci jemně modře svítí
// a po hladině běží světélkující vlnky. V dešti se čeří, v zimě zamrzne.
render_mode specular_schlick_ggx, cull_disabled;

#include "res://shaders/palette.gdshaderinc"

uniform vec3 deep_color : source_color = vec3(0.14, 0.36, 0.5);
uniform vec3 shallow_color : source_color = vec3(0.42, 0.72, 0.78);
uniform vec3 glow_color : source_color = vec3(0.25, 0.65, 1.0);
uniform vec3 ice_color : source_color = vec3(0.78, 0.88, 0.95);
uniform float night : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float calm = 1.0 - smoothstep(0.4, 0.7, snow_cover);
	float w = sin(world_pos.x * 0.35 + TIME * 0.9) * 0.04
			+ cos(world_pos.z * 0.28 + TIME * 0.7) * 0.04;
	VERTEX.y += w * calm * (1.0 + wetness);
}

void fragment() {
	float ice = smoothstep(0.4, 0.7, snow_cover);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 col = mix(deep_color, shallow_color, fres);
	// Několik vln v různých směrech = organické vlnky bez mřížky.
	vec2 p = world_pos.xz;
	float ripple = sin(dot(p, vec2(0.83, 0.31)) + TIME * 1.1)
			+ sin(dot(p, vec2(-0.42, 0.77)) * 1.3 - TIME * 0.9)
			+ sin(dot(p, vec2(0.18, -0.95)) * 0.7 + TIME * 0.6);
	ripple /= 3.0;
	// Déšť: drobné kroužky po hladině.
	vec2 cell = floor(p * 0.8);
	float t = fract(TIME * 0.8 + pal_hash(cell) * 7.0);
	float ring = smoothstep(0.06, 0.0, abs(length(fract(p * 0.8) - 0.5) - t * 0.45)) * (1.0 - t);
	float sparkle = smoothstep(0.7, 0.95, ripple) + ring * wetness * 0.8;
	col = mix(col * (1.0 - night * 0.6), ice_color * (1.0 - night * 0.55)
			* mix(0.92, 1.05, pal_hash(floor(p * 0.3))), ice);
	ALBEDO = col;
	ROUGHNESS = mix(0.08 + wetness * 0.1, 0.35, ice);
	METALLIC = 0.0;
	SPECULAR = 0.7;
	EMISSION = glow_color * night * (0.4 + 0.2 * ripple + sparkle * 0.6) * (1.0 - ice * 0.7);
}
