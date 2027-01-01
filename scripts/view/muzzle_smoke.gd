class_name MuzzleSmoke
extends MultiMeshInstance3D
## The wisps that guns leave at the muzzle: all of them one thing to draw. Bots see through smoke, so these stay thin,
## small and short, and are the same at every graphics setting.

const MOST := 64  ## wisps at once; more take the place of the oldest
const LIFE := .5  ## seconds
const WIDE := .30  ## metres across at the end
const THICK := .22  ## how much one hides at first; the shader halves it
const HOT := 6  ## shots in a row after which a gun smokes as much as it will
const COOLS := .35  ## seconds without a shot after which they count from one again

var _wisps := []  ## [where, speed, age, strength, a number of its own]
var _next := 0


func _init(sunny: bool) -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true  # its age and a number of its own, see puffs.gdshader
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3.ONE * -600, Vector3.ONE * 1200)
	material_override = Fire.puffs(sunny, false)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## One shot's worth. `muzzle` remembers how hot its gun is. `strength` is 0 to 1.
func puff(muzzle: Node3D, way: Vector3, strength: float) -> void:
	var now := Time.get_ticks_msec() * .001
	var heat: Array = muzzle.get_meta("heat", [0.0, 0])
	heat = [now, heat[1] + 1 if now - heat[0] < COOLS else 1]
	muzzle.set_meta("heat", heat)
	strength *= lerpf(.55, 1.0, minf(1.0, float(heat[1]) / HOT))
	var wisp := [muzzle.global_position + way * .06, way * randf_range(.3, .9) + Vector3(randf_range(-.15, .15), randf_range(.0, .25), randf_range(-.15, .15)), 0.0, strength, randf()]
	if _wisps.size() < MOST:
		_wisps.append(wisp)
	else:
		_wisps[_next] = wisp
		_next = (_next + 1) % MOST


func _process(delta: float) -> void:
	if _wisps.is_empty():
		return
	var left := false
	for i in _wisps.size():
		var w: Array = _wisps[i]
		w[2] += delta
		var k := minf(1.0, w[2] / LIFE)
		left = left or k < 1.0
		w[0] += w[1] * delta
		w[1] *= exp(-delta * 3.5)
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * lerpf(.09, WIDE, sqrt(k))), w[0]))
		multimesh.set_instance_custom_data(i, Color(0, k, w[4], 0))
		multimesh.set_instance_color(i, Materials.vertex(Color(.66, .65, .63, THICK * w[3] * (1 - k))))
	multimesh.visible_instance_count = _wisps.size() if left else 0
	if not left:
		_wisps.clear()
		_next = 0
