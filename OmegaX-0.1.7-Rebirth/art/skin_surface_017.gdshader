shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Rebirth 0.1.7: superfície dos personagens. Cor por vértice (linear),
// rugosidade/metal no UV. Sombreamento suave estilo cartoon de battle royale:
// luz "envolvente" com um degrau leve, contorno de luz e brilho largo.
uniform float wrap = 0.42;
uniform float band_strength = 0.16;
uniform float rim_strength = 0.22;
uniform vec3 shadow_tint : source_color = vec3(0.78, 0.80, 1.0);
uniform vec3 rim_fill : source_color = vec3(0.26, 0.28, 0.38);
uniform vec3 ambient_floor : source_color = vec3(0.11, 0.11, 0.14);

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ALBEDO = COLOR.rgb;
	ROUGHNESS = clamp(UV.x, 0.35, 1.0);
	// O glTF grava V invertido (v = 1 - v_blender): metal 0 chega como 1.0.
	METALLIC = clamp(1.0 - UV.y, 0.0, 0.6);
	SPECULAR = mix(0.35, 0.03, smoothstep(0.3, 0.72, ROUGHNESS));
	// Contorno independente da luz: tecidos escuros continuam legíveis de costas/na sombra.
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float dark = 1.0 - smoothstep(0.0, 0.22, max(ALBEDO.r, max(ALBEDO.g, ALBEDO.b)));
	EMISSION = rim_fill * edge * (0.45 + ALBEDO) + ambient_floor * dark;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrapped = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	float soft = smoothstep(0.0, 1.0, wrapped);
	float band = smoothstep(0.42, 0.52, wrapped);
	float shade = mix(soft, band, band_strength);
	vec3 tint = mix(shadow_tint, vec3(1.0), shade);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * shade * tint * 0.92;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * fres * rim_strength * (0.05 + ALBEDO) * smoothstep(-0.2, 0.4, ndl);
	vec3 halfway = normalize(LIGHT + VIEW);
	float rough = clamp(ROUGHNESS, 0.35, 1.0);
	float power = mix(64.0, 6.0, rough);
	float spec = pow(max(dot(NORMAL, halfway), 0.0), power) * (1.0 - rough) * (1.0 - rough) * (1.0 - rough) * 1.6;
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * spec * smoothstep(0.0, 0.2, ndl);
}
