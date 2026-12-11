shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// Underwater specks (BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit): bits of
// debris and plankton drifting in the water. Each particle is a camera facing quad that picks,
// from its own random number, one of two looks:
// - a speck: a small irregular white bit with a ragged edge, that glints as it tumbles;
// - a mote: a soft round glow, dimmer and a bit bigger, like light caught out of focus.
// They fade in and out over their life and with the distance, and are added on top (no fog:
// added fog would show each quad as a faint square).

uniform vec3 speck_color : source_color = vec3(0.9, 0.97, 1.0);
uniform vec3 mote_color : source_color = vec3(0.6, 0.88, 1.0);
uniform float speck_brightness = 1.0;
uniform float mote_brightness = 0.7;
uniform float mote_share : hint_range(0.0, 1.0) = 0.3; // how many are motes instead of specks
uniform float fade_distance = 16.0; // beyond this they fade out (m)

varying float life;
varying float seed;

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void vertex() {
	// camera facing, keeping the particle scale
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	// INSTANCE_CUSTOM.y is the particle's age 0-1
	life = INSTANCE_CUSTOM.y;
	seed = float(INSTANCE_ID);
}

void fragment() {
	vec2 uv = UV - 0.5;
	float d = length(uv) * 2.0;
	float in_out = smoothstep(0.0, 0.15, life) * (1.0 - smoothstep(0.75, 1.0, life));
	float far = 1.0 - smoothstep(fade_distance * 0.5, fade_distance, length(VERTEX));
	vec3 col;
	if (hash(seed) < mote_share) {
		// soft round glow
		float glow = pow(1.0 - smoothstep(0.0, 1.0, d), 2.0);
		col = mote_color * glow * mote_brightness;
	} else {
		// turning slowly and squashed a little, like a flat flake
		float spin = TIME * (0.5 + hash(seed + 1.0)) + seed;
		vec2 q = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * uv;
		q *= vec2(1.0, 1.0 + hash(seed + 2.0));
		// ragged edge: the radius changes with the angle, differently for each speck
		float a = atan(q.y, q.x);
		float r = 0.5 + 0.12 * sin(a * 3.0 + seed * 1.7) + 0.06 * sin(a * 5.0 + seed * 3.1);
		float dq = length(q) * 2.0;
		float shape = 1.0 - smoothstep(r * 0.7, r, dq);
		// glints as it tumbles
		float glint = 0.6 + 0.4 * sin(TIME * (1.5 + 2.0 * hash(seed + 3.0)) + seed);
		col = speck_color * shape * glint * speck_brightness;
	}
	ALBEDO = col * in_out * far;
}
