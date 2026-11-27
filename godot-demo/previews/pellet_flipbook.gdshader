shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform int effect = 0;
uniform float frame_phase = 0.0;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x),
		mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1)), f.x), f.y);
}

float gaussian(vec2 p, vec2 size) {
	vec2 q = p / size;
	return exp(-dot(q, q) * 2.0);
}

float filament(vec2 p, vec2 begin, vec2 end, float width) {
	vec2 line = end - begin;
	float u = clamp(dot(p - begin, line) / max(dot(line, line), 0.00001), 0.0, 1.0);
	vec2 local = p - (begin + line * u);
	float w = width * mix(0.28, 1.0, u);
	return exp(-2.0 * dot(local, local) / (w * w)) * smoothstep(0.0, 0.55, u);
}

// Layers accumulate in premultiplied form and are stored as straight RGBA.
vec4 over(vec4 base, vec3 ink, float opacity) {
	float a = clamp(opacity, 0.0, 1.0);
	return vec4(ink * a, a) + base * (1.0 - a);
}

vec4 projectile(vec2 p, float phase, bool large) {
	vec2 nose = p - vec2(0.58, 0.0);
	float back = max(-nose.x, 0.0);
	float life = (1.0 - smoothstep(0.24, 1.49, back)) * (1.0 - smoothstep(0.0, 0.17, nose.x));
	float meander = sin(back * 8.0 - phase * 6.283) * 0.077 * back;
	float w = mix(large ? 0.32 : 0.29, 0.038, min(back / 1.5, 1.0));
	float width = w * (0.86 + 0.29 * grain(vec2(back * 12.0, phase * 4.0)));
	vec2 plume = vec2(0, p.y - meander);
	float feather = gaussian(plume, vec2(1, width * 1.55)) * life;
	float hot_streak = gaussian(plume + vec2(0, meander * 0.55), vec2(1, width * 0.42)) * life;
	float wisp = gaussian(plume + vec2(0, sin(back * 8.0 - 1.4) * back * 0.14), vec2(1, 0.09)) * life * smoothstep(0.12, 0.45, back);
	vec3 rim = large ? vec3(0.36, 0.63, 0.92) : vec3(0.26, 0.92, 0.07);
	vec3 body = large ? vec3(0.82, 0.92, 1.0) : vec3(0.60, 1.0, 0.18);
	vec3 core = large ? vec3(1.0, 0.99, 0.97) : vec3(0.93, 1.0, 0.67);
	vec4 paint = over(vec4(0), rim, feather * 0.60 + wisp * 0.30);
	paint = over(paint, body, hot_streak * 0.91);
	paint = over(paint, rim, gaussian(nose, vec2(0.25, 0.51)) * 0.55);
	paint = over(paint, core, gaussian(nose, vec2(0.148, 0.27)) * 1.32);
	return paint;
}

vec4 muzzle(vec2 p, float phase) {
	vec2 local = p + vec2(0.28, 0.0);
	float decay = 1.0 - smoothstep(0.0, 0.96, phase);
	float jitter = grain(local * 19.0 + vec2(phase * 3.0, 0.0));
	float fog = gaussian(local - vec2(phase * 0.29, 0.0), vec2(0.55, 0.30 + phase * 0.23));
	vec4 paint = over(vec4(0), vec3(0.47, 0.67, 0.70), fog * decay * (0.24 + jitter * 0.24));
	for (int i = 0; i < 7; i++) {
		float index = float(i);
		float h = hash21(vec2(index, 7.13));
		vec2 ray = vec2(0.26 + phase * 0.33 + h * 0.42, (h - 0.50) * 0.86);
		float flame = filament(local, vec2(-0.11, 0.0), ray, 0.07 + 0.06 * h);
		paint = over(paint, vec3(0.79, 0.92, 0.95), flame * decay * (0.50 + jitter * 0.40));
	}
	return over(paint, vec3(1.0), gaussian(local, vec2(0.24, 0.18)) * decay * 1.5);
}

