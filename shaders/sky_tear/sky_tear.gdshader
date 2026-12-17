shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
// Sky tear (BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit)
//
// Lines are drawn across the sky, the sky rips along them like a sheet of paper and a second
// sky shows through the gaps. sky_tear.gd sends the lines and drives the animation; this
// file only draws.
//
// It is drawn on a quad that covers the screen, as far as the camera can see: everything in
// the scene hides it, like it hides the sky. The first sky is not in here: it is whatever
// the scene has already drawn, read back from the screen.
//
// How a pixel is drawn:
// 1. Each arc of each line near the pixel says how far the pixel is from the edge of its
//    piece of gap (negative inside, see sky_tear.gdshaderinc). The smallest answer wins, so
//    the gap is the union of all the pieces: a line can curl, cross itself or cross another
//    line and the gaps simply merge.
// 2. From the edge, moving outward: the gap (the second sky), a thin band of bare paper where
//    the printed layer came off, then the scene's sky, pulled apart and shaded as if the flap
//    was lifting. Whatever depends on the direction of the nearest edge is blended between
//    the arcs, so there is no seam where the nearest arc changes.
// 3. On top: the drawn lines, the sparks at their heads, light leaking from the gaps.

#include "sky_tear.gdshaderinc"

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

group_uniforms animation;
uniform vec4 tear_spark[MAX_TEARS];     // xyz = where the spark is, w = its brightness
uniform float tear_burst[MAX_TEARS];    // flash of light at the rip's head

group_uniforms paper;
uniform vec3 paper_color : source_color = vec3(0.94, 0.92, 0.86);
uniform float paper_brightness = 1.0;
uniform float fiber_width = 0.004;                         // how far the grain frays the edges
uniform float edge_paper : hint_range(0.0, 1.0) = 0.22;    // width of the band of bare paper on the torn edge, in gap widths
uniform float edge_paper_max = 0.03;                       // and the widest it gets
uniform float pull : hint_range(0.0, 1.0) = 0.4;           // how much the first sky is dragged apart with the flaps
uniform float lift_width = 0.06;                           // how far from the edge the flap looks lifted
uniform float lift_shade : hint_range(0.0, 1.0) = 0.4;
uniform float shadow_width = 0.025;                        // shadow the flap drops into the gap and on itself
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.7;
uniform vec3 light_direction = vec3(0.3, 0.8, 0.3);        // toward the light the flaps are shaded by

group_uniforms light;
uniform vec3 rift_color : source_color = vec3(0.75, 0.35, 1.0);
uniform float rim_glow = 0.55;
uniform float rim_width = 0.004;
uniform float ray_strength = 0.2;
uniform float ray_length = 0.16;
uniform vec3 ink_color : source_color = vec3(1.0, 0.82, 0.5);
uniform float ink_width = 0.0028;

group_uniforms sky_b;
uniform bool b_use_panorama = false;
uniform sampler2D b_panorama : source_color, filter_linear, repeat_enable;
uniform float b_energy = 1.0;
uniform float b_rotation = 0.0;                            // turns sky B around the vertical (radians)
uniform vec3 b_deep : source_color = vec3(0.01, 0.008, 0.035);
uniform vec3 b_nebula_1 : source_color = vec3(0.75, 0.12, 0.55);
uniform vec3 b_nebula_2 : source_color = vec3(0.1, 0.45, 0.85);
uniform float b_nebula_strength = 1.0;
uniform float b_stars = 1.0;
uniform float b_spin = 0.01;                               // radians per second, around the vertical
uniform vec3 b_planet_direction = vec3(0.25, 0.6, -0.75);
uniform float b_planet_size : hint_range(0.0, 1.0) = 0.2;  // 0 = no planet
uniform vec3 b_planet_color_1 : source_color = vec3(0.95, 0.55, 0.35);
uniform vec3 b_planet_color_2 : source_color = vec3(0.45, 0.2, 0.4);
uniform vec3 b_planet_light = vec3(-0.65, 0.35, 0.55);     // x right, y up, z toward the viewer


// --- noise ----------------------------------------------------------------------------------


// Random values for whole numbers, worked out on integers like hash11() in the include, for
// the same reason: the corner of a cell must get the same value from every cell around it,
// or the noise shows a hard line there.
float hash21(vec2 p) {
	uvec2 q = uvec2(ivec2(p)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	return float(n) * (1.0 / 4294967295.0);
}

float hash31(vec3 p) {
	uvec3 q = uvec3(ivec3(p)) * uvec3(1597334673u, 3812015801u, 2798796415u);
	uint n = (q.x ^ q.y ^ q.z) * 1597334673u;
	return float(n) * (1.0 / 4294967295.0);
}

vec3 hash33(vec3 p3) {
	p3 = fract(p3 * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yxx) * p3.zyx);
}


