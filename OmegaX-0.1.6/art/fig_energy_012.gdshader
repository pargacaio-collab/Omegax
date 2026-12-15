shader_type spatial;
render_mode unshaded,cull_disabled,blend_mix,depth_draw_never;
uniform vec4 energy_color:source_color=vec4(0.65,0.15,1.0,0.55);
uniform float burning=0.0;
void fragment(){
 float radius=UV.y;
 float rim=exp(-pow((radius-.967)*57.0,2.0));
 float inner=(1.0-smoothstep(.12,.85,radius))*.11;
 float mist=sin(UV.x*31.416+radius*18.0-TIME*.6)*.5+.5;
 float field=(1.0-smoothstep(.65,1.0,radius))*.027*mist;
 float pulse=.72+.10*sin(TIME*1.35+UV.x*12.566);
 ALBEDO=mix(energy_color.rgb,vec3(1.0,.25,.015),burning);
 ALPHA=energy_color.a*(rim*.78+inner+field)*pulse;
}
