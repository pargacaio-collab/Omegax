shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Superfície dos personagens. Cor por vértice (linear), rugosidade/metal no UV.
// Sombreamento suave estilo cartoon: luz "envolvente" com um degrau leve e brilho largo.
// 0.1.9: mesma escala de energia do resto do mundo (difuso / PI, como o Lambert do Godot);
// sem emissão própria (o personagem não "acende" à noite); faces internas (dentro do cabelo,
// mangas, golas) recebem só uma fração da luz, como uma oclusão, em vez de luz de face externa.
uniform float wrap = 0.35;
uniform float band_strength = 0.16;
uniform float rim_strength = 0.12;
uniform float inner_face_light = 0.32;
uniform float backlight_strength = 0.9;
uniform float light_floor = 0.34;
uniform vec3 shadow_tint : source_color = vec3(0.80, 0.82, 1.0);
// Câmera colada no personagem (paredes): dithering ordenado, sem passe transparente.
instance uniform float close_fade = 0.0;

varying float inner_face;

void fragment() {
	if (close_fade > 0.001) {
		ivec2 cell = ivec2(FRAGCOORD.xy) % 4;
		int index = cell.x + cell.y * 4;
		float bayer[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
		if ((bayer[index] + 0.5) / 16.0 < close_fade) {
			discard;
		}
	}
	inner_face = FRONT_FACING ? 0.0 : 1.0;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// Face interna: cor escurecida também para a luz ambiente (o ambiente usa ALBEDO).
	// Preto puro (0A0A10) vira um "buraco" sem volume: o tecido escuro fica em grafite, ainda
	// dependente da luz (não brilha no escuro).
	vec3 base = max(COLOR.rgb, vec3(0.045, 0.045, 0.052));
	ALBEDO = base * mix(1.0, inner_face_light, inner_face);
	ROUGHNESS = clamp(UV.x, 0.35, 1.0);
	// O glTF grava V invertido (v = 1 - v_blender): metal 0 chega como 1.0.
	METALLIC = clamp(1.0 - UV.y, 0.0, 0.6);
	SPECULAR = mix(0.35, 0.03, smoothstep(0.3, 0.72, ROUGHNESS)) * (1.0 - inner_face);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrapped = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	float soft = smoothstep(0.0, 1.0, wrapped);
	float band = smoothstep(0.42, 0.52, wrapped);
	// Piso de luz (como a 0.1.6): a cena quase não tem luz ambiente (terreno e grama fazem o próprio
	// preenchimento), então o lado sem sol recebe uma fração da luz do sol, que cai junto à noite.
	float shade = mix(light_floor, 1.0, mix(soft, band, band_strength));
	vec3 tint = mix(shadow_tint, vec3(1.0), shade);
	float facing = mix(1.0, inner_face_light, inner_face);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * shade * tint * facing / PI;
	// Contorno de luz só do lado iluminado e proporcional à luz da cena (some à noite com ela).
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * fres * rim_strength * (0.08 + ALBEDO) * smoothstep(0.0, 0.5, ndl) * (1.0 - inner_face) / PI;
	// Contraluz: com o sol atrás do personagem (de frente para a câmera), a borda acende como uma
	// luz de recorte real. Escala com a luz da cena: forte de dia, quase nada à noite.
	float backlit = clamp(dot(LIGHT, -VIEW), 0.0, 1.0);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * edge * backlit * backlight_strength * (0.22 + ALBEDO) * (1.0 - inner_face) / PI;
	vec3 halfway = normalize(LIGHT + VIEW);
	float rough = clamp(ROUGHNESS, 0.35, 1.0);
	float power = mix(64.0, 6.0, rough);
	float spec = pow(max(dot(NORMAL, halfway), 0.0), power) * (1.0 - rough) * (1.0 - rough) * (1.0 - rough) * 0.5;
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * spec * smoothstep(0.0, 0.2, ndl) * (1.0 - inner_face);
}
