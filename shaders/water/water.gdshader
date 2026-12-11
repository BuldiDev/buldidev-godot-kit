// Ocean water by BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit
// Driven by water.gd, which builds the mesh and sends waves and calm zones here every frame.
//
// WORDS USED IN THIS FILE
// - Flat point: where a vertex sits on the mesh BEFORE the waves move it, as world (x, z).
//   The mesh is a flat grid at sea level; every wave function below takes this flat point and
//   says where the vertex goes. Gerstner waves move vertices sideways too (not only up), so
//   the final position is different from the flat point: that's why we keep both.
// - Gerstner wave: instead of only going up and down, every point of the surface moves in a
//   small circle. Points bunch up at the top (sharp crests) and spread out at the bottom
//   (wide troughs), which looks like a real sea. A plain sine wave looks like rolling hills.
// - Phase: where a point is in the wave cycle (the angle of its circle). It grows along the
//   wave direction and over time, so the wave travels.
// - Squeeze: how much the surface got compressed around a point by the sideways motion.
//   1 = not compressed, close to 0 = the crest is about to fold over itself. Used for foam.
// - Calm factor: 1 in open sea, lower inside a CalmZone. Every wave is multiplied by it.
// - Ring grid (LOD): the mesh is dense near the camera and coarser far away. See vertex().
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_toon;

// Settings in the inspector, in groups. Values that almost nobody changes are constants
// further down (see "Fixed values").

group_uniforms Color;
// Shallow water (right above the sea floor) and deep water. The mix uses the meters of water
// the view ray crosses before hitting the floor: after depth_color_distance only a third of the
// shallow color is left. Using the view ray (not the vertical depth) makes water seen at a
// grazing angle look deep too, so underwater island walls don't stand out as columns.
uniform vec3 albedo : source_color = vec3(0.0, 0.78, 0.8);
uniform vec3 deep_color : source_color = vec3(0.02, 0.3, 0.66);
uniform float depth_color_distance = 5.0;
// Stylized look: the shallow-to-deep mix jumps in this many flat steps instead of a long
// gradient (0 = smooth).
uniform int color_steps = 2;
// Very shallow water along the beach: a pale aqua strip where the sea floor is closer than
// shore_color_depth meters (vertical, so it follows the coastline).
uniform vec3 shore_color : source_color = vec3(0.45, 0.97, 0.88);
uniform float shore_color_depth = 1.2;
// Shallow water glows a little, as if lit from the sand below
uniform float shallow_glow : hint_range(0.0, 1.0) = 0.35;
// Patches: the deep color comes and goes in large blotches, so the sea isn't one flat blue
uniform float color_patches : hint_range(0.0, 1.0) = 0.3;
uniform float color_patch_size = 22.0; // meters
// Darker far from the camera
uniform float dark_strength : hint_range(0.0, 1.0) = 0.5;

group_uniforms Transparency;
// Sea floor seen through the water: fades exponentially with the meters of water crossed
// (after depth_fade_distance a third is still visible) and gets a turquoise tint.
uniform float depth_fade_distance = 8.0;
uniform vec3 shallow_tint : source_color = vec3(0.55, 0.95, 0.9);
// Opacity in shallow water: there you see the floor, in deep water it turns opaque
uniform float shallow_opacity : hint_range(0.0, 1.0) = 0.1;

group_uniforms Light;
// How much the waves tilt the lighting: 0 = flat water, 1 = true slope
uniform float wave_shading : hint_range(0.0, 1.0) = 0.6;
// Light shining through the crests: stronger when looking towards the sun
uniform vec3 sss_color : source_color = vec3(0.2, 0.75, 0.7);
uniform float sss_strength : hint_range(0.0, 2.0) = 0.6;
// Sky reflection at grazing angles and the sun's glint (smaller size = glossier)
uniform vec3 sky_reflection_color : source_color = vec3(0.78, 0.93, 0.98);
uniform float sky_reflection : hint_range(0.0, 1.0) = 0.45;
uniform float sun_glint_size : hint_range(0.0, 1.0) = 0.05;
uniform float sun_glint : hint_range(0.0, 1.0) = 0.7;
// Sparkles: spots where the ripples reflect the sun straight into the camera
uniform float sparkle_strength : hint_range(0.0, 2.0) = 0.9;

group_uniforms Ripples;
// Small ripples: a normal map scrolling with the wind, in two layers
uniform vec2 wind_direction = vec2(1.0, 0.3); // ripples and foam drift this way
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float detail_scale = 0.08;     // repeats per meter
uniform float detail_speed = 0.03;     // scroll (repeats per second)
uniform float detail_strength : hint_range(0.0, 2.0) = 0.55;

