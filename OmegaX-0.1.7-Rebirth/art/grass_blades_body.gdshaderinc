// Corpo compartilhado de grass_blades (0.1.9). OMEGA_LITE = gráfico Mínimo.

// 0.1.9: a cor da touceira nasce da mesma paleta e do mesmo ruído do chão
// (grass_ground.gdshader), calculada uma vez por vértice. A raiz some no
// terreno, a ponta clareia, e manchas secas/quentes seguem as do chão.
uniform sampler2D blade_detail : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_fbm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float arrival_visibility : hint_range(0.0, 1.0) = 1.0;
uniform vec3 grass_center = vec3(0.0);
uniform float fade_start = 12.0;
uniform float fade_end = 16.0;
uniform float wind_strength : hint_range(0.0, 0.2) = 0.055;
uniform float quality_level : hint_range(0.0, 3.0) = 1.0;
uniform vec2 wind_direction = vec2(0.88, 0.48);
uniform float macro_size = 48.0;
uniform vec4 grass_light : source_color = vec4(0.36, 0.60, 0.17, 1.0);
uniform vec4 grass_dark : source_color = vec4(0.16, 0.40, 0.12, 1.0);
uniform vec4 grass_warm : source_color = vec4(0.52, 0.60, 0.20, 1.0);
uniform vec4 tip_tint : source_color = vec4(0.80, 0.90, 0.42, 1.0);

varying vec3 ground_tone;
varying float tip_amount;
varying float dryness;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	// 0.1.9: na chegada do céu a grama cresce do centro para fora (sem surgir
	// toda de uma vez); com arrival_visibility = 1 é idêntico ao alcance normal.
	float reach = max(arrival_visibility, 0.001);
	float coverage = (1.0 - smoothstep(fade_start * reach, fade_end * reach, distance(origin.xz, grass_center.xz))) * smoothstep(0.0, 0.25, arrival_visibility);
	float broad_wave = sin(TIME * 1.15 + dot(origin.xz, vec2(0.067, 0.045)));
	float flutter = sin(TIME * 3.3 + INSTANCE_CUSTOM.y * 6.28318 + VERTEX.x * 9.0);
	tip_amount = UV.y;
	// Mesma fórmula de cor do chão (large/medium), lida no centro do tufo.
	float large = textureLod(noise_fbm, origin.xz / macro_size / 32.0, 0.0).r;
	float medium = textureLod(noise_fbm, (origin.xz / 14.0 + 3.7) / 32.0, 0.0).g;
	vec3 tone = mix(grass_dark.rgb, grass_light.rgb, smoothstep(0.28, 0.72, large));
	dryness = smoothstep(0.62, 0.86, medium) * 0.55;
	ground_tone = mix(tone, grass_warm.rgb, dryness) * mix(0.90, 1.10, INSTANCE_CUSTOM.x);
	VERTEX *= coverage;
	// Rajadas: a onda larga percorre o campo; o tremor muda por lâmina.
	VERTEX.xz += wind_direction * (broad_wave + flutter * 0.25) * wind_strength * UV.y * UV.y * coverage;
}

void fragment() {
	// Faces da grama compartilham uma normal "para cima", inclusive o verso da
	// lâmina: evita pontilhado preto no GLES ao ver a parte de trás do tufo.
	vec3 up_normal = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 facing_normal = NORMAL * (dot(NORMAL, up_normal) < 0.0 ? -1.0 : 1.0);
	NORMAL = normalize(mix(facing_normal, up_normal, 0.55));
#ifdef OMEGA_LITE
	float veins = 1.0;
#else
	float veins = mix(1.0, dot(texture(blade_detail, UV).rgb, vec3(0.333)) * 1.6, 0.35);
#endif
	// Raiz um pouco mais escura que o chão (oclusão), ponta clara e quente.
	vec3 root = ground_tone * 0.72;
	vec3 tip = mix(ground_tone * 1.22, tip_tint.rgb, 0.12 + dryness * 0.45);
	ALBEDO = mix(root, tip, smoothstep(0.0, 1.0, tip_amount)) * veins;
	ROUGHNESS = quality_level >= 1.5 ? 0.80 : 0.95;
	SPECULAR = quality_level >= 1.5 ? 0.22 : 0.08;
	BACKLIGHT = ALBEDO * (0.10 + tip_amount * 0.22);
}
