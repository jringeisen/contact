shader_type spatial;
render_mode cull_disabled, unshaded;
// The shapes that cast the shadow of trees and bushes, moving in the wind like their leaves. Nobody sees them. See Growth._outline.

#include "res://scripts/view/growth.gdshaderinc"

void vertex() {
	VERTEX += sway(UV, UV2.y, UV2.x, 0.0);  // it stands where the level does
}
