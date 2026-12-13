shader_type spatial;
render_mode unshaded, cull_back;

// Reflexo solar analítico e normais animadas; superfície física mantém seu nível.
// Não usa SSR, depth texture nem refração, mantendo OpenGL ES3 compatível.
uniform vec4 shallow_color : source_color = vec4(0.11, 0.46, 0.53, 1.0);
uniform vec4 deep_color : source_color = vec4(0.035, 0.23, 0.37, 1.0);
uniform vec4 foam_color : source_color = vec4(0.83, 0.96, 0.94, 1.0);
uniform vec3 sun_direction = vec3(0.4, 0.7, -0.38);
uniform vec3 sunlight_color = vec3(1.0, 0.94, 0.79);
uniform float daylight = 1.0;
uniform float quality_level = 1.0;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_position.xz;
	float depth = UV.y;
	float wave_a = sin(p.x * 0.72 + p.y * 0.43 + TIME * 1.1);
	float wave_b = sin(p.x * 1.45 - p.y * 0.91 - TIME * 1.45);
	float wave_c = sin(p.x * 3.1 + p.y * 2.1 + TIME * 2.1);
	float high_quality = step(1.5, quality_level);
	float dx = cos(p.x * 0.72 + p.y * 0.43 + TIME * 1.1) * 0.043
		+ cos(p.x * 1.45 - p.y * 0.91 - TIME * 1.45) * 0.022;
	float dz = cos(p.x * 0.72 + p.y * 0.43 + TIME * 1.1) * 0.025
		- cos(p.x * 1.45 - p.y * 0.91 - TIME * 1.45) * 0.016;
	dx += cos(p.x * 3.1 + p.y * 2.1 + TIME * 2.1) * 0.018 * high_quality;
	dz += cos(p.x * 3.1 + p.y * 2.1 + TIME * 2.1) * 0.013 * high_quality;
	vec3 n = normalize(vec3(-dx, 1.0, -dz));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 v = normalize(CAMERA_POSITION_WORLD - world_position);
	vec3 l = normalize(sun_direction);
	float fresnel = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 4.0);
	float ripple = smoothstep(0.55, 0.95, (wave_a + wave_b + wave_c * 0.25) * 0.44) * 0.025;
	vec3 water = mix(shallow_color.rgb, deep_color.rgb, smoothstep(0.02, 0.54, depth));
	vec3 sky_reflection = mix(vec3(0.026, 0.05, 0.12), vec3(0.27, 0.48, 0.67), daylight);
	water = mix(water + ripple, sky_reflection, fresnel * (0.32 + high_quality * 0.27));
	float shore = (1.0 - smoothstep(0.01, 0.12, depth)) * 0.68;
	float shore_movement = sin(p.x * 2.2 + p.y * 1.8 + TIME * 1.4) * 0.10 + 0.90;
	vec3 surface_color = mix(water, foam_color.rgb, shore * shore_movement);
	// Uma só solução de luz evita somar o cubemap e o brilho do sol duas vezes.
	// A componente ambiente mantém a leitura da água durante a noite.
	vec3 illumination = mix(vec3(0.19, 0.25, 0.43), vec3(0.90, 0.98, 1.0), daylight);
	float normal_shading = mix(0.88, 1.0, clamp(dot(n, l) * 0.5 + 0.5, 0.0, 1.0));
	ALBEDO = surface_color * illumination * normal_shading;
	float glint = pow(max(dot(reflect(-l, n), v), 0.0), 150.0);
	glint += pow(max(dot(reflect(-l, n), v), 0.0), 42.0) * 0.12;
	EMISSION = sky_reflection * fresnel * 0.035 + sunlight_color * glint * daylight * high_quality * 0.9;
}
