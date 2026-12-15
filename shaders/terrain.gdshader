shader_type spatial;
// Terén: barva z vrcholů, měkké "obalené" světlo (lambert wrap) a žádné lesky.
// V noci jemný modrý nádech, ať je krajina čitelná jako na referenční fotce.
render_mode diffuse_lambert_wrap, specular_disabled;

void fragment() {
	// Barvy vrcholů jsou v sRGB, světlo se počítá lineárně.
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 1.0;
}
