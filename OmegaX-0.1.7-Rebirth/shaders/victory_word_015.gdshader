shader_type canvas_item;
render_mode unshaded;

uniform vec2 mark_size = vec2(1000.0, 200.0);
uniform float intro = 1.0;
varying vec2 mark_position;

void vertex() {
	// Canvas coordinates cover the entire authored word, never a glyph atlas cell.
	mark_position = VERTEX / max(mark_size, vec2(1.0));
}
void fragment() {
	vec4 source = texture(TEXTURE, UV) * COLOR;
	float y = clamp(mark_position.y, 0.0, 1.0);
	vec3 upper = vec3(0.96, 0.82, 1.0);
	vec3 middle = vec3(0.76, 0.29, 1.0);
	vec3 lower = vec3(0.39, 0.075, 0.86);
	vec3 pigment = mix(upper, middle, smoothstep(0.12, 0.52, y));
	pigment = mix(pigment, lower, smoothstep(0.50, 0.95, y));
	float bevel = exp(-abs(y - 0.28) * 95.0) * 0.22;
	// One soft diagonal sweep every four seconds, with a long quiet interval.
	float sweep = mod(TIME * 0.25 + 0.18, 1.0) * 2.6 - 0.8;
	float gleam = pow(max(0.0, 1.0 - abs(mark_position.x + y * 0.24 - sweep) / 0.13), 3.0);
	float impact = (1.0 - smoothstep(0.0, 0.80, intro)) * 0.32;
	pigment += vec3(bevel) + gleam * vec3(0.50, 0.46, 0.58) + impact;
	COLOR = vec4(pigment, source.a);
}
