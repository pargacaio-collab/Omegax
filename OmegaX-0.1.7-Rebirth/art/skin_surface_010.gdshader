shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Shared mobile cel material: linear vertex color, roughness/metallic in UV.
// Soft cel bands retain the forms; restrained broad highlights reveal black cloth.
void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ALBEDO = COLOR.rgb;
	ROUGHNESS = clamp(UV.x, 0.65, 1.0);
	METALLIC = clamp(UV.y, 0.0, 0.35);
	SPECULAR = 0.18;
}
void light() {
	float diffuse = dot(NORMAL, LIGHT);
	float shade = 0.16 + smoothstep(0.02, 0.10, diffuse) * 0.45 + smoothstep(0.56, 0.65, diffuse) * 0.39;
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * shade / PI;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * 0.025;
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * rim;
	// The former neutral diffuse fill plus 0.035 white lobe overwhelmed black
	// vertex pigments on convex torsos. A rough surface has a much lower peak;
	// keep a bounded material reflection without painting extra diffuse color.
	vec3 halfway = normalize(LIGHT + VIEW);
	float n_dot_h = max(dot(NORMAL, halfway), 0.0);
	float rough_reflection = n_dot_h * n_dot_h;
	rough_reflection *= rough_reflection;
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * rough_reflection * 0.0025;
}