group_uniforms Foam;
uniform vec3 foam_color : source_color = vec3(1.0, 1.0, 1.0);
uniform float foam_glow : hint_range(0.0, 3.0) = 0.15;
// Foam pattern (a cell network): the amount decides how much of the pattern fills in
uniform sampler2D foam_texture : filter_linear_mipmap, repeat_enable;
uniform float foam_scale = 0.35;        // repeats per meter
uniform float foam_speed = 0.04;        // pattern drift
// On crests: where the surface gets squeezed (1 = flat, 0 = crest folding over)
uniform float crest_foam_start : hint_range(0.0, 1.0) = 0.2;
uniform float crest_foam_end : hint_range(0.0, 1.0) = 0.6;
// Contact: white line where the water touches objects (m); it grows when a crest passes
uniform float contact_foam_size = 0.35;
// Thin white line where the water meets the beach (m of water depth)
uniform float shore_wash_depth = 0.12;
// Wide broken band along the shore, over water shallower than this (m); 0 = off.
// It reaches further when a crest passes and pulls back in the troughs.
uniform float shore_foam_depth = 1.2;
// Small specks of foam scattered over the whole sea, a little thicker in some areas (0 = off)
uniform float scattered_foam : hint_range(0.0, 0.5) = 0.12;

group_uniforms Underside;
// Surface seen from below: inside Snell's window (a ~48° cone above the camera) you see the
// world outside, outside the cone the water reflects itself (total internal reflection).
uniform vec3 underside_sky_color : source_color = vec3(0.55, 0.85, 0.95);
uniform vec3 underside_deep_color : source_color = vec3(0.03, 0.24, 0.42);
uniform float underside_sun : hint_range(0.0, 8.0) = 3.0;  // sun spot seen from below
uniform float underside_ripple : hint_range(0.0, 2.0) = 0.6; // ripple bumps seen from below
// foam seen from below: crests and wakes show as soft light patches (0 = hidden)
uniform float underside_foam : hint_range(0.0, 1.0) = 0.3;
// net of bright wavy lines: sunlight focused by the waves, seen from below (0 = off)
uniform float underside_lines : hint_range(0.0, 2.0) = 0.0; // off: raise it for caustic-like lines
uniform float underside_line_size = 2.2; // meters between two lines

// Everything below is written by OceanWater (water.gd): don't edit it in the material.
group_uniforms Set_by_OceanWater;
// Direction the sun shines FROM (normalized), copied from the `sun` light.
uniform vec3 sun_direction = vec3(0.4, 0.6, 0.7);
// Waves (Gerstner), one entry per wave of the `waves` array:
//   wave_shape.xy = direction on the XZ plane (unit vector)
//   wave_shape.z  = k, the wave number = 2*PI / wavelength (how many radians per meter)
//   wave_shape.w  = angular speed = sqrt(9.8 * k): long waves travel faster, like on real water
//   wave_size.x   = height of the wave (circle radius, m)
//   wave_size.y   = steepness 0-1: how far points slide sideways, so how sharp the crest is
const int MAX_WAVES = 8;  // same as OceanWater.MAX_WAVES
uniform vec4 wave_shape[MAX_WAVES];
uniform vec2 wave_size[MAX_WAVES];
uniform int wave_count = 0;
// How far each wave has traveled: its angular speed * the wave clock, wrapped to 0-2*PI by
// OceanWater in 64-bit floats. Sending the clock itself would lose precision after a few hours
// (32-bit floats here) and the waves would start to jitter.
uniform float wave_clock[MAX_WAVES];
// Calm zones (CalmZone nodes, usually around coasts): inside them the waves get lower.
// A zone is a disc that can be moved, rotated and stretched into an ellipse. To test if a
// point is inside, water.gd sends the inverse of the zone's transform: it turns a world (x, z)
// into "zone space", where the zone is always a circle of radius 1 at the origin. Then
// "inside" is just length(local) < 1, whatever the zone's shape.
// A 2D transform is 2 rows of 3 numbers, so each zone uses two vec4:
//   calm_row_x.xyz = first row  (local.x = dot(row.xy, p) + row.z)
//   calm_row_z.xyz = second row (local.y = dot(row.xy, p) + row.z)
//   calm_row_x.w   = how calm the center is (0 = no effect, 1 = flat water)
//   calm_row_z.w   = softness: how much of the radius fades back to open sea
const int MAX_CALM_ZONES = 64;  // same as OceanWater.MAX_CALM_ZONES
uniform vec4 calm_row_x[MAX_CALM_ZONES];
uniform vec4 calm_row_z[MAX_CALM_ZONES];
uniform int calm_count = 0;
// Ring grid info, from the mesh shape: number of cells from the center of a ring to its edge.
uniform float lod_half_cells = 64.0;
// Optional boat hull: water is never drawn inside it, even when a wave goes over the side.
// Set with OceanWater.set_hull(): world-to-hull transform, half width and half length of the
// inside, where bow and stern narrow to a point, and the height of the side.
// hull_half_size.x = 0 turns the mask off.
uniform mat4 hull_inverse;
uniform vec2 hull_half_size = vec2(0.0);
uniform float hull_taper = 1.5;
uniform float hull_top = 0.8;
// Wakes left by WaterTrail nodes, all trails one after the other, oldest point first:
//   trail_points.xy = position on the XZ plane
//   trail_points.z  = age, 0 = just left, 1 = faded away
//   trail_points.w  = half width of the wake there (m)
// Per trail: trail_end = index after its last point (it starts where the one before ends),
// trail_bounds = the rectangle that holds the whole wake (min x, min z, max x, max z). Pixels
// outside the rectangle skip the trail, so most of the sea doesn't pay for the wakes.
const int MAX_TRAIL_POINTS = 128;  // same as OceanWater.MAX_TRAIL_POINTS
const int MAX_TRAILS = 16;         // same as OceanWater.MAX_TRAILS
uniform vec4 trail_points[MAX_TRAIL_POINTS];
uniform int trail_end[MAX_TRAILS];
uniform vec4 trail_bounds[MAX_TRAILS];
uniform int trail_count = 0;
// Whether the camera is below the surface, worked out once per frame by OceanWater.
uniform bool camera_below_water = false;
// Crest foam memory (crest_foam_memory.gdshader), when OceanWater.crest_foam_linger is above 0:
// how much crest foam each flat point still holds, over a square around the camera.
//   crest_foam_area.xy = x, z of the square's center, .z = its side (m), .w = 1 on, 0 off
uniform sampler2D crest_foam_memory : filter_linear, repeat_disable;
uniform vec4 crest_foam_area = vec4(0.0);
group_uniforms;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture;

