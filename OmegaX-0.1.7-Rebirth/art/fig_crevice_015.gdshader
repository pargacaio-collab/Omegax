shader_type spatial;
render_mode unshaded,cull_disabled;
uniform float burning = 0.0;
uniform vec2 root_ground_slope = vec2(0.0);
void vertex() {
 VERTEX.y += dot(VERTEX.xz,root_ground_slope)*(1.0-smoothstep(.0,1.05,VERTEX.y));
}
void fragment() {
 float edge = pow(max(0.0,1.0-abs(UV.x-.5)*2.0),.5);
 float pulse = (.72+.12*sin(TIME*1.25-UV.y*2.3))*(.42+.58*smoothstep(.10,.40,.5+.5*sin(UV.y*6.3)));
 // 0.2.1: veios de cura mais vivos (roxo claro brilhante).
 vec3 violet = mix(vec3(.30,.06,.62),vec3(.92,.55,1.0),edge);
 vec3 ember = mix(vec3(.46,.055,.009),vec3(1.0,.36,.025),edge);
 ALBEDO = mix(violet,ember,burning)*pulse;
 EMISSION = mix(violet,ember,burning)*pulse*.9;
}
