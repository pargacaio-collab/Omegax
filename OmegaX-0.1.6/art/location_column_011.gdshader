shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 beam_color : source_color = vec4(0.025, 0.40, 1.0, 0.52);
void fragment() {
	float facing = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.7);
	float height_fade = smoothstep(0.0, 0.035, UV.y) * (1.0 - smoothstep(0.88, 1.0, UV.y));
	float energy = 0.88 + 0.12 * sin(UV.y * 21.0 - TIME * 2.3);
	ALBEDO = beam_color.rgb * energy;
	EMISSION = beam_color.rgb * 0.8;
	ALPHA = beam_color.a * facing * height_fade;
}
