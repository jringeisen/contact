class_name Minimap
extends Control
## The plan of the level, which BigMap draws, and which enemies have lately given themselves away: by firing a gun
## that is not suppressed close enough, by wading, or to a recon sweep. Nothing of it is on the screen by itself;
## Hud marks those a sweep has found.

const REACH := 30.0  ## metres from the middle to the rim
const RADIUS := 122.0  ## on screen
const PING_TIME := 2.2
const BORDER := 40.0  ## metres of empty ground drawn past the edge, more than REACH
const PX_PER_M := 6.0

var game: Match
var soldier: Soldier
var input: LocalInput
var _sweeps := {}  ## recon Support -> sweeps shown
var pings := {}  ## enemy -> [where they fired, age]
var found := {}  ## enemy -> seconds since a recon sweep found them

var reach := REACH  ## metres from the middle to the rim, as it is now
var _view: FirstPersonView  ## in Closing Ground, where the view can be with someone else

var _scale := PX_PER_M
var _half: Vector2  ## of the level. The last frame of a round may come after the level is gone.
var _picture := SubViewport.new()


func setup(p_match: Match, s: Soldier, p_input: LocalInput) -> void:
	game = p_match
	soldier = s
	input = p_input
	for other in game.soldiers:
		if other.state.team != soldier.state.team:
			other.fired.connect(func(from: Vector3, _hits: Array) -> void:
				if from.distance_to(soldier.eye()) < other.weapon.ping_radius:
					pings[other] = [from, 0.0])
	game.waded.connect(func(s: Soldier, loud: bool) -> void:
		if loud and s.state.team != soldier.state.team and s.global_position.distance_to(soldier.global_position) < Tuning.rounds().wade_heard_m:
			pings[s] = [s.global_position, 0.0])
	game.killed.connect(func(victim: Soldier, _k: Soldier, _h: bool, _how: String) -> void:
		pings.erase(victim)
		found.erase(victim))


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_half = game.level.half
	# The level never changes, so its plan is drawn once and then reused.
	_scale = minf(PX_PER_M, 2048.0 / maxf(_span().x, _span().y))  # a large level gets a coarser plan
	_picture.size = Vector2i(_span() * _scale)
	_picture.disable_3d = true
	_picture.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_picture)
	var plan := Plan.new()
	plan.half = _half
	plan.scale_ = _scale
	plan.shore = game.level.shore
	plan.roads = game.level.roads
	plan.shapes = _footprints()
	plan.pools = game.level.pools
	_picture.add_child(plan)


func _span() -> Vector2:
	return (_half + Vector2.ONE * BORDER) * 2


## Ground outline of everything that blocks a person: [polygon, height], lowest first.
func _footprints() -> Array:
	var out := []
	var all := game.level.get_children()
	for one in game.level.breakables:
		all.append_array(one.get_children())
	for body in all:
		if not body is StaticBody3D or not body.collision_layer & Soldier.LAYER_WORLD or body.has_meta("moves"):
			continue
		for c in body.get_children():
			if not c is CollisionShape3D or not c.shape is BoxShape3D and not c.shape is CylinderShape3D:
				continue
			var half: Vector3 = c.shape.size / 2 if c.shape is BoxShape3D else Vector3(c.shape.radius, c.shape.height / 2, c.shape.radius)
			var box: AABB = c.transform * AABB(-half, half * 2)
			var ground: float = game.level.floor_at(box.get_center())
			if box.end.y < ground + .8 or box.position.y > ground + 1.7:  # underfoot, or overhead like a roof
				continue
			var points := PackedVector2Array()
			for x: float in [-1.0, 1.0]:
				for y: float in [-1.0, 1.0]:
					for z: float in [-1.0, 1.0]:
						var p: Vector3 = c.transform * (half * Vector3(x, y, z))
						points.append((Vector2(p.x, p.z) + _span() / 2) * _scale)
			var hull := Geometry2D.convex_hull(points)
			hull.remove_at(hull.size() - 1)  # repeats the first point
			if hull.size() >= 3:
				out.append([hull, box.end.y - ground])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	return out


