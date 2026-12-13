shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.3, 0.1, 0.5, 1.0);
uniform vec4 accent_color : source_color = vec4(0.8, 0.2, 1.0, 1.0);
uniform int pattern = 0;
varying vec3 local_point;

void vertex() {
	local_point = VERTEX;
}

void fragment() {
	vec3 p = local_point * 26.0;
	float stripe = step(0.75, fract(p.z + p.y * 0.55));
	if (pattern == 1) {
		stripe = step(0.52, fract(p.z * 0.53 + floor(p.y * 0.8) * 0.27));
	} else if (pattern == 2) {
		stripe = smoothstep(0.65, 0.90, sin(p.z * 0.75 + sin(p.x + p.y) * 1.6) * 0.5 + 0.5);
	}
	ALBEDO = mix(base_color.rgb, accent_color.rgb, stripe * 0.88);
	ROUGHNESS = 0.47;
	METALLIC = 0.24;
	if (pattern == 2) {
		EMISSION = accent_color.rgb * stripe * 0.13;
	}
}
