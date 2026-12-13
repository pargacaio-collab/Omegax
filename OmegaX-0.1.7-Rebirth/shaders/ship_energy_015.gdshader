shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform vec4 energy_color : source_color = vec4(0.56, 0.17, 1.0, 1.0);
uniform float phase = 0.0;

// Fixed crossed ribbons; only the energy density travels away from the nozzle.
// Soft boundaries are analytic, so this never reads as an opaque polygon cone.
void fragment() {
	float travel = clamp(UV.y, 0.0, 1.0);
	float across = abs(UV.x * 2.0 - 1.0);
	float flow = TIME * 3.4 + phase;
	float wave = sin(travel * 23.0 - flow * 3.0) * 0.035;
	float width = mix(0.64, 0.045, pow(travel, 0.72)) + wave * travel;
	float soft_edge = 1.0 - smoothstep(width * 0.22, width, across);
	float inner = 1.0 - smoothstep(width * 0.03, width * 0.27, across);
	float current = 0.78 + sin(travel * 35.0 - flow * 7.0) * 0.12;
	float ends = (1.0 - smoothstep(0.70, 1.0, travel)) * smoothstep(0.0, 0.028, travel);
	float density = soft_edge * ends * current * (0.72 - travel * 0.30);
	ALBEDO = mix(energy_color.rgb, vec3(0.79, 0.43, 1.0), inner * (1.0 - travel) * 0.42);
	EMISSION = ALBEDO * 0.4;
	ALPHA = density * 0.58;
}
