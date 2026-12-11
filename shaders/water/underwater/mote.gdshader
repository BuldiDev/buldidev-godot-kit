shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
// Underwater motes (BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit): tiny bits
// floating in the water that catch the light. A camera facing quad drawn as a soft dot, added
// on top of the scene, that fades in and out over its life and with the distance.

uniform vec3 color : source_color = vec3(0.7, 0.9, 1.0);
uniform float brightness = 0.8;
uniform float fade_distance = 14.0; // beyond this they fade out (m)

varying float life;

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
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float dot_shape = 1.0 - smoothstep(0.2, 1.0, d);
	float in_out = smoothstep(0.0, 0.2, life) * (1.0 - smoothstep(0.7, 1.0, life));
	float far = 1.0 - smoothstep(fade_distance * 0.5, fade_distance, length(VERTEX));
	ALBEDO = color * dot_shape * in_out * far * brightness;
}
