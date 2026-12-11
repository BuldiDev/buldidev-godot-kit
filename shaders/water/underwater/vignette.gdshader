shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// Underwater vignette (BuldiDev - CC BY 4.0): a full screen quad that darkens and tints the
// screen edges. It doesn't read the screen, so the water surface and fog behind stay as they are.

uniform vec3 tint : source_color = vec3(0.0, 0.06, 0.14);
uniform float strength : hint_range(0.0, 1.0) = 0.65;
uniform float radius = 0.55;    // where the darkening starts, from the center
uniform float softness = 0.7;

void vertex() {
	// the 2x2 quad covers the whole screen, wherever the camera looks
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec2 c = SCREEN_UV - 0.5;
	c.x *= VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
	float edge = smoothstep(radius, radius + softness, length(c) * 1.6);
	ALBEDO = tint;
	ALPHA = edge * strength;
}
