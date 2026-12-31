class_name RifleModel
extends Node3D
## Every gun in the game. The guns themselves are models by other artists, prepared
## by tools/make_guns.py (see CREDITS.md); sights, grips and the other attachments are
## modelled here at real-world size and placed where each gun takes them. Barrel points
## down -z, bore on x = y = 0, one unit is a metre, and the trigger is in the same place
## on every gun. Used in the player's hands, by other soldiers and in the armory.

const RAIL_TOP := .0315  ## height of the rail the sights are modelled on
const DOT_Y := .0745
const HOLO_Y := .0650
const SCOPE_Y := .0790

## Where things are on each gun, in metres.
##   iron: height and place of its own rear sight, then of the front one. rail: height, front and back of the rail added for a sight, and the sight's z.
##   tip: end of the bare barrel; own: length of the gun's own muzzle device. wide: size of devices against a rifle's.
##   heel: top, back and bottom of the butt. tube: height of the bare tube left without a stock.
##   under: underside where grips clamp on. hand: middle of the left hand along the fore-end, as in tools/pose_hands.py.
##   aside: how far right of the bore the sights are. ahead: how much further from the eye it is aimed. travel: how far the action moves. port: where empty cases come out.
const OWN_RAIL := ["m4", "mp5", "m249", "scar", "m1014"]  ## a sight clamps straight onto these

const PLACES := {
	"m4": {"iron": [.0656, .0475, .0600, -.3994], "rail": [.0308, -.098, .070, -.010], "tip": -.4495, "own": .0472, "under": -.0256, "hand": -.225,
			"travel": .050, "heel": [.0184, .3518, -.110], "tube": .0010, "port": Vector3(.020, .004, -.045)},
	"m16": {"iron": [.0816, .090, .0655, -.388], "rail": [.0480, -.105, .080, -.010], "tip": -.507, "own": .050, "under": -.0290, "hand": -.235,
			"travel": .050, "heel": [.0310, .4400, -.104], "tube": -.0030, "port": Vector3(.018, .010, -.060)},
	"ak47": {"iron": [.0495, -.170, .0465, -.500], "rail": [.0520, -.090, .060, -.020], "tip": -.530, "own": .022, "under": -.0190, "hand": -.245,
			"travel": .075, "heel": [.0030, .3270, -.080], "tube": -.0120, "port": Vector3(.018, .012, -.070)},
	"mp5": {"iron": [.0600, .065, .0548, -.285], "rail": [.0610, -.094, -.012, -.050], "tip": -.326, "own": .006, "under": -.0250, "hand": -.205,
			"travel": .070, "heel": [.0210, .3650, -.116], "tube": -.0060, "port": Vector3(.022, .015, -.050)},
	"shotgun": {"iron": [.0165, .000, .0150, -.590], "rail": [.0170, -.140, .000, -.060], "ahead": .120, "tip": -.602, "own": .0, "under": -.0400, "hand": -.330,
			"travel": .085, "heel": [-.0450, .3660, -.168], "port": Vector3(.018, -.008, -.090)},
	"m82": {"iron": [.0820, 0, .0820, -1], "rail": [.0440, -.130, .060, -.030], "tip": -.975, "own": .070, "wide": 1.7, "under": -.0330, "hand": -.290,
			"travel": .090, "heel": [.0250, .4000, -.115], "port": Vector3(.030, .010, -.080)},
	"glock": {"iron": [.0154, .085, .0140, -.070], "rail": [.0154, 0, 0, .066], "tip": -.078, "own": .0,
			"travel": .036, "port": Vector3(.014, .010, .010)},
	"glock18": {"iron": [.0154, .085, .0140, -.085], "rail": [.0154, 0, 0, .066], "tip": -.093, "own": .0,
			"travel": .036, "port": Vector3(.014, .010, .010)},
	"scorpion": {"iron": [.0335, .0345, .0335, -.118], "rail": [.0400, -.075, .010, -.030], "tip": -.2035, "own": .0, "under": -.0200, "hand": -.066,
			"travel": .045, "port": Vector3(.012, .022, -.060)},
	"famas": {"iron": [.0985, .090, .0900, -.170], "rail": [.1075, -.075, .015, -.030], "tip": -.3154, "own": .042, "under": -.0331, "hand": -.150,
			"travel": .045, "heel": [.0460, .3990, -.070], "port": Vector3(.030, .008, .180)},
	"scar": {"iron": [.0879, .097, .0885, -.331], "rail": [.0485, -.300, .000, -.040], "tip": -.4584, "own": .0466, "under": -.0285, "hand": -.225,
			"travel": .060, "heel": [.0270, .3950, -.128], "port": Vector3(.022, .010, -.060)},
	"m249": {"iron": [.0642, .146, .0580, -.455], "rail": [.0519, -.110, .080, -.020], "tip": -.5103, "own": .050, "ahead": .110, "under": -.0686, "hand": -.215,
			"travel": .0, "heel": [.0190, .3597, -.130], "port": Vector3(.036, -.010, -.020)},
	"m1014": {"iron": [.0270, .018, .0284, -.489], "rail": [.0201, -.137, -.017, -.070], "tip": -.5247, "own": .040, "under": -.0449, "hand": -.234,
			"travel": .050, "heel": [-.0292, .3203, -.1326], "port": Vector3(.020, .0, -.047)},
	"svd": {"iron": [.0800, 0, .0800, -1], "rail": [.0, 0, 0, 0], "tip": -.818, "own": .072, "under": -.0180, "hand": -.360,
			"travel": .060, "heel": [.0200, .3350, -.108], "port": Vector3(.014, .018, -.140)},
	"m24": {"iron": [.0600, 0, .0600, -1], "rail": [.0255, -.160, -.020, -.080], "tip": -.7627, "own": .0, "under": -.0480, "hand": -.330,
			"travel": .078, "heel": [-.0210, .3273, -.1395], "port": Vector3(.018, .005, -.060)},
	"deagle": {"iron": [.0287, .080, .0287, -.140], "rail": [.0200, 0, 0, -.060], "tip": -.148, "own": .0,
			"travel": .040, "port": Vector3(.016, .015, .010)},
	"rpg7": {"iron": [.0888, .180, .0775, -.119], "aside": -.0175, "rail": [.0, 0, 0, 0], "ahead": .250, "tip": -.143, "own": .0, "under": -.0300, "hand": .190,
			"travel": .0, "heel": [.0370, .8050, -.063], "port": Vector3(.020, .0, .0)},
}

