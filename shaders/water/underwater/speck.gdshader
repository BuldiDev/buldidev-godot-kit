shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never;
// Underwater specks (BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit): tiny bits
// floating in the water. Each particle is a small camera facing quad that picks, from its own
// random number, one of three looks:
// - most are small light cyan bits with a slightly irregular edge;
// - a few are dark bits of debris;
// - a few are bigger and very faint, like specks out of focus close to the camera.
// They are blended normally, so the fog covers them with the distance like everything else.

uniform vec3 light_color : source_color = vec3(0.62, 0.95, 1.0);
uniform vec3 dark_color : source_color = vec3(0.02, 0.08, 0.14);
uniform float dark_share : hint_range(0.0, 1.0) = 0.12;
uniform float blur_share : hint_range(0.0, 1.0) = 0.1;
// Smallest size, in meters per meter of distance. Far away a speck would be smaller than a
// pixel and flicker as it moves: past that it is drawn this big and more see-through instead.
uniform float min_angle = 0.005;

varying float life;
varying float seed;
varying float px_fade;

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
	// the faint out of focus ones are drawn bigger
	if (hash(seed + 7.0) < blur_share) {
		VERTEX *= 3.0;
	}
	// never smaller than min_angle as seen from the camera
	float dist = length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	float size = 2.0 * abs(VERTEX.x) * length(MODEL_MATRIX[0].xyz);
	float grow = max(min_angle * dist / max(size, 0.0001), 1.0);
	VERTEX *= grow;
	px_fade = 1.0 / (grow * grow);
}

void fragment() {
	vec2 uv = (UV - 0.5) * 2.0;
	float in_out = smoothstep(0.0, 0.1, life) * (1.0 - smoothstep(0.85, 1.0, life));
	float kind = hash(seed + 7.0);
	float alpha;
	vec3 col = light_color;
	if (kind < blur_share) {
		// big soft blob
		alpha = (1.0 - smoothstep(0.2, 1.0, length(uv))) * 0.25;
	} else {
		// a small chunk: between a circle and a square, with a ragged edge
		float a = atan(uv.y, uv.x);
		float r = 0.8 + 0.08 * sin(a * 3.0 + seed * 1.7) + 0.04 * sin(a * 5.0 + seed * 3.1);
		float d = mix(length(uv), max(abs(uv.x), abs(uv.y)), hash(seed + 2.0));
		alpha = 1.0 - smoothstep(r * 0.45, r, d);
		if (kind > 1.0 - dark_share) {
			col = dark_color;
			alpha *= 0.7;
		} else {
			alpha *= 0.9;
		}
	}
	ALBEDO = col;
	ALPHA = alpha * in_out * px_fade;
}
