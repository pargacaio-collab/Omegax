shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * 0.35;
	ALPHA = COLOR.a * (0.68 + 0.18 * sin(TIME * 2.4 + VERTEX.x * 2.0));
}