// --- Fixed values ---
// Each wave fades out between these two distances from the camera, counted in wavelengths:
// far away the grid is coarse and short waves would flicker. Visual only: the real heights
// still come from OceanWater.get_height().
const vec2 wave_fade_wavelengths = vec2(6.0, 12.0);
// How blurred the edge between two color steps is (0-1)
const float color_step_softness = 0.25;
// Light through the crests: height above sea level where it's full, how much shows with the
// sun behind you, how narrow it is around the sun
const float sss_height = 0.6;
const float sss_base = 0.3;
const float sss_power = 3.0;
// Ripples fade out far away, they would flicker
const float detail_fade_start = 30.0;
const float detail_fade_end = 120.0;
// Sparkles: how much the ripples scatter them, how small they are, where they end (m)
const float sparkle_roughness = 1.6;
const float sparkle_sharpness = 600.0;
const float sparkle_distance = 90.0;
// Foam: edge softness, and the wobble of the contact line (scale and strength)
const float foam_softness = 0.05;
const float foam_edge_scale = 0.3;
const float foam_edge_wobble = 1.0;
// How much the contact line grows when a crest passes an object
const float contact_foam_rise = 1.5;
// how much the shore band widens per meter of crest passing (and narrows in a trough)
const float shore_foam_breath = 1.5;
// Scattered foam: size of the specks compared to the foam pattern, size of the areas with more
// or fewer specks (m), and where they fade out far away (m), before they would flicker
const float scattered_foam_scale = 1.4;
const float scattered_foam_area = 14.0;
const vec2 scattered_foam_fade = vec2(80.0, 180.0);
// Darkening with the distance: starts and ends (m)
const float dark_near = 70.0;
const float dark_far = 300.0;
// Seen from below: cosine of the critical angle, how much the ripples bend the view up
const float snell_window = 0.66;
const float underside_refraction = 0.03;
// How much the ripples bend the floor seen through the water (screen fraction per meter).
const float floor_refraction = 0.012;
// Crest foam memory: it fades out over this last part of the square (0-0.5 of the side), so
// its edge doesn't show
const float crest_memory_edge = 0.1;
// Where a ring starts blending into the coarser one outside (0 = right after the inner
// edge, 1 = only at the outer edge)
const float lod_morph_start = 0.4;

// Depth buffer differences between renderers: Forward+ and Mobile use reversed Z (0 = far),
// Compatibility (OpenGL) uses 1 = far and NDC z from -1 to 1.
bool depth_is_sky(float depth) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return depth >= 1.0;
#else
	return depth <= 0.0;
#endif
}

float depth_to_ndc(float depth) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return depth * 2.0 - 1.0;
#else
	return depth;
#endif
}

