shader_type canvas_item;
render_mode unshaded;

uniform float exposure : hint_range(0.0, 1.0) = 0.0;

float rain_streak(vec2 uv, float columns, float speed, float offset) {
	vec2 p = vec2((uv.x + uv.y * 0.12) * columns, uv.y * 4.5);
	float column = floor(p.x);
	float seed = fract(sin(column * 127.1 + offset) * 43758.5453);
	float drop = fract(p.y + TIME * speed + seed * 13.0);
	float width = 1.0 - smoothstep(0.025, 0.085, abs(fract(p.x) - 0.5));
	float tail = smoothstep(0.0, 0.035, drop) * (1.0 - smoothstep(0.08, 0.28, drop));
	return width * tail * step(0.42, seed);
}

void fragment() {
	float edge = smoothstep(0.25, 0.75, distance(UV, vec2(0.5)));
	float rain = rain_streak(UV, 88.0, 2.2, 1.0) + rain_streak(UV, 137.0, 3.1, 41.0) * 0.45;
	float haze = 0.045 + edge * 0.11;
	vec3 violet = mix(vec3(0.29, 0.08, 0.47), vec3(0.69, 0.43, 0.95), clamp(rain, 0.0, 1.0));
	COLOR = vec4(violet, (haze + rain * 0.22) * exposure);
}
