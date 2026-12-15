shader_type spatial;
// 0.1.9 Mínimo: luz Lambert e sem especular.
render_mode diffuse_lambert, specular_disabled;

#define OMEGA_LITE
#include "res://art/tree_body.gdshaderinc"