// Flat point of this pixel: the vertex shader passes it on, so the fragment shader can compute
// normals, foam and ripples for the same point of the wave the vertex came from.
varying vec2 flat_pos;

bool inside_hull(vec3 world) {
	if (hull_half_size.x <= 0.0) {
		return false;
	}
	vec3 local = (hull_inverse * vec4(world, 1.0)).xyz;
	float from_end = hull_half_size.y - abs(local.z);
	float half_width = hull_half_size.x * clamp(from_end / hull_taper, 0.0, 1.0);
	return from_end > 0.0 && abs(local.x) < half_width && local.y < hull_top;
}

// How much of wave i is left at this distance from the camera (1 = full, 0 = gone).
// A wave fades between wave_fade_wavelengths.x and .y times its own wavelength, so short
// waves disappear sooner, before the coarse grid far away can't draw them anymore.
float wave_fade(int i, float dist) {
	float len = 6.2832 / wave_shape[i].z;
	return 1.0 - smoothstep(len * wave_fade_wavelengths.x, len * wave_fade_wavelengths.y, dist);
}

// Calm factor at the flat point p: 1 = open sea, lower inside calm zones.
// For each zone: move p into zone space (where the zone is a unit circle), measure the
// distance from the center, and fade from "inside" (1) at the center to "outside" (0) at
// the edge over the softness band. The calmest zone wins (min).
// Same math as OceanWater._calm_at().
float calm_factor(vec2 p) {
	float k = 1.0;
	for (int i = 0; i < calm_count; i++) {
		vec2 local = vec2(dot(calm_row_x[i].xy, p) + calm_row_x[i].z, dot(calm_row_z[i].xy, p) + calm_row_z[i].z);
		float inside = 1.0 - smoothstep(1.0 - calm_row_z[i].w, 1.0, length(local));
		k = min(k, 1.0 - calm_row_x[i].w * inside);
	}
	return k;
}

// Phase of wave i at the flat point p: k * (distance along the wave direction) - speed * time
// (the second part comes ready in wave_clock).
float wave_phase(int i, vec2 p) {
	return wave_shape[i].z * dot(wave_shape[i].xy, p) - wave_clock[i];
}

// Where the waves move the flat point p, as an offset to add to it.
// Every wave adds a circle: up/down = height * sin(phase), sideways along the wave direction
// = (steepness / k) * cos(phase). Points on the crest slide towards it, points in the
// trough slide away. Everything is scaled by the distance fade and the calm factor.
vec3 wave_offset(vec2 p, float dist) {
	vec3 o = vec3(0.0);
	float calm = calm_factor(p);
	for (int i = 0; i < wave_count; i++) {
		float f = wave_fade(i, dist) * calm;
		float theta = wave_phase(i, p);
		o.xz += wave_shape[i].xy * (wave_size[i].y / wave_shape[i].z * f * cos(theta));
		o.y += wave_size[i].x * f * sin(theta);
	}
	return o;
}

// For the flat point p, returns the surface normal (for lighting) and two outputs:
//   squeeze = how compressed the surface is (1 = flat, towards 0 where a crest folds)
//   rise    = how high the point is lifted (used for the light shining through crests)
// It sums the derivatives of every wave: slope_x/z tilt the surface, xx/zz/xz measure how
// the sideways motion stretches or compresses it. along_x and along_z are the two directions
// along the moved surface; their cross product is the normal.
vec3 wave_normal(vec2 p, float dist, out float squeeze, out float rise) {
	float slope_x = 0.0;
	float slope_z = 0.0;
	float xx = 0.0;
	float zz = 0.0;
	float xz = 0.0;
	rise = 0.0;
	float calm = calm_factor(p);
	for (int i = 0; i < wave_count; i++) {
		vec2 d = wave_shape[i].xy;
		float f = wave_fade(i, dist) * calm;
		float theta = wave_phase(i, p);
		float s = sin(theta);
		float c = cos(theta);
		float ka = wave_shape[i].z * wave_size[i].x * f;
		float q = wave_size[i].y * f;
		slope_x += d.x * ka * c;
		slope_z += d.y * ka * c;
		xx += d.x * d.x * q * s;
		zz += d.y * d.y * q * s;
		xz += d.x * d.y * q * s;
		rise += wave_size[i].x * f * s;
	}
	vec3 along_x = vec3(1.0 - xx, slope_x, -xz);
	vec3 along_z = vec3(-xz, slope_z, 1.0 - zz);
	squeeze = (1.0 - xx) * (1.0 - zz) - xz * xz;
	return normalize(cross(along_z, along_x));
}

// Smooth random value 0-1 that changes over about 1 unit of p (value noise).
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

