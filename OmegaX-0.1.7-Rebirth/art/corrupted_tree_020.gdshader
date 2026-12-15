shader_type spatial;
// 0.2.0: árvores místicas corrompidas (tools/rebirth/build_corrupted_trees_020.py).
// UV.x: 0 madeira / 0.5 brilho / 1 folhagem. UV.y: altura. UV2: textura.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D bark_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D foliage_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float quality_level : hint_range(0.0, 3.0) = 1.0;
uniform float wind_strength : hint_range(0.0, 0.4) = 0.10;
uniform vec2 wind_direction = vec2(0.88, 0.48);
uniform vec4 trunk_base : source_color = vec4(0.10, 0.07, 0.12, 1.0);
uniform vec4 trunk_top : source_color = vec4(0.27, 0.19, 0.31, 1.0);
uniform vec4 leaf_base : source_color = vec4(0.13, 0.05, 0.21, 1.0);
uniform vec4 leaf_top : source_color = vec4(0.46, 0.20, 0.70, 1.0);
uniform vec4 glow_color : source_color = vec4(0.66, 0.22, 1.0, 1.0);
uniform float glow_energy : hint_range(0.0, 6.0) = 1.35;

varying vec3 painted_color;
varying float leaf_surface;
varying float glow_surface;
varying float pulse;

void vertex() {
	float height_tint = clamp(UV.y, 0.0, 1.0);
	leaf_surface = step(0.75, UV.x);
	glow_surface = step(0.25, UV.x) * (1.0 - leaf_surface);
	vec3 world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = sin(TIME * 0.9 + dot(world_at.xz, vec2(0.061, 0.043)));
	float fine = sin(TIME * 2.3 + VERTEX.x * 1.5 + INSTANCE_CUSTOM.x * 6.28318);
	float bend = smoothstep(0.12, 0.96, height_tint);
	float sway = 1.0 - (1.0 - leaf_surface) * (1.0 - glow_surface) * 0.6;
	VERTEX.xz += wind_direction * (gust * 0.8 + fine * 0.25 * sway) * wind_strength * bend;
	vec3 wood = mix(trunk_base.rgb, trunk_top.rgb, height_tint);
	vec3 leaves = mix(leaf_base.rgb, leaf_top.rgb, height_tint);
	painted_color = mix(wood, leaves, leaf_surface) * mix(0.88, 1.12, INSTANCE_CUSTOM.x);
	// Pulso lento e defasado por árvore: a floresta "respira".
	pulse = 0.72 + 0.28 * sin(TIME * 1.6 + world_at.y * 0.35 + INSTANCE_CUSTOM.x * 9.0 + dot(world_at.xz, vec2(0.11, 0.07)));
}

void fragment() {
	vec2 material_uv = UV2 * mix(vec2(1.25, 2.0), vec2(2.5, 2.5), leaf_surface);
	vec2 material_dx = dFdx(material_uv);
	vec2 material_dy = dFdy(material_uv);
	if (glow_surface > 0.5) {
		ALBEDO = glow_color.rgb * 0.6;
		EMISSION = glow_color.rgb * glow_energy * pulse;
		ROUGHNESS = 0.4;
	} else {
		vec3 texel;
		if (leaf_surface > 0.5) texel = textureGrad(foliage_texture, material_uv, material_dx, material_dy).rgb;
		else texel = textureGrad(bark_texture, material_uv, material_dx, material_dy).rgb;
		// Textura em tons de cinza tingida de violeta: mantém o relevo sem o verde original.
		float luma = dot(texel, vec3(0.299, 0.587, 0.114));
		ALBEDO = painted_color * (0.55 + luma * 1.05);
		ROUGHNESS = mix(0.94, 0.70, leaf_surface);
		SPECULAR = mix(0.10, 0.32, leaf_surface);
		// Brilho fraco nas copas: parecem acesas por dentro.
		EMISSION = glow_color.rgb * leaf_surface * 0.22 * pulse * smoothstep(0.35, 1.0, UV.y);
		BACKLIGHT = ALBEDO * leaf_surface * 0.18;
	}
}