static var _surfaces := {}
static var _mats := {}  ## one of each kind of _mat()
static var _ready_made := {}  ## the models that prepare() has loaded, so that they stay in memory

var id := "m4"
var fitted := {}  ## slot -> attachment id
var finish := ""  ## one of Materials.FINISHES
var pistol := false
var launcher := false  ## carried over the shoulder; its "magazine" is the rocket in the end of it
var sight_x := 0.0
var sight_y := .06  ## height of the aiming line above the bore
var ahead := 0.0  ## how much further than others it is held from the eye when aimed
var sight_tilt := 0.0  ## radians it climbs towards the muzzle
var muzzle_z := -.5
var fore := -.262  ## how far ahead the left hand holds, or a grip is clamped on
var right_hold: Array  ## how the hands take the gun, see HandModel
var left_hold: Array
var rest_hold: Array  ## left hand under the butt, with the gun on its bipod
var mag_hold: Array  ## left hand on the magazine
var rack_hold: Array  ## left hand working the action
var work_hold: Array  ## right hand on the knob of a bolt action
var mag_rest := Vector3.ZERO
var bolt_travel := .05
var cycles := true  ## the action is seen moving with each shot; some handles stay still
var locks_open := true  ## action stays back on an empty magazine
var pumped := false  ## worked by the left hand after each shot
var bolted := false  ## worked by the right hand after each shot
var by_shell := false  ## loaded one shell at a time

var magazine := Node3D.new()
var bolt := Node3D.new()
var muzzle := Node3D.new()
var eject := Node3D.new()
var bipod: BipodModel  ## its legs, if it has any

var _near: bool
var _place: Dictionary
var _into: Node3D = self  ## what the helpers below build into
var _line := 0.0  ## height of the fitted sight's aiming line in its own holder
var _dot: MeshInstance3D
var _window := Vector2.ZERO  ## half size of the clear glass
var _round_window := true
var _mini_z := 0.0  ## where a pistol sight has its glass; 0 if there is none
var _anodised: Material
var _steel: Material
var _polymer: Material
var _black: Material
var _screw: Material


func _init(first_person := false, p_id := "m4", build := {}) -> void:
	_near = first_person
	id = p_id
	fitted = build.get("attachments", {})
	finish = build.get("finish", "")


func _part(slot: String) -> String:
	return fitted.get(slot, "")


func _mat(tint: Color, metal: float, rough: float, grain := .3, tile := .10, shine := .4) -> StandardMaterial3D:
	var key := [tint, metal, rough, grain, tile, shine, _near]
	if not _mats.has(key):
		_mats[key] = _make_mat(tint, metal, rough, grain, tile, shine)
	return _mats[key]


func _make_mat(tint: Color, metal: float, rough: float, grain: float, tile: float, shine: float) -> StandardMaterial3D:
	var m: StandardMaterial3D = Materials.get_material("metal", tint, tile, metal, false).duplicate()
	m.vertex_color_use_as_albedo = true
	m.normal_scale = grain
	m.metallic_specular = shine
	m.roughness = rough
	return near(m) if _near else m


## Draws a held object in front of nearby walls instead of poking through them.
static func near(m: StandardMaterial3D) -> StandardMaterial3D:
	var c: StandardMaterial3D = m.duplicate()
	c.set("use_z_clip_scale", true)
	c.set("z_clip_scale", 0.12)
	return c


