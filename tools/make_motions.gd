extends Node
## Makes models/motions.res, the whole-body recordings that Motions plays, out of Mixamo's FBX files.
## Run: godot --headless --path . res://tools/make_motions.tscn -- <folder with the packs>
##
## The folder holds Mixamo's packs "Pro Rifle Pack", "Basic Shooter Pack" and "Pistol_Handgun Locomotion
## Pack", and a folder "more" with the single recordings listed under MORE, which has their names there; all
## downloaded as FBX, without skin, with 30 frames a second. Mixamo allows its recordings in a finished game but not
## passing them on, so neither the packs nor motions.res may be put in this public repository.
##
## Every recording becomes thirty poses a second, in the game's axes (-z ahead, x right): the places in
## Motions.PLACES and the turns in Motions.TURNS away from someone standing with their arms out. Hips and legs
## are in metres of our soldier and without the way covered; the arms are measured from the hips.

const BONES := ["Hips", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg", "LeftFoot", "RightFoot", "LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftHand", "RightHand"]
const TURNED := ["Hips", "LeftFoot", "RightFoot", "Spine2", "Head", "RightHand", "LeftHand"]
const FLIP := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1))  ## they face +z
const LEG := .888  ## their leg, hip to ankle
const FOOT := .0873  ## and their ankle's height above the ground
const SCALE := (SoldierBody.THIGH + SoldierBody.SHIN) / LEG
const WAYS := ["forward", "forward left", "left", "backward left", "backward", "backward right", "right", "forward right"]
const RIFLE := ["idle", "idle aiming", "idle crouching", "idle crouching aiming", "turn 90 left", "turn 90 right",
		"crouching turn 90 left", "crouching turn 90 right", "jump up", "jump loop", "jump down"]
const BASIC := ["reloading", "hit reaction"]
const THROW := "toss grenade"
## Our name -> the description Mixamo has for it, as several there share a name.
const MORE := {"prone idle": "Lying Down Prone With Rifle", "prone forward": "Moving Forward While In Prone Position",
		"prone reloading": "Reloading Rifle In Prone", "prone death": "Dying From A Prone Position",
		"rifle kneel to prone": "Rifle Kneeling To Prone", "rifle prone to kneel": "Rifle Prone To Kneeling",
		"running slide": "Running To Slide And Back To Running", "gun reload walking": "Gun Reload While Walking",
		"run and throw grenade": "Throw Grenade While Running", "prone throw grenade": "Throw Grenade While In Prone Position"}
const THROWS := [THROW, "run and throw grenade", "prone throw grenade"]
const OWN_START := ["gun reload walking", "run and throw grenade"]  ## these begin with a gun held straight ahead
const FALLS := ["death from the front", "death from front headshot", "death from the back", "death from back headshot",
		"death from right", "death crouching headshot front"]  ## these keep the way covered
const PISTOL := ["pistol idle", "pistol run"]
const PAIRS := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]  ## of BONES, left and right


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("which folder are the packs in?")
		get_tree().quit(1)
		return
	var root := args[0]
	var rifle := RIFLE.duplicate()
	for gait: String in ["walk ", "run ", "sprint ", "walk crouching "]:
		for way: String in WAYS:
			rifle.append(gait + way)
	rifle.append_array(FALLS)
	var out := {}
	# No gun was recorded. In the first pose of these the right hand holds one straight ahead.
	for pack: Array in [["Pro Rifle Pack", rifle, "idle aiming"], ["Basic Shooter Pack", BASIC, "rifle aiming idle"], ["Pistol_Handgun Locomotion Pack", PISTOL, "pistol idle"]]:
		var straight := _read("%s/%s/%s.fbx" % [root, pack[0], pack[2]], Quaternion.IDENTITY)
		if straight.is_empty():
			get_tree().quit(1)
			return
		var first: Vector4 = straight.turns[5][0]
		var back := Quaternion(first.x, first.y, first.z, first.w).inverse()
		for name: String in pack[1]:
			var d := _read("%s/%s/%s.fbx" % [root, pack[0], name], back)
			if d.is_empty():
				get_tree().quit(1)
				return
			if name not in FALLS:
				d.turns.resize(Motions.TURNS)
			out[name] = d
		if pack[0] == "Basic Shooter Pack":  # recorded right-handed, and here the left hand throws
			var d := _read("%s/%s/%s.fbx" % [root, pack[0], THROW], back)
			if d.is_empty():
				get_tree().quit(1)
				return
			out[THROW] = _mirrored(d)
	var lying := _read("%s/more/prone idle.fbx" % root, Quaternion.IDENTITY)
	for name: String in MORE:
		var path := "%s/more/%s.fbx" % [root, name]
		var straight := _read(path, Quaternion.IDENTITY) if name in OWN_START else lying
		if straight.is_empty():
			get_tree().quit(1)
			return
		var first: Vector4 = straight.turns[5][0]
		var d := _read(path, Quaternion(first.x, first.y, first.z, first.w).inverse())
		if d.is_empty():
			get_tree().quit(1)
			return
		if name in THROWS:
			d = _mirrored(d)
		else:
			d.turns.resize(Motions.TURNS)
		out[name] = d
	out["death from left"] = _mirrored(out["death from right"])
	var res := Resource.new()
	res.set_meta("motions", out)
	var failed := ResourceSaver.save(res, Motions.FILE, ResourceSaver.FLAG_COMPRESS)
	print("%d recordings in %s" % [out.size(), Motions.FILE])
	get_tree().quit(failed)


