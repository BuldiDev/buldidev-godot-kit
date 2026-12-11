shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never;
// Underwater specks (BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit): plain
// billboard particles, each a soft round dot. The color (mostly light cyan, a few dark) and the
// size are picked by the particle system when the speck is born. They fade in and out over
// their life and fade out with the distance and very close to the camera, and never get smaller than a few pixels.

uniform float fade_distance = 14.0; // fully gone at this distance (m)
// Smallest size, in meters per meter of distance (about 3 pixels at 720p). A dot of 1-2 pixels
// changes shape every frame as it moves (a dot, a cross, a line) and looks like it flickers:
// smaller ones are drawn this big and more see-through instead.
uniform float min_angle = 0.006;

varying float life;
varying float thin;

void vertex() {
	// face the camera, keeping the particle scale (like Particle Billboard)
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	// INSTANCE_CUSTOM.y is the particle's age 0-1
	life = INSTANCE_CUSTOM.y;
	float dist = length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	float size = 2.0 * abs(VERTEX.x) * length(MODEL_MATRIX[0].xyz);
	float grow = max(min_angle * dist / max(size, 0.0001), 1.0);
	VERTEX *= grow;
	thin = 1.0 / (grow * grow);
}

void fragment() {
	float dot = 1.0 - smoothstep(0.3, 1.0, length(UV - 0.5) * 2.0);
	float in_out = smoothstep(0.0, 0.1, life) * (1.0 - smoothstep(0.85, 1.0, life));
	float dist = length(VERTEX);
	// gone far away, and right in front of the lens (where one passing by would flash)
	float far = (1.0 - smoothstep(fade_distance * 0.5, fade_distance, dist)) * smoothstep(0.4, 1.2, dist);
	ALBEDO = COLOR.rgb;
	ALPHA = dot * COLOR.a * in_out * far * thin;
}