// Distance to the closest edge of a moving Voronoi cell (0 on the edges): the net of light
// lines seen from below, like caustics.
float cell_edge(vec2 p, float t) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 h = vec2(hash12(i + g), hash12(i + g + 31.7)) * 6.2832;
			float d = length(g + 0.5 + 0.38 * sin(t + h) - f);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return d2 - d1;
}

// Crest foam (0-1) at the flat point p: where the surface folds right now, and what the crest
// foam memory still holds there, if it's on.
float crest_amount(vec2 p, float squeeze) {
	float crest = 1.0 - smoothstep(crest_foam_start, crest_foam_end, squeeze);
	if (crest_foam_area.w > 0.0) {
		vec2 uv = (p - crest_foam_area.xy) / crest_foam_area.z + 0.5;
		vec2 edge = min(uv, 1.0 - uv);
		float inside = smoothstep(0.0, crest_memory_edge, min(edge.x, edge.y));
		crest = max(crest, texture(crest_foam_memory, clamp(uv, 0.0, 1.0)).r * inside);
	}
	return crest;
}

// Foam is a noise texture (cells). `amount` (0-1) is how much foam we want here: with a
// small amount only the brightest parts of the texture become foam, with 1 all of it does.
float foam_pattern(float amount, float pattern) {
	return smoothstep(1.0 - amount, 1.0 - amount + foam_softness, pattern) * step(0.001, amount);
}

