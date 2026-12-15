shader_type spatial;
// 0.1.9 Mínimo: luz Lambert, sem especular e sem textura de nervuras por pixel.
render_mode cull_disabled, diffuse_lambert, specular_disabled;

#define OMEGA_LITE
#include "res://art/grass_blades_body.gdshaderinc"