func _poly(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q: Array in points:
		out.append(Vector2(q[0], q[1]))
	return out


## Side-profile part: (z, y) outline, given thickness in x.
func _side(points: Array, width: float, bevel: float, mat: Material, x := 0.0, parent: Node3D = _into) -> MeshInstance3D:
	return Parts.add(parent, Parts.plate(_poly(points), width, bevel), mat, Vector3(x, 0, 0), Vector3.ZERO, not _near)


func _box(size: Vector3, bevel: float, mat: Material, at: Vector3, rot := Vector3.ZERO, parent: Node3D = _into) -> MeshInstance3D:
	return Parts.add(parent, Parts.block(size, bevel), mat, at, rot, not _near)


func _spun(points: Array, mat: Material, at := Vector3.ZERO, rot := Vector3.ZERO, sides := 32, parent: Node3D = _into) -> MeshInstance3D:
	return Parts.add(parent, Parts.turned(points, sides if _near else 14), mat, at, rot, not _near)


## Pin or screw head lying across the rifle, on side s (-1 left, 1 right).
func _pin(s: float, y: float, z: float, r: float, x: float, mat: Material, slotted := false) -> void:
	_spun([[0, r], [.0012, r], [.0018, r * .8]], mat, Vector3(s * x, y, z), Vector3(0, s * PI / 2, 0), 18)
	if slotted and _near:
		_box(Vector3(.0006, r * .45, r * 1.5), .0001, _black, Vector3(s * (x + .0018), y, z), Vector3(.5, 0, 0))


## Ellipse-like arc of (x, y) points for rounded cross-sections.
func _arc(cx: float, cy: float, rx: float, ry: float, from: float, to: float, n: int) -> Array:
	var out := []
	for i in n + 1:
		var a := deg_to_rad(lerpf(from, to, float(i) / n))
		out.append([cx + cos(a) * rx, cy + sin(a) * ry])
	return out


## Rounded slot outline in (z, y).
func _capsule(z: float, y: float, half: float, r: float) -> Array:
	var out := []
	for k in 7:
		var a := -PI / 2 + PI * k / 6
		out.append([z + half - r + cos(a) * r, y + sin(a) * r])
	for k in 7:
		var a := PI / 2 + PI * k / 6
		out.append([z - half + r + cos(a) * r, y + sin(a) * r])
	return out


func _rail(z0: float, z1: float) -> void:
	# Dovetail base plus teeth on the standard 10 mm pitch.
	Parts.sweep(_into, _poly([[-.0078, .0225], [.0078, .0225], [.0078, .0250], [.0104, .0268], [.0104, .0282], [-.0104, .0282], [-.0104, .0268], [-.0078, .0250]]), _anodised, z0, z1, .0004, not _near)
	var tooth := _poly([[-.0104, .0278], [.0104, .0278], [.0084, RAIL_TOP], [-.0084, RAIL_TOP]])
	var z := z0 + .0035
	while z < z1 - .002:
		Parts.sweep(_into, tooth, _anodised, z - .0024, z + .0024, .0004, not _near)
		z += .010


## Flash hider: collar, waist, then four long prongs with open slots between.
func _prongs(tip: float) -> void:
	var end := tip - .034
	_spun([[tip + .004, .0090], [tip + .014, .0090]], _black)
	var rim := []
	for k in 7:
		rim.append(Vector2.from_angle(deg_to_rad(lerpf(-29, 29, k / 6.0))) * .0110)
	for k in range(6, -1, -1):
		rim.append(Vector2.from_angle(deg_to_rad(lerpf(-29, 29, k / 6.0))) * .0068)
	for q in 4:
		var turned := PackedVector2Array()
		for p: Vector2 in rim:
			turned.append(p.rotated(PI / 4 + q * PI / 2))
		Parts.sweep(_into, turned, _steel, end + .003, tip + .012, .0006, not _near)
	Parts.add(_into, Parts.lathe([[end, .0068], [end, .0098], [end + .0012, .0110], [end + .0060, .0110], [end + .0060, .0068]], 32), _steel, Vector3.ZERO, Vector3.ZERO, not _near)


## The gun's own surface: colour, roughness and metal from its pictures.
static func surface(gun: String, sheet: String, close: bool, finish := "") -> Material:
	var key := "%s_%s_%s_%s" % [gun, sheet, close, finish]
	if finish and not _surfaces.has(key):
		_surfaces[key] = Materials.finished(surface(gun, sheet, close), finish)
	if not _surfaces.has(key):
		var m := StandardMaterial3D.new()
		var path := "res://models/guns/%s_%s_%%s.jpg" % [gun, sheet]
		var orm: Texture2D = load(path % "orm")
		m.albedo_texture = load(path % "base")
		m.normal_enabled = true
		m.normal_texture = load(path % "normal")
		m.normal_scale = .5 if gun == "m249" else 1.0  # its dents are drawn far too deep
		m.roughness_texture = orm
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.metallic = 1.0
		m.metallic_texture = orm
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_surfaces[key] = near(m) if close else m
	return _surfaces[key]


func _ready() -> void:
	_anodised = _mat(Color(.17, .172, .18), .35, .85)
	_steel = _mat(Color(.22, .22, .222), .75, .75, .4)
	_polymer = _mat(Color(.13, .13, .132), 0, 1.0, .8, .03)
	_black = _mat(Color(.018, .018, .02), 0, 1.0, .3, .10, .08)
	_screw = _mat(Color(.42, .42, .43), .9, .7)
	launcher = Armory.launcher(id)
	pistol = Armory.sidearm(id) and not launcher
	pumped = Armory.weapon(id).fire_mode == "pump"
	bolted = Armory.weapon(id).fire_mode == "bolt"
	by_shell = Armory.weapon(id).get("reload_style", "") == "per_shell"
	_place = PLACES[id]
	var iron: Array = _place.iron
	sight_tilt = (iron[2] - iron[0]) / (iron[1] - iron[3])
	sight_y = iron[0] + sight_tilt * iron[1]
	ahead = _place.get("ahead", 0.0)
	sight_x = _place.get("aside", 0.0)
	fore = 0.0 if pistol else float(_place.hand)
	right_hold = HandModel.on(id, "right")
	left_hold = HandModel.on(id, _part("grip") if _part("grip") in ["vert", "stub", "angled"] else "hold")
	rest_hold = left_hold
	if _part("grip") == "bipod":
		rest_hold = HandModel.moved(left_hold, Vector3(0, _place.heel[2] + .030 - _place.under, _place.heel[1] - .085 - _place.hand))
	mag_hold = HandModel.on(id, "mag")
	rack_hold = HandModel.on(id, "rack")
	work_hold = HandModel.on(id, "work")
	bolt_travel = _place.travel
	cycles = id not in ["m4", "mp5", "shotgun", "m24"]
	locks_open = id in ["m16", "m82", "glock", "deagle", "glock18", "svd", "scar", "scorpion", "m249", "m1014"]
	for n: Node3D in [magazine, bolt, muzzle, eject]:
		add_child(n)
	Parts.keeping = true
	_build()
	Parts.keeping = false
	magazine.position = mag_rest
	magazine.visible = not by_shell  # a loose shell, seen only while loading
	muzzle.position = Vector3(0, 0, muzzle_z)
	eject.position = _place.port


## Loads a gun as others hold it and shapes all that fits on it, so that the first one to turn up in a fight
## does not hold up the picture.
static func prepare(p_id: String, builds: Array) -> void:
	var path := "res://models/guns/%s.glb" % p_id
	if not _ready_made.has(path):
		_ready_made[path] = load(path)
	var here := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(here)
	for b: Dictionary in builds:
		var g := RifleModel.new(false, p_id, b)
		here.add_child(g)
		Materials.light(g)
	here.free()


func _build() -> void:
	var optic := _part("optic")
	var barrel := _part("barrel")
	var longer: float = {"long": .070, "short": -.060}.get(barrel, 0.0)
	if pistol:
		longer = .030 if barrel == "long" else 0.0
	elif id in ["m4", "mp5", "scorpion"]:  # hardly any barrel to take off
		longer = maxf(longer, -.020)
	var gone := []
	gone.append_array(["sight", "scope"] if optic else ["rail"])
	if _part("muzzle"):
		gone.append("device")
	if _part("magazine") != "loader":
		gone.append("loader")
	if _part("stock") in ["light", "none"]:
		gone.append("stock")
	var gun := (load("res://models/guns/%s.glb" % id) as PackedScene).instantiate()
	for source: MeshInstance3D in gun.find_children("*", "MeshInstance3D"):
		var part := String(source.name)
		if part in gone:
			continue
		var m := MeshInstance3D.new()
		m.mesh = source.mesh
		m.position = source.position
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _near else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for i in m.mesh.get_surface_count():
			m.set_surface_override_material(i, surface(id, m.mesh.surface_get_material(i).resource_name, _near, "" if part == "scope" or (launcher and part == "magazine") else finish))
		match part:
			"magazine":
				mag_rest = m.position
				m.position = Vector3.ZERO
				magazine.add_child(m)
				continue
			"bolt":
				bolt.add_child(m)
				continue
			"barrel":
				if not pistol:
					var length := m.position.z - float(_place.tip)
					m.scale.z = (length + longer) / length
				if barrel == "heavyb":
					m.scale *= Vector3(1.3, 1.3, 1)
			"device":
				m.position.z -= longer
			"front":
				if id == "ak47":  # stands on the end of the barrel
					m.position.z -= longer
		add_child(m)
	gun.free()
	if launcher:  # what is hidden in the tube until the rocket is taken out
		_holder(-mag_rest + Vector3(0, 0, _place.tip + .05), 1.0, magazine)
		RocketModel.tail(_into, _near, .28, false)
		_done()
	elif id == "famas" and not optic:
		_channel_sights()
	elif id == "shotgun":  # its own bead is too small to aim with
		_holder(Vector3(0, _place.iron[2], _place.iron[3] - longer))
		_box(Vector3(.0024, .0050, .0036), .0005, _anodised, Vector3(0, -.0034, 0))
		_spun([[-.0028, .0005], [-.0023, .0016], [-.0013, .0025], [0, .0028], [.0013, .0025], [.0023, .0016], [.0028, .0005]], _mat(Color(.78, .60, .28), .9, .5))
		_done()
	elif id == "m24":  # the rest of the bolt, seen when it is drawn back
		_holder(Vector3.ZERO, 1.0, bolt)
		_spun([[-.092, .0070], [-.090, .0082], [-.004, .0082]], _screw)
		_done()
	if id == "m16":  # takes the same magazine as the M4
		_borrow_magazine("m4", Vector3(0, -.0085, 0))
	_fit_magazine(_part("magazine"))
	_fit_optic(optic)
	_fit_muzzle(_part("muzzle"), _place.tip - longer)
	if not pistol:
		_fit_grip(_part("grip"))
		_fit_stock(_part("stock"))


func _borrow_magazine(from: String, shift: Vector3) -> void:
	var gun := (load("res://models/guns/%s.glb" % from) as PackedScene).instantiate()
	var source: MeshInstance3D = gun.find_child("magazine")
	var m: MeshInstance3D = magazine.get_child(0)
	m.mesh = source.mesh
	mag_rest = source.position + shift
	for i in m.mesh.get_surface_count():
		m.set_surface_override_material(i, surface(from, m.mesh.surface_get_material(i).resource_name, _near, finish))
	gun.free()


## The FAMAS model has no sights. The real ones sit low between the walls of the carrying handle.
func _channel_sights() -> void:
	var iron: Array = _place.iron
	_holder(Vector3(0, iron[0], iron[1]))
	Parts.add(_into, Parts.lathe([[0, .0027], [0, .0040], [.0004, .0044], [.0016, .0044], [.0020, .0040], [.0020, .0027], [0, .0027]], 32 if _near else 14), _anodised, Vector3.ZERO, Vector3.ZERO, not _near)
	_box(Vector3(.0056, .0080, .0020), .0004, _anodised, Vector3(0, -.0076, .0010))
	_box(Vector3(.0150, .0030, .0070), .0006, _anodised, Vector3(0, -.0112, .0010))
	_done()
	_holder(Vector3(0, iron[2], iron[3]))
	_box(Vector3(.0017, .0080, .0020), .0002, _anodised, Vector3(0, -.0040, 0))
	_done()


## Starts a holder for one attachment; the helpers build into it until _done().
func _holder(at := Vector3.ZERO, size := 1.0, parent: Node3D = self) -> void:
	_into = Node3D.new()
	parent.add_child(_into)
	_into.position = at
	_into.scale = Vector3.ONE * size


func _done() -> void:
	Parts.merge(_into)
	_into = self


func _fit_optic(kind: String) -> void:
	if kind == "":
		return
	var rail: Array = _place.rail
	var up: float = rail[0]
	if pistol:  # on the Glock it rides on the slide
		_holder(Vector3(0, up, rail[3]), 1.0, bolt if id in ["glock", "glock18"] else self)
		_mini_dot()
	else:
		up -= RAIL_TOP
		_holder(Vector3(0, up, 0))
		if id not in OWN_RAIL:
			_rail(rail[1], rail[2])
		if id == "ak47":  # the rail stands clear of the cover on an arm from the left side
			_side([[-.070, -.0300], [.010, -.0300], [.016, -.0220], [.016, .0260], [-.076, .0260], [-.076, -.0220]], .0040, .0008, _anodised, -.0205)
			_box(Vector3(.0170, .0040, .0860), .0010, _anodised, Vector3(-.0140, .0245, -.030))
			_spun([[0, .0070], [.0060, .0070], [.0072, .0058]], _screw, Vector3(-.0220, -.0160, -.030), Vector3(0, -PI / 2, 0), 18)
		_done()
		_holder(Vector3(0, up, rail[3]))
		match kind:
			"dot": _red_dot()
			"holo": _window_sight()
			"x3": _scope_3x()
	Parts.merge(_into)
	_lenses()
	_into = self
	sight_y = up + _line
	sight_tilt = 0.0


func _fit_muzzle(kind: String, tip: float) -> void:
	var size: float = _place.get("wide", 1.0)
	if pistol:
		if kind:
			tip -= .012  # a threaded end long enough to take it
		if tip < float(_place.tip):
			_holder()
			_spun([[tip, .0056], [tip + .0012, .0066], [_place.tip + .012, .0066]], _steel)
			_spun([[tip - .0004, .0046], [tip + .003, .0046]], _black)
			_done()
	if kind == "":
		muzzle_z = tip - float(_place.own)
		return
	_holder(Vector3(0, 0, tip), size)
	muzzle_z = tip + size * _muzzle_device(kind)
	_done()


## Builds a device on a barrel that ends at z = 0; returns where its own end is.
func _muzzle_device(kind: String) -> float:
	if kind == "choke":  # screws into the shotgun's barrel
		_spun([[-.030, .0098], [-.029, .0112], [.004, .0112], [.006, .0104]], _steel)
		for k in 10:
			var a := TAU * k / 10
			_box(Vector3(.0024, .0012, .0140), .0003, _black, Vector3(cos(a), sin(a), 0) * .0110 + Vector3(0, 0, -.018), Vector3(0, 0, a - PI / 2))
		_spun([[-.0304, .0080], [-.026, .0080]], _black)
		return -.030
	# Threaded collar every device screws up against.
	_spun([[.012, .0098], [.014, .0110], [.024, .0110], [.026, .0098]], _steel)
	match kind:
		"flash":
			_prongs(0)
			return -.034
		"supp":
			_spun([[-.150, .0165], [-.148, .0190], [.008, .0190], [.012, .0170]], _polymer)
			for i in 5:
				_spun([[-.0014, .01915], [.0014, .01915]], _black, Vector3(0, 0, -.010 - i * .009))
			_spun([[-.1504, .0050], [-.146, .0050]], _black)
			return -.150
		"comp":
			_spun([[-.046, .0105], [-.0445, .0120], [.010, .0120], [.012, .0105]], _steel)
			for i in 3:  # ports cut in the top push the muzzle down
				for s: float in [-1.0, 1.0]:
					_box(Vector3(.0062, .0016, .0070), .0004, _black, Vector3(s * .0052, .0106, -.008 - i * .012), Vector3(0, 0, -s * .45))
			_spun([[-.0464, .0050], [-.042, .0050]], _black)
			return -.046
	# Side-port brake.
	_side([[-.050, -.0085], [-.047, -.0115], [.010, -.0115], [.012, -.0085], [.012, .0085], [.010, .0115], [-.047, .0115], [-.050, .0085]], .0250, .0030, _steel)
	for s: float in [-1.0, 1.0]:
		for i in 2:
			_side(_capsule(-.010 - i * .021, 0, .0078, .0062), .0016, .0003, _black, s * .0120)
	_spun([[-.0504, .0050], [-.046, .0050]], _black)
	return -.050


func _fit_magazine(kind: String) -> void:
	if by_shell:
		_shells(kind)
		return
	var box: MeshInstance3D = magazine.get_child(0)
	if kind == "drum":
		box.free()
		_holder(Vector3.ZERO, 1.0, magazine)
		_drum(.066, .0235)
		_done()
		mag_hold = HandModel.moved(mag_hold, Vector3(-.022, -.010, 0), true)
	elif kind == "ext":
		box.scale.y = 1.16 if pistol else 1.30
		mag_hold = HandModel.moved(mag_hold, Vector3(0, -.015, 0), true)
	elif kind == "fast":  # shorter, with a loop under it to pull it out by
		box.scale.y = .97 if pistol else .88
		var size := box.mesh.get_aabb()
		var faces := box.mesh.get_faces()
		var at := Vector3.ZERO
		var n := 0
		for p in faces:
			if p.y < size.position.y + .008:
				at += p
				n += 1
		_holder(Vector3(0, size.position.y * box.scale.y, at.z / n), 1.0, magazine)
		for z: float in [-.014, .014]:
			_box(Vector3(.0120, .0260, .0040), .0012, _black, Vector3(0, -.0060, z))
		_box(Vector3(.0120, .0044, .0320), .0014, _black, Vector3(0, -.0185, 0))
		_done()


## The shotgun's shells: one in the hand while loading, and more tube or a row on the side.
func _shells(kind: String) -> void:
	mag_rest = Vector3(0, -.052, -.050)
	_holder(Vector3.ZERO, 1.0, magazine)
	_shell(Vector3.ZERO, Vector3.ZERO)
	_done()
	if kind == "ext":
		_holder(Vector3(0, -.0270 if id == "shotgun" else -.0300, 0))
		_spun([[_place.tip + .004, .0090], [_place.tip + .008, .0120], [-.470, .0120]], _steel)
		_done()
	elif kind == "loader" and id == "shotgun":  # the other has one of its own
		_holder(Vector3(-.0200, -.0300, -.072))
		_box(Vector3(.0050, .0340, .1120), .0012, _polymer, Vector3(.0020, 0, 0))
		for i in 5:
			_shell(Vector3(-.0085, .004, -.044 + i * .022), Vector3(PI / 2, 0, 0))
			_box(Vector3(.0190, .0160, .0010), .0003, _polymer, Vector3(-.0070, -.004, -.055 + i * .022))
		_done()


func _shell(at: Vector3, rot: Vector3) -> void:
	_spun([[-.036, .0080], [-.034, .0098], [.016, .0100]], _mat(Color(.42, .035, .03), 0, .7, .2), at, rot, 20)
	_spun([[.012, .0102], [.026, .0102], [.0262, .0112], [.028, .0112]], _mat(Color(1.0, .68, .28), .9, .6), at, rot, 20)


func _drum(depth: float, width: float) -> void:
	_side([[-depth / 2, .012], [depth / 2, .012], [depth / 2 - .002, -.060], [-depth / 2 - .004, -.060]], width, .0036, _polymer)
	var hub := Vector3(0, -.092, -.010)
	_spun([[-.030, .0470], [-.027, .0510], [.027, .0510], [.030, .0470]], _polymer, hub, Vector3(0, PI / 2, 0), 48)
	for s: float in [-1.0, 1.0]:
		_spun([[0, .0390], [.0022, .0390], [.0032, .0375]], _black, hub + Vector3(s * .0296, 0, 0), Vector3(0, s * PI / 2, 0), 40)
		_spun([[0, .0120], [.0060, .0120], [.0072, .0105]], _polymer, hub + Vector3(s * .0300, 0, 0), Vector3(0, s * PI / 2, 0), 24)
		for k in 8:
			var a := TAU * k / 8
			_box(Vector3(.0030, .0050, .0220), .0008, _polymer, hub + Vector3(s * .0322, sin(a) * .0255, cos(a) * .0255), Vector3(-a, 0, 0))


func _fit_grip(kind: String) -> void:
	if kind == "":
		return
	if kind != "bipod":  # leave room for it ahead of the hand
		fore += .035
	_holder(Vector3(0, float(_place.under) + .0205, fore + .262))
	match kind:
		"angled":
			# Low angled hand stop screwed to the underside slots.
			_side([[-.352, -.0205], [-.236, -.0205], [-.234, -.0250], [-.260, -.0330], [-.306, -.0450], [-.330, -.0520], [-.340, -.0510], [-.349, -.0430], [-.354, -.0260]], .0225, .0022, _polymer)
			if _near:
				for s: float in [-1.0, 1.0]:
					for i in 5:
						_box(Vector3(.0010, .0020, .010), .0003, _polymer, Vector3(s * .0114, -.0268 - i * .0033, -.324 - i * .002), Vector3(.2, 0, 0))
		"vert", "stub":
			# Upright grip just ahead of the hand, which braces against it.
			var low := -.098 if kind == "vert" else -.060
			_box(Vector3(.0250, .0080, .0420), .0022, _polymer, Vector3(0, -.0240, -.327))
			_spun([[0, .0125], [.006, .0140], [-.0300 - low, .0148], [-.0260 - low, .0135], [-.0240 - low, .0110]], _polymer, Vector3(0, -.0260, -.327), Vector3(PI / 2, 0, 0), 28)
			for i in int((-.034 - low) / .0075):
				_spun([[-.0012, .0151], [.0012, .0151]], _black, Vector3(0, -.0360 - i * .0075, -.327), Vector3(PI / 2, 0, 0), 28)
		"bipod":
			# The block its legs hang from, just ahead of the hand.
			_box(Vector3(.0340, .0140, .0300), .0030, _anodised, Vector3(0, -.0270, -.345))
			for s: float in [-1.0, 1.0]:
				_pin(s, -.0330, -.350, .0060, .0170, _screw, true)
			bipod = BipodModel.new(_near, _steel, _polymer)
			add_child(bipod)
			bipod.position = _into.position + Vector3(0, -.0330, -.350)
	_done()


func _fit_stock(kind: String) -> void:
	if kind == "":
		return
	if kind in ["padded", "cheek"]:
		_holder()
		_stock_extras(kind, _place.heel[0], _place.heel[1], _place.heel[2])
		_done()
		return
	if id == "mp5":  # nothing behind its end cap
		return
	# The bare tube behind the receiver, then nothing or an open frame.
	_holder(Vector3(0, float(_place.tube) + .002, 0))
	_spun([[.112, .0146], [.262, .0146], [.264, .0136]], _anodised, Vector3(0, -.002, 0))
	_box(Vector3(.0085, .0090, .140), .0012, _anodised, Vector3(0, -.0185, .190))
	_spun([[.1190, .0180], [.1200, .0190], [.1290, .0190], [.1300, .0180]], _steel, Vector3(0, -.002, 0))
	if kind == "none":
		_spun([[.258, .0160], [.260, .0172], [.272, .0172], [.275, .0150]], _polymer, Vector3(0, -.002, 0))
	else:
		_side([[.196, .0165], [.268, .0165], [.274, .0120], [.274, -.0180], [.196, -.0180]], .0330, .0060, _polymer)
		_side([[.262, .0130], [.336, .0130], [.336, .0030], [.262, .0010]], .0150, .0030, _polymer)
		_side([[.226, -.0160], [.244, -.0160], [.334, -.0800], [.334, -.0940], [.322, -.0930]], .0130, .0030, _polymer)
		_side([[.332, .0165], [.342, .0150], [.345, .0040], [.345, -.0900], [.342, -.0990], [.332, -.0990]], .0290, .0035, _polymer)
	_done()


## Padded and raised-cheek versions add to the gun's own stock.
func _stock_extras(kind: String, top: float, back: float, low: float) -> void:
	match kind:
		"padded":
			_side([[back - .004, top - .002], [back + .012, top - .004], [back + .019, top - .016], [back + .020, low + .012], [back + .014, low], [back - .004, low - .002]], .0370, .0060, _polymer)
			for i in int((top - low - .024) / .0135):
				_box(Vector3(.0300, .0030, .0020), .0005, _black, Vector3(0, top - .022 - i * .0135, back + .0198))
			_side([[back - .118, top - .008], [back - .110, top + .004], [back - .026, top + .004], [back - .018, top - .008]], .0360, .0050, _polymer)
		"cheek":
			for z: float in [back - .100, back - .044]:
				_spun([[-.016, .0036], [.012, .0036]], _screw, Vector3(0, top + .004, z), Vector3(PI / 2, 0, 0), 12)
			_side([[back - .134, top + .010], [back - .124, top + .022], [back - .026, top + .022], [back - .016, top + .010], [back - .024, top + .006], [back - .126, top + .006]], .0300, .0060, _polymer)


func _red_dot() -> void:
	# Compact tube red-dot sight on a raised mount, about 50 mm long.
	_line = DOT_Y
	var at := Vector3(0, DOT_Y, 0)
	var shell := [
		[.0060, .0128], [.0060, .0144], [.0052, .0152], [.0000, .0152], [-.0010, .0146], [-.0310, .0146],
		[-.0330, .0160], [-.0340, .0166], [-.0430, .0166], [-.0440, .0158], [-.0440, .0144]]
	Parts.add(_into, Parts.lathe(shell, 56 if _near else 16), _anodised, at, Vector3.ZERO, not _near)
	# Dark, ridged inside of the tube.
	Parts.add(_into, Parts.lathe([[.0058, .0126], [.0058, .0130], [-.0438, .0146], [-.0438, .0142]], 40 if _near else 12), _black, at, Vector3.ZERO, false)
	# Adjuster housings and caps, top and right; brightness dial on the left.
	for turn: float in [0.0, -PI / 2]:
		var out := Vector3.UP.rotated(Vector3.BACK, turn)
		var rot := Vector3(-PI / 2, 0, 0) if turn == 0.0 else Vector3(0, PI / 2, 0)
		_spun([[0, .0080], [.0035, .0076]], _anodised, at + out * .0142 + Vector3(0, 0, -.016), rot, 28)
		_spun([[.0035, .0068], [.0078, .0068], [.0086, .0060]], _polymer, at + out * .0142 + Vector3(0, 0, -.016), rot, 28)
		if _near:
			_box(Vector3(.0012, .0008, .0075) if turn == 0.0 else Vector3(.0008, .0012, .0075), .0002, _black, at + out * .0229 + Vector3(0, 0, -.016))
			for k in 16:  # knurling
				var a := TAU * k / 16
				var ring := (Vector3(cos(a), 0, sin(a)) if turn == 0.0 else Vector3(0, cos(a), sin(a))) * .0068
				_box(Vector3(.0010, .0036, .0010) if turn == 0.0 else Vector3(.0036, .0010, .0010), .0002, _polymer, at + out * .0198 + ring + Vector3(0, 0, -.016))
	_spun([[0, .0092], [.0050, .0092], [.0060, .0082]], _polymer, at + Vector3(-.0142, 0, -.016), Vector3(0, -PI / 2, 0), 28)
	# Mount: saddle under the tube, narrow riser, rail clamp with a cross bolt.
	Parts.sweep(_into, _poly([[-.0105, .0585], [-.0085, .0505], [.0085, .0505], [.0105, .0585], [.0095, .0612], [-.0095, .0612]]), _anodised, -.0350, .0080, .0012, not _near)
	_side([[-.0330, .0520], [.0050, .0520], [.0080, .0400], [.0100, .0365], [-.0390, .0365], [-.0365, .0400]], .0150, .0014, _anodised)
	Parts.sweep(_into, _poly([[-.0128, .0285], [-.0128, .0345], [-.0100, .0385], [.0100, .0385], [.0128, .0345], [.0128, .0285], [.0106, .0275], [.0106, .0316], [-.0106, .0316], [-.0106, .0275]]), _anodised, -.0390, .0100, .0008, not _near)
	_spun([[0, .0052], [.0045, .0052], [.0055, .0044]], _screw, Vector3(.0122, .0325, -.0145), Vector3(0, PI / 2, 0), 6)
	_pin(-1, .0325, -.0145, .0036, .0122, _screw, true)
	for z: float in [-.0290, .0010]:
		_pin(1, .0445, z, .0020, .0072, _screw, true)


## Holographic-style sight: a small window in a thin rounded hood on a low body.
func _window_sight() -> void:
	_line = HOLO_Y
	_window = Vector2(.0150, .0110)
	_round_window = false
	Parts.sweep(_into, _poly([[-.0128, .0318], [-.0150, .0380], [-.0150, .0480], [-.0120, .0515], [.0120, .0515], [.0150, .0480], [.0150, .0380], [.0128, .0318]]), _anodised, -.050, .036, .0012, not _near)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(.0026, .0070, .080), .0006, _anodised, Vector3(s * .0117, .0305, -.007))
	# Hood, built as a closed strip around the opening.
	var outer := []
	var inner := []
	for q: Array in [[.0110, .0690, 0], [-.0110, .0690, 90], [-.0110, .0540, 180], [.0110, .0540, 270]]:
		outer.append_array(_arc(q[0], q[1], .0072, .0100, q[2], q[2] + 90, 5))
		inner.append_array(_arc(q[0], q[1], .0046, .0074, q[2], q[2] + 90, 5))
	for i in outer.size():
		var j := (i + 1) % outer.size()
		Parts.sweep(_into, _poly([outer[i], outer[j], inner[j], inner[i]]), _anodised, -.046, -.012, .00005, false)
	for s: float in [-1.0, 1.0]:
		_side([[-.046, .0450], [.004, .0450], [-.010, .0640], [-.020, .0720], [-.044, .0720]], .0024, .0008, _anodised, s * .0186)
		_pin(s, .0430, -.036, .0026, .0150, _screw, true)
	for z: float in [.012, .024]:  # brightness buttons on the back
		_box(Vector3(.0060, .0020, .0070), .0006, _polymer, Vector3(0, .0520, z))
	_spun([[0, .0050], [.0045, .0050], [.0055, .0042]], _screw, Vector3(.0122, .0325, .010), Vector3(0, PI / 2, 0), 6)


