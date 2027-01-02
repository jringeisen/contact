class_name RoyaleHud
extends Control
## Everything on screen that only Closing Ground has: squads left, the area's clock, the player's own squad,
## armor, what a key would do here, and the map of the whole island.

const AMBER := Color(1.0, .62, .28)
const STEEL := Color(.45, .72, 1.0)
const EDGE := 56.0

var _spares := 0  ## plates carried and armor worn when last drawn, to hear one go on
var _armor_was := 0.0
var hud: Hud
var game: Match
var royale: Royale
var soldier: Soldier
var input: LocalInput
var view: FirstPersonView
var map: Minimap

var _found: Royale.Loot  ## what F would pick up
var _car: Car  ## or get into
var _wait := 0.0
var _time := 0.0
var _outside := 0.0  ## how much of the warning shows
var _in_car := 0.0  ## seconds in one
var _drop_time := 0.0  ## seconds falling, or under the parachute


func setup(p_hud: Hud, p_view: FirstPersonView, p_map: Minimap) -> void:
	hud = p_hud
	view = p_view
	map = p_map
	game = hud.game
	royale = game.royale
	soldier = hud.soldier
	input = hud.input
	royale.squad_out.connect(func(squad: int, place: int) -> void:
		if squad != soldier.state.team and place > 1:
			hud.alert("Squad %d is out.  %d left" % [squad + 1, place - 1], true))
	royale.collected.connect(func(s: Soldier, what: String) -> void:
		if s == soldier:
			hud.award(Royale.NAMES[what] if what != "tag" else "Tag taken.  Find a radio", 0)
			Sfx.play_ui({"ammo": "shell_in", "armor": "switch", "frag": "pin", "tag": "reward"}[what], -8))
	royale.went_down.connect(func(s: Soldier, by: Soldier, _how: String) -> void:
		if s != soldier and s.state.team == soldier.state.team:
			hud.alert("%s is wounded" % s.state.name, false)
		elif by == soldier and s != soldier:
			hud.award("Wounded %s" % s.state.name, 0))
	royale.helped_up.connect(func(s: Soldier, by: Soldier) -> void:
		if s.state.team == soldier.state.team:
			hud.alert("%s helped %s up" % ["You" if by == soldier else by.state.name, "you" if s == soldier else s.state.name], true))
	royale.called.connect(func(k: Royale.Call) -> void:
		Sfx.play_ui("radio", -8)
		var t := Tuning.royale()
		if k.by.state.team == soldier.state.team:
			hud.alert({"back": "%s called for %s" % ["You" if k.by == soldier else k.by.state.name, _names(k.back)], "sweep": "Enemies within %d m of the radar are marked" % roundi(t.sweep_m),
				"supply": "Supplies come down %d m from here" % roundi(k.over.distance_to(_here())), "lamp": "The area after the next is on your map"}[k.radio.kind], true)
		else:
			hud.alert({"back": "Squad %d is calling someone back: %s", "sweep": "Squad %d has the radar on: %s", "supply": "Squad %d called for supplies: %s",
				"lamp": "Squad %d has lit the lamp: %s"}[k.radio.kind] % [k.by.state.team + 1, k.radio.place], false))
	royale.marked.connect(func(m: Royale.Mark) -> void:
		if m.by.state.team == soldier.state.team:
			Sfx.play_ui("radio", -16))
	royale.area_news.connect(func(what: String) -> void:
		hud.alert("The area is closing" if what == "closing" else "The area has closed", what != "closing" or royale.safe_by(_here(), game.now()) > 0.0))


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


## Whoever the view is with.
func _who() -> Soldier:
	return view.watched if view.watched else soldier


func _here() -> Vector3:
	return RoyaleView.shown_feet(_who())


