shader_type sky;
// Stylizovaná obloha: barevný přechod, slunce, měsíc, hvězdy, mléčná dráha
// a občas padající hvězda. Barvy nastavuje DayNightCycle (day_night_cycle.gd).

uniform vec3 top_color : source_color = vec3(0.36, 0.62, 0.9);
uniform vec3 horizon_color : source_color = vec3(0.8, 0.9, 0.96);
uniform vec3 ground_color : source_color = vec3(0.25, 0.3, 0.28);
uniform vec3 sun_color : source_color = vec3(1.0, 0.92, 0.75);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform float night : hint_range(0.0, 1.0) = 0.0;

float hash13(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

vec3 stars(vec3 d, float time) {
	vec3 p = d * 120.0;
	vec3 cell = floor(p);
	float r = hash13(cell);
	if (r < 0.965) {
		return vec3(0.0);
	}
	float dist = length(fract(p) - 0.5);
	float star = smoothstep(0.3, 0.0, dist);
	float twinkle = 0.65 + 0.35 * sin(time * (1.0 + r * 3.0) + r * 60.0);
	vec3 tint = mix(vec3(1.0, 0.92, 0.8), vec3(0.8, 0.9, 1.0), hash13(cell + 7.0));
	return tint * star * twinkle * 1.6;
}

vec3 shooting_star(vec3 d, float time) {
	// Každých ~9 s jedna krátká padající hvězda na náhodném místě.
	float period = 9.0;
	float slot = floor(time / period);
	float t = fract(time / period) * period;
	if (t > 0.9) {
		return vec3(0.0);
	}
	float a = hash13(vec3(slot, 1.0, 2.0)) * 6.2831;
	vec3 start = normalize(vec3(cos(a), 0.55 + 0.35 * hash13(vec3(slot, 3.0, 4.0)), sin(a)));
	vec3 side = normalize(cross(start, vec3(0.0, 1.0, 0.0)));
	vec3 dir = normalize(side - vec3(0.0, 0.6, 0.0));
	vec3 head = normalize(start + dir * t * 0.35);
	vec3 tail_dir = -dir;
	// vzdálenost od úsečky hlava -> ocas
	vec3 rel = d - head;
	float along = clamp(dot(rel, tail_dir), 0.0, 0.12);
	float dist = length(rel - tail_dir * along);
	float line = smoothstep(0.004, 0.0, dist) * (1.0 - along / 0.12);
	float fade = smoothstep(0.0, 0.1, t) * smoothstep(0.9, 0.6, t);
	return vec3(0.85, 0.95, 1.0) * line * fade * 2.5;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 col = mix(horizon_color, top_color, smoothstep(-0.02, 0.55, h));
	col = mix(col, ground_color, smoothstep(0.0, -0.25, h));

	float sd = max(dot(d, normalize(sun_dir)), 0.0);
	col += sun_color * (smoothstep(0.9993, 0.9997, sd) * 8.0 + pow(sd, 10.0) * 0.25) * (1.0 - night);

	// Srpek měsíce: disk mínus posunutý disk.
	vec3 md = normalize(moon_dir);
	float moon_disk = smoothstep(0.99955, 0.99975, dot(d, md));
	vec3 bite_dir = normalize(md + vec3(0.012, 0.008, 0.0));
	float bite = smoothstep(0.99955, 0.99975, dot(d, bite_dir));
	float moon = clamp(moon_disk - bite, 0.0, 1.0);
	float halo = pow(max(dot(d, md), 0.0), 60.0);
	col += (vec3(0.95, 0.95, 1.0) * moon * 3.0 + vec3(0.5, 0.55, 0.9) * halo * 0.35) * night;

	if (night > 0.01 && h > 0.0) {
		float above = smoothstep(0.0, 0.2, h);
		col += stars(d, TIME) * night * above;
		float band = exp(-pow(dot(d, normalize(vec3(0.3, 0.2, 1.0))) * 4.0, 2.0));
		col += vec3(0.35, 0.28, 0.6) * band * 0.22 * night * above;
		col += shooting_star(d, TIME) * night * above;
	}
	COLOR = col;
}
