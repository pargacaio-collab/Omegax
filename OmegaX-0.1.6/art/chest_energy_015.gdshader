shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform bool energy_ring = false;
void vertex() {
	// Each instance keeps its own world translation/scale and faces the viewer.
	float sx = length(MODELVIEW_MATRIX[0].xyz);
	float sy = length(MODELVIEW_MATRIX[1].xyz);
	float sz = length(MODELVIEW_MATRIX[2].xyz);
	MODELVIEW_MATRIX = mat4(vec4(sx,0.0,0.0,0.0),vec4(0.0,sy,0.0,0.0),vec4(0.0,0.0,sz,0.0),MODELVIEW_MATRIX[3]);
}
void fragment() {
	float radius = length(UV * 2.0 - 1.0);
	float soft = pow(max(0.0, 1.0 - radius), 2.2);
	float ring = (1.0 - smoothstep(0.045, 0.15, abs(radius - 0.72))) * (1.0 - smoothstep(0.8, 1.0, radius));
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * 0.45;
	ALPHA = COLOR.a * (energy_ring ? ring : soft);
}
