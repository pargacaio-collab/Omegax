shader_type spatial;
render_mode cull_disabled;
void fragment() {
 ALBEDO = COLOR.rgb;
 ROUGHNESS = .89;
 METALLIC = 0.0;
 BACKLIGHT = COLOR.rgb*.15;
}
