// Sky tear, the shape of the tears (BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit)
//
// Shared by sky_tear.gdshader, that draws the tears, and by the shaders of the objects that
// live behind the sky (behind_sky.gdshader, or your own): include this file, give the
// material to the SkyTear node (behind_materials) and tear_gap() tells you where the sky is
// open.
//
// Every line is a chain of arcs on the sky. The rip runs a little off the drawn line,
// wandering left and right, and the gap opens around the rip.
//
// Distances on the sky are chords between unit directions (length(a - b)). For small angles
// a chord is the angle in radians, and unlike acos() it stays precise close to zero.

const int MAX_TEARS = 6;          // MAX_TEARS in sky_tear.gd
const int POINTS_PER_TEAR = 32;   // POINTS_PER_TEAR in sky_tear.gd

group_uniforms lines;
// Points of every line, POINTS_PER_TEAR for each tear one after the other.
// xyz = direction of the point, w = how far along its line it is (0..1)
uniform vec4 stroke[192];
uniform int tear_count = 0;             // tears to look at (some may be empty)
uniform vec4 tear_bounds[MAX_TEARS];    // xyz = middle of the line, w = its furthest point from there
uniform vec4 tear_line[MAX_TEARS];      // x = points in use, y = length (radians), z = seed, w = half width of the gap
// x = the line is visible up to here (0..1), y = brightness of the line,
// z = how far the rip has run (0..1), w = how far the flaps have moved apart (0..1, overshoots)
uniform vec4 tear_state[MAX_TEARS];

group_uniforms shape;
uniform float tip_sharpness : hint_range(0.3, 4.0) = 1.7;  // below 1 the ends are round, above 1 they are long thin points
uniform float rip_front : hint_range(0.02, 1.0) = 0.3;     // length of the narrow part behind the rip's head
uniform float edge_wander : hint_range(0.0, 0.5) = 0.14;   // how far the rip strays from the line, in tear widths
uniform float edge_scale = 26.0;                           // bumps of the rip per radian
uniform float edge_softness = 0.0012;
group_uniforms;

// Random value for a whole number, worked out on integers. A hash made of float arithmetic
// can give two slightly different answers for the same number, depending on how the driver
// rearranges the sums, and the noise built on it then jumps at the edge of a cell.
float hash11(float p) {
	uint n = uint(int(p)) * 1597334673u;
	n = (n ^ (n >> 16u)) * 3812015801u;
	return float(n ^ (n >> 16u)) * (1.0 / 4294967295.0);
}

float noise1(float x) {
	float i = floor(x);
	float f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(hash11(i), hash11(i + 1.0), f);
}

float fbm1(float x) {
	return noise1(x) * 0.55 + noise1(x * 2.7 + 4.1) * 0.3 + noise1(x * 7.3 + 9.7) * 0.15;
}

// Closest point to dir of one arc of a line: the piece of great circle between the points
// index and index + 1 of `stroke`.
// dist: how far it is. along: how far along its line it sits (0..1). above: which side of the
// arc dir is on, and how far from its circle. normal: across the arc, always toward the same side.
void tear_arc(vec3 dir, int index, out float dist, out float along, out float above, out vec3 normal) {
	vec3 a = stroke[index].xyz;
	vec3 b = stroke[index + 1].xyz;
	normal = normalize(cross(a, b));
	above = dot(dir, normal);
	vec3 p = normalize(dir - normal * above + a * 1e-6);   // dir dropped onto the circle
	float k = 0.0;
	vec3 nearest = a;
	if (dot(cross(a, p), normal) > 0.0) {
		if (dot(cross(p, b), normal) > 0.0) {
			nearest = p;
			k = clamp(length(p - a) / length(b - a), 0.0, 1.0);
		} else {
			nearest = b;
			k = 1.0;
		}
	}
	dist = length(dir - nearest);
	along = mix(stroke[index].w, stroke[index + 1].w, k);
}

// Distance from the edge of the piece of gap that one arc of tear t opens: negative inside.
// Takes what tear_arc() found.
// half_width: of the gap there. open: 0 where the rip hasn't arrived yet. flap: which of the
// two flaps the pixel is on (-1 or 1). across: where the pixel is between the two edges of
// the gap, -1 on one, 0 on the rip, 1 on the other and past it: flap, without the jump.
float tear_edge(int t, float dist, float above, float along, out float half_width, out float open, out float flap, out float across) {
	float along_rad = along * tear_line[t].y;
	float seed = tear_line[t].z;
	float width = tear_line[t].w;
	float rip = tear_state[t].z;
	float widen = tear_state[t].w;
	// pointed at both ends, widest in the middle
	float lens = pow(4.0 * along * (1.0 - along), tip_sharpness);
	// the rip's head runs along the line; the gap grows behind it
	float behind_head = smoothstep(0.0, rip_front, rip * (1.0 + rip_front) - along);
	half_width = width * widen * lens * behind_head;
	open = smoothstep(0.0, edge_softness * 2.0, half_width);
	// the rip: the drawn line, wandering
	float tips = smoothstep(0.0, 0.25, along) * smoothstep(0.0, 0.25, 1.0 - along);
	float wander = (fbm1(along_rad * edge_scale + seed) + noise1(along_rad * edge_scale * 0.23 + seed) - 1.0)
			* 1.5 * edge_wander * width * tips;
	float from_rip = dist * (above < 0.0 ? -1.0 : 1.0) - wander;
	flap = from_rip < 0.0 ? -1.0 : 1.0;
	across = clamp(from_rip / max(half_width, 1e-5), -1.0, 1.0);
	// where the rip hasn't arrived the edge is pushed away, or noise added to it later
	// would open holes along the bare line
	return abs(from_rip) - half_width + (1.0 - open) * 0.03;
}

// Distance from dir to the nearest edge of a gap, any tear: negative where the sky is open.
// The gap is the union of the pieces every arc opens, so lines can curl and cross.
float tear_gap(vec3 dir) {
	float to_gap = 1e3;
	for (int t = 0; t < tear_count; t++) {
		int count = int(tear_line[t].x);
		float width = tear_line[t].w;
		if (count < 2 || length(dir - tear_bounds[t].xyz) > tear_bounds[t].w + width * 1.5 + 0.05) {
			continue;
		}
		for (int i = 0; i < count - 1; i++) {
			float dist;
			float along;
			float above;
			vec3 normal;
			tear_arc(dir, t * POINTS_PER_TEAR + i, dist, along, above, normal);
			if (dist > width * 1.5 + 0.05) {
				continue;
			}
			float half_width;
			float open;
			float flap;
			float across;
			to_gap = min(to_gap, tear_edge(t, dist, above, along, half_width, open, flap, across));
		}
	}
	return to_gap;
}
