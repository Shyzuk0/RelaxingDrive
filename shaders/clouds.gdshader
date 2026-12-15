shader_type spatial;
// Mraky z kulatých obláčků: nahoře prosvětlené, dole stínované,
// okraje se měkce ztrácí. Počet viditelných obláčků řídí `coverage`
// (instance s COLOR.a nad coverage se schovají).
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

uniform vec3 lit_color : source_color = vec3(1.0);
uniform vec3 shade_color : source_color = vec3(0.75, 0.8, 0.9);
uniform float opacity = 0.92;
uniform float coverage = 0.4;

varying float visible;
varying float up;

void vertex() {
	visible = step(COLOR.a, coverage);
	up = NORMAL.y;
	if (visible < 0.5) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	float edge = smoothstep(0.0, 0.55, dot(NORMAL, VIEW));
	float light = smoothstep(-0.6, 0.8, up);
	ALBEDO = mix(shade_color, lit_color, light);
	ALPHA = opacity * edge * visible;
}
