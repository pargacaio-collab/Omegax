shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D blade_detail : source_color, filter_linear_mipmap, repeat_enable;
uniform float arrival_visibility : hint_range(0.0, 1.0) = 1.0;
uniform vec3 grass_center = vec3(0.0);
uniform float fade_start = 12.0;
uniform float fade_end = 16.0;
uniform float wind_strength : hint_range(0.0, 0.2) = 0.055;
uniform float quality_level : hint_range(0.0, 3.0) = 1.0;
uniform vec2 wind_direction = vec2(0.88, 0.48);
uniform vec4 root_color : source_color = vec4(0.20, 0.37, 0.075, 1.0);
uniform vec4 tip_color : source_color = vec4(0.48, 0.72, 0.17, 1.0);

varying float color_variation;
varying float tip_amount;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	float coverage = (1.0 - smoothstep(fade_start, fade_end, distance(origin.xz, grass_center.xz))) * arrival_visibility;
	float broad_wave = sin(TIME * 1.15 + dot(origin.xz, vec2(0.067, 0.045)));
	float flutter = sin(TIME * 3.3 + INSTANCE_CUSTOM.y * 6.28318);
	tip_amount = UV.y;
	color_variation = mix(0.90, 1.14, INSTANCE_CUSTOM.x);
	VERTEX *= coverage;
	VERTEX.xz += wind_direction * (broad_wave + flutter * 0.20) * wind_strength * UV.y * UV.y * coverage;
}

void fragment() {
	// Lit grass faces share an upward normal, including the reverse side of a blade.
	// This prevents black stippling when GLES renders the back of opaque tufts.
	vec3 up_normal = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 facing_normal = NORMAL * (dot(NORMAL, up_normal) < 0.0 ? -1.0 : 1.0);
	NORMAL = normalize(mix(facing_normal, up_normal, 0.42));
	vec3 veins = texture(blade_detail, UV).rgb;
	ALBEDO = mix(root_color.rgb, tip_color.rgb, tip_amount) * veins * color_variation;
	ROUGHNESS = quality_level >= 1.5 ? 0.79 : 0.95;
	SPECULAR = quality_level >= 1.5 ? 0.28 : 0.09;
	BACKLIGHT = ALBEDO * (0.08 + tip_amount * 0.12);
}
