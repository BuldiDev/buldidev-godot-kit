// Crest foam memory by BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit
// Run by OceanWater (water.gd) when crest_foam_linger is above 0, never used on its own.
//
// A square texture over the sea around the camera that remembers where crests folded. Each
// texel is a flat point (see the top of water.gdshader): the point of the water at rest that
// the waves move around in a small circle. Foam stored there stays with that piece of water
// while the crest travels on, so it is left behind the crest instead of following it.
//
// Every frame, for every texel:
// 1. read what the texel held last frame (the texture follows the camera, so the same flat
//    point may sit in another texel: it's looked up by world position);
// 2. mix it a little with its neighbours, so the foam spreads and its edges soften;
// 3. let it fade: multiply by `decay` (worked out from crest_foam_linger and the frame time);
// 4. add the foam of a crest folding there right now, with the same math as water.gdshader,
//    and the foam of splashes (OceanWater.add_foam()).
// The water reads the result as the crest foam amount, and the foam pattern does the rest:
// the lower the amount, the more the foam breaks into cells, so it thins out instead of fading
// to grey.
//
// Two of these textures take turns (one reads the other), see OceanWater._update_foam_memory().
shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Last frame's memory and where it was: x, z of its center
uniform sampler2D previous : filter_linear, repeat_disable;
uniform vec2 previous_center;
// This frame: x, z of the center, side of the square (m), size of one texel in uv
uniform vec4 area;
// Per frame: how much is kept (0-1), how much it mixes with the neighbours (0-1), and a small
// amount taken away on top, so the foam always reaches 0 (8-bit textures would get stuck)
uniform float decay = 1.0;
uniform float spread = 0.0;
uniform float min_step = 0.0;
// Copied from the water material: where crest foam starts and is full (squeeze, 1 = flat)
uniform float crest_foam_start = 0.2;
uniform float crest_foam_end = 0.6;
// Copied from OceanWater, same meaning as in water.gdshader
uniform vec2 camera_xz;
const int MAX_WAVES = 8;
uniform vec4 wave_shape[MAX_WAVES];
uniform vec2 wave_size[MAX_WAVES];
uniform int wave_count = 0;
uniform float wave_clock[MAX_WAVES];
const int MAX_CALM_ZONES = 64;
uniform vec4 calm_row_x[MAX_CALM_ZONES];
uniform vec4 calm_row_z[MAX_CALM_ZONES];
uniform int calm_count = 0;
// Foam added this frame by OceanWater.add_foam(): xy = flat point, z = radius (m), w = amount
const int MAX_FOAM_STAMPS = 16;  // same as OceanWater.MAX_FOAM_STAMPS
uniform vec4 foam_stamps[MAX_FOAM_STAMPS];
uniform int foam_stamp_count = 0;

// Same as in water.gdshader
const vec2 wave_fade_wavelengths = vec2(6.0, 12.0);

// Same math as calm_factor() in water.gdshader
float calm_factor(vec2 p) {
	float k = 1.0;
	for (int i = 0; i < calm_count; i++) {
		vec2 local = vec2(dot(calm_row_x[i].xy, p) + calm_row_x[i].z, dot(calm_row_z[i].xy, p) + calm_row_z[i].z);
		float inside = 1.0 - smoothstep(1.0 - calm_row_z[i].w, 1.0, length(local));
		k = min(k, 1.0 - calm_row_x[i].w * inside);
	}
	return k;
}

// The squeeze of wave_normal() in water.gdshader: 1 = flat, towards 0 where a crest folds
float squeeze_at(vec2 p) {
	float xx = 0.0;
	float zz = 0.0;
	float xz = 0.0;
	float calm = calm_factor(p);
	float dist = distance(p, camera_xz);
	for (int i = 0; i < wave_count; i++) {
		float len = 6.2832 / wave_shape[i].z;
		float fade = 1.0 - smoothstep(len * wave_fade_wavelengths.x, len * wave_fade_wavelengths.y, dist);
		float q = wave_size[i].y * fade * calm;
		float s = sin(wave_shape[i].z * dot(wave_shape[i].xy, p) - wave_clock[i]);
		vec2 d = wave_shape[i].xy;
		xx += d.x * d.x * q * s;
		zz += d.y * d.y * q * s;
		xz += d.x * d.y * q * s;
	}
	return (1.0 - xx) * (1.0 - zz) - xz * xz;
}

void fragment() {
	// flat point of this texel
	vec2 p = area.xy + (UV - 0.5) * area.z;
	// the same flat point in last frame's texture (outside it: nothing remembered)
	vec2 uv = (p - previous_center) / area.z + 0.5;
	float kept = 0.0;
	if (all(greaterThanEqual(uv, vec2(0.0))) && all(lessThanEqual(uv, vec2(1.0)))) {
		float t = area.w;
		float here = texture(previous, uv).r;
		float around = (texture(previous, uv + vec2(t, 0.0)).r + texture(previous, uv - vec2(t, 0.0)).r
				+ texture(previous, uv + vec2(0.0, t)).r + texture(previous, uv - vec2(0.0, t)).r) * 0.25;
		kept = max(mix(here, around, spread) * decay - min_step, 0.0);
	}
	float crest = 1.0 - smoothstep(crest_foam_start, crest_foam_end, squeeze_at(p));
	for (int i = 0; i < foam_stamp_count; i++) {
		vec4 st = foam_stamps[i];
		crest = max(crest, st.w * (1.0 - smoothstep(st.z * 0.5, st.z, distance(p, st.xy))));
	}
	COLOR = vec4(max(kept, crest), 0.0, 0.0, 1.0);
}
