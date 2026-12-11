shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Underwater bubble (BuldiDev - CC BY 4.0): a camera facing quad drawn as a small sphere of air.
// The quad gets the normal of a sphere, so the edge catches light like a real bubble (Fresnel
// rim), the middle stays clear and shows what's behind slightly bent, and a small highlight
// sits on the side towards the sun and moves with it. Each bubble wobbles as it rises.
// Fresnel rim as in the GDQuest shader demos.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform vec3 rim_color : source_color = vec3(0.85, 0.97, 1.0);
uniform float rim_power = 3.0;
uniform float rim_strength = 1.5;
uniform float clarity : hint_range(0.0, 1.0) = 0.12;  // how much the middle shows at all
uniform float refraction = 0.012;                      // how much the middle bends the view
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);       // towards the sun; set by Underwater
uniform float highlight_size = 0.22;
uniform float wobble = 0.12;        // how much the bubble squashes as it rises
uniform float wobble_speed = 9.0;

varying float phase;

void vertex() {
	// camera facing, keeping the particle scale
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	// every bubble gets its own rhythm from where it is
	phase = fract(sin(dot(MODEL_MATRIX[3].xyz, vec3(12.9898, 78.233, 37.719))) * 43758.5453) * 6.2832;
	float w = sin(TIME * wobble_speed + phase) * wobble;
	VERTEX.x *= 1.0 + w;
	VERTEX.y *= 1.0 - w;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float r2 = dot(p, p);
	if (r2 > 1.0) {
		discard;
	}
	// sphere normal in view space: z towards the camera
	vec3 n = vec3(p, sqrt(1.0 - r2));
	float rim = pow(1.0 - n.z, rim_power) * rim_strength;
	// highlight on the side facing the sun, seen from where the camera is
	vec2 to_sun = (VIEW_MATRIX * vec4(normalize(sun_direction), 0.0)).xy;
	vec2 highlight_at = length(to_sun) > 0.01 ? normalize(to_sun) * 0.45 : vec2(0.0, 0.45);
	float spot = 1.0 - smoothstep(highlight_size * 0.5, highlight_size, distance(p, highlight_at));
	spot *= 0.75 + 0.25 * sin(TIME * 5.0 + phase);
	vec3 behind = texture(screen_texture, SCREEN_UV - n.xy * refraction).rgb;
	float edge_aa = 1.0 - smoothstep(0.9, 1.0, r2);
	ALBEDO = behind * (1.0 + clarity) + rim_color * (rim + spot);
	ALPHA = clamp(clarity + rim + spot, 0.0, 1.0) * edge_aa * COLOR.a;
}
