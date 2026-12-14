// 0.2.1: envelopes novos (do zero). Entrada: ponto local da peça (m) e padrão.
// 0 Magma Fendido: basalto com rachaduras que brilham.
// 1 Glacial Digital: camuflagem em pixels de três tons.
// 2 Galáxia X: nebulosa em espiral com estrelas.
float wrap_hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float wrap_cells(vec3 p) {
	// Distância à borda da célula (Voronoi simples): rachaduras finas.
	vec3 cell = floor(p);
	float first = 9.0;
	float second = 9.0;
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		vec3 o = vec3(float(x), float(y), float(z));
		vec3 seed = cell + o + vec3(wrap_hash(cell + o), wrap_hash(cell + o + 3.1), wrap_hash(cell + o + 7.7));
		float d = length(seed - p);
		if (d < first) { second = first; first = d; } else if (d < second) { second = d; }
	}
	return second - first;
}

// rgb = cor final; a = intensidade de brilho (emissão)
vec4 wrap_pattern(vec3 local_point, int pattern, vec3 base, vec3 accent) {
	if (pattern == 0) {
		float edge = wrap_cells(local_point * 22.0);
		float crack = 1.0 - smoothstep(0.03, 0.12, edge);
		float speck = step(0.93, wrap_hash(floor(local_point * 70.0)));
		vec3 rock = base * (0.85 + 0.25 * speck);
		return vec4(mix(rock, accent, crack), crack * 0.9);
	} else if (pattern == 1) {
		vec3 cell = floor(local_point * vec3(30.0, 30.0, 18.0));
		float h = wrap_hash(cell);
		float big = wrap_hash(floor(local_point * vec3(12.0, 12.0, 7.0)) + 4.0);
		float tone = h * 0.35 + big * 0.65;
		vec3 mid = mix(base, accent, 0.45);
		vec3 color = tone < 0.42 ? base : (tone < 0.72 ? mid : accent);
		return vec4(color, 0.0);
	}
	vec3 p = local_point * 14.0;
	float swirl = sin(p.z * 0.9 + sin(p.y * 1.7 + p.x * 1.3) * 2.2) * 0.5 + 0.5;
	vec3 color = mix(base, accent, smoothstep(0.35, 0.95, swirl) * 0.8);
	float star = step(0.985, wrap_hash(floor(local_point * 120.0)));
	color = mix(color, vec3(1.0), star);
	return vec4(color, star * 1.4 + smoothstep(0.8, 1.0, swirl) * 0.25);
}