func _process(delta: float) -> void:
	_time += delta
	var st := soldier.state
	_wait -= delta
	if _wait <= 0.0:
		_wait = .08
		_found = royale.in_reach(soldier)
		_car = royale.car_near(soldier) if _found == null and not st.in_car() else null
	_in_car = _in_car + delta if st.in_car() and st.alive else 0.0
	_drop_time = _drop_time + delta if st.flying() and st.alive else 0.0
	var out := royale.safe_by(_here(), game.now()) < 0.0 and not _who().state.flying() and _who().state.alive
	_outside = move_toward(_outside, 1.0 if out else 0.0, delta * 3)
	map.reach = lerpf(map.reach, 230.0 if _who().state.flying() else 120.0 if _who().state.in_car() else 80.0, 1 - exp(-delta * 3))
	queue_redraw()


func _draw() -> void:
	var c := size / 2
	var st := soldier.state
	if _outside > 0.0:
		_warn(c)
	_clock()
	_squad()
	_marks(c)
	_wounded(c)
	_tags(c)
	if st.alive and not st.wounded:
		_armor(st)
		_prompts(c, st)
	elif view.watched:
		var all := royale.squad(st.team).any(func(s: Soldier) -> bool: return s.state.alive)
		_on(Vector2(c.x, size.y - 130), "Watching %s" % view.watched.state.name, 26, Hud.INK, HORIZONTAL_ALIGNMENT_CENTER)
		_on(Vector2(c.x, size.y - 100), "Click for the next one" if all else "Your squad is out.  Click for the next one", 18, Color(Hud.INK, .75), HORIZONTAL_ALIGNMENT_CENTER)
		if all:
			_on(Vector2(c.x, size.y - 164), _hope(), 20, AMBER, HORIZONTAL_ALIGNMENT_CENTER)


static func _minutes(s: float) -> String:
	return "%d:%02d" % [ceili(s) / 60, ceili(s) % 60]


