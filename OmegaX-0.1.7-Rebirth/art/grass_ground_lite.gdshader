shader_type spatial;
// 0.1.9 Mínimo: luz Lambert, sem especular, rocha com 1 leitura e sem mapa normal.
render_mode diffuse_lambert, specular_disabled;

#define OMEGA_LITE
#include "res://art/grass_ground_body.gdshaderinc"
