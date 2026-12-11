shader_type fog;
// Underwater light shafts (BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit).
// Columns of fog leaning along the sun direction: they start at the surface and fade with depth.
// The sun lights them through the volumetric fog of the underwater environment, so islands and
// boats cut the shafts with their shadow. Underwater sets sun_direction and water_level.

uniform vec3 sun_direction = vec3(0.55, 0.65, -0.5); // towards the sun, normalized
uniform float water_level = 0.0;
// Sun energy times how high it is: a low or dim sun gives weak shafts. Set by Underwater.
uniform float sun_strength = 1.0;
uniform float density = 0.25;
// Own light of the shafts: most of their look. Low density and strong glow keep them bright and
// clear; with more density they turn into grey haze.
uniform float glow = 3.0;
uniform vec3 albedo : source_color = vec3(0.55, 0.92, 1.0);
uniform float shaft_size = 1.1;              // meters between two shafts
uniform float shaft_coverage : hint_range(0.0, 1.0) = 0.5;
uniform vec2 shaft_drift = vec2(0.08, 0.03); // slow scroll, in shafts per second
uniform float fade_depth = 18.0;             // meters of water after which a third is left
// Shafts come in brighter and darker patches, like light through uneven waves, and flicker.
uniform float patch_size = 14.0;             // meters across a patch
uniform float flicker_speed = 0.6;

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p))) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	return float(n) * (1.0 / 4294967295.0);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fog() {
	vec3 wp = WORLD_POSITION;
	float y = wp.y - water_level;
	// Surface point the light reaching this point came through: shafts follow the sun's slant.
	float sy = max(sun_direction.y, 0.2);
	vec2 p = (wp.xz - sun_direction.xz / sy * y) / shaft_size + shaft_drift * TIME;
	float n = value_noise(p) * 0.65 + value_noise(p * 2.1 + 5.0) * 0.35;
	float threshold = 1.0 - shaft_coverage * 0.6;
	float shafts = smoothstep(threshold - 0.04, threshold + 0.04, n);
	// Not the same everywhere: big slow patches decide where the shafts are strong.
	vec2 q = (wp.xz - sun_direction.xz / sy * y) / patch_size;
	float patches = smoothstep(0.2, 0.65, value_noise(q + TIME * 0.02) * 0.7 + value_noise(q * 2.7 - 3.0) * 0.3);
	// Each shaft flickers on its own as the waves above move.
	float flicker = 0.55 + 0.45 * sin(TIME * flicker_speed * 6.2832 + value_noise(p * 0.5) * 12.0);
	shafts *= patches * flicker;
	// Soft box sides, and nothing above the surface.
	vec3 e = min(UVW, 1.0 - UVW);
	float edge = smoothstep(0.0, 0.15, min(e.x, e.z));
	float below = smoothstep(0.2, -0.6, y);
	float k = shafts * edge * below * exp(min(y, 0.0) / fade_depth);
	DENSITY = density * k * sun_strength;
	ALBEDO = albedo;
	EMISSION = albedo * glow * k * sun_strength;
}