float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
			mix(mix(hash31(i), hash31(i + vec3(1.0, 0.0, 0.0)), f.x),
				mix(hash31(i + vec3(0.0, 1.0, 0.0)), hash31(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			mix(mix(hash31(i + vec3(0.0, 0.0, 1.0)), hash31(i + vec3(1.0, 0.0, 1.0)), f.x),
				mix(hash31(i + vec3(0.0, 1.0, 1.0)), hash31(i + vec3(1.0, 1.0, 1.0)), f.x), f.y),
			f.z);
}


float fbm2(vec2 p) {
	float sum = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 5; i++) {
		sum += noise2(p) * amp;
		// turned at every step, or the grid of the noise shows as straight streaks
		p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p + vec2(17.3, 9.1);
		amp *= 0.5;
	}
	return sum;
}

float fbm3(vec3 p) {
	float sum = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		sum += noise3(p) * amp;
		p = p * 2.02 + vec3(11.7, 5.3, 8.9);
		amp *= 0.5;
	}
	return sum;
}

vec2 panorama_uv(vec3 dir) {
	return vec2(atan(dir.x, -dir.z) / TAU + 0.5, acos(clamp(dir.y, -1.0, 1.0)) / PI);
}


// --- the second sky: the one behind ------------------------------------------------------------------

float star_layer(vec3 dir, float scale, float amount) {
	vec3 p = dir * scale;
	vec3 cell = floor(p);
	vec3 r = hash33(cell);
	vec3 offset = fract(p) - 0.5 - (r - 0.5) * 0.6;
	float lit = step(1.0 - amount, r.x);
	float twinkle = 0.7 + 0.3 * sin(TIME * (1.5 + r.y * 4.0) + r.z * TAU);
	return lit * smoothstep(0.12, 0.0, length(offset)) * (0.4 + r.y * 1.6) * twinkle;
}

vec3 sky_b(vec3 dir) {
	float turn = b_rotation + TIME * b_spin;
	vec3 d = vec3(dir.x * cos(turn) - dir.z * sin(turn), dir.y, dir.x * sin(turn) + dir.z * cos(turn));
	if (b_use_panorama) {
		return textureLod(b_panorama, panorama_uv(d), 0.0).rgb * b_energy;
	}

	// nebula: two clouds of gas, each bent by a slower noise so it comes out in wisps
	vec3 bend = vec3(fbm3(d * 1.3 + 3.0), fbm3(d * 1.3 + 17.0), fbm3(d * 1.3 + 31.0)) - 0.5;
	float gas_1 = fbm3(d * 2.1 + bend * 1.8);
	float gas_2 = fbm3(d * 2.6 - bend * 1.5 + 40.0);
	vec3 color = b_deep;
	color += b_nebula_1 * pow(smoothstep(0.38, 0.8, gas_1), 1.6) * b_nebula_strength;
	color += b_nebula_2 * pow(smoothstep(0.38, 0.8, gas_2), 1.6) * b_nebula_strength;
	// dust lanes
	color *= 0.25 + 0.75 * smoothstep(0.3, 0.62, fbm3(d * 4.0 + bend + 60.0));

	float stars = star_layer(d, 60.0, 0.1) + star_layer(d, 130.0, 0.08) * 0.6;
	color += vec3(0.85, 0.9, 1.0) * stars * 5.0 * b_stars;

	if (b_planet_size > 0.0) {
		vec3 center = normalize(b_planet_direction);
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), center) + vec3(1e-5, 0.0, 0.0));
		vec3 top = cross(center, right);
		vec2 on_disc = vec2(dot(dir, right), dot(dir, top)) / b_planet_size;
		float r = length(on_disc);
		if (dot(dir, center) > 0.0) {
			if (r < 1.0) {
				vec3 normal = vec3(on_disc, sqrt(1.0 - r * r));
				float light = max(dot(normal, normalize(b_planet_light)), 0.0);
				float bands = fbm2(vec2(on_disc.x * 0.8 + normal.z, on_disc.y * 7.0 + noise2(on_disc * 3.0)));
				vec3 surface = mix(b_planet_color_2, b_planet_color_1, bands) * (light * 1.6 + 0.015);
				surface += b_planet_color_1 * pow(r, 6.0) * light * 0.8;   // thin lit atmosphere
				color = mix(surface, color, smoothstep(0.985, 1.0, r));
			}
			color += b_planet_color_1 * 0.35 * exp(-max(r - 1.0, 0.0) * 9.0) * step(1.0, r);
		}
	}
	return color * b_energy;
}


