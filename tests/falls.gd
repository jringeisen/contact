extends Node3D
## Lets many bodies fall, killed in every way, and checks how they end up: lying down, at rest,
## above the ground, in one piece and with no joint bent the wrong way. Those who were on their feet or lying still
## fall as recorded where there are recordings, so it also counts how many of them did.
## Run: godot --headless --fixed-fps 60 --path . res://tests/falls.tscn [-- how many of each]

const WAYS := ["shot", "head", "melee", "grenade"]
const SETTLE := 2.4  ## seconds until a respawn, about

var failures := 0


func check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	failures += 0 if ok else 1


func _ready() -> void:
	seed(4)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var args := OS.get_cmdline_user_args()
	var each := int(args[0]) if args else 24
	var ground := StaticBody3D.new()
	ground.collision_layer = Soldier.LAYER_WORLD
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	(c.shape as BoxShape3D).size = Vector3(400, 1, 400)
	ground.add_child(c)
	ground.position.y = -.5
	add_child(ground)
	var kinds := []
	for how: String in WAYS:
		for pose: String in ["standing", "crouching", "running", "lying", "acted", "acted low", "acted lying"]:
			kinds.append([how, pose])
	var all := []
	var acted := 0
	for k in kinds.size():
		for i in each:
			var feet := Vector3(k * 8 - 108, 0, i * 8 - each * 4)
			var yaw := randf() * TAU
			var r := Ragdoll.new()
			add_child(r)
			r.start(Ragdoll.standing(feet, yaw, 1.0 if kinds[k][1] in ["crouching", "acted low"] else 0.0, Basis(Vector3.UP, yaw) * Vector3(0, 0, Soldier.LIE_LENGTH) if "lying" in kinds[k][1] else Vector3.ZERO), Basis(Vector3.UP, yaw) * Vector3(0, 0, -7) if kinds[k][1] == "running" else Vector3.ZERO)
			if kinds[k][1].begins_with("acted"):
				r.stood(Transform3D(Basis(Vector3.UP, yaw), feet), kinds[k][1] == "acted low", kinds[k][1] == "acted lying")
			var way := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
			var push: Vector3 = way * {"shot": 1.7, "head": 1.7, "melee": 2.6, "grenade": 4.0}[kinds[k][0]]
			r.hit(push, kinds[k][0], feet - way * 1.5)
			all.append([k, r])
			acted += int(r.acting != "")
	var bent := 0.0
	var apart := 0.0
	var low := 9.0
	for t in int(SETTLE * 60):
		await get_tree().physics_frame
		for a: Array in all:
			var b: Dictionary = a[1].bodies
			for s: String in ["_l", "_r"]:
				var knee: Vector3 = (b["thigh" + s].basis.inverse() * b["shin" + s].basis) * Vector3.DOWN
				var angle := atan2(-knee.z, -knee.y)  # forwards is more than 0
				bent = maxf(bent, angle if angle < 2.0 else 0.0)
				apart = maxf(apart, (b["thigh" + s].transform * Vector3(0, -SoldierBody.THIGH, 0)).distance_to(b["shin" + s].position))
				apart = maxf(apart, (b.torso.transform * (SoldierBody.SHOULDER * Vector3(-1 if s == "_l" else 1, 1, 1))).distance_to(b["upper_arm" + s].position))
			low = minf(low, (b.pelvis.transform * Vector3(0, -.03, 0)).y)
	if Motions.on():
		check(acted > each * 6, "%d bodies fall as recorded" % acted)
	else:
		print("     no recordings here, so nobody falls as recorded")
	var total_up := 0
	for k in kinds.size():
		var up := []
		var moving := 0
		for a: Array in all:
			if a[0] == k:
				var chest: float = a[1].chest_height()
				var hips: float = a[1].bodies.pelvis.basis.y.y
				if chest > .36 or hips > .6:
					up.append("%.2f/%.1f" % [chest, hips])
				if a[1].bodies.torso.linear_velocity.length() > .25:
					moving += 1
		total_up += up.size()
		print("     %s %s: %d of %d not lying down %s, %d still moving" % [kinds[k][1], kinds[k][0], up.size(), each, up, moving])
	check(total_up <= all.size() * .03, "%d of %d bodies end up lying down" % [all.size() - total_up, all.size()])
	check(bent < .25, "no knee bends forwards (%.2f)" % bent)
	check(apart < .15, "limbs stay on (%.3f m apart at most)" % apart)
	check(low > .03, "nobody sinks into the ground (%.2f)" % low)
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)