## Who is left, and what the area does next.
func _clock() -> void:
	var c := Vector2(size.x / 2, 52)
	var squads := royale.squads_left()
	var people := royale.people_left()
	_on(c + Vector2(-14, 0), "%d squads" % squads if squads != 1 else "1 squad", 28, Hud.INK, HORIZONTAL_ALIGNMENT_RIGHT)
	_on(c + Vector2(14, 0), "%d left" % people, 28, Hud.INK, HORIZONTAL_ALIGNMENT_LEFT)
	draw_line(c + Vector2(0, -20), c + Vector2(0, 2), Color(Hud.INK, .4), 1.5)
	var now := game.now()
	if now / Royale.TICKS < royale.off_land:
		return
	var a := royale.next_area(now)
	if a[1] <= 0.0 and a[2] <= 0.0:
		_on(c + Vector2(0, 28), "No safe ground left", 18, AMBER, HORIZONTAL_ALIGNMENT_CENTER)
	elif a[3]:
		_on(c + Vector2(0, 28), "Area closing  %s" % _minutes(a[2]), 18, AMBER.lerp(Color.WHITE, .25 + .25 * sin(_time * 6)), HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_on(c + Vector2(0, 28), "Area closes in %s" % _minutes(a[2]), 18, Color(Hud.INK, .8), HORIZONTAL_ALIGNMENT_CENTER)
	# How far it is to where the next one will be.
	if not a[1] <= 0.0 and _who().state.alive:
		var here := _here()
		var far: float = Vector2(here.x - a[0].x, here.z - a[0].z).length() - a[1]
		if far > 0.0:
			var to: Vector3 = a[0] - here
			var way := Vector2.UP.rotated(input.yaw - atan2(-to.x, -to.z))
			var at := c + Vector2(-68, 52)
			draw_colored_polygon(PackedVector2Array([at + way * 9, at - way * 7 + way.orthogonal() * 6, at - way * 3, at - way * 7 - way.orthogonal() * 6]), Hud.INK)
			_on(c + Vector2(-52, 58), "%d m to the next area" % ceili(far), 16, Color(Hud.INK, .8), HORIZONTAL_ALIGNMENT_LEFT)


func _on(at: Vector2, s: String, px: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var f := Lettering.face(px, true)
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		at.x -= w / 2
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		at.x -= w
	draw_string(f, at + Vector2(1, 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0, 0, 0, .6 * color.a))
	draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


## Outside the area: colour at the edges of the screen, and which way is back.
func _warn(c: Vector2) -> void:
	var beat := .75 + .25 * sin(_time * 5)
	var tint := Color(.85, .36, .08, .42 * _outside * beat)
	var clear := Color(tint, 0)
	var m := size * Vector2(.24, .30)
	for q: Array in [[Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x - m.x, m.y), m], [Vector2(0, size.y), size, size - m, Vector2(m.x, size.y - m.y)],
			[Vector2.ZERO, Vector2(0, size.y), Vector2(m.x, size.y - m.y), m], [Vector2(size.x, 0), size, size - m, Vector2(size.x - m.x, m.y)]]:
		draw_polygon(PackedVector2Array(q), PackedColorArray([tint, tint, clear, clear]))
	var here := _here()
	var a := royale.area(game.now())
	var to: Vector3 = a[0] - here
	var way := Vector2.UP.rotated(input.yaw - atan2(-to.x, -to.z))
	var at := c + way * 150
	var ink := Color(AMBER, _outside)
	draw_colored_polygon(PackedVector2Array([at + way * 26, at - way * 14 + way.orthogonal() * 18, at - way * 5, at - way * 14 - way.orthogonal() * 18]), ink)
	_on(Vector2(c.x, c.y - 196), "Outside the area", 30, ink, HORIZONTAL_ALIGNMENT_CENTER)
	_on(Vector2(c.x, c.y - 168), "%d m back" % maxi(1, ceili(-royale.safe_by(here, game.now()))), 20, Color(Hud.INK, _outside), HORIZONTAL_ALIGNMENT_CENTER)


## What the squad has pointed out, kept at the edge of the screen when it is out of view.
func _marks(c: Vector2) -> void:
	for m in royale.marks_of(soldier.state.team):
		var at := m.at + Vector3.UP * (.5 if m.kind != "enemy" else .9)
		var p := _on_screen(c, at)
		var off := p - c
		var ink := mark_ink(m.kind)
		ink.a = clampf((m.ends - game.now()) / 60.0, 0.0, 1.0) * (.45 if off.length() < 40.0 else 1.0)  # not in the way of the sights
		sign_of(self, m.kind, p, 9.0, ink)
		var what := "%d m" % roundi(_here().distance_to(m.at))
		if m.kind == "thing":
			what = "%s  %s" % [(royale.loot[m.loot] as Royale.Loot).title(), what]
		_on(p + Vector2(0, 30), what, 16, ink, HORIZONTAL_ALIGNMENT_CENTER)
		if m.by != soldier and off.length() >= 40.0:
			_on(p + Vector2(0, -18), m.by.state.name, 14, Color(Hud.INK, .8 * ink.a), HORIZONTAL_ALIGNMENT_CENTER)


## Those of the squad who lie wounded, with the time they have; and what the player has to know when that is themself.
func _wounded(c: Vector2) -> void:
	var st := soldier.state
	var bleed: float = Tuning.royale().bleed_s
	for s: Soldier in royale.squad(st.team):
		if s == soldier or not s.state.alive or not s.state.wounded:
			continue
		var p := _on_screen(c, RoyaleView.shown_feet(s) + Vector3.UP * .9)
		var left := clampf(s.state.health / PlayerState.MAX_HEALTH, 0.0, 1.0)
		draw_circle(p, 15, Color(0, 0, 0, .55), true, -1, true)
		draw_arc(p, 15, -PI / 2, -PI / 2 + TAU * left, 32, AMBER, 3.5, true)
		draw_rect(Rect2(p - Vector2(7, 2), Vector2(14, 4)), Hud.INK)
		draw_rect(Rect2(p - Vector2(2, 7), Vector2(4, 14)), Hud.INK)
		_on(p + Vector2(0, 36), "%s  %d m" % [s.state.name, roundi(_here().distance_to(s.global_position))], 16, AMBER, HORIZONTAL_ALIGNMENT_CENTER)
	if not st.alive:
		return
	var at := Vector2(c.x, size.y - 190)
	if st.action == PlayerState.Act.TEND and st.action_total > 0.0:
		var o := royale.tends(soldier)
		_bar(at, st.action_time() / st.action_total, "Helping %s up" % o.state.name if o else "Calling", Hud.ALLY)
	elif st.wounded:
		var by := royale.helper_of(soldier)
		var beat := .75 + .25 * sin(_time * 4)
		var tint := Color(.45, .02, .02, .5 * beat)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, size.y * .22), Vector2(0, size.y * .22)]), PackedColorArray([tint, tint, Color(tint, 0), Color(tint, 0)]))
		draw_polygon(PackedVector2Array([Vector2(0, size.y * .7), Vector2(size.x, size.y * .7), size, Vector2(0, size.y)]), PackedColorArray([Color(tint, 0), Color(tint, 0), tint, tint]))
		if by:
			_bar(at, by.state.action_time() / maxf(.1, by.state.action_total), "%s is helping you up" % by.state.name, Hud.ALLY)
		else:
			_bar(at, st.health / PlayerState.MAX_HEALTH, "Wounded.  Crawl to your squad.  %d s" % ceili(st.health / PlayerState.MAX_HEALTH * bleed), AMBER)