func _scope_mount(z0: float, z1: float, ring: float) -> void:
	for z: float in [z0, z1]:
		_side([[z - .010, .0275], [z + .010, .0275], [z + .008, SCOPE_Y - ring * .6], [z - .008, SCOPE_Y - ring * .6]], .0250, .0020, _anodised)
		_spun([[z - .0085, ring + .0010], [z - .0070, ring + .0028], [z + .0070, ring + .0028], [z + .0085, ring + .0010]], _anodised, Vector3(0, SCOPE_Y, 0))
		for s: float in [-1.0, 1.0]:
			_box(Vector3(.0060, .0070, .0130), .0010, _anodised, Vector3(s * (ring + .0040), SCOPE_Y, z))
			_pin(s, .0330, z, .0036, .0122, _screw, true)


func _turret(at: Vector3, out: Vector3, r: float, height: float) -> void:
	var rot := Vector3(-PI / 2, 0, 0) if out.y > .5 else Vector3(0, signf(out.x) * PI / 2, 0)
	_spun([[0, r * .8], [height * .35, r * .8], [height * .36, r], [height * .92, r], [height, r * .85]], _anodised, at, rot, 28)
	if _near:
		for k in 20:  # knurling
			var a := TAU * k / 20
			var ring := (Vector3(cos(a), 0, sin(a)) if out.y > .5 else Vector3(0, cos(a), sin(a))) * r
			var long := height * .4
			_box(Vector3(.0010, long, .0010) if out.y > .5 else Vector3(long, .0010, .0010), .0002, _polymer, at + out * height * .66 + ring)


