// Splash sheets by BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit
// The solid parts of a WaterSplash (water_splash.gd), drawn on meshes the script builds:
//   shape 0, crown: a ring of water thrown up around the impact. It shoots up fast, flares
//            out, then falls back while it tears into pieces from the top.
//   shape 1, ring: a flat ring of foam on the water that spreads out and breaks up.
//   shape 2, bow wave: a sheet of water peeling off a moving hull, one per side. Bumps run
//            along it from the bow backwards and it frays into spray at the back and the top.
// The mesh only gives UV (x around or along, y from bottom to top or from inside to outside):
// the vertex shader shapes it, so one mesh serves every size and moment of the effect.
// The pieces tear off by comparing a noise against a threshold that grows with age: no
// transparency, so there's nothing to sort against the water.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform int shape = 0;
uniform vec3 color : source_color = vec3(0.96, 1.0, 1.0);
// Color at the foot of the sheets, where they come out of the water
uniform vec3 foot_color : source_color = vec3(0.55, 0.92, 0.95);
// How fine the tearing is
uniform float tear_scale = 1.0;

// Per mesh, set by water_splash.gd:
//   age: 0 = just thrown, 1 = gone (crown and ring)
//   size: crown and ring radius, bow wave length (m)
//   strength: 0-1, how big the splash is or how fast the hull moves
//   seed: random number, so two splashes don't look alike
//   side: bow wave only, -1 = left, 1 = right
//   hull: bow wave only, the hull's half width at the bow (x) and at its widest (y), and how
//         far behind the bow it gets that wide (z, m): the sheet starts along the hull's side
instance uniform float age = 0.0;
instance uniform float size = 1.0;
instance uniform float strength = 1.0;
instance uniform float seed = 0.0;
instance uniform float side = 1.0;
instance uniform vec3 hull = vec3(0.8, 0.8, 1.0);
// Bow wave: how high and how far out it gets at full strength (m)
uniform float bow_height = 0.6;
uniform float bow_flare = 1.4;

varying float tear;

float hash12(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}
float noise2(vec2 p) {
	return value_noise(p) * 0.65 + value_noise(p * 2.13 + 17.0) * 0.35;
}
// Noise around a circle (no seam where UV.x goes from 1 back to 0)
float ring_noise(float u, float scale, float s) {
	float a = u * 6.2832;
	return noise2(vec2(cos(a), sin(a)) * scale + s);
}

void vertex() {
	float t = clamp(age, 0.0, 1.0);
	float u = UV.x;
	float v = UV.y;
	if (shape == 0) {
		// crown: up fast, holds a moment, falls back
		float a = u * 6.2832;
		float up = smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.4, 1.0, t));
		// uneven top edge: tall spikes and low parts
		float spikes = 0.35 + 1.1 * ring_noise(u, 2.2, seed);
		float h = size * (0.6 + 0.9 * strength) * up * spikes;
		float r = size * (0.3 + 0.7 * sqrt(t)) + v * h * 0.6 * (0.6 + 0.4 * t);
		// the top curls out a little more
		r += v * v * h * 0.25;
		VERTEX = vec3(cos(a) * r, v * h, sin(a) * r);
		tear = smoothstep(0.25, 1.0, t) * 1.05 + v * 0.35 * t;
	} else if (shape == 1) {
		// ring of foam spreading on the water
		float a = u * 6.2832;
		float outer = size * (0.5 + 1.5 * sqrt(t));
		float width = size * (0.45 - 0.25 * t) * (0.7 + 0.6 * ring_noise(u, 1.7, seed + 5.0));
		float r = outer - width * (1.0 - v);
		VERTEX = vec3(cos(a) * r, 0.04, sin(a) * r);
		tear = t * 0.95 + abs(v - 0.5) * 0.5;
	} else {
		// bow wave along the hull: u = 0 at the bow, 1 at the back; v = 0 at the water
		float k = clamp(strength, 0.0, 1.0);
		// bumps travel backwards with the water sliding along the hull
		float bumps = 0.65 + 0.7 * noise2(vec2(u * 5.0 - TIME * 3.0, seed));
		float hump = pow(sin(3.1416 * clamp(u * 1.4, 0.0, 1.0)), 0.6);
		float h = bow_height * k * hump * bumps;
		float away = (0.15 + bow_flare * u) * v * k * (0.8 + 0.4 * bumps);
		float along = u * size;
		float wall = mix(hull.x, hull.y, smoothstep(0.0, max(hull.z, 0.01), along));
		VERTEX = vec3(side * (wall + away), v * h, along);
		tear = 0.05 + 0.6 * smoothstep(0.45, 1.0, u) + 0.3 * v * v * v + (1.0 - k) * 0.6;
	}
}

void fragment() {
	float n;
	if (shape == 2) {
		n = noise2(vec2(UV.x * 7.0 - TIME * 4.0, UV.y * 2.5 + seed) * tear_scale);
	} else {
		float a = UV.x * 6.2832;
		n = noise2((vec2(cos(a), sin(a)) * 3.0 + vec2(UV.y * 2.5, seed)) * tear_scale);
	}
	if (n < tear) {
		discard;
	}
	float foot = shape == 1 ? 1.0 : smoothstep(0.0, 0.45, UV.y);
	vec3 c = mix(foot_color, color, foot);
	// the inside of the crown and the hull side of the bow wave are in their own shade
	if (!FRONT_FACING) {
		c = mix(c, foot_color, 0.45);
	}
	// thin bright edge where a piece is about to tear off
	c += vec3(0.06) * (1.0 - smoothstep(0.0, 0.06, n - tear));
	ALBEDO = c;
}
