shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Omega X 0.1.7 Rebirth — oceano cartoon de BR: turquesa raso junto à praia,
// azul profundo ao largo, faixas de espuma animadas e brilho de fresnel.
// Sem leitura de tela/profundidade (OpenGL Compatibility, mobile).
uniform float daylight = 1.0;
uniform vec3 sun_direction = vec3(0.3, 0.7, 0.4);
uniform vec4 shallow_color : source_color = vec4(0.22, 0.80, 0.82, 1.0);
uniform vec4 mid_color : source_color = vec4(0.07, 0.52, 0.78, 1.0);
uniform vec4 deep_color : source_color = vec4(0.04, 0.27, 0.62, 1.0);
uniform vec4 night_color : source_color = vec4(0.02, 0.05, 0.13, 1.0);
varying vec3 world_point;
void vertex() { world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
#include "res://art/coastline_mask_014.gdshaderinc"

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = world_point.xz;
	float coast = 1000.0;
	if (length(p) < 420.0) coast = omega_coast_distance(p);
	// Praia e oceano nunca disputam o mesmo fragmento de profundidade.
	if (coast < 0.0) discard;
	float t = TIME;
	// Ondas: duas direções largas + ruído animado para as normais.
	vec2 flow = p * 0.06 + vec2(t * 0.05, t * 0.035);
	float n1 = vnoise(flow * 3.0);
	float n2 = vnoise(flow * 5.3 - vec2(t * 0.08, 0.0));
	float wx = sin(p.x * 0.12 + t * 0.8) * 0.04 + (n1 - 0.5) * 0.10;
	float wz = cos(p.y * 0.15 - t * 0.65) * 0.035 + (n2 - 0.5) * 0.10;
	NORMAL = normalize((VIEW_MATRIX * vec4(wx, 1.0, wz, 0.0)).xyz);
	// Cor por distância da costa: turquesa → azul → azul profundo.
	float shallow = 1.0 - smoothstep(0.0, 22.0, coast);
	float mid = 1.0 - smoothstep(18.0, 90.0, coast);
	vec3 day = mix(deep_color.rgb, mid_color.rgb, mid);
	day = mix(day, shallow_color.rgb, shallow * (0.75 + 0.25 * n1));
	vec3 water = mix(night_color.rgb, day, daylight);
	// Espuma: linha de arrebentação + segunda faixa que avança e recua.
	float foam = 0.0;
	if (coast < 9.0) {
		float wobble = sin(p.x * 0.09 + p.y * 0.11 + t * 0.65) * 0.55 + (n2 - 0.5) * 0.8;
		float line1 = 1.0 - smoothstep(0.10, 1.10, abs(coast - 1.2 - wobble));
		float pulse = fract(t * 0.12 + n1 * 0.3);
		float line2 = (1.0 - smoothstep(0.10, 0.70, abs(coast - 2.0 - pulse * 6.0 - wobble))) * (1.0 - pulse);
		foam = max(line1, line2 * 0.75) * smoothstep(0.25, 0.55, vnoise(p * 0.8 + t * 0.2) + 0.25);
	}
	// Fresnel: o horizonte fica mais claro, como nos BRs cartoon.
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	vec3 horizon = mix(vec3(0.03, 0.06, 0.14), vec3(0.62, 0.84, 1.0), daylight);
	water = mix(water, horizon, fresnel * 0.55);
	ALBEDO = mix(water, vec3(0.96, 0.99, 1.0), foam * 0.85 * mix(0.35, 1.0, daylight));
	ROUGHNESS = mix(0.18, 0.6, foam);
	METALLIC = 0.0;
	SPECULAR = 0.55;
	EMISSION = water * 0.12 * daylight;
}
