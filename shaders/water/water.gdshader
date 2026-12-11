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

// Direction the sun shines FROM (normalized). water.gd copies it from its `sun` light.
uniform vec3 sun_direction = vec3(0.4, 0.6, 0.7);
// Wind on the XZ plane: ripples and foam drift this way.
uniform vec2 wind_direction = vec2(1.0, 0.3);

// --- Waves (Gerstner) ---
// Written by water.gd from its `waves` array, one entry per wave:
//   wave_shape.xy = direction on the XZ plane (unit vector)
//   wave_shape.z  = k, the wave number = 2*PI / wavelength (how many radians per meter)
//   wave_shape.w  = angular speed = sqrt(9.8 * k): long waves travel faster, like on real water
//   wave_size.x   = height of the wave (circle radius, m)
//   wave_size.y   = steepness 0-1: how far points slide sideways, so how sharp the crest is
const int MAX_WAVES = 8;  // same as OceanWater.MAX_WAVES
uniform vec4 wave_shape[MAX_WAVES];
uniform vec2 wave_size[MAX_WAVES];
uniform int wave_count = 0;
uniform float time = 0.0;
// Each wave fades out between these two distances from the camera, counted in wavelengths:
// far away the grid is coarse and short waves would flicker. Visual only: the real heights
// still come from OceanWater.get_height().
uniform vec2 wave_fade_wavelengths = vec2(6.0, 12.0);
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
// How much the waves tilt the lighting: 0 = flat water, 1 = true slope
uniform float wave_shading : hint_range(0.0, 1.0) = 0.6;

// --- Color ---
// Shallow water (right above the sea floor) and deep water. The mix uses the meters of water
// the view ray crosses before hitting the floor: after depth_color_distance only a third of the
// shallow color is left. Using the view ray (not the vertical depth) makes water seen at a
// grazing angle look deep too, so underwater island walls don't stand out as columns.
uniform vec3 albedo : source_color = vec3(0.18, 0.85, 0.92);
uniform vec3 deep_color : source_color = vec3(0.03, 0.42, 0.6);
uniform float depth_color_distance = 5.0;

// Sea floor seen through the water: fades exponentially with the meters of water crossed
// (after depth_fade_distance a third is still visible) and gets a turquoise tint.
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture;
uniform float depth_fade_distance = 3.0;
uniform vec3 shallow_tint : source_color = vec3(0.55, 0.95, 0.9);
// Opacity in shallow water: there you see the floor, in deep water it turns opaque
uniform float shallow_opacity : hint_range(0.0, 1.0) = 0.4;

// Light shining through the crests: stronger when looking towards the sun
uniform vec3 sss_color : source_color = vec3(0.2, 0.75, 0.7);
uniform float sss_strength : hint_range(0.0, 2.0) = 0.6;
uniform float sss_height = 0.6;                      // height above sea level where it's full
uniform float sss_base : hint_range(0.0, 1.0) = 0.3; // how much shows with the sun behind you
uniform float sss_power = 3.0;                       // how narrow it is around the sun

// Sky reflection at grazing angles and the sun's glint
uniform vec3 sky_reflection_color : source_color = vec3(0.78, 0.93, 0.98);
uniform float sky_reflection : hint_range(0.0, 1.0) = 0.45;
uniform float sun_glint_size : hint_range(0.0, 1.0) = 0.12;
uniform float sun_glint : hint_range(0.0, 1.0) = 0.35;

// Small ripples: a normal map scrolling with the wind, in two layers
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float detail_scale = 0.08;     // repeats per meter
uniform float detail_speed = 0.03;     // scroll (repeats per second)
uniform float detail_strength : hint_range(0.0, 2.0) = 0.35;
uniform float detail_fade_start = 30.0; // far away they fade out, they would flicker
uniform float detail_fade_end = 120.0;

// Sparkles: spots where the ripples reflect the sun straight into the camera
uniform float sparkle_roughness : hint_range(0.0, 4.0) = 1.6; // how much the ripples scatter them
uniform float sparkle_sharpness = 600.0;
uniform float sparkle_strength : hint_range(0.0, 2.0) = 0.9;
uniform float sparkle_distance = 90.0; // beyond this they're gone

