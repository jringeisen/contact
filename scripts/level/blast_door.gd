class_name BlastDoor
extends Node3D
## A steel door that drops from the wall above a doorway and is drawn up into it again. The level
## says how high it hangs, tick by tick (Level.keep_time), so it is in the same place for everyone
## who plays together. It stands on the origin; people pass along z.

const HEIGHT := 2.6  ## of the doorway
const THICK := .44
const DUCK := Soldier.STAND_HEIGHT + .3  ## a gap lower than this makes those under it crouch
const OUT := Soldier.CROUCH_HEIGHT + .22  ## and lower than this pushes them out
const PUSH := 3.2  ## metres a second
const RED := Color(1.0, .13, .08)
const GREEN := Color(.15, 1.0, .45)
const AMBER := Color(1.0, .55, .06)

var wide := 2.6
var lift := 1.0  ## 0 is shut, 1 is all the way up
var open := true  ## whether bots may count on getting through
var colour := GREEN  ## of its lamps, and on the map

var _leaf := Node3D.new()
var _body := StaticBody3D.new()
var _signs: Array[StandardMaterial3D] = []
var _words: Array[Label3D] = []
var _links: Array[RID] = []


func _init(width := 2.6) -> void:
	wide = width


## Draws it with the level's light. `dark` and `striped` are the paint of the leaf and of its lower edge.
func build(area: ScannedArea, coat: Color) -> void:
	add_child(_leaf)
	var steel := Materials.placed(_paint(coat), area)
	var rib := Materials.placed(_paint(coat.darkened(.3)), area)
	var hazard := Materials.placed(_paint(Color(1.0, .66, .08)), area)
	var black := Materials.placed(_paint(Color(.05, .05, .05)), area)
	var full := wide + .2  # it runs in grooves at the sides
	_block(steel, Vector3(0, HEIGHT / 2 + .05, 0), Vector3(full, HEIGHT + .1, THICK - .12))
	for side: float in [-1.0, 1.0]:
		for y: float in [.62, 1.3, 1.98]:
			_block(rib, Vector3(0, y, side * (THICK / 2 - .04)), Vector3(wide, .16, .08))
		for x: float in [-wide / 2 + .12, wide / 2 - .12, 0.0]:
			_block(rib, Vector3(x, HEIGHT / 2, side * (THICK / 2 - .04)), Vector3(.18, HEIGHT, .075))
		_block(hazard, Vector3(0, .15, side * (THICK / 2 - .03)), Vector3(wide, .3, .075))
		var n := roundi(wide / .42)
		for i in n:
			var slant := _block(black, Vector3((i + .5 - n / 2.0) * wide / n, .15, side * (THICK / 2 + .002)), Vector3(.13, .27, .02))
			slant.basis = Basis(Vector3(1, 0, 0), Vector3(.42, 1, 0), Vector3(0, 0, 1))
	_block(black, Vector3(0, .02, 0), Vector3(full, .04, THICK))
	# A lamp over the doorway on each side, green when open.
	for side: float in [-1.0, 1.0]:
		var m := Materials.glow(GREEN, 1.2 if Materials.simple() else 3.0)  # or OpenGL shows it white
		_signs.append(m)
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.5, .09, .07)
		mi.mesh = box
		mi.material_override = m
		mi.position = Vector3(0, HEIGHT + .16, side * .43)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_to_group("overlay")
		add_child(mi)
		var words := Label3D.new()
		words.font_size = 72
		words.pixel_size = .0036
		words.outline_size = 0
		words.modulate = Color(1, .93, .8)
		words.position = Vector3(0, HEIGHT + .4, side * .43)
		words.rotation.y = 0.0 if side > 0 else PI
		words.double_sided = false
		add_child(words)
		_words.append(words)
	_body.collision_layer = Soldier.LAYER_WORLD
	_body.collision_mask = 0
	_body.set_meta("surface", "metal")
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(full, HEIGHT + .1, THICK)
	c.shape = s
	c.position.y = HEIGHT / 2 + .05
	_body.add_child(c)
	add_child(_body)
	raise(1.0)


func _paint(color: Color) -> StandardMaterial3D:
	return Materials.get_material("metal", color, 1.6, .35)


func _block(mat: Material, at: Vector3, size: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = at
	mi.add_to_group("overlay")  # it moves, so bullets leave no marks that would stay behind
	_leaf.add_child(mi)
	return mi


## A way through for bots, which `allow` opens and shuts. The ground under the door is not in the
## level's own ways: see Level.keep_time.
func link(map: RID) -> void:
	for x: float in ([-wide / 4, wide / 4] if wide > 2.0 else [0.0]):
		var rid := NavigationServer3D.link_create()
		NavigationServer3D.link_set_map(rid, map)
		NavigationServer3D.link_set_bidirectional(rid, true)
		NavigationServer3D.link_set_start_position(rid, to_global(Vector3(x, .05, -.95)))
		NavigationServer3D.link_set_end_position(rid, to_global(Vector3(x, .05, .95)))
		NavigationServer3D.link_set_enabled(rid, open)
		_links.append(rid)


func allow(on: bool) -> bool:
	if on == open:
		return false
	open = on
	for rid in _links:
		NavigationServer3D.link_set_enabled(rid, on)
	return true


func raise(to: float) -> void:
	lift = to
	_leaf.position.y = to * HEIGHT
	_body.position.y = to * HEIGHT


func show_sign(color: Color, text: String) -> void:
	colour = color
	for w in _words:
		if w.text != text:
			w.text = text
	for m in _signs:
		if m.emission != color:
			m.emission = color
			m.albedo_color = color


## Whoever is under it as it comes down has to duck, and in the end is pushed out to the nearer side.
func mind(s: Soldier, delta: float) -> void:
	var gap := lift * HEIGHT
	if gap >= DUCK:
		return
	var here := to_local(s.global_position)
	var reach := THICK / 2 + Soldier.RADIUS
	if absf(here.z) >= reach or absf(here.x) > wide / 2 + .1 or here.y > gap or here.y < -.5:
		return
	s.state.low_left = maxf(s.state.low_left, .1)
	if gap >= OUT:
		return
	var way := to_global(Vector3(0, 0, signf(here.z) if here.z else 1.0)) - global_position
	s.global_position += way * minf(PUSH * delta, reach + .01 - absf(here.z))
	var into := s.velocity.dot(way)
	if into < 0.0:
		s.velocity -= way * into


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for rid in _links:
			NavigationServer3D.free_rid(rid)
