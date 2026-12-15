shader_type spatial;
// Kapky deště na čelním skle. `drops` = kolik kapek (0..1), `wipe` = výseč
// setřená stěrači (0..1 podle úhlu ramen). Levné: mřížka buněk s náhodnou kapkou.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform float drops : hint_range(0.0, 1.0) = 0.0;
uniform float time_seed = 0.0;
uniform vec3 tint : source_color = vec3(0.78, 0.86, 0.95);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV * vec2(40.0, 22.0);
	vec2 cell = floor(uv);
	vec2 f = fract(uv) - 0.5;
	float h = hash(cell + floor(time_seed));
	// Jen část buněk má kapku – podle množství deště.
	float present = step(h, drops * 0.85);
	vec2 off = vec2(hash(cell + 3.1), hash(cell + 7.7)) - 0.5;
	float r = mix(0.12, 0.3, hash(cell + 1.3));
	float d = length((f - off * 0.4) * vec2(1.0, 1.3));
	float drop = smoothstep(r, r * 0.55, d) * present;
	// Světlý okraj a tmavší střed – vypadá to jako čočka.
	float rim = smoothstep(r * 0.55, r, d) * drop;
	ALBEDO = mix(tint * 0.75, tint * 1.15, rim);
	ALPHA = drop * 0.45;
}