func _scope_glass(front: float, front_r: float, back: float, back_r: float) -> void:
	var glass := _mat(Color(.05, .06, .11), .9, .12, 0, .10, 1.0)
	_spun([[front, front_r], [front + .001, front_r]], glass, Vector3(0, SCOPE_Y, 0))
	_spun([[back - .001, back_r], [back, back_r]], glass, Vector3(0, SCOPE_Y, 0))


## Short fixed-power scope.
func _scope_3x() -> void:
	_line = SCOPE_Y
	var at := Vector3(0, SCOPE_Y, 0)
	Parts.add(_into, Parts.lathe([[-.082, .0168], [-.082, .0192], [-.080, .0200], [-.052, .0200], [-.044, .0170], [.022, .0170], [.030, .0195], [.052, .0195], [.055, .0185], [.055, .0160], [.046, .0150], [-.072, .0150]], 48 if _near else 16), _anodised, at, Vector3.ZERO, not _near)
	_scope_glass(-.076, .0168, .049, .0160)
	_scope_mount(-.034, .012, .0170)
	_turret(at + Vector3(0, .0155, -.012), Vector3.UP, .0092, .0110)
	_turret(at + Vector3(.0155, 0, -.012), Vector3.RIGHT, .0092, .0110)


## Small open red-dot sight for a pistol.
func _mini_dot() -> void:
	_line = .0165
	_window = Vector2(.0105, .0085)
	_round_window = false
	_mini_z = -.013
	_side([[-.020, -.0010], [.020, -.0010], [.019, .0050], [-.006, .0065], [-.020, .0065]], .0250, .0018, _anodised)
	for s: float in [-1.0, 1.0]:
		_side([[-.017, .0040], [-.006, .0040], [-.009, .0260], [-.016, .0260]], .0024, .0007, _anodised, s * .0122)
	_box(Vector3(.0268, .0026, .0075), .0008, _anodised, Vector3(0, .0268, -.0125))


