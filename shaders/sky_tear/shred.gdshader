shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Sky tear shreds (BuldiDev - CC BY 4.0): scraps of the sky that fly off when it rips.
// Each one is a quad with a torn outline that tumbles on its own axis: sky printed on one
// face, bare paper on the other.

uniform vec3 sky_color : source_color = vec3(0.3, 0.5, 0.85);
uniform vec3 paper_color : source_color = vec3(0.94, 0.92, 0.86);
uniform float tumble_speed = 5.0;

varying float seed;
varying float shade;

vec3 hash3(float n) {
	return fract(sin(vec3(n, n + 17.13, n + 41.7)) * vec3(43758.5453, 22578.1459, 19642.3490));
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(12.9898, 78.233))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(12.9898, 78.233))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(12.9898, 78.233))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(12.9898, 78.233))) * 43758.5453);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 turn(vec3 v, vec3 axis, float angle) {
	return mix(dot(axis, v) * axis, v, cos(angle)) + cross(axis, v) * sin(angle);
}

void vertex() {
	vec3 r = hash3(float(INSTANCE_ID));
	seed = r.x * 50.0;
	float age = INSTANCE_CUSTOM.y;   // 0 when it leaves the sky, 1 when it is gone

	vec3 axis = normalize(r - 0.5);
	float angle = TIME * tumble_speed * mix(0.5, 1.5, r.y) + r.z * TAU;
	// a strip, not a square, and it shrinks away at the end
	VERTEX *= vec3(1.0, mix(0.45, 1.0, r.z), 1.0) * (1.0 - smoothstep(0.45, 1.0, age));
	VERTEX = turn(VERTEX, axis, angle);
	NORMAL = turn(NORMAL, axis, angle);

	// brighter when the face turns up toward the sky
	vec3 world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	shade = 0.7 + 0.3 * abs(world_normal.y);
}

void fragment() {
	vec2 c = UV - 0.5;
	float outline = length(c) + (noise2(UV * 5.0 + seed) - 0.5) * 0.35;
	if (outline > 0.42) {
		discard;
	}
	ALBEDO = (FRONT_FACING ? sky_color : paper_color) * shade;
}
