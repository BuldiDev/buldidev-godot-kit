shader_type spatial;
// Demo sand (BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit): plain sand with
// patches of seaweed and rock below the water. The caustics on it come from WaterCaustics
// (water_caustics.gd), a light, so they work on any material.

uniform vec3 albedo : source_color = vec3(0.88, 0.78, 0.52);
uniform float water_level = 0.0;
uniform vec3 patch_color : source_color = vec3(0.42, 0.5, 0.34);
uniform float patch_size = 6.0;     // meters across a patch

varying vec3 world_pos;

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p))) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	return float(n) * (1.0 / 4294967295.0);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Smooth random value 0-1 that changes over about 1 unit of p.
float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i * 7.0), hash(i * 7.0 + vec2(7.0, 0.0)), f.x),
			mix(hash(i * 7.0 + vec2(0.0, 7.0)), hash(i * 7.0 + vec2(7.0, 7.0)), f.x), f.y);
}

void fragment() {
	float y = world_pos.y - water_level;
	// Seaweed and rock patches below the water: they show through the clear shallow water
	float n = value_noise(world_pos.xz / patch_size) * 0.65 + value_noise(world_pos.xz / patch_size * 2.7 + 9.0) * 0.35;
	// soft edges and a mottled inside, so they read as growth on the sand and not as paint
	float mottle = value_noise(world_pos.xz * 1.3 + 3.0);
	float patches = smoothstep(0.55, 0.72, n) * smoothstep(-1.5, -4.0, y) * mix(0.45, 0.8, mottle);
	ALBEDO = mix(albedo, patch_color, patches);
	ROUGHNESS = 1.0;
}

