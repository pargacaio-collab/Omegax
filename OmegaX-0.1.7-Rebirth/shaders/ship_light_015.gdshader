shader_type spatial;
render_mode unshaded, shadows_disabled;

// The machined light strips never move. Small luminance changes stay within
// their actual geometry and do not scale the nozzle mouths around the ship.
void fragment() {
	float pulse = 0.96 + sin(TIME * 2.5) * 0.04;
	ALBEDO = COLOR.rgb * pulse;
	EMISSION = COLOR.rgb * pulse * 0.7;
}
