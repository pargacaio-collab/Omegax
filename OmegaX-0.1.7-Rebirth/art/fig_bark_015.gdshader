shader_type spatial;
render_mode cull_back;
uniform float charred : hint_range(0.0,1.0) = 0.0;
uniform vec2 root_ground_slope = vec2(0.0);
varying vec3 local_position;
void vertex() {
 VERTEX.y += dot(VERTEX.xz,root_ground_slope)*(1.0-smoothstep(.0,1.05,VERTEX.y));
 local_position = VERTEX;
}
void fragment() {
 float grain = sin(UV.x*110.0+sin(UV.y*1.6)*1.8+sin(UV.x*53.0+UV.y*.8)*.8);
 float split = pow(clamp(.5+.5*grain,0.0,1.0),14.0);
 float fine = .965+.035*sin(UV.x*540.0+UV.y*7.0);
 float height_tone = smoothstep(0.0,3.3,local_position.y);
 vec3 living = COLOR.rgb * mix(.80,1.17,height_tone) * fine * (1.0-split*.17);
 vec3 ash = mix(vec3(.065,.057,.071),vec3(.165,.145,.150),clamp(.55+.4*grain,0.0,1.0));
 ALBEDO = mix(living,ash,charred);
 ROUGHNESS = .94;
 METALLIC = 0.0;
}
