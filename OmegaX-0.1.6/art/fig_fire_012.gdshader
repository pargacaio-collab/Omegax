shader_type spatial;
render_mode unshaded,cull_disabled,blend_mix,depth_draw_never;
void vertex(){VERTEX.x+=sin(VERTEX.y*3.0+TIME*5.0)*0.12;VERTEX.z+=cos(VERTEX.y*2.0+TIME*4.0)*0.12;}
void fragment(){
 float flame=sin(UV.x*38.0+TIME*7.0)*0.15+sin(UV.x*79.0-TIME*11.0)*0.08;
 float mask=1.0-smoothstep(0.25+flame,0.95,UV.y);
 ALBEDO=mix(vec3(1.0,0.55,0.04),vec3(0.15,0.12,0.18),smoothstep(0.45,0.9,UV.y));
 ALPHA=mask*0.65;
}
