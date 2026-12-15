shader_type canvas_item;
render_mode unshaded;
// 0.2.2: efeito novo de "dentro da tempestade" (substitui a chuva roxa antiga).
// Bordas de energia roxa girando devagar, faixas de vento cruzando a tela, um leve
// tom violeta no centro e clarões curtos de vez em quando. Barato: 3 oitavas de
// ruído por pixel, sem texturas.

uniform float exposure : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.55;
	for (int i = 0; i < 3; i++) {
		value += noise(p) * amplitude;
		p = p * 2.03 + vec2(13.1, 7.7);
		amplitude *= 0.5;
	}
	return value;
}

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float aspect = SCREEN_PIXEL_SIZE.y / max(SCREEN_PIXEL_SIZE.x, 1e-6);
	centered.x *= aspect;
	float radius = length(centered);
	float angle = atan(centered.y, centered.x);
	float t = TIME;
	// Energia girando nas bordas (coordenadas polares deslizando no tempo).
	vec2 swirl = vec2(angle * 1.6 + t * 0.35, radius * 5.0 - t * 0.6);
	float clouds = fbm(swirl * 1.4 + fbm(swirl * 0.8 - t * 0.12) * 1.3);
	float edge = smoothstep(0.30, 0.78, radius);
	float energy = smoothstep(0.38, 0.80, clouds) * edge;
	// Riscos de vento finos e rápidos cruzando a tela na diagonal.
	float rows = 70.0;
	float lane = UV.y * rows + UV.x * 6.0;
	float row = floor(lane);
	float profile = 1.0 - smoothstep(0.0, 0.5, abs(fract(lane) - 0.5) * 2.0 - 0.5);
	float speed = 1.2 + hash(vec2(row, 1.7)) * 1.4;
	float along = UV.x * 2.2 - t * speed + hash(vec2(row, 9.1)) * 7.0;
	float dash = smoothstep(0.82, 0.97, noise(vec2(along * 2.5, row * 1.37)));
	float streak = dash * profile * step(0.55, hash(vec2(row, 4.2))) * (0.3 + 0.7 * edge);
	// Clarões curtos (cerca de um a cada 3–4 s), mais fortes nas bordas.
	float beat = floor(t * 0.29);
	float flash_time = fract(t * 0.29);
	float flash = step(0.55, hash(vec2(beat, 3.0))) * exp(-flash_time * 18.0) * (0.25 + 0.75 * edge);
	// Pulsação lenta do tom geral.
	float pulse = 0.5 + 0.5 * sin(t * 1.7);
	vec3 deep = vec3(0.22, 0.05, 0.40);
	vec3 bright = vec3(0.78, 0.45, 1.0);
	vec3 color = mix(deep, bright, clamp(energy * 1.2 + streak * 0.6 + flash, 0.0, 1.0));
	float alpha = 0.12 + 0.05 * pulse;          // véu violeta no centro
	alpha += edge * 0.30;                        // bordas fechando em roxo
	alpha += energy * 0.45 + streak * 0.22 + flash * 0.30;
	COLOR = vec4(color, clamp(alpha, 0.0, 0.85) * exposure);
}
