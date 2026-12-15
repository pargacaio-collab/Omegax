shader_type spatial;
render_mode unshaded, specular_disabled, cull_back;

uniform vec3 sun_direction = vec3(0.4, 0.7, -0.38);
uniform vec3 sun_color = vec3(1.0, 0.94, 0.79);
uniform float daylight = 1.0;
uniform float quality_level = 1.0;
varying vec3 world_normal;
varying vec3 cloud_world;
varying float body_height;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float drift = TIME * 0.006 + INSTANCE_CUSTOM.x * 6.2831853;
	VERTEX.x += sin(drift) * 13.0;
	VERTEX.z += cos(drift * 0.8) * 7.0;
	cloud_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	body_height = UV.y;
}

void fragment() {
	vec3 n = normalize(world_normal);
	float direct = smoothstep(-0.6, 0.8, dot(n, normalize(sun_direction)));
	float base = smoothstep(0.0, 0.8, body_height);
	float texture_light = sin(cloud_world.x * 0.26 + sin(cloud_world.z * 0.19))
		* sin(cloud_world.z * 0.31 + cloud_world.y * 0.21) * 0.025 * min(quality_level, 2.0);
	float amount = clamp(base * 0.43 + direct * 0.54 + texture_light, 0.0, 1.0);
	vec3 shaded = mix(vec3(0.43, 0.56, 0.73), vec3(1.0, 0.99, 0.93), smoothstep(0.05, 0.92, amount));
	vec3 eye = normalize(CAMERA_POSITION_WORLD - cloud_world);
	float edge_light = pow(1.0 - abs(dot(n, eye)), 2.0) * 0.22;
	shaded = mix(shaded, vec3(1.0, 0.98, 0.91), edge_light);
	float sunset = 1.0 - smoothstep(0.05, 0.5, abs(sun_direction.y));
	shaded = mix(shaded, mix(vec3(0.42, 0.35, 0.57), sun_color, amount), sunset * 0.62);
	vec3 night = mix(vec3(0.045, 0.062, 0.11), vec3(0.15, 0.20, 0.32), amount);
	ALBEDO = mix(night, shaded, daylight);
}
