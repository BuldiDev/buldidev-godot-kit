shader_type spatial;
// Demo sand with caustics (BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit).
// Below the water level the sunlight focused by the waves draws a moving net of bright lines.
// The net is projected from the surface along the sun direction and fades with depth.

uniform vec3 albedo : source_color = vec3(0.88, 0.78, 0.52);
uniform vec3 sun_direction = vec3(-0.553, 0.755, -0.352); // towards the sun, as the Sun node
uniform float water_level = 0.0;
uniform vec3 caustic_color : source_color = vec3(0.85, 1.0, 1.0);
uniform float caustic_strength = 0.35;
uniform float caustic_size = 3.5;   // meters between two lines
uniform float caustic_speed = 0.8;
uniform float caustic_depth = 12.0; // meters of water after which a third is left

varying vec3 world_pos;

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p))) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	return float(n) * (1.0 / 4294967295.0);
}

// Distance to the closest edge of an animated Voronoi cell: 0 on the edges.
float cell_edge(vec2 p, float t) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 h = vec2(hash(i + g), hash(i + g + 31.7)) * 6.2832;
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

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = albedo;
	ROUGHNESS = 1.0;
	float y = world_pos.y - water_level;
	if (y < 0.0) {
		float sy = max(sun_direction.y, 0.2);
		vec2 p = (world_pos.xz - sun_direction.xz / sy * y) / caustic_size;
		float t = TIME * caustic_speed;
		// wobble the cells so the lines bend like real caustics instead of a tiled net
		p += vec2(sin(p.y * 1.7 + t), cos(p.x * 1.3 - t)) * 0.3;
		float a = cell_edge(p, t);
		float b = cell_edge(p * 1.43 + vec2(5.2, 1.3), t * 1.3 + 2.0);
		float line = 1.0 - smoothstep(0.0, 0.035, min(a, b));
		float fade = smoothstep(-0.3, -2.0, y) * exp(y / caustic_depth);
		EMISSION = caustic_color * line * fade * caustic_strength;
	}
}
