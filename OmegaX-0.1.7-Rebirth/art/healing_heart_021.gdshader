shader_type spatial;
// 0.2.1: coração de cristal flutuando na copa: gira e sobe/desce devagar.
render_mode unshaded, cull_back, shadows_disabled;
uniform vec4 core_color : source_color = vec4(0.70, 0.30, 1.0, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.92, 1.0, 1.0);
void vertex() {
	float a = TIME * 0.55;
	VERTEX.xz = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * VERTEX.xz;
	VERTEX.y += sin(TIME * 1.3) * 0.16;
}
void fragment() {
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 1.6);
	float pulse = 0.85 + 0.15 * sin(TIME * 2.6);
	ALBEDO = mix(core_color.rgb, rim_color.rgb, rim) * pulse;
}
