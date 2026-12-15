shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform float radius=420.0;
uniform float closing=0.0;
uniform float reveal=1.0;
varying vec3 world_point;
void vertex(){world_point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
 // Integer angular harmonics meet at the cylinder seam. Filter the thin
 // filaments in screen space instead of letting a pow(22) subpixel line
 // flash on/off when the camera rotates or the radius changes.
 float phase=UV.x*94.2477796+sin(UV.y*38.0+TIME*0.7)*2.0+TIME*1.1;
 float sweep=sin(phase);
 float filament=pow(max(0.0,sweep),12.0);
 float footprint=max(fwidth(phase),0.001);
 filament=mix(filament,0.114,clamp((footprint-0.35)/1.5,0.0,1.0));
 float cell=sin(UV.x*169.6460033+UV.y*80.0-TIME*0.8)*sin(UV.x*87.9645943-UV.y*66.0+TIME*0.6);
 float pulses=pow(max(0.0,cell),8.0);
 float ground=1.0-smoothstep(3.0,95.0,world_point.y);
 float top_fade=1.0-smoothstep(180.0,460.0,world_point.y);
 ALBEDO=mix(vec3(0.25,0.035,0.56),vec3(0.80,0.35,1.0),filament*0.7+pulses*0.3);
 EMISSION=ALBEDO*(0.4+filament*0.7);
 ALPHA=(0.075+ground*0.09+filament*0.19+pulses*0.12+closing*0.025)*top_fade*reveal;
}
