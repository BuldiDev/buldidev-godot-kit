shader_type sky;
// Demo sky (BuldiDev - CC BY 4.0): a day sky with moving clouds and the sun of the scene's
// DirectionalLight3D. Any sky works with the sky tear: this one is only here so the demo has
// something nice to rip.

uniform float energy = 1.0;
uniform vec3 zenith : source_color = vec3(0.12, 0.33, 0.72);
uniform vec3 horizon : source_color = vec3(0.62, 0.78, 0.92);
uniform vec3 ground : source_color = vec3(0.28, 0.3, 0.32);
uniform vec3 cloud_color : source_color = vec3(1.0, 0.98, 0.96);
uniform vec3 cloud_shadow : source_color = vec3(0.52, 0.6, 0.74);
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.5;
uniform float cloud_scale = 0.9;
uniform vec2 wind = vec2(0.012, 0.004);
uniform float sun_size = 0.035;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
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

vec3 day_sky(vec3 dir, vec3 sun, vec3 sun_light) {
	float up = max(dir.y, 0.0);
	vec3 color = mix(horizon, zenith, pow(up, 0.5));

	float toward_sun = max(dot(dir, sun), 0.0);
	color += sun_light * 0.12 * pow(toward_sun, 8.0);
	color += sun_light * 0.35 * pow(toward_sun, 200.0);

	// clouds: a flat layer above the camera
	vec2 p = dir.xz / (up + 0.14) * cloud_scale + TIME * wind;
	float thin = 1.0 - cloud_cover;
	float density = smoothstep(thin, thin + 0.3, fbm2(p));
	// the same layer read a step toward the sun: where it is thinner there, this side is lit
	float toward = smoothstep(thin, thin + 0.3, fbm2(p + sun.xz * 0.25));
	float lit = clamp(0.65 + (density - toward) * 1.2, 0.0, 1.0);
	vec3 cloud = mix(cloud_shadow, cloud_color, lit) + sun_light * 0.1 * pow(toward_sun, 8.0);
	color = mix(color, cloud, density * smoothstep(0.0, 0.12, dir.y));

	float disc = length(dir - sun);
	color += sun_light * 6.0 * (1.0 - smoothstep(sun_size * 0.85, sun_size, disc)) * (1.0 - density);

	color = mix(ground, color, smoothstep(-0.03, 0.0, dir.y));
	return color * energy;
}

void sky() {
	vec3 sun = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 1.0, 0.0);
	vec3 sun_light = LIGHT0_ENABLED ? LIGHT0_COLOR * LIGHT0_ENERGY : vec3(0.0);
	COLOR = day_sky(normalize(EYEDIR), sun, sun_light);
}
