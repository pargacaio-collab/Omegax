// Corpo compartilhado de tree (0.1.9). OMEGA_LITE = gráfico Mínimo.

uniform sampler2D bark_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D foliage_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D foliage_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float quality_level : hint_range(0.0, 3.0) = 1.0;
uniform float wind_strength : hint_range(0.0, 0.4) = 0.12;
uniform vec2 wind_direction = vec2(0.88, 0.48);
uniform vec4 trunk_base : source_color = vec4(0.42, 0.29, 0.19, 1.0);
uniform vec4 trunk_top : source_color = vec4(0.62, 0.46, 0.30, 1.0);
uniform vec4 leaf_base : source_color = vec4(0.17, 0.44, 0.13, 1.0);
uniform vec4 leaf_top : source_color = vec4(0.52, 0.78, 0.24, 1.0);

varying vec3 painted_color;
varying float leaf_surface;

void vertex() {
	float height_tint = clamp(UV.y, 0.0, 1.0);
	leaf_surface = step(0.5, UV.x);
	vec3 world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = sin(TIME * 1.15 + dot(world_at.xz, vec2(0.067, 0.045)));
	float fine = sin(TIME * 2.9 + VERTEX.x * 1.7 + INSTANCE_CUSTOM.x * 6.28318);
	// Trunk bases stay rooted. Crown flutter and branch bending share the grass wind.
	float bend = smoothstep(0.08, 0.96, height_tint);
	VERTEX.xz += wind_direction * (gust * 0.85 + fine * 0.20 * leaf_surface) * wind_strength * bend;
	VERTEX.y += fine * wind_strength * 0.13 * leaf_surface * bend;
	vec3 wood = mix(trunk_base.rgb, trunk_top.rgb, height_tint);
	wood = mix(wood, vec3(1.74, 1.64, 1.42), step(0.9, INSTANCE_CUSTOM.g) * 0.80);
	vec3 leaves = mix(leaf_base.rgb, leaf_top.rgb, height_tint);
	leaves *= mix(vec3(1.0), vec3(0.81, 0.96, 0.89), step(0.35, INSTANCE_CUSTOM.g) * (1.0 - step(0.9, INSTANCE_CUSTOM.g)));
	painted_color = mix(wood, leaves, leaf_surface) * mix(0.92, 1.10, INSTANCE_CUSTOM.x);
}

void fragment() {
	vec2 material_uv = UV2 * mix(vec2(1.25, 2.0), vec2(2.5, 2.5), leaf_surface);
	// Preserve the original mip gradients even at a bark/leaf boundary.
	vec2 material_dx = dFdx(material_uv);
	vec2 material_dy = dFdy(material_uv);
	// The material flag is constant on every triangle, including helper
	// fragments. Do not fetch the other material only to multiply it by zero.
	vec3 texel;
	if (leaf_surface > 0.5) texel = textureGrad(foliage_texture, material_uv, material_dx, material_dy).rgb;
	else texel = textureGrad(bark_texture, material_uv, material_dx, material_dy).rgb;
	ALBEDO = texel * painted_color * 1.16;
	ROUGHNESS = mix(0.96, 0.82, leaf_surface);
	SPECULAR = mix(0.12, 0.26, leaf_surface);
#ifndef OMEGA_LITE
	if (quality_level >= 1.5) {
		if (leaf_surface > 0.5) NORMAL_MAP = textureGrad(foliage_normal, material_uv, material_dx, material_dy).rgb;
		else NORMAL_MAP = textureGrad(bark_normal, material_uv, material_dx, material_dy).rgb;
		NORMAL_MAP_DEPTH = mix(0.42, 0.24, leaf_surface);
		ROUGHNESS = mix(0.92, 0.72, leaf_surface);
	}
#endif
	// A restrained wrap fill keeps saturated crown colors readable in shadow.
	BACKLIGHT = ALBEDO * leaf_surface * 0.12;
}
