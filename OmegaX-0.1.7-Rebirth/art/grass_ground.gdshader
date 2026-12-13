shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Omega X 0.1.7 Rebirth — terreno estilizado de battle royale cartoon.
// Grama viva com manchas quentes/frias, trilhas de terra, rocha cinza com
// estratos e topo verde, praia clara. Mesmos uniforms da 0.1.6: o terreno, a
// colisão, a navegação e os mapas pré-calculados não mudam.
uniform sampler2D grass_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float quality_level : hint_range(0.0, 3.0) = 1.0;
uniform float tile_size : hint_range(2.0, 16.0) = 6.0;
uniform float macro_size : hint_range(16.0, 128.0) = 58.0;
uniform vec2 world_offset = vec2(0.0);
uniform vec4 cliff_color : source_color = vec4(0.72, 0.67, 0.52, 1.0);
uniform vec3 sun_direction = vec3(0.4, 0.7, 0.4);
uniform float daylight = 1.0;
// Paleta (sRGB) — ajustável no inspetor.
uniform vec4 grass_light : source_color = vec4(0.36, 0.60, 0.17, 1.0);
uniform vec4 grass_dark : source_color = vec4(0.16, 0.40, 0.12, 1.0);
uniform vec4 grass_warm : source_color = vec4(0.52, 0.60, 0.20, 1.0);
uniform vec4 dirt_color : source_color = vec4(0.62, 0.47, 0.30, 1.0);
uniform vec4 rock_light : source_color = vec4(0.56, 0.55, 0.53, 1.0);
uniform vec4 rock_dark : source_color = vec4(0.30, 0.31, 0.34, 1.0);
uniform vec4 sand_color : source_color = vec4(0.93, 0.84, 0.60, 1.0);
uniform vec4 wet_sand_color : source_color = vec4(0.72, 0.62, 0.42, 1.0);
varying vec2 world_xz;
varying float world_height;
varying float slope;
varying vec3 ground_world_normal;

void vertex() {
	vec3 world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_xz = world_at.xz + world_offset;
	world_height = world_at.y;
	ground_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	slope = 1.0 - ground_world_normal.y;
}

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
float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.07 + 17.1) * 0.28 + vnoise(p * 4.13 - 9.3) * 0.17;
}

void fragment() {
	// A borda submersa da malha continua física, mas o mar é o único dono
	// visual fora da costa. Não há duas superfícies quase coplanares ali.
	if (dot(world_xz, world_xz) > 235.0 * 235.0 && omega_coast_distance(world_xz) >= 0.0) discard;
	vec2 base_uv = world_xz / tile_size;
	// A textura original vira apenas detalhe de luminância: a cor vem da paleta.
	vec3 tex = texture(grass_texture, base_uv).rgb;
	float detail = clamp(dot(tex, vec3(0.30, 0.59, 0.11)) * 2.2, 0.55, 1.35);
	float large = fbm(world_xz / macro_size);
	float medium = fbm(world_xz / 14.0 + 3.7);
	vec3 grass = mix(grass_dark.rgb, grass_light.rgb, smoothstep(0.28, 0.72, large));
	grass = mix(grass, grass_warm.rgb, smoothstep(0.62, 0.86, medium) * 0.55);
	grass *= mix(0.88, 1.08, detail - 0.45);
	// Manchas de terra batida nas áreas planas (clareiras e trilhas naturais).
	float dirt_noise = fbm(world_xz / 22.0 - 11.0);
	float dirt = smoothstep(0.68, 0.80, dirt_noise) * (1.0 - smoothstep(0.08, 0.2, slope));
	vec3 ground = mix(grass, dirt_color.rgb * mix(0.9, 1.08, detail - 0.4), dirt * 0.85);
	// Rocha: encostas íngremes. Estratos horizontais e ruído quebram o cone liso
	// das montanhas; o topo plano das montanhas continua gramado.
	float ridge = fbm(vec2(world_xz.x + world_xz.y, world_height * 3.0) / 9.0);
	float rock_amount = smoothstep(0.30 + ridge * 0.10, 0.42 + ridge * 0.12, slope);
	// Encostas médias recebem afloramentos esparsos em vez de rocha contínua.
	rock_amount = max(rock_amount, smoothstep(0.60, 0.74, fbm(world_xz / 13.0 + world_height * 0.04)) * smoothstep(0.10, 0.20, slope));
	rock_amount = max(rock_amount, smoothstep(44.0, 58.0, world_height) * smoothstep(0.12, 0.22, slope) * 0.8);
	// Encostas gramadas mais escuras e frias que o vale dão volume às montanhas.
	ground *= mix(1.0, 0.82, smoothstep(0.06, 0.25, slope));
	vec2 rock_uv = world_xz / 7.5;
	vec2 rock_uv_dx = dFdx(rock_uv);
	vec2 rock_uv_dy = dFdy(rock_uv);
	vec2 strata_uv = rock_uv + vec2(world_height * 0.013);
	vec3 albedo = ground;
	if (rock_amount > 0.0) {
		vec3 rock_tex = textureGrad(rock_texture, strata_uv, dFdx(strata_uv), dFdy(strata_uv)).rgb;
		float rock_lum = dot(rock_tex, vec3(0.33));
		float band = fract(world_height / 4.4 + fbm(world_xz / 18.0) * 1.6);
		float strata = smoothstep(0.0, 0.18, band) * (1.0 - smoothstep(0.82, 1.0, band));
		vec3 rock = mix(rock_dark.rgb, rock_light.rgb, clamp(rock_lum * 1.4 * (0.75 + strata * 0.35), 0.0, 1.0));
		// Fendas escuras entre camadas dão leitura de "penhasco" a distância.
		rock *= mix(0.84, 1.0, strata);
		albedo = mix(ground, rock, rock_amount);
	}
	// Praia: areia clara e areia molhada junto da água.
	float shore = smoothstep(220.0, 248.0, length(world_xz)) * (1.0 - smoothstep(-0.8, 3.2, world_height));
	vec3 sand = mix(wet_sand_color.rgb, sand_color.rgb, clamp((world_height + 1.5) / 3.0, 0.0, 1.0)) * (0.94 + detail * 0.06);
	albedo = mix(albedo, sand, shore);
	// Margens de rio/lago: faixa úmida mais escura.
	float bank = (1.0 - smoothstep(5.2, 5.9, world_height)) * (1.0 - shore) * (1.0 - rock_amount);
	albedo = mix(albedo, albedo * vec3(0.72, 0.78, 0.70), bank * 0.6);
	ALBEDO = albedo;
	ROUGHNESS = mix(0.96, 0.86, rock_amount);
	SPECULAR = 0.12;
	if (quality_level >= 1.5) {
		vec3 detail_normal = texture(ground_normal, base_uv).rgb;
		if (rock_amount > 0.0) detail_normal = mix(detail_normal, textureGrad(rock_normal, rock_uv, rock_uv_dx, rock_uv_dy).rgb, rock_amount);
		detail_normal = detail_normal * 2.0 - 1.0;
		vec3 bumped = normalize(ground_world_normal + vec3(detail_normal.x, 0.0, detail_normal.y) * mix(0.12, 0.38, rock_amount));
		NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);
	}
}
