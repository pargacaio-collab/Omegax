shader_type canvas_item;
render_mode unshaded;

uniform float victory = 1.0;
uniform float banner_mode = 0.0;
uniform float aspect_ratio = 1.77778;
uniform float intro = 1.0;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(aspect_ratio, 1.0);
	float radius = length(p);
	float diagonal = min(abs(p.y - p.x * 0.64), abs(p.y + p.x * 0.64));
	float big_x = (1.0 - smoothstep(0.08, 0.12, diagonal)) * (1.0 - smoothstep(0.55, 0.9, radius));
	float x_edge = exp(-abs(diagonal - 0.10) * 130.0);
	float glow = exp(-radius * 2.5);
	vec3 color = vec3(0.019, 0.008, 0.045) + vec3(0.055, 0.009, 0.10) * glow;
	color += victory * (big_x * vec3(0.10, 0.022, 0.19) + x_edge * vec3(0.045, 0.008, 0.08));
	float alpha = 0.91;
	if (banner_mode > 0.5) {
		float pulse = 0.96 + 0.04 * sin(TIME * 1.45);
		vec2 q = abs(p) - vec2(aspect_ratio * 0.5 - 0.10, 0.40);
		float rounded_distance = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.10;
		alpha = 1.0 - smoothstep(-0.003, 0.003, rounded_distance);
		float edge = 1.0 - smoothstep(0.003, 0.011, abs(rounded_distance));
		float core = exp(-length(p * vec2(0.65, 1.0)) * 2.6);
		color = vec3(0.055, 0.012, 0.115) + victory * core * vec3(0.075, 0.017, 0.125) * pulse;
		color += edge * vec3(0.35, 0.105, 0.58);
		color += victory * pow(1.0 - intro, 3.0) * core * vec3(0.16, 0.055, 0.24);
	}
	COLOR = vec4(color, alpha);
}
