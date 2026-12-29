shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// Large puffs, which reach into the ground and walls.

#define SOFT
#include "res://scripts/view/puffs.gdshaderinc"