static func _names(all: Array[Soldier]) -> String:
	return " and ".join(all.map(func(s: Soldier) -> String: return s.state.name))


## Seconds until someone called for is there.
func _back_in(s: Soldier) -> int:
	return maxi(0, ceili((royale.back_at(royale.coming[s.state.id]) - game.now()) / Royale.TICKS))


## What someone who is out can hope for.
func _hope() -> String:
	if royale.coming.has(soldier.state.id):
		return "You come back in %d" % _back_in(soldier)
	if not royale.may_call():
		return "Nobody can be called back any more"
	if royale.tags.has(soldier.state.id):
		return "%s has your tag, and can call you back at a radio" % royale.tags[soldier.state.id].state.name
	return "Your squad can take your tag to a radio and call you back"


## Tags of the squad that lie about, and the nearest radio once one is carried.
func _tags(c: Vector2) -> void:
	if not soldier.state.alive or soldier.state.flying() or soldier.state.wounded:
		return
	for l: Royale.Loot in royale.loot.values():
		if l.kind == "tag" and royale.may_call() and royale.wants(soldier, l):
			var p := _on_screen(c, l.at + Vector3.UP * .5)
			draw_circle(p, 12, Color(0, 0, 0, .55), true, -1, true)
			draw_rect(Rect2(p - Vector2(4, 6), Vector2(8, 12)), Hud.ALLY)
			draw_circle(p + Vector2(0, -3), 1.6, Color(0, 0, 0, .8))
			_on(p + Vector2(0, 30), "%s's tag  %d m" % [game.soldiers[l.ammo].state.name, roundi(_here().distance_to(l.at))], 16, Hud.ALLY, HORIZONTAL_ALIGNMENT_CENTER)
	for k in royale.on_air:
		if k.radio.kind == "supply" and k.by.state.team == soldier.state.team and game.now() < k.tick + 50.0 * Royale.TICKS:
			var p := _on_screen(c, royale.supply_at(k, game.now()) + Vector3.UP)
			radio_sign(self, "supply", p, 10.0, AMBER)
			_on(p + Vector2(0, 30), "%d m" % roundi(_here().distance_to(k.over)), 16, AMBER, HORIZONTAL_ALIGNMENT_CENTER)
	if not royale.may_call() or royale.to_call(soldier.state.team).is_empty():
		return
	var best: Royale.Radio
	for r in royale.radios:
		if r.kind == "back" and not r.used and (best == null or r.at.distance_to(_here()) < best.at.distance_to(_here())):
			best = r
	if best and best.at.distance_to(_here()) > 6.0:
		var p := _on_screen(c, best.at + Vector3.UP * 1.2)
		radio_sign(self, "back", p, 10.0, AMBER)
		_on(p + Vector2(0, 30), "%s  %d m" % [best.place, roundi(_here().distance_to(best.at))], 16, AMBER, HORIZONTAL_ALIGNMENT_CENTER)