// Wake at the world point p (x, z): foam (0-1) and how churned the water is (0-1, for a lighter color).
// For each piece of line between two trail points: how far p is from it, and the age and
// width there. The wake has two sharp arms along its sides, a churned middle right behind
// the object, and fades as it ages.
vec2 trail_wake(vec2 p, float pattern) {
	float foam = 0.0;
	float churn = 0.0;
	int start = 0;
	for (int k = 0; k < trail_count; k++) {
		int end = trail_end[k];
		vec4 box = trail_bounds[k];
		if (any(lessThan(p, box.xy)) || any(greaterThan(p, box.zw))) {
			start = end;
			continue;  // far from this wake
		}
		for (int i = start + 1; i < end; i++) {
			vec4 b = trail_points[i];
			vec4 a = trail_points[i - 1];
			vec2 ab = b.xy - a.xy;
			float t = clamp(dot(p - a.xy, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
			float d = distance(p, a.xy + ab * t);
			float w = mix(a.w, b.w, t);
			if (d > w * 1.2) {
				continue;
			}
			float age = mix(a.z, b.z, t);
			float life = 1.0 - age;
			// arms: a line on each side that wobbles with the foam pattern
			float arm = 1.0 - smoothstep(w * 0.1, w * 0.3, abs(d - w * (0.8 + (pattern - 0.5) * 0.3)));
			// middle: thick foam right behind, it breaks up as it ages
			float middle = (1.0 - smoothstep(w * 0.3, w * 0.75, d)) * life;
			foam = max(foam, max(foam_pattern(arm * sqrt(life), pattern), foam_pattern(middle, pattern)));
			churn = max(churn, (1.0 - smoothstep(w * 0.5, w * 1.1, d)) * life);
		}
		start = end;
	}
	return vec2(foam, churn);
}

// Center of the ring with cells of this size: the camera's position rounded down to a step of
// two cells. Each ring follows the camera in jumps of its own size, so the small rings stay
// close around the camera and the big ones don't move every frame.
vec2 ring_origin(vec2 camera, float cell) {
	return floor(camera / (2.0 * cell)) * (2.0 * cell);
}

void vertex() {
	vec2 camera = CAMERA_POSITION_WORLD.xz;
	// RING GRID (geometry clipmap). The mesh is square rings around the camera, each with cells
	// twice as big as the ring inside it. UV2 tells each vertex its ring's cell size (x) and
	// inner edge (y, negative = last ring, which blends into nothing).
	// Each ring jumps on its own (see ring_origin()), so the inner ring sits either flush with
	// one side of the hole it lives in or one cell over: the hole is one cell wider than it.
	// The cells around the hole ("trim", UV = their cell index, the rest have UV far away)
	// fill the uncovered side; the ones the inner ring covers fold into a point and vanish.
	float cell = UV2.x;
	vec2 origin = ring_origin(camera, cell);
	bool covered = false;
	if (UV.x < 100000.0) {
		// where the inner ring sits in this ring's hole: 0 or 1 cell over, on each axis
		vec2 over = round((ring_origin(camera, cell * 0.5) - origin) / cell);
		float h = lod_half_cells * 0.5;
		// tested at the cell's center, so rounding in the numbers can't tip it over
		vec2 center = UV + 0.5;
		covered = all(greaterThan(center, over - h)) && all(lessThan(center, over + h));
	}
	if (covered) {
		VERTEX = vec3(0.0);
		flat_pos = vec2(0.0);
	} else {
		// the mesh node is only moved, never rotated or scaled
		VERTEX.xz += origin - MODEL_MATRIX[3].xz;
		vec2 global_position = VERTEX.xz + MODEL_MATRIX[3].xz;
		// Where two rings meet, the inner ring has 2 vertices for every 1 of the outer ring,
		// which would leave cracks and visible steps.
		// Fix: near its outer edge, every odd vertex of a ring slides onto its even neighbour,
		// so the ring takes exactly the shape of the coarser ring outside. The slide depends
		// on the distance from the camera, not on where the ring is, so when a ring jumps
		// nothing pops. The camera is up to 2 cells off the ring's center, so the blend keeps
		// 4 cells away from both edges: the last 2-cell band is always fully coarse (it can be
		// swapped with the trim of the ring outside) and the trim around the hole never blends.
		if (UV2.y >= 0.0) {
			float margin = 4.0 * cell;
			vec2 rel = abs(global_position - camera);
			float d = max(rel.x, rel.y);
			float end = cell * lod_half_cells - margin;
			float start = mix(UV2.y + margin, end, lod_morph_start);
			float morph = clamp((d - start) / (end - start), 0.0, 1.0);
			vec2 grid = round(global_position / cell);
			vec2 odd = grid - 2.0 * floor(grid * 0.5);
			vec2 shift = odd * cell * morph;
			global_position -= shift;
			VERTEX.xz -= shift;
		}
		// This is the flat point: now the waves move it.
		flat_pos = global_position;
		VERTEX += wave_offset(global_position, distance(global_position, camera));
	}
}

void fragment() {
	vec3 world_water = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (inside_hull(world_water)) {
		discard;
	}
	// Only one side of the surface is ever drawn, so throw the other away before any wave math.
	// With the camera underwater the top of the waves is never really visible: to reach it the
	// view would first cross the surface from below. The water doesn't write depth, so where
	// waves overlap (a far trough lower than the camera) the top would show through the
	// underside as lighter, faceted patches.
	// The back of the waves is drawn only with the camera underwater. Checking whether the
	// camera is below the surface right where it stands is enough: with the camera above the
	// water but lower than a far crest (a boat in a trough) the back of that crest would
	// pass a test against the fragment height and get drawn dark.
	if (FRONT_FACING == camera_below_water) {
		discard;
	}
	vec3 sun = normalize(sun_direction);
	float depth_value = texture(depth_texture, SCREEN_UV).r;
	bool has_floor = !depth_is_sky(depth_value);
	float cam_dist = length(VERTEX);
	float squeeze;
	float rise;
	vec3 wave_n = wave_normal(flat_pos, distance(flat_pos, CAMERA_POSITION_WORLD.xz), squeeze, rise);

	// Everything that samples a mipmapped texture or uses dFdx/dFdy is done here, before the
	// branch on the side: those look at the neighbouring pixels, which must run the same code
	// (where the top and the underside meet on screen they wouldn't).
	// Ripples: two layers of the normal map scrolling with the wind, the same on both sides.
	vec2 wind = normalize(wind_direction + vec2(1e-5));
	vec2 uv = flat_pos * detail_scale;
	vec2 d1 = texture(detail_normal, uv + wind * detail_speed * TIME).xy * 2.0 - 1.0;
	vec2 d2 = texture(detail_normal, uv * 2.3 + vec2(wind.y, -wind.x) * detail_speed * 1.4 * TIME).xy * 2.0 - 1.0;
	vec2 ripple_xz = (d1 + d2) * 0.5;
	// ripples fade out far away, or they shimmer
	float near = 1.0 - smoothstep(detail_fade_start, detail_fade_end, cam_dist);
	// foam pattern, its wobbly edges and the scattered specks
	vec2 foam_drift = wind * foam_speed * TIME;
	float pattern = texture(foam_texture, flat_pos * foam_scale + foam_drift).r;
	float edge_noise = texture(foam_texture, flat_pos * foam_edge_scale - foam_drift).r;
	// (two layers at odd scales and angles, so the specks don't sit on a regular grid)
	vec2 sp = flat_pos * foam_scale * scattered_foam_scale - foam_drift * 0.5;
	float specks = texture(foam_texture, sp + vec2(0.37, 0.71)).r
			* texture(foam_texture, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * sp * 0.73 + vec2(0.11, 0.53)).r;
	// What's behind the water: sea floor position from the depth buffer
	vec4 view_floor = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth_to_ndc(depth_value), 1.0);
	view_floor /= view_floor.w;
	vec3 world_floor = (INV_VIEW_MATRIX * vec4(view_floor.xyz, 1.0)).xyz;
	// The shore effects (pale strip, glow, foam band) belong to a beach: a floor that lies
	// flat-ish. Not to the steep sides of rocks or of a floating hull, which already get
	// the contact line (a hull a meter under the surface would otherwise look like sand).
	vec3 floor_n = normalize(cross(dFdx(world_floor), dFdy(world_floor)));
	float flat_floor = smoothstep(0.75, 0.9, abs(floor_n.y));

	if (!FRONT_FACING) {
		// Ripples from below too, faded with the distance like on top.
		vec2 ripple_u = ripple_xz * near;
		vec3 n_under = normalize(wave_n + vec3(ripple_u.x, 0.0, ripple_u.y) * underside_ripple);
		// the back face looks down, towards the camera
		NORMAL = -(VIEW_MATRIX * vec4(n_under, 0.0)).xyz;
		float cos_view = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float window = smoothstep(snell_window - 0.04, snell_window + 0.04, cos_view);
		// Inside the window: the world above (sky, hulls, islands) bent by the ripples.
		// (mip 0: the screen copy is sharp anyway, and a texture() here would need derivatives)
		vec3 above = textureLod(screen_texture, SCREEN_UV + ripple_u * underside_refraction, 0.0).rgb;
		vec3 outside = has_floor ? above * shallow_tint : mix(above, underside_sky_color, 0.35);
		// Outside the window the surface mirrors the water below: dark at grazing angles,
		// lighter towards the window, with the ripples catching some light.
		float toward_window = smoothstep(0.15, snell_window, cos_view);
		vec3 mirror = underside_deep_color * (0.7 + 0.6 * toward_window)
				+ underside_sky_color * (0.12 * toward_window + 0.1 * max(ripple_u.x + ripple_u.y, 0.0));
		vec3 to_frag = (INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz;
		float sun_spot = pow(max(dot(to_frag, sun), 0.0), 2000.0) * underside_sun;
		ALBEDO = vec3(0.0);
		EMISSION = mix(mirror, outside + underside_sky_color * sun_spot, window);
		// light lines, bent by the ripples, brighter inside the window where the sky is
		vec2 lp = flat_pos / underside_line_size + ripple_u * 0.1;
		float edge_u = min(cell_edge(lp, TIME * 0.8), cell_edge(lp * 1.37 + vec2(3.1, 7.4), TIME * 1.1 + 2.0));
		float lines_u = (1.0 - smoothstep(0.0, 0.06, edge_u)) * (1.0 - smoothstep(12.0, 45.0, cam_dist));
		EMISSION += underside_sky_color * lines_u * underside_lines * (0.5 + 0.5 * window);
		// Foam from below: the same crest foam and wakes as on top, seen through. Light comes
		// through the bubbles softened and a little blue, so they read as pale patches.
		float foam_u = foam_pattern(crest_amount(flat_pos, squeeze), pattern);
		foam_u = max(foam_u, trail_wake(world_water.xz, pattern).x);
		vec3 foam_seen = mix(underside_sky_color, foam_color, 0.6) * (0.6 + 0.4 * window);
		EMISSION = mix(EMISSION, foam_seen, foam_u * underside_foam);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		ALPHA = 1.0;
	} else {
		vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_water);

		vec3 ripple = vec3(ripple_xz.x, 0.0, ripple_xz.y);
		vec3 n = normalize(mix(vec3(0.0, 1.0, 0.0), wave_n, wave_shading) + ripple * detail_strength * near);

		// --- How deep the water is here (floor from the depth buffer, above) ---
		// nothing behind the water (sky): very deep
		float water_depth = has_floor ? VERTEX.z - view_floor.z : 1e4;
		float vertical_depth = has_floor ? max(0.0, world_water.y - world_floor.y) : 1e4;
		// meters of water the view ray crosses down to the floor
		float path = has_floor ? distance(view_floor.xyz, VERTEX) : 1e4;
		float depth_factor = 1.0 - exp(-path / depth_fade_distance);

		// --- Color: turquoise over a shallow floor, blue where it's deep ---
		float deepness = 1.0 - exp(-path / depth_color_distance);
		// blotches, only away from the beach
		deepness = clamp(deepness + (noise2(flat_pos / color_patch_size) - 0.5) * 2.0 * color_patches
				* smoothstep(0.1, 0.5, deepness), 0.0, 1.0);
		if (color_steps > 0) {
			// flat steps: each step keeps its color, the edges blur over color_step_softness
			float s = deepness * float(color_steps);
			float edge = smoothstep(1.0 - color_step_softness, 1.0, fract(s));
			deepness = min((floor(s) + edge) / float(color_steps), 1.0);
		}
		vec3 color = mix(albedo, deep_color, deepness);
		// pale strip along the beach, with a crisp edge (only over a beach: flat_floor, above)
		color = mix(shore_color, color, max(smoothstep(shore_color_depth * 0.7, shore_color_depth, vertical_depth), 1.0 - flat_floor));

		// --- Foam (patterns sampled above, before the branch) ---
		// on crests that fold over, and left behind them if the memory is on
		float crest = crest_amount(flat_pos, squeeze);
		// thin line where the water touches the beach
		float wash = 1.0 - smoothstep(shore_wash_depth * 0.6, shore_wash_depth, vertical_depth);
		float foam = max(foam_pattern(crest, pattern), wash);
		// small specks everywhere: the same pattern, smaller and drifting a bit slower, so they
		// don't line up with the crest foam
		specks = sqrt(specks);
		// clumps: whole areas without specks, others with more
		float clumps = smoothstep(0.35, 0.8, noise2(flat_pos / scattered_foam_area + 7.3));
		float speck_amount = scattered_foam * clumps * 4.0
				* (1.0 - smoothstep(scattered_foam_fade.x, scattered_foam_fade.y, cam_dist));
		foam = max(foam, foam_pattern(speck_amount, specks));
		// wide band along the shore: solid near the beach, breaking up into patches outwards
		float reach = shore_foam_depth * max(1.0 + rise * shore_foam_breath, 0.3);
		// only over a beach (flat_floor, above)
		float band = (1.0 - smoothstep(0.0, max(reach, 1e-3), vertical_depth + (edge_noise - 0.5) * reach * 0.5))
				* step(0.001, shore_foam_depth) * flat_floor;
		foam = max(foam, foam_pattern(band, pattern));
		// contact foam, with the edge wobbled by the pattern
		float contact = contact_foam_size * (1.0 + max(rise, 0.0) * contact_foam_rise);
		float edge_foam = 1.0 - step(contact, water_depth + (edge_noise - 0.5) * foam_edge_wobble);
		foam = max(foam, edge_foam);
		// wakes behind moving objects
		// measured where the water really is, not at the flat point: the waves push the water
		// sideways by up to a meter, and the wake would slide away from the object that left it
		vec2 wake = trail_wake(world_water.xz, pattern);
		foam = max(foam, wake.x);
		color = mix(color, shore_color, wake.y * 0.45);

		color *= 1.0 - smoothstep(dark_near, dark_far, cam_dist) * dark_strength;
		float fresnel = pow(1.0 - clamp(dot(n, view_dir), 0.0, 1.0), 4.0);
		color = mix(color, sky_reflection_color, fresnel * sky_reflection);

		// --- Light through the crests ---
		vec2 look = -view_dir.xz;
		float toward_sun = max(dot(normalize(look + vec2(1e-5)), normalize(sun.xz + vec2(1e-5))), 0.0);
		float glow = clamp(rise / sss_height, 0.0, 1.0) * mix(sss_base, 1.0, pow(toward_sun, sss_power));
		vec3 sss = sss_color * glow * sss_strength * (1.0 - foam);

		// --- Sparkles ---
		vec3 sparkle_n = normalize(wave_n + ripple * sparkle_roughness);
		float sparkle = pow(max(dot(reflect(-view_dir, sparkle_n), sun), 0.0), sparkle_sharpness);
		sparkle = smoothstep(0.3, 0.6, sparkle) * sparkle_strength * (1.0 - foam)
				* (1.0 - smoothstep(sparkle_distance * 0.7, sparkle_distance, cam_dist));

		// How much the water covers: in shallow water you see the tinted floor, in deep water
		// it disappears into the water color; foam always stays on top
		float cover = max(mix(shallow_opacity, 1.0, depth_factor), foam);
		// The floor seen through the water: bent a little by the ripples, and tinted by the water,
		// pale where it's shallow, more and more the water color as the path gets longer
		vec2 bend = ripple.xz * floor_refraction * near * min(path, 2.0);
		vec3 below = textureLod(screen_texture, SCREEN_UV + bend, 0.0).rgb
				* mix(shallow_tint, color * 1.4, depth_factor);
		NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
		ALBEDO = mix(color, foam_color, foam) * cover;
		ALPHA = 1.0;
		// The floor is already lit: it goes into emission so it isn't lit twice
		vec3 glow_shallow = color * shallow_glow * (1.0 - deepness) * (1.0 - foam) * cover * flat_floor;
		EMISSION = below * (1.0 - cover) + foam_color * foam * foam_glow + sss * cover + vec3(sparkle)
				+ glow_shallow;
		METALLIC = 0.0;
		ROUGHNESS = sun_glint_size;
		SPECULAR = sun_glint * (1.0 - foam);
	}
}
