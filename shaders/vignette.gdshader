shader_type canvas_item;
// Jemná vinětace přes celý obraz (bez čtení obrazovky, takže skoro zdarma).
// Ve dne teplá, v noci do modra – drží "chill" náladu.

uniform vec3 tint : source_color = vec3(0.1, 0.07, 0.15);
uniform float strength = 0.35;

void fragment() {
	vec2 p = UV - 0.5;
	p.x *= 1.25;
	float v = smoothstep(0.35, 0.85, length(p));
	COLOR = vec4(tint, v * strength);
}