// --- Foam ---
uniform vec3 foam_color : source_color = vec3(1.0, 1.0, 1.0);
uniform float foam_glow : hint_range(0.0, 3.0) = 0.15;
// Foam pattern (a cell network): the amount decides how much of the pattern fills in
uniform sampler2D foam_texture : filter_linear_mipmap, repeat_enable;
uniform float foam_scale = 0.35;        // repeats per meter
uniform float foam_speed = 0.04;        // pattern drift
uniform float foam_softness : hint_range(0.001, 0.3) = 0.05;
// On crests: where the surface gets squeezed (1 = flat, 0 = crest folding over)
uniform float crest_foam_start : hint_range(0.0, 1.0) = 0.35;
uniform float crest_foam_end : hint_range(0.0, 1.0) = 0.75;
// Contact: white line where the water touches objects, with a wobbly edge
uniform float contact_foam_size = 1.2;
uniform float foam_edge_scale = 0.3;
uniform float foam_edge_wobble : hint_range(0.0, 3.0) = 1.0;
// Shore: bands rolling towards the coast where the sea floor rises
uniform float shore_band_distance = 4.0; // depth beyond which there are none (m)
uniform float shore_band_spacing = 1.3;  // meters of depth between two bands
uniform float shore_band_speed = 0.35;   // bands per second
uniform float shore_band_width : hint_range(0.0, 1.0) = 0.35;

// Darker with the distance from the camera
uniform float dark_near = 70.0;
uniform float dark_far = 300.0;
uniform float dark_strength : hint_range(0.0, 1.0) = 0.5;

// Surface seen from below: inside Snell's window (a ~48° cone above the camera) you see the
// world outside, outside the cone the water reflects itself (total internal reflection).
uniform vec3 underside_sky_color : source_color = vec3(0.55, 0.85, 0.95);
uniform vec3 underside_deep_color : source_color = vec3(0.03, 0.24, 0.42);
uniform float snell_window : hint_range(0.0, 1.0) = 0.66; // cosine of the critical angle
uniform float underside_sun : hint_range(0.0, 8.0) = 3.0;  // sun spot seen from below
uniform float underside_ripple : hint_range(0.0, 2.0) = 0.6;      // ripple bumps seen from below
uniform float underside_refraction : hint_range(0.0, 0.1) = 0.03; // how much they bend the view up

// Ring grid info, written by water.gd from the mesh shape:
//   lod_snap_half  = half the step the mesh jumps by when it follows the camera (m)
//   lod_half_cells = number of cells from the center of a ring to its edge
uniform float lod_snap_half = 4.0;
uniform float lod_half_cells = 64.0;
// Where a ring starts blending into the coarser one outside (0 = right after the inner
// edge, 1 = only at the outer edge).
uniform float lod_morph_start : hint_range(0.0, 0.95) = 0.4;

// Optional boat hull: water is never drawn inside it, even when a wave goes over the side.
// Set with OceanWater.set_hull(): world-to-hull transform, half width and half length of the
// inside, where bow and stern narrow to a point, and the height of the side.
// hull_half_size.x = 0 turns the mask off.
uniform mat4 hull_inverse;
uniform vec2 hull_half_size = vec2(0.0);
uniform float hull_taper = 1.5;
uniform float hull_top = 0.8;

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

