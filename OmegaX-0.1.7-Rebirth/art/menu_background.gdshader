shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec2 uv = UV;
	vec3 bottom = vec3(0.012, 0.027, 0.072);
	vec3 top = vec3(0.035, 0.16, 0.33);
	vec3 color = mix(bottom, top, 1.0 - uv.y);
	float glow = exp(-length((uv - vec2(0.78, 0.22)) * vec2(1.1, 1.7)) * 3.5);
	color += vec3(0.03, 0.12, 0.19) * glow;
	float stripe = smoothstep(0.94, 0.98, fract((uv.x + uv.y * 0.55) * 16.0));
	color += vec3(0.013, 0.023, 0.040) * stripe;
	float vignette = smoothstep(0.18, 0.85, distance(uv, vec2(0.5)));
	color *= 1.0 - vignette * 0.35;
	COLOR = vec4(color, 1.0);
}