## A mast with waves to both sides.
## The others: a dish's sweep, a crate under a parachute, and a lamp with its beams.
static func radio_sign(on: CanvasItem, kind: String, p: Vector2, r: float, ink: Color) -> void:
	on.draw_circle(p, r + 3.0, Color(0, 0, 0, .6 * ink.a), true, -1, true)
	match kind:
		"sweep":
			on.draw_arc(p, r * .8, 0, TAU, 24, ink, 1.6, true)
			on.draw_line(p, p + Vector2(.55, -.55) * r, ink, 1.8, true)
			on.draw_circle(p + Vector2(-.3, .25) * r, 1.6, ink, true, -1, true)
			return
		"supply":
			on.draw_arc(p + Vector2(0, -r * .05), r * .75, PI, TAU, 16, ink, 2.0, true)
			for side: float in [-1.0, 1.0]:
				on.draw_line(p + Vector2(side * r * .75, -r * .05), p + Vector2(side * r * .2, r * .4), ink, 1.2, true)
			on.draw_rect(Rect2(p + Vector2(-.28, .38) * r, Vector2(.56, .5) * r), ink)
			return
		"lamp":
			on.draw_circle(p, r * .26, ink, true, -1, true)
			for side: float in [-1.0, 1.0]:
				on.draw_line(p + Vector2(side * .4, -.12) * r, p + Vector2(side * .95, -.45) * r, ink, 1.6, true)
				on.draw_line(p + Vector2(side * .4, .12) * r, p + Vector2(side * .95, .45) * r, ink, 1.6, true)
			return
	on.draw_line(p + Vector2(0, -r * .2), p + Vector2(0, r * .8), ink, 2.0, true)
	on.draw_circle(p + Vector2(0, -r * .25), 2.0, ink, true, -1, true)
	for side: float in [0.0, PI]:
		on.draw_arc(p + Vector2(0, -r * .25), r * .6, side - .7, side + .7, 10, ink, 1.8, true)


func _bar(at: Vector2, share: float, what: String, ink: Color) -> void:
	_on(at, what, 22, Hud.INK, HORIZONTAL_ALIGNMENT_CENTER)
	draw_rect(Rect2(at + Vector2(-130, 12), Vector2(260, 7)), Hud.SHADE)
	draw_rect(Rect2(at + Vector2(-130, 12), Vector2(260 * clampf(share, 0.0, 1.0), 7)), ink)


## Where a place is on the screen, or the edge of it on that side.
func _on_screen(c: Vector2, at: Vector3) -> Vector2:
	var cam := hud.camera
	var seen := cam.global_transform.affine_inverse() * at
	var off := Vector2(seen.x, maxf(-seen.y, .01)).normalized() * size.x  # behind: to the side it is on
	if seen.z < -.3:  # nearer than that it cannot be told where on the screen it would be
		off = cam.unproject_position(at) - c
	var room := c - Vector2(90, 120)
	return c + off / maxf(1.0, maxf(absf(off.x) / room.x, absf(off.y) / room.y))


static func mark_ink(kind: String) -> Color:
	return {"place": Hud.ALLY, "enemy": Hud.ENEMY, "thing": AMBER}[kind]


## A mark's own shape, so that they can be told apart without the colour: a pin for a place, a diamond with a stroke
## in it for an enemy, and a box for a thing.
static func sign_of(on: CanvasItem, kind: String, p: Vector2, r: float, ink: Color) -> void:
	var shape: Array = {"place": [Vector2(-.8, -1), Vector2(.8, -1), Vector2(.8, .1), Vector2(0, 1.1), Vector2(-.8, .1)],
		"enemy": [Vector2(0, -1.25), Vector2(1.25, 0), Vector2(0, 1.25), Vector2(-1.25, 0)],
		"thing": [Vector2(-.9, -.9), Vector2(.9, -.9), Vector2(.9, .9), Vector2(-.9, .9)]}[kind]
	for one: Array in [[r + 3.0, Color(0, 0, 0, .6 * ink.a)], [r, ink]]:
		on.draw_colored_polygon(PackedVector2Array(shape.map(func(v: Vector2) -> Vector2: return p + v * one[0])), one[1])
	if kind == "enemy":
		on.draw_line(p + Vector2(0, -r * .6), p + Vector2(0, r * .15), Color(0, 0, 0, .8 * ink.a), 2.5)
		on.draw_circle(p + Vector2(0, r * .55), 1.6, Color(0, 0, 0, .8 * ink.a))


