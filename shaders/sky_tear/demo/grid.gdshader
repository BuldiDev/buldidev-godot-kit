shader_type spatial;
// Demo floor (BuldiDev - CC BY 4.0): white with a grid, one line every meter and a heavier one
// every ten. The lines are drawn in world space, so the mesh can be any size.

uniform vec3 floor_color : source_color = vec3(0.92, 0.92, 0.92);
uniform vec3 line_color : source_color = vec3(0.55, 0.57, 0.62);
uniform float cell = 1.0;            // meters
uniform float line_width = 0.02;     // meters
uniform float fade_distance = 120.0; // the lines fade out toward here, where they would shimmer

varying vec3 world_position;

// How much of the pixel a grid of this size covers: lines one pixel wide at least, faded
// instead of flickering when they get thinner than that.
float grid(vec2 p, float size, float width) {
	vec2 q = p / size;
	vec2 pixel = fwidth(q);
	vec2 drawn = max(vec2(width / size), pixel);
	vec2 to_line = abs(fract(q - 0.5) - 0.5);
	vec2 covered = (1.0 - smoothstep(drawn * 0.5, drawn * 0.5 + pixel, to_line)) * clamp(width / size / pixel, 0.0, 1.0);
	return max(covered.x, covered.y);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_position.xz;
	float lines = max(grid(p, cell, line_width) * 0.6, grid(p, cell * 10.0, line_width * 3.0));
	lines *= 1.0 - smoothstep(fade_distance * 0.3, fade_distance, length(world_position - CAMERA_POSITION_WORLD));
	ALBEDO = mix(floor_color, line_color, lines);
	ROUGHNESS = 0.85;
}