func _read(path: String, back: Quaternion) -> Dictionary:
	var doc := FBXDocument.new()
	var state := FBXState.new()
	if doc.append_from_file(path, state) != OK:
		push_error("cannot read " + path)
		return {}
	var scene := doc.generate_scene(state, 60.0)
	var sk: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	var player: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var a := player.get_animation("mixamo_com")
	var tracks := {}
	for t in a.get_track_count():
		tracks[[sk.find_bone(str(a.track_get_path(t)).get_slice(":", 1)), a.track_get_type(t)]] = t
	var rest: Array[Quaternion] = []
	for b in sk.get_bone_count():
		rest.append(sk.get_bone_global_rest(b).basis.get_rotation_quaternion())
	var n := roundi(a.length * 30) + 1
	var places: Array[PackedVector3Array] = []
	places.resize(BONES.size())
	var turns: Array[PackedVector4Array] = []
	turns.resize(TURNED.size())
	for k in n:
		var at := minf(k / 30.0, a.length)
		var all: Array[Transform3D] = []
		for b in sk.get_bone_count():
			var q := sk.get_bone_rest(b).basis.get_rotation_quaternion()
			var p := sk.get_bone_rest(b).origin
			if tracks.has([b, Animation.TYPE_ROTATION_3D]):
				q = a.rotation_track_interpolate(tracks[[b, Animation.TYPE_ROTATION_3D]], at)
			if tracks.has([b, Animation.TYPE_POSITION_3D]):
				p = a.position_track_interpolate(tracks[[b, Animation.TYPE_POSITION_3D]], at)
			var up := sk.get_bone_parent(b)
			var own := Transform3D(Basis(q), p)
			all.append(own if up < 0 else all[up] * own)
		for i in BONES.size():
			places[i].append(FLIP * all[sk.find_bone("mixamorig_" + BONES[i])].origin)
		for i in TURNED.size():
			var b := sk.find_bone("mixamorig_" + TURNED[i])
			var turn := (FLIP * Basis(all[b].basis.get_rotation_quaternion() * rest[b].inverse()) * FLIP).get_rotation_quaternion()
			if i == 5:
				turn *= back
			turns[i].append(Vector4(turn.x, turn.y, turn.z, turn.w))
	scene.free()
	# The left hand turns as the gun it holds on to does, which at first points straight ahead.
	var other := turns[6][0]
	var undo := Quaternion(other.x, other.y, other.z, other.w).inverse()
	for k in n:
		var turn := Quaternion(turns[6][k].x, turns[6][k].y, turns[6][k].z, turns[6][k].w) * undo
		turns[6][k] = Vector4(turn.x, turn.y, turn.z, turn.w)

	var way := (places[0][-1] - places[0][0]) * Vector3(1, 0, 1)
	if way.length() < .5 or path.get_file().get_basename() in FALLS + THROWS + ["prone death"]:  # stays where it is, or its way is wanted
		way = Vector3.ZERO
	for k in n:
		var hips := places[0][k]
		for i in BONES.size():
			if i >= 7:
				places[i][k] -= hips
			else:
				var p := places[i][k] - way * k / (n - 1)
				places[i][k] = Vector3(p.x * SCALE, (p.y - FOOT) * SCALE + SoldierBody.ANKLE.y, p.z * SCALE)
	# Where in the recording the left foot is highest above the right, so that all strides can go in step.
	var wave := Vector2.ZERO
	for k in n - 1:
		wave += Vector2.from_angle(-TAU * k / (n - 1)) * (places[5][k].y - places[6][k].y)
	return {"seconds": a.length, "stride": way.length() * SCALE, "phase": -wave.angle() / TAU, "places": places, "turns": turns}


## The same done the other way round. The gun's turn is then that of the hand that did not hold it by the
## grip, and what the other one held comes last, beyond Motions.TURNS.
func _mirrored(d: Dictionary) -> Dictionary:
	var out := d.duplicate(true)
	for i in range(0, PAIRS.size(), 2):
		out.places[PAIRS[i]] = d.places[PAIRS[i + 1]].duplicate()
		out.places[PAIRS[i + 1]] = d.places[PAIRS[i]].duplicate()
	out.turns = [d.turns[0], d.turns[2], d.turns[1], d.turns[3], d.turns[4], d.turns[6], d.turns[5]].map(func(row: PackedVector4Array) -> PackedVector4Array: return row.duplicate())
	for row: PackedVector3Array in out.places:
		for k in row.size():
			row[k].x *= -1
	for row: PackedVector4Array in out.turns:
		for k in row.size():
			row[k] = Vector4(row[k].x, -row[k].y, -row[k].z, row[k].w)
	return out
