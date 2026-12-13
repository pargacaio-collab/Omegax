shader_type sky;

// Céu original pintado por funções: atmosfera, cirrus, estrelas e discos solares.
// Sem TIME: o cubemap só atualiza no ritmo limitado do ciclo de iluminação.
uniform vec3 sun_direction = vec3(0.5, 0.7, -0.38);
uniform vec3 sun_color = vec3(1.0, 0.94, 0.79);
uniform float daylight = 1.0;
uniform float twilight = 0.0;
uniform float quality_level = 1.0;
uniform vec2 cloud_offset = vec2(0.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}
float cloud_noise(vec2 p) {
	float n = noise2(p) * 0.57 + noise2(p * 2.03 + 11.0) * 0.28;
	if (quality_level > 1.5) {
		n += noise2(p * 4.11 + 5.0) * 0.10 + noise2(p * 8.17) * 0.05;
	} else {
		n += noise2(p * 4.11 + 5.0) * 0.15;
	}
	return n;
}

void sky() {
	vec3 direction = normalize(EYEDIR);
	vec3 sun = normalize(sun_direction);
	float height = clamp(direction.y, 0.0, 1.0);
	float gradient = pow(height, 0.42);
	// 0.1.7: azul cartoon mais vivo e horizonte ciano claro.
	vec3 day_top = vec3(0.07, 0.34, 0.86);
	vec3 day_horizon = vec3(0.60, 0.86, 1.0);
	vec3 night_top = vec3(0.006, 0.014, 0.049);
	vec3 night_horizon = vec3(0.055, 0.085, 0.17);
	vec3 top = mix(night_top, day_top, daylight);
	vec3 horizon = mix(night_horizon, day_horizon, daylight);
	float toward_sun = pow(max(dot(normalize(vec3(direction.x, 0.02, direction.z)),
		normalize(vec3(sun.x, 0.02, sun.z))), 0.0), 3.0);
	vec3 sunset = mix(vec3(0.53, 0.20, 0.32), vec3(1.0, 0.49, 0.24), toward_sun);
	horizon = mix(horizon, sunset, twilight * 0.76);
	vec3 color = mix(horizon, top, gradient);
	float haze = pow(1.0 - height, 9.0) * daylight;
	color += vec3(0.12, 0.15, 0.16) * haze;

	// Camada distante suave; os cúmulos próximos são volumes em dois MultiMeshes.
	if (direction.y > 0.035) {
		vec2 cloud_uv = direction.xz / (direction.y + 0.20) * 2.1 + cloud_offset;
		float warp = noise2(cloud_uv * 0.42) * 1.8;
		float field = cloud_noise(cloud_uv + vec2(warp, warp * 0.4));
		float cirrus = smoothstep(0.58, 0.83, field);
		cirrus *= smoothstep(0.04, 0.17, direction.y) * (0.28 + 0.15 * quality_level);
		vec3 cloud_color = mix(vec3(0.12, 0.17, 0.30), vec3(0.88, 0.94, 1.0), daylight);
		cloud_color = mix(cloud_color, sun_color * 0.90, twilight * toward_sun * 0.55);
		color = mix(color, cloud_color, cirrus);
	}

	float sun_dot = clamp(dot(direction, sun), 0.0, 1.0);
	float sun_above_horizon = smoothstep(-0.075, 0.015, sun.y);
	// Auréola desenhada no próprio céu, inclusive no Compatibility sem glow.
	float halo = pow(sun_dot, 32.0) * 0.12 + pow(sun_dot, 260.0) * 0.35
		+ pow(sun_dot, 1800.0) * 0.44;
	vec3 warm_halo = mix(vec3(1.0, 0.83, 0.56), sun_color, twilight);
	color = mix(color, warm_halo, halo * sun_above_horizon * 0.62);
	float sun_disc = smoothstep(0.99978, 0.99994, sun_dot);
	vec3 sun_core = mix(vec3(1.30, 1.16, 0.83), sun_color * 1.35, twilight);
	color = mix(color, sun_core, sun_disc * sun_above_horizon);
	float moon_dot = max(dot(direction, -sun), 0.0);
	float moon_disc = smoothstep(0.99961, 0.99982, moon_dot);
	float moon_halo = pow(moon_dot, 150.0) * 0.10;
	color += vec3(0.68, 0.78, 1.0) * (moon_disc * 0.76 + moon_halo) * (1.0 - daylight);
	if (quality_level > 0.5 && direction.y > 0.05) {
		vec2 stars_uv = vec2(atan(direction.z, direction.x), asin(direction.y)) * vec2(155.0, 210.0);
		vec2 cell = floor(stars_uv);
		float star = smoothstep(0.985, 0.9998, hash21(cell));
		float center = 1.0 - smoothstep(0.01, 0.15, length(fract(stars_uv) - 0.5));
		float stars_visible = 1.0 - smoothstep(0.02, 0.42, daylight);
		color += vec3(0.68, 0.82, 1.0) * star * center * stars_visible * 1.8;
	}
	if (direction.y < 0.0) {
		// Sky beyond the visual sea continues the marine horizon at every time
		// of day. It must never paint an artificial green landmass around the island.
		// 0.1.7: mesmo azul do oceano distante (sRGB 0.04,0.27,0.62 → linear),
		// com o horizonte claro do fresnel, sem a faixa escura entre mar e céu.
		vec3 sea_distance = mix(vec3(0.009, 0.025, 0.060), vec3(0.06, 0.24, 0.52), daylight);
		color = mix(horizon + vec3(0.12, 0.15, 0.16) * daylight,
			sea_distance, smoothstep(0.0, 0.35, -direction.y));
	}
	COLOR = max(color, vec3(0.0));
}
