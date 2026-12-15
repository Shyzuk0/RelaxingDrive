shader_type sky;
// Stylizovaná obloha: měkký přechod s teplou září kolem slunce, slunce, srpek
// měsíce, hvězdy, mléčná dráha, padající hvězdy, zatažená obloha, duha
// po dešti, polární záře v zimních nocích a záblesk blesku na obzoru.
// Barvy a stav nastavuje DayNightCycle (day_night_cycle.gd).
// Pozor: v rendereru Compatibility nejde TIME ve vlastních funkcích – předává se.

uniform vec3 top_color : source_color = vec3(0.36, 0.62, 0.9);
uniform vec3 horizon_color : source_color = vec3(0.8, 0.9, 0.96);
uniform vec3 ground_color : source_color = vec3(0.25, 0.3, 0.28);
uniform vec3 sun_color : source_color = vec3(1.0, 0.92, 0.75);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float overcast : hint_range(0.0, 1.0) = 0.0;
uniform vec3 overcast_color : source_color = vec3(0.62, 0.66, 0.72);
uniform float rainbow : hint_range(0.0, 1.0) = 0.0;
uniform float aurora : hint_range(0.0, 1.0) = 0.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 flash_dir = vec3(1.0, 0.15, 0.0);

float hash13(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

vec3 stars(vec3 d, float time) {
	vec3 p = d * 120.0;
	vec3 cell = floor(p);
	float r = hash13(cell);
	if (r < 0.962) {
		return vec3(0.0);
	}
	float dist = length(fract(p) - 0.5);
	float star = smoothstep(0.3, 0.0, dist);
	float twinkle = 0.6 + 0.4 * sin(time * (1.0 + r * 3.0) + r * 60.0);
	vec3 tint = mix(vec3(1.0, 0.88, 0.75), vec3(0.75, 0.88, 1.0), hash13(cell + 7.0));
	// Pár větších, jasnějších hvězd.
	float big = step(0.993, r) * 1.5;
	return tint * star * twinkle * (1.4 + big);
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
	vec3 rel = d - head;
	float along = clamp(dot(rel, tail_dir), 0.0, 0.12);
	float dist = length(rel - tail_dir * along);
	float line = smoothstep(0.004, 0.0, dist) * (1.0 - along / 0.12);
	float fade = smoothstep(0.0, 0.1, t) * smoothstep(0.9, 0.6, t);
	return vec3(0.85, 0.95, 1.0) * line * fade * 2.5;
}

vec3 hue(float x) {
	return clamp(abs(mod(x * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
}

vec3 aurora_curtains(vec3 d, float time) {
	// Zelenofialové "záclony" nízko na severní obloze: zvlněný pás se světlejší
	// spodní hranou, nepravidelné paprsky a slabší druhá vrstva výš.
	if (d.z > 0.2 || d.y < 0.02) {
		return vec3(0.0);
	}
	float az = atan(d.x, -d.z);
	float fold = sin(az * 3.0 + time * 0.05) * 0.05 + sin(az * 7.3 - time * 0.11) * 0.025;
	float base = 0.10 + fold;
	float band = smoothstep(base - 0.015, base + 0.03, d.y) * (1.0 - smoothstep(base + 0.04, base + 0.32, d.y));
	float edge = smoothstep(base - 0.015, base + 0.008, d.y) * (1.0 - smoothstep(base + 0.008, base + 0.05, d.y));
	float rays = 0.55 + 0.25 * sin(az * 41.0 + time * 0.35 + sin(az * 5.0 + time * 0.07) * 4.0)
			+ 0.2 * sin(az * 97.0 - time * 0.5 + sin(az * 11.0) * 2.0);
	float pulse = 0.7 + 0.3 * sin(az * 2.0 - time * 0.2);
	float base2 = 0.24 + sin(az * 4.0 - time * 0.08) * 0.04;
	float band2 = smoothstep(base2 - 0.02, base2 + 0.04, d.y) * (1.0 - smoothstep(base2 + 0.05, base2 + 0.25, d.y));
	float side_fade = smoothstep(0.2, -0.4, d.z);
	vec3 col = mix(vec3(0.15, 1.0, 0.55), vec3(0.55, 0.3, 1.0), smoothstep(base + 0.04, base + 0.28, d.y));
	vec3 c = col * band * rays * pulse + vec3(0.5, 1.0, 0.7) * edge * 0.5 * pulse
			+ vec3(0.45, 0.3, 1.0) * band2 * 0.3 * rays;
	return c * side_fade * 0.85;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 sd3 = normalize(sun_dir);
	// Základní přechod (mírně zakřivený, ať je modrá nahoře sytější).
	vec3 col = mix(horizon_color, top_color, pow(smoothstep(-0.02, 0.6, h), 0.75));
	// Teplá záře nízko u obzoru na straně slunce (svítání, západ).
	vec2 dflat = normalize(d.xz + vec2(0.0001));
	vec2 sflat = normalize(sd3.xz + vec2(0.0001));
	float low_sun = 1.0 - smoothstep(0.0, 0.45, sd3.y);
	float side = pow(max(dot(dflat, sflat), 0.0), 3.0);
	col += sun_color * side * (1.0 - smoothstep(-0.05, 0.35, h)) * low_sun * smoothstep(-0.25, 0.0, sd3.y) * 0.45;
	col = mix(col, ground_color, smoothstep(0.0, -0.25, h));

	// Zataženo: šedivá, světlejší u obzoru.
	vec3 grey = overcast_color * mix(1.05, 0.85, smoothstep(0.0, 0.6, h));
	col = mix(col, grey, overcast * 0.85);

	float sd = max(dot(d, sd3), 0.0);
	float clear = 1.0 - overcast;
	col += sun_color * (smoothstep(0.9993, 0.9997, sd) * 8.0 * clear + pow(sd, 10.0) * 0.25
			+ pow(sd, 3.0) * 0.08) * (1.0 - night);

	// Srpek měsíce: disk mínus posunutý disk.
	vec3 md = normalize(moon_dir);
	float moon_disk = smoothstep(0.99955, 0.99975, dot(d, md));
	vec3 bite_dir = normalize(md + vec3(0.012, 0.008, 0.0));
	float bite = smoothstep(0.99955, 0.99975, dot(d, bite_dir));
	float moon = clamp(moon_disk - bite, 0.0, 1.0);
	float halo = pow(max(dot(d, md), 0.0), 60.0);
	col += (vec3(0.95, 0.95, 1.0) * moon * 3.0 * (1.0 - overcast * 0.8)
			+ vec3(0.5, 0.55, 0.9) * halo * 0.35) * night;

	if (night > 0.01 && h > 0.0) {
		float above = smoothstep(0.0, 0.2, h) * (1.0 - overcast * 0.95);
		col += stars(d, TIME) * night * above;
		float band = exp(-pow(dot(d, normalize(vec3(0.3, 0.2, 1.0))) * 4.0, 2.0));
		col += vec3(0.35, 0.28, 0.6) * band * 0.22 * night * above;
		col += shooting_star(d, TIME) * night * above;
		if (aurora > 0.0) {
			col += aurora_curtains(d, TIME) * aurora * night * above;
		}
	}

	// Duha naproti slunci (~42°).
	if (rainbow > 0.0) {
		float ang = degrees(acos(clamp(dot(d, -sd3), -1.0, 1.0)));
		float r = (ang - 39.5) / 4.0;
		float arc = smoothstep(0.0, 0.15, r) * smoothstep(1.0, 0.85, r);
		col += hue(clamp(1.0 - r, 0.0, 1.0) * 0.8) * arc * rainbow * 0.35 * smoothstep(-0.02, 0.1, h) * (1.0 - night);
	}

	// Blesk: krátké rozsvícení oblohy kolem místa blesku.
	if (flash > 0.0) {
		float f = pow(max(dot(d, normalize(flash_dir)), 0.0), 6.0);
		col += vec3(0.85, 0.88, 1.0) * flash * (f * 2.0 + 0.25);
	}
	COLOR = col;
}
