shader_type spatial;
render_mode cull_disabled, specular_disabled;  // it takes shadow as the kind for near by does, or it would be paler

#define FURTHER  // several kinds in one mesh: see Growth._far_mesh

#include "res://scripts/view/plant.gdshaderinc"
