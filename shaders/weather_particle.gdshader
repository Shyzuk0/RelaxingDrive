shader_type spatial;
// Částice počasí (déšť, sníh, listí, okvětní lístky). Billboard se dělá tady,
// aby šlo částice těsně u kamery schovat – v autě pak neprší "do kabiny".
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform sampler2D shape_tex : filter_linear, source_color;
// 0 = natočené ke kameře, 1 = svislé (déšť).
uniform int billboard = 0;
uniform float near_fade = 0.5;
uniform float opacity = 1.0;
uniform float emission = 0.0;

void vertex() {
	if (billboard == 1) {
		vec3 up = vec3(0.0, 1.0, 0.0);
		vec3 right = normalize(cross(up, INV_VIEW_MATRIX[2].xyz));
		vec3 fwd = cross(right, up);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), vec4(up, 0.0), vec4(fwd, 0.0), MODEL_MATRIX[3]);
	} else {
		// Natočit ke kameře a zachovat rotaci částice kolem osy pohledu.
		mat4 mat_world = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]),
				normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
		float a = INSTANCE_CUSTOM.x;
		mat_world = mat_world * mat4(vec4(cos(a), -sin(a), 0.0, 0.0), vec4(sin(a), cos(a), 0.0, 0.0),
				vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		float s = length(MODEL_MATRIX[0].xyz);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat_world * mat4(vec4(s, 0, 0, 0), vec4(0, s, 0, 0), vec4(0, 0, s, 0), vec4(0, 0, 0, 1));
	}
}

void fragment() {
	vec4 tex = texture(shape_tex, UV);
	float dist = length(VERTEX);
	ALBEDO = COLOR.rgb * tex.rgb;
	ALPHA = tex.a * COLOR.a * opacity * smoothstep(near_fade, near_fade + 1.0, dist);
	EMISSION = ALBEDO * emission;
}
