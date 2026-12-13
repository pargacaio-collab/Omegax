shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

// Doze fragmentos conservam a mesma animação; o lote inteiro usa uma chamada.
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform bool death_effect = false;
uniform vec4 effect_color : source_color = vec4(0.38, 0.88, 1.0, 0.9);

mat3 rotation_xyz(vec3 angle) {
	vec3 c = cos(angle);
	vec3 s = sin(angle);
	mat3 rx = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c.x, s.x), vec3(0.0, -s.x, c.x));
	mat3 ry = mat3(vec3(c.y, 0.0, -s.y), vec3(0.0, 1.0, 0.0), vec3(s.y, 0.0, c.y));
	mat3 rz = mat3(vec3(c.z, s.z, 0.0), vec3(-s.z, c.z, 0.0), vec3(0.0, 0.0, 1.0));
	return ry * rx * rz;
}

void vertex() {
	float piece = INSTANCE_CUSTOM.r * 11.0;
	float angle = piece * 6.28318530718 / 12.0 + progress * 1.8;
	float radius = death_effect ? (0.15 + progress * 0.6) : (0.7 - progress * 0.4);
	vec3 offset = vec3(cos(angle) * radius, 0.2 + mod(piece * 0.17 + progress * 2.2, 2.0), sin(angle) * radius);
	VERTEX = rotation_xyz(vec3(progress * 3.0, angle, progress * 2.0)) * VERTEX * (1.0 - progress * 0.75) + offset;
}

void fragment() {
	ALBEDO = effect_color.rgb;
	ALPHA = effect_color.a * (1.0 - progress);
}
