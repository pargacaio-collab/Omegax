shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D grass_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float quality_level : hint_range(0.0, 3.0) = 1.0;
uniform float tile_size : hint_range(2.0, 16.0) = 6.0;
uniform float macro_size : hint_range(16.0, 128.0) = 58.0;
uniform vec2 world_offset = vec2(0.0);
uniform vec4 cliff_color : source_color = vec4(0.72, 0.67, 0.52, 1.0);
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

void fragment() {
	// A borda submersa da malha continua física, mas o mar é o único dono
	// visual fora da costa. Não há duas superfícies quase coplanares ali.
	if (dot(world_xz,world_xz)>235.0*235.0 && omega_coast_distance(world_xz)>=0.0) discard;
	vec2 base_uv = world_xz / tile_size;
	vec3 grass = texture(grass_texture, base_uv).rgb;
	// Rotate the low frequency layer, so the 1024px ground tile never makes a grid.
	mat2 rotation = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	float macro_green = texture(grass_texture, rotation * world_xz / macro_size + vec2(0.37, 0.71)).g;
	float variation = smoothstep(0.35, 0.65, macro_green);
	vec3 green = grass * mix(vec3(0.89, 0.98, 0.78), vec3(1.13, 1.07, 0.90), variation);
	float rock_amount = smoothstep(0.12, 0.29, slope);
	rock_amount = max(rock_amount, smoothstep(28.0, 49.0, world_height) * 0.88);
	vec2 rock_uv = world_xz / 7.5;
	vec2 rock_uv_dx = dFdx(rock_uv);
	vec2 rock_uv_dy = dFdy(rock_uv);
	vec2 strata_uv = rock_uv + vec2(world_height * 0.013);
	vec2 strata_uv_dx = dFdx(strata_uv);
	vec2 strata_uv_dy = dFdy(strata_uv);
	ALBEDO = green;
	if (rock_amount > 0.0) {
		vec3 rock = textureGrad(rock_texture, strata_uv, strata_uv_dx, strata_uv_dy).rgb;
		// Preserve all strata and blends where rock contributes to the image.
		float strata = 0.92 + 0.10 * smoothstep(0.18, 0.72, fract(world_height / 4.8 + sin(world_xz.x * 0.035) * 0.12));
		vec3 cliff = rock * cliff_color.rgb * 1.29 * strata;
		ALBEDO = mix(green, cliff, rock_amount);
	}
	// Only the outer island gets sand; the original flat central clearing stays grass.
	float shore = smoothstep(220.0, 248.0, length(world_xz)) * (1.0-smoothstep(-0.8,3.2,world_height));
	vec3 sand = mix(vec3(0.47,0.36,0.20),vec3(0.78,0.68,0.43),clamp((world_height+2.0)/4.0,0.0,1.0));
	ALBEDO = mix(ALBEDO,sand*(0.95+variation*0.1),shore);
	ROUGHNESS = mix(0.94, 0.91, rock_amount);
	SPECULAR = 0.13;
	if (quality_level >= 1.5) {
		vec3 detail = texture(ground_normal, base_uv).rgb;
		if (rock_amount > 0.0) detail = mix(detail, textureGrad(rock_normal, rock_uv, rock_uv_dx, rock_uv_dy).rgb, rock_amount);
		detail = detail * 2.0 - 1.0;
		// World-aligned relief also works on terrain meshes without tangent arrays.
		vec3 bumped = normalize(ground_world_normal + vec3(detail.x, 0.0, detail.y) * mix(0.15, 0.32, rock_amount));
		NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);
		ROUGHNESS = mix(0.88, 0.80, rock_amount);
	}
}