vec4 impact(vec2 p, float phase) {
	float hot = 1.0 - smoothstep(0.03, 0.44, phase);
	float noise = grain(p * 13.0 - vec2(phase * 2.0, phase * 5.0));
	vec2 warped = p + vec2(noise - 0.5, grain(p * 8.0 + 4.0) - 0.5) * 0.23;
	float vapor = gaussian(warped + vec2(phase * 0.16, phase * 0.31),
		vec2(0.34 + phase * 0.38, 0.18 + phase * 0.37));
	float haze = vapor * smoothstep(0.0, 0.22, phase) * (1.0 - phase) * (0.30 + noise * 0.46);
	vec4 paint = over(vec4(0), mix(vec3(0.22, 0.26, 0.29), vec3(0.64, 0.58, 0.50), noise), haze);
	paint = over(paint, vec3(1.0, 0.43, 0.12), gaussian(warped, vec2(0.33, 0.39)) * hot * 0.68);
	for (int i = 0; i < 21; i++) {
		float index = float(i);
		float h = hash21(vec2(index, 7.19));
		float h2 = hash21(vec2(index, 11.41));
		float h3 = hash21(vec2(index, 3.83));
		float angle = i < 15 ? 1.53 + h * 3.02 : (h - 0.52) * 2.86;
		vec2 dir = vec2(cos(angle), sin(angle));
		float flight = max(phase - h3 * 0.10, 0.0);
		float distance = sqrt(flight) * (0.12 + 0.90 * h2);
		vec2 tip = dir * distance + vec2(0.0, 0.29 * flight * flight);
		vec2 tail = tip - dir * (0.057 + 0.31 * h3) * (1.0 - phase);
		float intensity = smoothstep(0.0, 0.10, flight + 0.055) * (1.0 - smoothstep(0.34 + 0.29 * h2, 0.97, phase));
		float width = 0.015 + h2 * 0.028;
		float ember = filament(p, tail, tip, width);
		float head = gaussian(p - tip, vec2(width * 0.64));
		paint = over(paint, mix(vec3(1.0, 0.25, 0.04), vec3(1.0, 0.83, 0.40), h3),
			ember * intensity * (0.54 + h2 * 0.46));
		paint = over(paint, vec3(1.0, 0.94, 0.73), head * intensity);
	}
	float slash = filament(p, vec2(0.03, -0.42), vec2(-0.11, 0.41), 0.053);
	return over(paint, vec3(1.0, 0.97, 0.81), (gaussian(p, vec2(0.135, 0.22)) * 1.35 + slash * 0.76) * hot);
}

vec4 wreck(vec2 p, float phase) {
	float fade = 1.0 - smoothstep(0.42, 1.0, phase);
	float burst = 1.0 - smoothstep(0.08, 0.36, phase);
	float drift = grain(p * 5.6 + vec2(-phase * 1.8, phase * 0.9));
	float streak = grain(p * 16.0 + vec2(1.3, phase * 3.0));
	vec2 warped = p + (vec2(drift, streak) - 0.5) * 0.27;
	vec4 paint = vec4(0);
	for (int i = 0; i < 4; i++) {
		float layer = float(i);
		float age = max(phase - layer * 0.054, 0.0);
		vec2 rising = vec2(sin(layer * 2.33) * (0.07 + 0.23 * age) + phase * 0.12, -age * (0.4 + layer * 0.17));
		float density = gaussian(warped - rising, vec2(0.30 + age * 0.47, 0.16 + age * 0.34));
		float a = (0.39 + 0.54 * drift) * density * smoothstep(0.0, 0.15, age) * fade;
		paint = over(paint, mix(vec3(0.13, 0.15, 0.18), vec3(0.43, 0.40, 0.37), streak), a);
	}
	float bloom = gaussian(warped, vec2(0.42 + 0.36 * phase, 0.26 + 0.25 * phase));
	float scallops = smoothstep(0.17, 0.72, drift + streak * 0.25);
	paint = over(paint, vec3(0.80, 0.19, 0.045), bloom * scallops * burst * 0.80);
	paint = over(paint, vec3(1.0, 0.62, 0.16), gaussian(warped + vec2(0.03, 0.07), vec2(0.28, 0.22)) * burst * (0.42 + 0.53 * streak));
	for (int i = 0; i < 13; i++) {
		float id = float(i);
		float h = hash21(vec2(id, 5.14));
		float h2 = hash21(vec2(id, 31.24));
		float theta = 6.283 * h;
		vec2 outward = vec2(cos(theta), sin(theta));
		vec2 tip = outward * (0.15 + 0.69 * h2) * sqrt(phase) + vec2(0.0, -0.12 * phase);
		vec2 back = tip - outward * (0.06 + h * 0.14) * (1.0 - phase);
		float ember = filament(p, back, tip, 0.016 + h2 * 0.035);
		float brightness = (1.0 - smoothstep(0.19 + 0.24 * h, 0.65 + 0.25 * h, phase));
		paint = over(paint, mix(vec3(0.99, 0.27, 0.065), vec3(1.0, 0.84, 0.52), h2), ember * brightness);
	}
	return paint;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec4 paint;
	if (effect <= 1) {
		paint = projectile(p, frame_phase, effect == 1);
	} else if (effect == 2) {
		paint = muzzle(p, frame_phase);
	} else if (effect == 3) {
		paint = impact(p, frame_phase);
	} else {
		paint = wreck(p, frame_phase);
	}
	float border = 1.0 - smoothstep(0.864, 0.985, max(abs(p.x), abs(p.y)));
	COLOR = vec4(paint.rgb / max(paint.a, 0.0001), paint.a * border);
}
