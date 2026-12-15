shader_type spatial;
// 0.2.1: cachos de flores de luz da árvore de cura. UV.y = 0 no galho, 1 na ponta
// (balança mais na ponta); UV.x = fase de cada cacho. Brilho próprio (não depende do sol).
render_mode cull_disabled, shadows_disabled;
uniform float burning = 0.0;
void vertex() {
	float hang = UV.y * UV.y;
	float phase = UV.x * 6.2831;
	VERTEX.x += sin(TIME * 1.15 + phase) * 0.16 * hang;
	VERTEX.z += cos(TIME * 0.9 + phase * 1.3) * 0.12 * hang;
}
void fragment() {
	float pulse = 0.82 + 0.18 * sin(TIME * 2.1 + UV.x * 6.2831 + UV.y * 4.0);
	vec3 glow = mix(COLOR.rgb, vec3(1.0, 0.45, 0.05), burning);
	ALBEDO = glow * 0.55;
	EMISSION = glow * (0.95 * pulse);
	ROUGHNESS = 0.6;
}
