shader_type canvas_item;
// Filtry foťáku. Stejný shader slouží pro živý náhled v hledáčku (from_screen = true,
// čte obrazovku) i pro úpravu hotové fotky (from_screen = false, čte TEXTURE).
// Režimy: 0 žádný, 1 teplý film, 2 černobílý, 3 sépie, 4 pastel, 5 snový, 6 modrá hodinka.

uniform int mode = 0;
uniform bool from_screen = false;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec2 uv = from_screen ? SCREEN_UV : UV;
	vec2 px = from_screen ? SCREEN_PIXEL_SIZE : TEXTURE_PIXEL_SIZE;
	vec3 c;
	vec3 blur;
	vec2 o = px * 4.0;
	if (from_screen) {
		c = texture(screen_tex, uv).rgb;
		blur = texture(screen_tex, uv + vec2(o.x, 0.0)).rgb + texture(screen_tex, uv - vec2(o.x, 0.0)).rgb
				+ texture(screen_tex, uv + vec2(0.0, o.y)).rgb + texture(screen_tex, uv - vec2(0.0, o.y)).rgb;
	} else {
		c = texture(TEXTURE, uv).rgb;
		blur = texture(TEXTURE, uv + vec2(o.x, 0.0)).rgb + texture(TEXTURE, uv - vec2(o.x, 0.0)).rgb
				+ texture(TEXTURE, uv + vec2(0.0, o.y)).rgb + texture(TEXTURE, uv - vec2(0.0, o.y)).rgb;
	}
	blur *= 0.25;
	vec2 q = uv - 0.5;
	float vig = clamp(1.0 - dot(q, q) * 1.1, 0.0, 1.0);
	if (mode == 1) {
		c = c * vec3(1.08, 1.0, 0.84) + vec3(0.035, 0.018, 0.0);
		c = mix(vec3(luma(c)), c, 1.12);
		c *= mix(1.0, vig, 0.55);
	} else if (mode == 2) {
		float l = smoothstep(0.04, 0.96, luma(c));
		c = vec3(l) * mix(1.0, vig, 0.7);
	} else if (mode == 3) {
		float l = luma(c);
		c = vec3(l) * vec3(1.07, 0.88, 0.66) + vec3(0.05, 0.025, 0.0);
		c *= mix(1.0, vig, 0.6);
	} else if (mode == 4) {
		c = mix(c, vec3(luma(c)), 0.3);
		c = c * 0.78 + 0.22;
		c *= vec3(1.0, 0.97, 1.04);
	} else if (mode == 5) {
		vec3 glow = max(blur - 0.55, 0.0) * 1.6;
		c = mix(c, blur, 0.35) + glow * vec3(1.0, 0.85, 0.95);
		c *= vec3(1.04, 0.97, 1.06);
		c *= mix(1.0, vig, 0.4);
	} else if (mode == 6) {
		c = mix(c, vec3(luma(c)), 0.25) * vec3(0.86, 0.95, 1.12);
		c *= mix(1.0, vig, 0.5);
	}
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
