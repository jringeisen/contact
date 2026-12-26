class_name PointsHud
extends Control
## Everything on screen about the points to capture: a badge for each under the score, a
## marker where each one is, and how it goes while the player stands on one.

const EDGE := Vector2(90, 180)  ## how near the edge of the screen a marker may go
const FOOT := 300.0  ## and the bottom, where the ammunition and rewards are
const WARN_EVERY := 8.0

var game: Match
var soldier: Soldier
var camera: Camera3D
var hud: Hud
var _time := 0.0
var _quiet := []  ## seconds since each point was last under attack
var _said := []  ## and since the player was told


static func color_of(team: int, ours: int) -> Color:
	return Color(.90, .92, .90) if team < 0 else (Hud.ALLY if team == ours else Hud.ENEMY)


func setup(p_hud: Hud) -> void:
	hud = p_hud
	game = hud.game
	soldier = hud.soldier
	camera = hud.camera
	for p in game.points:
		_quiet.append(99.0)
		_said.append(99.0)
	game.point_changed.connect(_on_changed)


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func _on_changed(p: ControlPoint, team: int, _by: Array) -> void:
	var ours := soldier.state.team
	if team < 0:
		return
	hud.alert("%s took %s" % ["We" if team == ours else "The enemy", p.letter()], team == ours)
	Sfx.play_ui("radio" if team == ours else "alarm", -8)


func _process(delta: float) -> void:
	_time += delta
	var ours := soldier.state.team
	for p in game.points:
		_quiet[p.id] += delta
		_said[p.id] += delta
		if p.team == ours and p.here[1 - ours] > 0:
			if _quiet[p.id] > 2.0 and _said[p.id] > WARN_EVERY and not p.inside(soldier.global_position):
				_said[p.id] = 0.0
				hud.alert("%s is under attack" % p.letter(), false)
				Sfx.play_ui("alarm", -13)
			_quiet[p.id] = 0.0
	queue_redraw()


func _draw() -> void:
	var middle := size.x / 2
	var under: ControlPoint
	for p in game.points:
		if soldier.state.alive and p.inside(soldier.global_position):
			under = p
		_badge(Vector2(middle + (p.id - (game.points.size() - 1) / 2.0) * 50, 134), 17, p, 1.0)
	for p in game.points:
		if p != under and not soldier.looks_through_scope():
			_marker(p)
	if under:
		_standing(under)


## A letter in the colour of whoever holds the point, in a ring that shows how much of it.
## It blinks while someone is taking it.
func _badge(at: Vector2, r: float, p: ControlPoint, alpha: float) -> void:
	var ours := soldier.state.team
	var ink := color_of(p.team, ours)
	var taking: bool = (p.here[0] > 0 or p.here[1] > 0) and not (p.team >= 0 and p.safe(p.team))
	var blink := .55 + .45 * sin(_time * 9) if taking else 1.0
	draw_circle(at, r + 3, Color(0, 0, 0, .55 * alpha), true, -1, true)
	if p.team >= 0:
		draw_circle(at, r - 2, Color(ink, (.35 + .5 * blink) * alpha), true, -1, true)
	var by := 0 if p.hold > 0 else 1
	if p.hold != 0.0:
		draw_arc(at, r + .5, -PI / 2, -PI / 2 + TAU * p.share(by), 40, Color(color_of(by, ours), alpha), 3.0, true)
	else:
		draw_arc(at, r + .5, 0, TAU, 40, Color(ink, .4 * alpha), 1.5, true)
	var px := roundi(r * 1.2)
	hud.write(self, at + Vector2(0, px * .37), p.letter(), px, Color(Color(.05, .07, .09) if p.team >= 0 else Hud.INK, alpha), p.team < 0)


## Kept on the screen when the point is out of view, at the side it is on.
func _marker(p: ControlPoint) -> void:
	var world := p.at + Vector3.UP * 2.4
	var local := camera.global_transform.affine_inverse() * world
	var c := size / 2
	var at := camera.unproject_position(world) if local.z < -.1 else Vector2.INF
	var room := Rect2(EDGE, size - EDGE - Vector2(EDGE.x, FOOT))
	if not room.has_point(at):
		var way := (at - c) if local.z < -.1 else Vector2(local.x, maxf(absf(local.y), .3 * absf(local.x)))
		if way.length() < .001:
			way = Vector2.DOWN
		var high := c.y - room.position.y if way.y < 0 else room.end.y - c.y
		at = c + way * minf(room.size.x / 2 / maxf(.001, absf(way.x)), high / maxf(.001, absf(way.y)))
	var alpha := .9
	if soldier.state.alive:  # not in the way of the sights
		alpha = lerpf(.3 if soldier.state.aim_amount > .5 else .55, .9, smoothstep(60, 200, at.distance_to(c)))
	_badge(at, 15, p, alpha)
	hud.write(self, at + Vector2(0, 36), "%d m" % roundi(p.at.distance_to(soldier.global_position)), 15, Color(Hud.INK, alpha))


## Says what is going on at the point the player stands on.
func _standing(p: ControlPoint) -> void:
	var ours := soldier.state.team
	var at := size / 2 + Vector2(0, 218)
	var text := "Holding %s"
	var ink := Hud.ALLY
	var full := p.share(ours)
	if p.contested():
		text = "%s is contested"
		ink = Hud.GOLD
		full = absf(p.hold)
	elif p.team == 1 - ours:
		text = "Clearing %s"
		ink = Hud.ENEMY
		full = p.share(1 - ours)
	elif not p.safe(ours):
		text = "Taking %s" if p.team < 0 else "Securing %s"
	hud.write(self, at, text % p.letter(), 21, ink, true)
	draw_rect(Rect2(at + Vector2(-110, 12), Vector2(220, 7)), Hud.SHADE)
	draw_rect(Rect2(at + Vector2(-110, 12), Vector2(220 * full, 7)), ink)
