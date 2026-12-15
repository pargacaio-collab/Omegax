shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://art/wrap_patterns_021.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.3, 0.1, 0.5, 1.0);
uniform vec4 accent_color : source_color = vec4(0.8, 0.2, 1.0, 1.0);
uniform int pattern = 0;
varying vec3 local_point;

void vertex() {
	local_point = VERTEX;
}

void fragment() {
	vec4 wrap = wrap_pattern(local_point, pattern, base_color.rgb, accent_color.rgb);
	ALBEDO = wrap.rgb;
	ROUGHNESS = pattern == 1 ? 0.62 : 0.40;
	METALLIC = pattern == 0 ? 0.12 : 0.30;
	EMISSION = accent_color.rgb * wrap.a * 0.55;
}
