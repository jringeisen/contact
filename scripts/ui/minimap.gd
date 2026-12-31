class_name Minimap
extends Control
## Round map that turns with the player. Teammates always show; an enemy shows
## for a moment after firing a gun that is not suppressed, if close enough.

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
	game.killed.connect(func(victim: Soldier, _k: Soldier, _h: bool, _how: String) -> void: pings.erase(victim))


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2.ONE * RADIUS * 2
	size = custom_minimum_size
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
	queue_redraw()


## A recon sweep by our side shows every enemy, wherever they are, each time it comes round.
func _sweep() -> void:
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


## Seconds of recon left for our side.
func recon_left() -> float:
	var left := 0.0
	for sup: Support in game.supports:
		if sup.kind == Support.Kind.RECON and sup.owner.state.team == soldier.state.team:
			left = maxf(left, sup.lasts() - sup.age(game.now()))
	return left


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


func _draw() -> void:
	var c := Vector2.ONE * RADIUS
	var here := _here()
	var turn := Basis(Vector3.UP, input.yaw)
	var rim := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 64:
		var v := Vector2.from_angle(TAU * i / 64) * RADIUS
		var p := here + turn * Vector3(v.x, 0, v.y) * reach / RADIUS
		rim.append(c + v)
		uvs.append((Vector2(p.x, p.z) + _span() / 2) / _span())
	draw_polygon(rim, PackedColorArray([Color(1, 1, 1, .84)]), uvs, _picture.get_texture())
	draw_arc(c, RADIUS, 0, TAU, 96, Color(0, 0, 0, .7), 5, true)
	draw_arc(c, RADIUS, 0, TAU, 96, Color(Hud.INK, .55), 1.5, true)
	_draw_train(c)
	if game.royale:
		_draw_area(c)
	if recon_left() > 0.0:  # a line sweeping round
		var a := fmod(recon_left() / maxf(.5, Tuning.streaks().recon_sweep), 1.0) * -TAU
		for i in 14:
			var p := Vector2.from_angle(a - i * .035) * RADIUS
			draw_line(c, c + p, Color(Hud.ALLY, .5 * (1 - i / 14.0)), 3.0)
	for carrier: Carrier in game.level.carriers if is_instance_valid(game.level) else []:
		var at := carrier.at(game.on_screen())
		if Vector2(at.x - here.x, at.z - here.z).length() < REACH + 4:
			var shape := PackedVector2Array()
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				shape.append(c + place(at + Vector3(carrier.size.x * corner.x, 0, carrier.size.y * corner.y) / 2))
			for part in Geometry2D.intersect_polygons(shape, rim):
				draw_colored_polygon(part, Color(Hud.INK, .35))
	for d: BlastDoor in game.level.doors if is_instance_valid(game.level) else []:
		var across := d.global_basis.x * d.wide / 2
		var p := place(d.global_position - across)
		var q := place(d.global_position + across)
		if maxf(p.length(), q.length()) < RADIUS - 3:
			draw_line(c + p, c + q, Color(0, 0, 0, .7), 7.5, true)
			draw_line(c + p, c + q, d.colour, 4.5, true)
	for g in game.grenades:
		if g.kind != "frag":
			continue
		if g.global_position.distance_to(here) < reach:
			draw_circle(c + place(g.global_position), 3.5, Hud.GOLD, true, -1, true)
	for p in game.points:
		var at := c + place(p.at).limit_length(RADIUS - 12)
		var ink := PointsHud.color_of(p.team, soldier.state.team)
		draw_circle(at, 10.0, Color(0, 0, 0, .65), true, -1, true)
		draw_arc(at, 9.5, 0, TAU, 28, ink, 1.8, true)
		var font := ThemeDB.fallback_font
		draw_string(font, at + Vector2(-font.get_string_size(p.letter(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x / 2, 4.8), p.letter(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ink)
	for s in game.soldiers:
		if s == (_view.watched if _view and _view.watched else soldier) or s.state.team != soldier.state.team or not s.state.alive:
			continue
		var at := place(RoyaleView.shown_feet(s))
		var far := at.length() > RADIUS - 9
		_arrow(c + at.limit_length(RADIUS - 9), input.yaw - s.state.yaw, 7.0, Color(Hud.ALLY, .6 if far else 1.0))
	for p: Array in pings.values():
		var at := c + place(p[0]).limit_length(RADIUS - 8)
		var fade := clampf((PING_TIME - p[1]) * 1.5, 0, 1)
		draw_circle(at, 7.0, Color(0, 0, 0, .6 * fade), true, -1, true)
		draw_circle(at, 5.2, Color(1.0, .30, .20, fade), true, -1, true)
	_arrow(c, 0, 8.5, Hud.INK)


## The part of a passing train that is on the map.
func _draw_train(c: Vector2) -> void:
	var train := game.level.train if is_instance_valid(game.level) else null
	if train == null or not train.about(game.now()):
		return
	var here := _here()
	var aside := train.x - here.x
	if absf(aside) >= REACH - 2.0:
		return
	var reach := sqrt(pow(REACH - 1.5, 2) - aside * aside)
	var front := train.front(game.now())
	var tail := front - train.way_at(game.now()).z * train.long
	var low := maxf(minf(front, tail), maxf(here.z - reach, -_half.y))
	var high := minf(maxf(front, tail), minf(here.z + reach, _half.y))
	if low < high:
		var w := 2.9 * RADIUS / REACH
		draw_line(c + place(Vector3(train.x, 0, low)), c + place(Vector3(train.x, 0, high)), Color(0, 0, 0, .6), w + 3)
		draw_line(c + place(Vector3(train.x, 0, low)), c + place(Vector3(train.x, 0, high)), Color(1, .62, .2, .95), w)


## The edge of the area now, and of the next one, as far as they cross the map; and cars.
func _draw_area(c: Vector2) -> void:
	var now := game.now()
	var next := game.royale.next_area(now)
	for ring: Array in [[game.royale.area(now), RoyaleHud.AMBER, 3.0], [next, Color.WHITE, 1.8]]:
		var line := PackedVector2Array()
		var wide: float = ring[0][1]
		var n := clampi(int(wide * 1.5), 48, 360)
		for i in n + 1:
			var a := TAU * i / n
			var p: Vector2 = place(ring[0][0] + Vector3(cos(a), 0, sin(a)) * wide)
			if p.length() < RADIUS - 2:
				line.append(c + p)
			else:
				if line.size() > 1:
					draw_polyline(line, ring[1], ring[2], true)
				line.clear()
		if line.size() > 1:
			draw_polyline(line, ring[1], ring[2], true)
	for car: Car in game.royale.cars:
		var p := place(car.place().origin)
		if not car.gone and p.length() < RADIUS - 6:
			draw_rect(Rect2(c + p - Vector2(3, 3), Vector2(6, 6)), Color(.95, .95, .9, .85))


## Arrowhead pointing up the map at angle 0, clockwise from there.
func _arrow(at: Vector2, angle: float, r: float, color: Color) -> void:
	var shape := PackedVector2Array()
	var edge := PackedVector2Array()
	for p: Vector2 in [Vector2(0, -1.25), Vector2(.85, .95), Vector2(0, .5), Vector2(-.85, .95)]:
		shape.append(at + p.rotated(angle) * r)
		edge.append(at + p.rotated(angle) * (r + 2.2))
	draw_colored_polygon(edge, Color(0, 0, 0, .65 * color.a))
	draw_colored_polygon(shape, color)
