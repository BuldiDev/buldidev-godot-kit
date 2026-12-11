// Splash drops by BuldiDev - CC BY 4.0 - github.com/BuldiDev/buldidev-godot-kit
// Moves the drops of a WaterSplash (water_splash.gd). The script throws every drop itself
// (position, size, speed and color), this only makes them fly: gravity, a little air drag,
// shrinking at the end of their life, and gone as soon as they fall back below the water level
// they started from.
shader_type particles;
render_mode disable_force;

uniform float gravity = 9.8;
uniform float drag = 0.6;
// The drop starts shrinking after this part of its life (0-1)
uniform float shrink_start : hint_range(0.0, 1.0) = 0.5;
// How far below its start a drop can fall before it's gone (m): the water moves meanwhile
uniform float sink_depth = 0.3;

void start() {
	// CUSTOM.x = size given by the script, .y = age 0-1, .z = height of the water it left,
	// .w = how long this drop lives compared to LIFETIME (the script sends it in the color's
	// alpha, so drops of one splash don't all vanish together)
	CUSTOM = vec4(length(TRANSFORM[0].xyz), 0.0, TRANSFORM[3].y, max(COLOR.a, 0.05));
	COLOR.a = 1.0;
}

void process() {
	CUSTOM.y += DELTA / (LIFETIME * CUSTOM.w);
	VELOCITY.y -= gravity * DELTA;
	VELOCITY *= 1.0 - min(drag * DELTA, 1.0);
	float size = CUSTOM.x * (1.0 - smoothstep(shrink_start, 1.0, CUSTOM.y));
	// stretched a little along the way it flies, like a falling drop
	float stretch = 1.0 + min(length(VELOCITY) * 0.06, 0.6);
	vec3 along = length(VELOCITY) > 0.01 ? normalize(VELOCITY) : vec3(0.0, 1.0, 0.0);
	vec3 side = normalize(abs(along.y) < 0.99 ? cross(along, vec3(0.0, 1.0, 0.0)) : vec3(1.0, 0.0, 0.0));
	vec3 other = cross(side, along);
	TRANSFORM[0].xyz = side * size;
	TRANSFORM[1].xyz = along * size * stretch;
	TRANSFORM[2].xyz = other * size;
	if (CUSTOM.y >= 1.0 || (VELOCITY.y < 0.0 && TRANSFORM[3].y < CUSTOM.z - sink_depth)) {
		ACTIVE = false;
	}
}
