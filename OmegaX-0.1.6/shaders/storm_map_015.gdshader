shader_type canvas_item;
render_mode unshaded;
uniform vec2 canvas_size = vec2(512.0);
uniform vec2 zone_center = vec2(256.0);
uniform float zone_radius = 200.0;
uniform vec2 next_center = vec2(256.0);
uniform float next_radius = 120.0;
uniform float show_next = 1.0;
uniform float reveal : hint_range(0.0,1.0) = 0.0;
void fragment() {
 vec2 pixel = UV * canvas_size;
 float d = length(pixel - zone_center) - zone_radius;
 // Both boundaries share exactly d==0, with fixed screen-pixel widths.
 float aa = max(0.55, fwidth(d) * 0.65);
 float outside = smoothstep(-aa, aa, d);
 float ring = 1.0 - smoothstep(0.85, 0.85 + aa, abs(d));
 ring *= step(0.01, zone_radius);
 float next_d = length(pixel - next_center) - next_radius;
 float next_aa = max(0.55, fwidth(next_d) * 0.65);
 float preview = (1.0 - smoothstep(0.55, 0.55 + next_aa, abs(next_d))) * step(0.01, next_radius);
 float angle = atan(pixel.y - next_center.y, pixel.x - next_center.x);
 float dash = smoothstep(-0.15, 0.15, sin(angle * 48.0));
 preview *= dash * show_next;
 float mask_a = outside * 0.33;
 float ring_a = ring * 0.96;
 float preview_a = preview * 0.95;
 vec3 premul = vec3(0.14, 0.025, 0.24) * mask_a;
 premul = mix(premul, vec3(0.81, 0.29, 1.0), ring_a);
 float alpha = mask_a + ring_a * (1.0 - mask_a);
 premul = premul * (1.0 - preview_a) + vec3(0.97) * preview_a;
 alpha = alpha + preview_a * (1.0 - alpha);
 COLOR = vec4(premul / max(0.0001, alpha), alpha * reveal);
}