// Phase of wave i at the flat point p: k * (distance along the wave direction) - speed * time.
float wave_phase(int i, vec2 p) {
	return wave_shape[i].z * dot(wave_shape[i].xy, p) - wave_shape[i].w * time;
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

// Water height at a world point (x, z), without distance fading. Same math as
// OceanWater.get_height().
// Problem: the waves move points sideways, so the water above `target` is NOT the flat point
// at `target`, but some other flat point that the waves pushed there. We search for it:
// guess p = target, see where the waves move it, correct the guess by the error, repeat.
// After a few steps p lands on target and its height is the answer.
float water_height(vec2 target) {
	vec2 p = target;
	for (int i = 0; i < 6; i++) {  // like OceanWater.INVERSION_STEPS
		p = target - wave_offset(p, 0.0).xz;
	}
	return wave_offset(p, 0.0).y;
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

// Foam is a noise texture (cells). `amount` (0-1) is how much foam we want here: with a
// small amount only the brightest parts of the texture become foam, with 1 all of it does.
float foam_pattern(float amount, float pattern) {
	return smoothstep(1.0 - amount, 1.0 - amount + foam_softness, pattern) * step(0.001, amount);
}

void vertex() {
	vec2 global_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	vec2 camera = CAMERA_POSITION_WORLD.xz;
	// RING GRID. The mesh is square rings around the camera, each with cells twice as big as
	// the ring inside it. Where two rings meet, the inner ring has 2 vertices for every 1 of
	// the outer ring, which would leave cracks and visible steps.
	// Fix: near its outer edge, every odd vertex of a ring slides onto its even neighbour, so
	// the ring takes exactly the shape of the coarser ring outside. UV2 tells each vertex its
	// ring's cell size (x) and inner edge (y). The slide depends on the distance from the
	// camera, not on the mesh position, so when the mesh jumps to follow the camera nothing
	// pops.
	float cell = UV2.x;
	if (cell > 0.0) {
		float outer = cell * lod_half_cells;
		float inner = UV2.y;
		vec2 rel = abs(global_position - camera);
		float d = max(rel.x, rel.y);
		float end = outer - lod_snap_half;
		float start = mix(inner + lod_snap_half, end, lod_morph_start);
		float morph = clamp((d - start) / (end - start), 0.0, 1.0);
		vec2 grid = round(global_position / cell);
		vec2 odd = grid - 2.0 * floor(grid * 0.5);
		vec2 shift = odd * cell * morph;
		global_position -= shift;
		// the grid is only moved, never rotated or scaled: the world offset works in local too
		VERTEX.xz -= shift;
	}
	// This is the flat point: now the waves move it.
	flat_pos = global_position;
	VERTEX += wave_offset(global_position, distance(global_position, camera));
}

void fragment() {
	vec3 world_water = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (inside_hull(world_water)) {
		discard;
	}
	vec3 sun = normalize(sun_direction);
	float depth_value = texture(depth_texture, SCREEN_UV).r;
	bool has_floor = !depth_is_sky(depth_value);
	float cam_dist = length(VERTEX);
	float squeeze;
	float rise;
	vec3 wave_n = wave_normal(flat_pos, distance(flat_pos, CAMERA_POSITION_WORLD.xz), squeeze, rise);
	if (!FRONT_FACING) {
		// The back of the waves is drawn only with the camera underwater. Checking whether the
		// camera is below the surface right where it stands is enough: with the camera above the
		// water but lower than a far crest (a boat in a trough) the back of that crest would
		// pass a test against the fragment height and get drawn dark.
		vec3 cam = CAMERA_POSITION_WORLD;
		if (cam.y > MODEL_MATRIX[3].y + water_height(cam.xz)) {
			discard;
		}
		// Ripples from below too: the same two scrolling layers of the normal map as on top.
		vec2 wind_u = normalize(wind_direction + vec2(1e-5));
		vec2 uv_u = flat_pos * detail_scale;
		vec2 r1 = texture(detail_normal, uv_u + wind_u * detail_speed * TIME).xy * 2.0 - 1.0;
		vec2 r2 = texture(detail_normal, uv_u * 2.3 + vec2(wind_u.y, -wind_u.x) * detail_speed * 1.4 * TIME).xy * 2.0 - 1.0;
		vec2 ripple_u = (r1 + r2) * 0.5;
		// fade the ripples with the distance, like on top, or far away they shimmer
		ripple_u *= 1.0 - smoothstep(detail_fade_start, detail_fade_end, cam_dist);
		vec3 n_under = normalize(wave_n + vec3(ripple_u.x, 0.0, ripple_u.y) * underside_ripple);
		// the back face looks down, towards the camera
		NORMAL = -(VIEW_MATRIX * vec4(n_under, 0.0)).xyz;
		float cos_view = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float window = smoothstep(snell_window - 0.04, snell_window + 0.04, cos_view);
		// Inside the window: the world above (sky, hulls, islands) bent by the ripples.
		vec3 above = texture(screen_texture, SCREEN_UV + ripple_u * underside_refraction).rgb;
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
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		ALPHA = 1.0;
	} else {
		vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_water);

		// --- Ripples: two layers of the normal map scrolling with the wind ---
		vec2 wind = normalize(wind_direction + vec2(1e-5));
		vec2 uv = flat_pos * detail_scale;
		vec2 d1 = texture(detail_normal, uv + wind * detail_speed * TIME).xy * 2.0 - 1.0;
		vec2 d2 = texture(detail_normal, uv * 2.3 + vec2(wind.y, -wind.x) * detail_speed * 1.4 * TIME).xy * 2.0 - 1.0;
		vec3 ripple = vec3(d1.x + d2.x, 0.0, d1.y + d2.y) * 0.5;
		float near = 1.0 - smoothstep(detail_fade_start, detail_fade_end, cam_dist);
		vec3 n = normalize(mix(vec3(0.0, 1.0, 0.0), wave_n, wave_shading) + ripple * detail_strength * near);

		// --- What's behind the water: sea floor position from the depth buffer ---
		vec4 view_floor = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth_to_ndc(depth_value), 1.0);
		view_floor /= view_floor.w;
		// nothing behind the water (sky): very deep
		float water_depth = has_floor ? VERTEX.z - view_floor.z : 1e4;
		vec3 world_floor = (INV_VIEW_MATRIX * vec4(view_floor.xyz, 1.0)).xyz;
		float vertical_depth = has_floor ? max(0.0, world_water.y - world_floor.y) : 1e4;
		// meters of water the view ray crosses down to the floor
		float path = has_floor ? distance(view_floor.xyz, VERTEX) : 1e4;
		float depth_factor = 1.0 - exp(-path / depth_fade_distance);

		// --- Color: turquoise over a shallow floor, blue where it's deep ---
		vec3 color = mix(albedo, deep_color, 1.0 - exp(-path / depth_color_distance));
		color *= 1.0 - smoothstep(dark_near, dark_far, cam_dist) * dark_strength;
		float fresnel = pow(1.0 - clamp(dot(n, view_dir), 0.0, 1.0), 4.0);
		color = mix(color, sky_reflection_color, fresnel * sky_reflection);

		// --- Foam ---
		vec2 foam_drift = wind * foam_speed * TIME;
		float pattern = texture(foam_texture, flat_pos * foam_scale + foam_drift).r;
		// on crests that fold over
		float crest = 1.0 - smoothstep(crest_foam_start, crest_foam_end, squeeze);
		// bands rolling to the shore
		float shore = 1.0 - smoothstep(0.0, shore_band_distance, vertical_depth);
		float band = smoothstep(1.0 - shore_band_width, 1.0, fract(vertical_depth / shore_band_spacing + TIME * shore_band_speed));
		float foam = foam_pattern(max(crest, band * shore), pattern);
		// contact foam, with the edge wobbled by the pattern
		float edge_noise = texture(foam_texture, flat_pos * foam_edge_scale - foam_drift).r;
		float edge_foam = 1.0 - step(contact_foam_size, water_depth + (edge_noise - 0.5) * foam_edge_wobble);
		foam = max(foam, edge_foam);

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
		vec3 below = texture(screen_texture, SCREEN_UV).rgb * shallow_tint;
		NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
		ALBEDO = mix(color, foam_color, foam) * cover;
		ALPHA = 1.0;
		// The floor is already lit: it goes into emission so it isn't lit twice
		EMISSION = below * (1.0 - cover) + foam_color * foam * foam_glow + sss * cover + vec3(sparkle);
		METALLIC = 0.0;
		ROUGHNESS = sun_glint_size;
		SPECULAR = sun_glint * (1.0 - foam);
	}
}
