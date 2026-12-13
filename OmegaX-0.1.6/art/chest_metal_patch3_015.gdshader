shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

void fragment() {
	// Alpha is a material tag, never transparency. Liners remain readable
	// without glowing; only the luminous inlays have an energy value of1.
	float energy = step(0.9, COLOR.a);
	float lining = step(0.1, COLOR.a) * (1.0 - energy);
	ALBEDO = COLOR.rgb;
	METALLIC = mix(mix(0.78, 0.24, lining), 0.15, energy);
	ROUGHNESS = mix(mix(0.38, 0.78, lining), 0.24, energy);
	EMISSION = COLOR.rgb * energy * (1.25 + 0.12 * sin(TIME * 1.7));
}