## The others in the player's squad: how they are.
func _squad() -> void:
	var y := size.y - 126.0
	for s: Soldier in royale.squad(soldier.state.team):
		if s == soldier:
			continue
		var st := s.state
		var ink := Hud.ALLY if st.alive else Color(Hud.INK, .4)
		var words := st.name
		if not st.alive:
			words += "   out" if not royale.may_call() else "   tag taken" if royale.tags.has(st.id) else "   out, left a tag"
			if royale.coming.has(st.id):
				words = "%s   back in %d" % [st.name, _back_in(s)]
		elif st.wounded:
			words += "   wounded"
			ink = AMBER
		elif st.in_car():
			words += "   in a car"
		elif st.flying():
			words += "   in the air"
		elif s.weapon.unarmed():
			words += "   unarmed"
		_on(Vector2(EDGE, y), words, 17, ink)
		draw_rect(Rect2(EDGE, y + 6, 130, 4), Hud.SHADE)
		if st.alive:
			draw_rect(Rect2(EDGE, y + 6, 130 * clampf(st.health / PlayerState.MAX_HEALTH, 0, 1), 4), ink)
		y -= 34


func _armor(st: PlayerState) -> void:
	var at := Vector2(EDGE, size.y - 51)
	for i in 2:
		var share := clampf(st.armor / Royale.PLATE - i, 0, 1)
		draw_rect(Rect2(at + Vector2(i * 112, 0), Vector2(108, 6)), Hud.SHADE)
		draw_rect(Rect2(at + Vector2(i * 112, 0), Vector2(108 * share, 6)), STEEL)
	if st.plates > 0:  # those still carried, beside the health
		var held := "%d spare plate%s" % [st.plates, "" if st.plates == 1 else "s"]
		_on(Vector2(EDGE + 220, size.y - 74), held, 18, Color(Hud.INK, .7), HORIZONTAL_ALIGNMENT_RIGHT)
	if st.plates < _spares and st.armor > _armor_was:
		Sfx.play_ui("switch", -8)  # one of them has gone on
	_spares = st.plates
	_armor_was = st.armor


## A key in a box, and what it does.
func _key(c: Vector2, key: String, what: String, alpha := 1.0) -> void:
	var px := 20
	var kw := Lettering.face(px, true).get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 16
	var w := kw + 12 + Lettering.face(px, true).get_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var x := c.x - w / 2
	draw_rect(Rect2(x, c.y - 21, kw, 29), Color(0, 0, 0, .55 * alpha))
	draw_rect(Rect2(x, c.y - 21, kw, 29), Color(Hud.INK, .8 * alpha), false, 1.5)
	_on(Vector2(x + 8, c.y), key, px, Color(Hud.INK, alpha))
	_on(Vector2(x + kw + 12, c.y), what, px, Color(Hud.INK, alpha))


