class_name BigMap
extends Control
## The whole island at once, in Closing Ground: the names of places, the area now and next, the way the
## helicopters fly, and the player's squad. North, which is -z, is up.

var map: Minimap
var game: Match
var soldier: Soldier
var _font := FontVariation.new()


func setup(p_map: Minimap, s: Soldier) -> void:
	map = p_map
	game = map.game
	soldier = s
	visible = false


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_font.base_font = ThemeDB.fallback_font
	_font.variation_embolden = .7


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _text(at: Vector2, s: String, px: int, color: Color) -> void:
	at.x -= _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / 2
	draw_string_outline(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 5, Color(0, 0, 0, .7 * color.a))
	draw_string(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _draw() -> void:
	var royale := game.royale
	var side := minf(size.x, size.y) * .86
	var from := (size - Vector2.ONE * side) / 2
	var frame := Rect2(from, Vector2.ONE * side)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, .45))
	draw_texture_rect(map.plan(), frame, false, Color(1, 1, 1, .97))
	draw_rect(frame, Color(Hud.INK, .5), false, 1.5)
	var per_m := side / map._whole()
	var at := func(p: Vector3) -> Vector2: return from + map.on_plan(p) * side
	var now := game.now()
	var a := royale.area(now)
	var next := royale.next_area(now)
	_ring(at.call(a[0]), a[1] * per_m, RoyaleHud.AMBER, 3.0, frame)
	if next[1] > 0.0:
		_ring(at.call(next[0]), next[1] * per_m, Color.WHITE, 2.0, frame)
	if now / Royale.TICKS < royale.off_land:
		var speed: float = Tuning.royale().flight_speed
		var here: Vector3 = royale.from + royale.along * now / Royale.TICKS * speed
		var on: Vector3 = royale.from + royale.along * royale.over_land * speed
		var off: Vector3 = royale.from + royale.along * royale.off_land * speed
		draw_dashed_line(at.call(on), at.call(off), Color(Hud.INK, .8), 2.0, 9.0)
		var p: Vector2 = at.call(here)
		if frame.has_point(p):
			_arrow(p, atan2(royale.along.x, -royale.along.z), 11.0, Hud.INK)
	var later := royale.foreseen(soldier.state.team, now)
	if later:  # seen from the lighthouse
		_ring(at.call(later[0]), later[1] * per_m, Color(1.0, .88, .5), 2.0, frame)
		_text(at.call(later[0]), "after that", 14, Color(1.0, .88, .5))
	for s: Soldier in map.found:
		draw_circle(at.call(s.global_position), 4.5, Hud.ENEMY, true, -1, true)
	for c in royale.on_air:
		if c.radio.kind == "supply":
			var p: Vector2 = at.call(c.over)
			draw_arc(p, 11, 0, TAU, 32, RoyaleHud.AMBER, 2.5, true)
			RoyaleHud.radio_sign(self, "supply", p, 9.0, RoyaleHud.AMBER)
	for r in royale.radios:
		var p: Vector2 = at.call(r.at)
		var busy := royale.on_air.any(func(c: Royale.Call) -> bool: return c.radio == r)
		if busy:  # for everyone to see
			var k := fmod(Time.get_ticks_msec() / 1000.0, 1.2) / 1.2
			draw_arc(p, 8 + 18 * k, 0, TAU, 40, Color(RoyaleHud.AMBER, 1 - k), 3.0, true)
		if busy or not r.used:
			RoyaleHud.radio_sign(self, r.kind, p, 9.0, RoyaleHud.AMBER if busy else Hud.INK)
	for n: Array in game.level.names():
		_text(at.call(n[1]) + Vector2(0, -14), n[0], 17, Color(Hud.INK, .92))
	for c: Car in royale.cars:
		if not c.gone:
			draw_rect(Rect2(at.call(c.place().origin) - Vector2(2.5, 2.5), Vector2(5, 5)), Color(.95, .95, .9, .8))
	for s: Soldier in royale.squad(soldier.state.team):
		if s.state.alive:
			var p: Vector2 = at.call(RoyaleView.shown_feet(s))
			if frame.has_point(p):
				_arrow(p, -s.state.yaw if s != soldier else -map.input.yaw, 9.0, Hud.INK if s == soldier else Hud.ALLY)
	for m in royale.marks_of(soldier.state.team):
		var p: Vector2 = at.call(m.at)
		if frame.has_point(p):
			RoyaleHud.sign_of(self, m.kind, p, 7.0, RoyaleHud.mark_ink(m.kind))
	_text(Vector2(size.x / 2, from.y + side - 12), "%s  close the map" % KeyBindings.key("map"), 16, Color(Hud.INK, .7))


## A circle, only where it is on the map.
func _ring(middle: Vector2, r: float, color: Color, wide: float, frame: Rect2) -> void:
	var line := PackedVector2Array()
	for i in 181:
		var p := middle + Vector2.from_angle(TAU * i / 180) * r
		if frame.has_point(p):
			line.append(p)
		else:
			if line.size() > 1:
				draw_polyline(line, color, wide, true)
			line.clear()
	if line.size() > 1:
		draw_polyline(line, color, wide, true)


func _arrow(at: Vector2, angle: float, r: float, color: Color) -> void:
	var shape := PackedVector2Array()
	var edge := PackedVector2Array()
	for p: Vector2 in [Vector2(0, -1.25), Vector2(.85, .95), Vector2(0, .5), Vector2(-.85, .95)]:
		shape.append(at + p.rotated(angle) * r)
		edge.append(at + p.rotated(angle) * (r + 2.5))
	draw_colored_polygon(edge, Color(0, 0, 0, .7))
	draw_colored_polygon(shape, color)
