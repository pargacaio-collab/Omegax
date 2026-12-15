shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Sombra de contato estática: um quad, sem textura nem shadow map.
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	ALBEDO = vec3(0.15, 0.19, 0.20);
	ALPHA = (1.0 - smoothstep(0.08, 1.0, dot(p, p))) * 0.18;
}
