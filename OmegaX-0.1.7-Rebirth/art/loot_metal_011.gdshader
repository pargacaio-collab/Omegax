shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
void fragment() {
	ALBEDO = COLOR.rgb;
	METALLIC = 0.65;
	ROUGHNESS = 0.55;
	float rune = smoothstep(0.2, 0.4, COLOR.b - COLOR.g);
	EMISSION = COLOR.rgb * rune * (0.65 + 0.15 * sin(TIME * 2.0));
}
