shader_type canvas_item;
// Caustic net for WaterCaustics (BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit).
// Drawn once into a texture: bright wavy lines on black, the edges of uneven cells. The cells
// wrap around, so the texture repeats with no seam.

uniform float cells = 8.0; // cells across the texture: a whole number

vec2 hash2(vec2 p, float period) {
	p = mod(p, period);
	uvec2 q = uvec2(ivec2(p)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	uint m = n * 3812015801u;
	return vec2(float(n), float(m)) * (1.0 / 4294967295.0);
}

// Distance to the closest cell edge at p (0 on the edges), cells wrapping every `period`.
float cell_edge(vec2 p, float period) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = 0.15 + 0.7 * hash2(i + g, period);
			float d = length(g + o - f);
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

void fragment() {
	vec2 p = UV * cells;
	// bend the cells so the lines curve; the waves repeat a whole number of times across the
	// texture, so it still has no seam
	float w = 6.2832 / cells;
	p += vec2(sin(p.y * w * 3.0) + 0.5 * sin(p.y * w * 7.0 + 1.3),
			cos(p.x * w * 4.0) + 0.5 * cos(p.x * w * 9.0 + 0.7)) * 0.22;
	float edge = cell_edge(p, cells);
	// a finer, fainter second net breaks up the big cells
	float fine = cell_edge(p * 2.0 + 0.37, cells * 2.0);
	// thin bright core with a soft glow around it
	float line = (1.0 - smoothstep(0.0, 0.05, edge)) + (1.0 - smoothstep(0.0, 0.2, edge)) * 0.25
			+ (1.0 - smoothstep(0.0, 0.06, fine)) * 0.35;
	COLOR = vec4(vec3(clamp(line, 0.0, 1.0)), 1.0);
}