func _lenses() -> void:
	if not _near or _part("optic") not in ["dot", "holo"]:
		return
	var holo := _part("optic") == "holo"
	var lens_z := _mini_z if _mini_z else (-.040 if holo else -.036)
	# Coated glass: nearly clear in the middle, faint colour towards the rim.
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0, .62, .9, 1])
	g.colors = PackedColorArray([Color(.55, .75, .85, .03), Color(.45, .65, .80, .05), Color(.25, .30, .55, .16), Color(.03, .03, .05, .55)])
	var tint := GradientTexture2D.new()
	tint.gradient = g
	tint.fill = GradientTexture2D.FILL_RADIAL
	tint.fill_from = Vector2(.5, .5)
	tint.fill_to = Vector2(1, .5)
	tint.width = 128
	tint.height = 128
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_texture = tint
	glass.roughness = .04
	glass.metallic_specular = .3
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	if holo or _mini_z:
		glass.albedo_texture = null
		glass.albedo_color = Color(.45, .62, .75, .05)
		var sheet := QuadMesh.new()
		sheet.size = Vector2(.0312, .0296) if holo else Vector2(.0228, .0200)
		Parts.add(_into, sheet, near(glass), Vector3(0, _line - (.0035 if holo else .0005), lens_z), Vector3.ZERO, false)
	else:
		Parts.add(_into, Parts.disc(.0140, 40), near(glass), Vector3(0, _line, lens_z), Vector3.ZERO, false)
		_window = Vector2.ONE * .0130
	# The aiming point itself, drawn as a soft red spot on the front lens.
	var spot := g.duplicate()
	spot.offsets = PackedFloat32Array([0, .26, .36, 1])
	spot.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, .9, .9, 1), Color(1, .5, .5, .22), Color(1, .3, .3, 0)])
	if holo:  # ring around a small dot
		spot.offsets = PackedFloat32Array([0, .05, .08, .80, .84, .90, .94, 1])
		var on := Color(1, .85, .85, 1)
		var off := Color(1, .3, .3, 0)
		spot.colors = PackedColorArray([on, on, off, off, on, on, off, off])
	var soft := tint.duplicate()
	soft.gradient = spot
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color(2.6, .16, .10)
	red.albedo_texture = soft
	red.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	red.render_priority = 2
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (.0100 if holo else .0021)
	_dot = Parts.add(_into, quad, near(red), Vector3(0, _line, lens_z + .0005), Vector3.ZERO, false)


## A real red dot is projected to infinity: it marks where the barrel points
## whatever the eye position, and is only seen by an eye behind the glass.
func aim_dot(eye: Vector3) -> void:
	if _dot == null:
		return
	var local := (_dot.get_parent() as Node3D).to_local(eye)
	_dot.position.x = local.x
	_dot.position.y = local.y
	var off := Vector2(local.x, local.y - _line)
	_dot.visible = off.length() < _window.x if _round_window else absf(off.x) < _window.x and absf(off.y) < _window.y
