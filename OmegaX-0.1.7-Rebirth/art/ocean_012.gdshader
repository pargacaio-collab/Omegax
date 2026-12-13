shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float daylight = 1.0;
uniform vec3 sun_direction = vec3(0.3,0.7,0.4);
varying vec3 world_point;
void vertex(){world_point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
#include "res://art/coastline_mask_014.gdshaderinc"
void fragment(){
 vec2 p=world_point.xz;
 float coast=1000.0;
 if(length(p)<330.0)coast=omega_coast_distance(p);
 // Praia e oceano nunca disputam o mesmo fragmento de profundidade. Antes,
 // o terreno suavizado chegava a milímetros de y=-2, piscando no mobile.
 if(coast<0.0)discard;
 // No wave/lighting work for fragments rejected under the island.
 float wave=sin(p.x*0.12+TIME*0.8)*0.035+cos(p.y*0.17-TIME*0.65)*0.025;
 NORMAL=normalize((VIEW_MATRIX*vec4(wave,1.0,sin(p.x*0.07+p.y*0.09+TIME*0.7)*0.04,0.0)).xyz);
 // Uma linha suave acompanha a costa. O limiar antigo criava blocos
 // retangulares luminosos separados que pareciam uma borda artificial.
 float foam=0.0;
 // Original foam is identically zero beyond 1.6 + .55 + 1.6 metres.
 if(coast<3.75){
  float foam_offset=coast-1.6-sin(p.x*0.09+p.y*0.11+TIME*0.65)*0.55;
  foam=(1.0-smoothstep(0.15,1.6,abs(foam_offset)))*(0.66+0.34*sin(p.x*0.12-p.y*0.08+TIME*0.55));
 }
 vec3 water=mix(vec3(0.009,0.033,0.09),vec3(0.025,0.18,0.34),daylight);
 ALBEDO=mix(water,vec3(0.43,0.72,0.76),foam*0.40);
 ROUGHNESS=0.38;METALLIC=0.05;SPECULAR=0.45;
 EMISSION=water*0.1;
}