void vertex() {
	// the quad covers the whole screen, just in front of the far plane (depth 0)
	POSITION = vec4(VERTEX.xy, 1e-6, 1.0);
}

void fragment() {
	// where this pixel looks, in the world
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	vec3 dir = normalize(mat3(INV_VIEW_MATRIX) * (view.xyz / view.w));
	vec3 sun = normalize(light_direction);

	// distance from the pixel to the nearest edge of a gap and to the nearest edge of a
	// band of bare paper: negative inside
	float to_gap = 1e3;
	float to_band = 1e3;
	// about the arc that gave to_gap
	float edge_along = 0.0;
	float edge_flap = 1.0;
	// blended between all the arcs nearby, the closest edges counting the most
	float weight_sum = 0.0;
	vec3 pull_sum = vec3(0.0);     // direction away from the rip, times the gap's half width
	float facing_sum = 0.0;        // how much that direction faces the light
	// the same for a pixel inside the gap, where it has a flap on each side: it goes from one
	// flap's to the other's across the gap, with no jump on the rip
	float gap_facing_sum = 0.0;
	float open_sum = 0.0;          // 0 where the rip hasn't arrived yet
	float ray_sum = 0.0;
	vec3 line_light = vec3(0.0);   // hidden inside the gaps
	vec3 light = vec3(0.0);

	// paper grain: frays the edges. The band of bare paper is wider in some places than others
	float grain = noise3(dir * 240.0) - 0.5;
	float clumps = noise3(dir * 30.0);

	for (int t = 0; t < tear_count; t++) {
		int count = int(tear_line[t].x);
		float from_center = length(dir - tear_bounds[t].xyz);
		float reach = tear_bounds[t].w + 0.9;
		if (count < 2 || from_center > reach) {
			continue;
		}
		// wide glows fade out before the cut-off above, so it never shows
		float far_fade = 1.0 - smoothstep(reach - 0.45, reach, from_center);
		float line_length = tear_line[t].y;
		float seed = tear_line[t].z;
		float width = tear_line[t].w;
		float widen = tear_state[t].w;

		float line_dist = 10.0;   // to the drawn line itself
		float line_along = 0.0;
		for (int i = 0; i < count - 1; i++) {
			float dist;
			float along;
			float above;
			vec3 normal;
			tear_arc(dir, t * POINTS_PER_TEAR + i, dist, along, above, normal);
			if (dist < line_dist) {
				line_dist = dist;
				line_along = along;
			}
			if (dist > width * 1.4 + 0.5) {
				continue;   // too far to matter
			}
			float half_width;
			float open;
			float flap;
			float across;
			float edge = tear_edge(t, dist, above, along, half_width, open, flap, across);
			float along_rad = along * line_length;
			// 1 beside the arc, down to 0 straight past one of its ends: what an arc does to
			// its sides stops there, or the two sides would meet in a seam past the tips
			float beside = clamp(abs(above) / max(dist, 1e-5), 0.0, 1.0);
			vec3 outward = normal * flap * beside;   // from the rip toward the flap this pixel is on
			float band = min(half_width * edge_paper, edge_paper_max) * (0.45 + 0.9 * clumps);

			if (edge < to_gap) {
				to_gap = edge;
				edge_along = along_rad;
				edge_flap = flap;
			}
			to_band = min(to_band, edge - band);

			float weight = exp(-edge / 0.012);
			weight_sum += weight;
			pull_sum += outward * half_width * weight;
			facing_sum += dot(outward, sun) * weight;
			gap_facing_sum += dot(normal, sun) * beside * across * weight;
			open_sum += open * weight;
			// rays leaking out over the first sky, perpendicular to the rip
			float streaks = noise1(along_rad * 55.0 + flap * 20.0 + seed + TIME * 0.35) * 0.65
					+ noise1(along_rad * 150.0 + flap * 7.0 + seed) * 0.35;
			float ray_ends = smoothstep(0.0, 0.06, along) * smoothstep(0.0, 0.06, 1.0 - along);
			ray_sum += pow(streaks, 3.0) * 3.0 * min(widen, 1.0) * far_fade * weight
					* smoothstep(0.88, 1.0, beside) * ray_ends;
		}

		// the drawn line
		float written = 1.0 - smoothstep(tear_state[t].x - 0.004, tear_state[t].x + 0.004, line_along);
		float flicker = 0.75 + 0.25 * noise1(line_along * line_length * 120.0 - TIME * 9.0);
		float core = exp(-pow(line_dist / ink_width, 2.0));
		float halo = exp(-line_dist / (ink_width * 5.0));
		float ink = tear_state[t].y;
		line_light += (vec3(1.0) * core * 3.0 * ink + ink_color * halo * min(ink, 1.5)) * flicker * written;

		// the spark: the pen while drawing, the rip's head while tearing
		float to_spark = length(dir - tear_spark[t].xyz);
		light += (vec3(1.0) * exp(-to_spark / (ink_width * 2.5)) * 6.0
				+ ink_color * exp(-to_spark / (ink_width * 14.0)) * 2.0) * tear_spark[t].w;
		// flash where the paper is giving way: it travels with the rip's head
		light += rift_color * tear_burst[t] * (exp(-to_spark / 0.03) * 3.0 + exp(-to_spark / 0.25) * 0.45) * far_fade;
	}

	if (weight_sum <= 0.0) {
		// far from every gap: only the glow of the lines and sparks, if any reaches here
		vec3 glow = light + line_light;
		if (glow.r + glow.g + glow.b < 0.003) {
			discard;
		}
		ALBEDO = textureLod(screen_texture, SCREEN_UV, 0.0).rgb + glow;
	} else {
		vec3 pull_by = pull_sum / weight_sum;
		float facing = facing_sum / weight_sum;
		float open = open_sum / weight_sum;
		float past_edge = max(to_gap, 0.0);
		float past_band = max(to_band, 0.0);

		float in_gap = 1.0 - smoothstep(-edge_softness, edge_softness, to_gap + grain * fiber_width);
		float on_band = 1.0 - smoothstep(-edge_softness, edge_softness, to_band - grain * fiber_width);

		// --- the first sky: the flaps ---
		float lifted = exp(-past_band / lift_width) * open;
		// dragged apart: near the edge it shows what used to be closer to the line. Only
		// sky is dragged: where that spot is off the screen or has something in front
		// of it, the pixel keeps its own sky
		vec3 dir_a = normalize(dir - pull_by * pull * exp(-past_edge / (lift_width * 2.5)));
		vec4 clip = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * dir_a, 0.0);
		vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
		if (clip.w <= 0.0 || uv != clamp(uv, vec2(0.0), vec2(1.0)) || textureLod(depth_texture, uv, 0.0).r > 0.0) {
			uv = SCREEN_UV;
		}
		vec3 color = textureLod(screen_texture, uv, 0.0).rgb;
		// the flap bends up toward the viewer: the side facing the light catches it
		color *= 1.0 + lift_shade * lifted * (facing * 0.9 - 0.2);
		// and the torn edge drops a thin shadow on it
		color *= 1.0 - shadow_strength * 0.6 * exp(-past_band / (shadow_width * 0.6)) * open;

		// the torn edge: a thin band of bare paper where the printed layer came off, with
		// fibers running across the rip
		float across_band = clamp(past_edge / max(to_gap - to_band, 1e-5), 0.0, 1.0);
		float fibers = noise1(edge_along * 500.0 + edge_flap * 50.0) * 0.5 + noise3(dir * 380.0) * 0.5;
		vec3 paper = paper_color * paper_brightness * (0.8 + 0.2 * fibers);
		paper *= 0.5 + 0.5 * sin(across_band * PI) + facing * 0.25 * (0.5 - across_band);
		color = mix(color, paper, on_band);

		// --- the second sky: the gap ---
		if (in_gap > 0.0) {
			vec3 behind = sky_b(dir);
			// the flap toward the light drops a wider shadow inside
			float shade = exp(to_gap / (shadow_width * (1.0 + 0.6 * gap_facing_sum / weight_sum))) * shadow_strength;
			behind *= 1.0 - min(shade, 1.0);
			color = mix(color, behind, in_gap);
		}

		// --- light ---
		// rim: light from behind catching the torn edge
		light += rift_color * exp(-abs(to_gap) / rim_width) * open * rim_glow;
		float rays = ray_sum / weight_sum * exp(-past_band / ray_length) * open * (1.0 - on_band);
		light += rift_color * rays * ray_strength;

		ALBEDO = color + light + line_light * (1.0 - in_gap);
	}
}