func _prompts(c: Vector2, st: PlayerState) -> void:
	var low := c + Vector2(0, size.y * .5 - 190)
	match st.move:
		PlayerState.Move.RIDE:
			var s := game.now() / Royale.TICKS
			if royale.may_jump(game.now()):
				_key(low, KeyBindings.key("jump"), "Jump")
				_on(low + Vector2(0, 34), "Last chance in %d" % maxi(0, ceili(royale.off_land - s)), 17, Color(Hud.INK, .8), HORIZONTAL_ALIGNMENT_CENTER)
			else:
				_on(low, "Over the island in %d" % ceili(royale.over_land - s), 22, Hud.INK, HORIZONTAL_ALIGNMENT_CENTER)
			_on(low + Vector2(0, 62), "%s  the whole map" % KeyBindings.key("map"), 16, Color(Hud.INK, .65), HORIZONTAL_ALIGNMENT_CENTER)
			return
		PlayerState.Move.FALL, PlayerState.Move.CHUTE:
			var up := soldier.global_position.y - maxf(0.0, game.level.floor_at(soldier.global_position))
			_on(c + Vector2(150, 6), "%d m" % maxi(0, roundi(up)), 26, Hud.INK)
			draw_line(c + Vector2(138, -40), c + Vector2(138, 40), Color(Hud.INK, .4), 2)
			var k := clampf(up / 250.0, 0, 1)
			draw_circle(c + Vector2(138, 40 - 80 * k), 5, Hud.INK, true, -1, true)
			if st.move == PlayerState.Move.FALL:
				_key(low, KeyBindings.key("jump"), "Open the parachute")
				_on(low + Vector2(0, 34), "It opens by itself close to the ground", 16, Color(Hud.INK, .7 * clampf(7.0 - _drop_time, 0, 1)), HORIZONTAL_ALIGNMENT_CENTER)
			elif _drop_time < 14.0:
				_on(low, "Look down and hold W to drop faster", 18, Color(Hud.INK, .8), HORIZONTAL_ALIGNMENT_CENTER)
			return
	if st.in_car():
		var fade := clampf(7.0 - _in_car, 0, 1)
		if st.move == PlayerState.Move.DRIVE:
			_on(Vector2(size.x - EDGE, size.y - 58), "%d km/h" % roundi(royale.cars[st.car - 1].speed() * 3.6), 34, Hud.INK, HORIZONTAL_ALIGNMENT_RIGHT)
			if fade > 0.0:
				_on(low + Vector2(0, -34), "%s %s %s %s  drive      %s  brake" % ["forward", "left", "back", "right", "jump"].map(KeyBindings.short), 18, Color(Hud.INK, fade), HORIZONTAL_ALIGNMENT_CENTER)
		if fade > 0.0:
			_key(low, KeyBindings.key("use"), "Get out", fade)
		var whole := clampf(royale.cars[st.car - 1].health / float(Tuning.royale().car_health), 0, 1)
		var at := Vector2(size.x - EDGE - 180, size.y - 40)
		draw_rect(Rect2(at, Vector2(180, 6)), Hud.SHADE)
		if whole <= 0.0:
			_on(at + Vector2(180, -40), "Engine dead", 20, AMBER, HORIZONTAL_ALIGNMENT_RIGHT)
		draw_rect(Rect2(at, Vector2(180 * whole, 6)), Hud.ENEMY if whole < .4 else Hud.INK)
		return
	var hurt := royale.tends(soldier)
	if hurt and st.action != PlayerState.Act.TEND:
		_key(low, KeyBindings.key("use"), "Hold to help %s up" % hurt.state.name)
	elif royale.radio_for(soldier) and st.action != PlayerState.Act.TEND:
		var what: String = {"back": "Hold to call back %s" % _names(royale.to_call(st.team)), "sweep": "Hold to find enemies within %d m" % roundi(Tuning.royale().sweep_m),
			"supply": "Hold to call for supplies", "lamp": "Hold to light the lamp, and see the area after the next"}[royale.radio_for(soldier).kind]
		_key(low, KeyBindings.key("use"), what)
		_on(low + Vector2(0, 34), "Everyone will hear it", 16, Color(Hud.INK, .7), HORIZONTAL_ALIGNMENT_CENTER)
	elif _found and royale.loot.get(_found.id) == _found:
		var what := _found.title()
		if _found.kind == "gun":
			what += ",  %s" % Armory.weapon(_found.gun).class
		var parts: int = _found.build.get("attachments", {}).size()
		_key(low, KeyBindings.key("use"), "%s   %d / %d%s" % [what, _found.ammo, _found.reserve, "   %d attachment%s" % [parts, "" if parts == 1 else "s"] if parts else ""])
		if not soldier.guns[0].unarmed() and not soldier.guns[1].unarmed():
			_on(low + Vector2(0, 32), "in place of the %s" % soldier.weapon.display_name, 16, Color(Hud.INK, .7), HORIZONTAL_ALIGNMENT_CENTER)
	elif _car and not _car.gone:
		_key(low, KeyBindings.key("use"), "Drive" if _car.free_seat(soldier) == 0 else "Get in")
	elif soldier.guns[0].unarmed() and soldier.guns[1].unarmed() and st.on_floor:
		_on(low, "Find a gun.  They lie in buildings and near every place on the map", 18, Color(Hud.INK, .75), HORIZONTAL_ALIGNMENT_CENTER)