class Plan extends Control:
	var half: Vector2  ## of the level, in metres
	var scale_ := PX_PER_M
	var shore: PackedVector2Array  ## in place of the whole rectangle, if there is one
	var roads := []
	var shapes := []
	var pools: Array[Rect2] = []

	func _draw() -> void:
		var middle := (half + Vector2.ONE * BORDER) * scale_
		var ground := half * scale_
		draw_rect(Rect2(Vector2.ZERO, middle * 2), Color(.06, .07, .08))
		if shore.is_empty():
			draw_rect(Rect2(middle - ground, ground * 2), Color(.20, .22, .235))
		else:
			draw_colored_polygon(Transform2D(0, Vector2.ONE * scale_, 0, middle) * shore, Color(.20, .22, .235))
		for r in pools:
			draw_rect(Rect2(middle + r.position * scale_, r.size * scale_), Color(.13, .25, .31))
		for r: Array in roads:
			draw_polyline(Transform2D(0, Vector2.ONE * scale_, 0, middle) * (r[1] as PackedVector2Array), Color(.30, .33, .35), r[0] * 2 * scale_)
		for s: Array in shapes:
			# From its own corner: far from the corner of the map, one of a quarter of a dot is lost in rounding and gives an error.
			draw_set_transform(s[0][0])
			draw_colored_polygon(Transform2D(0, -s[0][0]) * (s[0] as PackedVector2Array), Color(.36, .39, .41) if s[1] < 1.7 else Color(.58, .61, .62))


func _process(delta: float) -> void:
	_sweep()
	for s: Soldier in game.devices.marks:
		if game.devices.marked(s, soldier.state.team):
			pings[s] = [s.global_position, 0.0]
	for s: Soldier in pings.keys():
		pings[s][1] += delta
		if pings[s][1] > PING_TIME:
			pings.erase(s)
	for s: Soldier in found.keys():
		found[s] += delta
		if found[s] > PING_TIME or not s.state.on_foot():
			found.erase(s)


## A recon sweep by our side shows every enemy, wherever they are, each time it comes round.
func _sweep() -> void:
	if game.royale:
		var radar := game.royale.sweeping(soldier.state.team, game.now())
		if radar != Vector3.INF and game.tick % 90 < 12:  # each time it comes round
			for s in game.soldiers:
				if s.state.team != soldier.state.team and s.state.on_foot() and s.global_position.distance_to(radar) < float(Tuning.royale().sweep_m):
					found[s] = 0.0
	for sup: Support in game.supports:
		if sup.kind != Support.Kind.RECON or sup.owner.state.team != soldier.state.team:
			continue
		var n := floori(sup.age(game.now()) / maxf(.5, Tuning.streaks().recon_sweep))
		if n >= 0 and n != _sweeps.get(sup, -1):
			_sweeps[sup] = n
			Sfx.play_ui("radar", -16)
			for s in game.soldiers:
				if s.state.team != soldier.state.team and s.state.on_foot() and not s.has_specialty("quiet"):
					pings[s] = [s.global_position, 0.0]
					found[s] = 0.0


## Where a point in the level falls on the map, from its middle.
func place(at: Vector3) -> Vector2:
	var to := Basis(Vector3.UP, input.yaw).inverse() * (at - _here())
	return Vector2(to.x, to.z) * RADIUS / reach


func watch(view: FirstPersonView) -> void:
	_view = view


## The plan of the whole level, and where a place is on it, from 0 to 1.
func plan() -> Texture2D:
	return _picture.get_texture()


func on_plan(at: Vector3) -> Vector2:
	return (Vector2(at.x, at.z) + _span() / 2) / _span()


## Metres across the plan.
func _whole() -> float:
	return _span().x


func _here() -> Vector3:
	if _view:
		return RoyaleView.shown_feet(_view.watched if _view.watched else soldier)
	return soldier.get_global_transform_interpolated().origin
