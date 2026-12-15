shader_type spatial;
// 0.2.1: aura roxa de cura. mode 0 = brilho em volta da copa (borda da esfera);
// mode 1 = cortina de luz no raio de cura (sobe do chão e some no alto).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 aura_color : source_color = vec4(0.70, 0.30, 1.0, 1.0);
uniform float strength = 0.5;
uniform int mode = 0;
void fragment() {
	float pulse = 0.78 + 0.22 * sin(TIME * 1.6);
	float a = 0.0;
	if (mode == 0) {
		// Brilho suave: mais forte no meio, some na borda (sem contorno de bolha).
		float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
		a = pow(facing, 1.8);
	} else {
		float rise = 1.0 - smoothstep(0.0, 1.0, UV.y);
		float bottom = smoothstep(0.0, 0.08, UV.y);
		float stripes = 0.55 + 0.45 * sin(UV.x * 6.2831 * 24.0 + UV.y * 9.0 - TIME * 2.4);
		a = rise * rise * bottom * stripes;
	}
	ALBEDO = aura_color.rgb * strength * pulse * a;
}
