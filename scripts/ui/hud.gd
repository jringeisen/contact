class_name Hud
extends Control
## In-game overlay. Only reads state.

const INK := Color(.94, .95, .93)
const SHADE := Color(0, 0, 0, .55)
const ENEMY := Color(.95, .42, .30)
const GOLD := Color(.96, .76, .36)
const ALLY := Color(.50, .78, 1.0)
const NAME_REACH := 50.0  ## metres at which the crosshair names an enemy, times any scope zoom
const GRENADE_NEAR := 9.0

var game: Match
var soldier: Soldier
var camera: Camera3D
var input: LocalInput

var _hit := 0.0
var _hit_lethal := false
var _hit_head := false
var _hit_plate := false  ## it was held off by armor
var _hit_age := 9.0
var _flash := 0.0  ## just been hurt
var _beat := 0.0  ## until the next heartbeat
var _hurts := []  ## [world position, age, damage]
var _feed := []  ## [killer, victim, killer team, victim team, how, age, stars on the gun, killer's rank, victim's rank, gun, whether it is about the player]; a rank is a picture or null
var _awards := []  ## [text, money, age]
var _levels := []  ## [title, detail, age, sound, picture], shown one at a time
var _alerts := []  ## [text, good for us, age]
var _killer := ""
var _killer_card := {}  ## see Ranks
var _board: PanelContainer  ## the scores, while their key is held
var _board_age := 0.0
var _killer_stars := 0  ## on the gun that did it
var _notice := ""
var _notice_age := 9.0
var _meter := 0.0  ## how plainly the energy shows
var _aboard := false  ## in a helicopter's gunner seat
var _blink := 0.0  ## the dark moment of getting in or out
var _ride_time := 0.0
var _shot_at := 0.0  ## the helicopter has just been hit
var _targets := []  ## enemies its gunner has a line to
var _in_sight := {}  ## teammate -> true if nothing blocks the view of them
var _pointed: Soldier  ## whoever is under the crosshair
var _look := 0.0
var _time := 0.0
var _ammo := -1  ## rounds in the gun at the last frame, and which gun
var _ammo_of := ""
var _nudge := 0.0  ## 1 as a shot leaves, then falling: the number of rounds jumps a little
var _lost := 0.0  ## health that has just gone, still shown behind the bar
var _lost_wait := 0.0  ## seconds before it drains
var _outlines := {}  ## gun -> picture, loaded before the round so that the first kill does not wait
var _cramped := 0.0  ## how long they have been trying to lie down where there is no room
var _view: FirstPersonView
var _finds: Minimap  ## which enemies a recon sweep has found
var _map: Control  ## of the whole level, in Closing Ground
var _down := 0.0  ## how much lower the messages start, to clear the points


func setup(p_match: Match, s: Soldier, view: FirstPersonView, p_input: LocalInput) -> void:
	_view = view
	var cam := view.camera
	game = p_match
	soldier = s
	camera = cam
	input = p_input
	game.hit_landed.connect(func(shooter: Soldier, v: Soldier, head: bool, lethal: bool, _amount: float) -> void:
		if shooter == soldier:
			if lethal or not (_hit_lethal and _hit_age < .15):  # a kill is not painted over by a later pellet
				_hit_lethal = lethal
				_hit_head = head
				_hit_plate = v.state.armor > 0.0
				_hit = 1.0
			var again := _hit_age < .07 and _aboard and not lethal  # a minigun's hits would run into one noise
			if not again:
				_hit_age = 0.0
				Sfx.play_ui(["hitmarker", "hit_head", "killmarker", "kill_head"][int(head) + 2 * int(lethal)], -4 if head or lethal else -8))
	game.killed.connect(func(victim: Soldier, killer: Soldier, head: bool, how: String) -> void:
		_feed.push_front([killer.state.name, victim.state.name, killer.state.team, victim.state.team, how if how != "shot" else ("headshot" if head else "shot"), 0.0, _stars_of(killer) if how == "shot" else 0, _rank_of(killer), _rank_of(victim), killer.weapon.id if how == "shot" else "rpg7" if how == "rocket" else "", soldier in [killer, victim]])
		if game.level.indoors and Support.cause(how, true):
			_feed[0][4] = Support.cause(how, true)
		_feed[0][4] = _feed[0][4].replace("_", " ")
		_feed.resize(mini(_feed.size(), 5))
		if victim == soldier:
			_killer_card = Ranks.card_of(killer) if killer != soldier else {}
			_killer_stars = _stars_of(killer) if how == "shot" else 0
			var cause: String = {"airstrike": "airstrike", "helicopter": "helicopter", "barrage": "barrage", "rocket": "rocket", "minigun": "minigun", "car": "car", "car_blast": "car", "mine": "mine"}.get(how, "")
			if cause and game.level.indoors and how in Support.HOW:
				cause = Support.cause(how, true)
			if how == "area":
				_killer = "being outside the area"
			elif killer == soldier:
				_killer = {"train": "the train", "fall": "the fall", "crash": "the crash"}.get(how, "your own %s" % (cause if cause else "grenade"))
			else:
				_killer = "%s's %s" % [killer.state.name, cause] if cause else killer.state.name)
	game.reward_earned.connect(func(s: Soldier, kind: int) -> void:
		if s == soldier:
			var key: String = KeyBindings.key(KeyBindings.REWARDS[kind])
			_levels.append(["%s ready" % Support.name_of(kind, game.level.indoors), ("Hold %s to aim, let go to call it in" if kind == Support.Kind.AIRSTRIKE else "Press %s to call it in") % key, 0.0, "reward"]))
	game.traded.connect(func(s: Soldier, kind: int) -> void:
		if s == soldier:
			_levels.append(["Traded up: %s ready" % Support.name_of(kind, game.level.indoors), "Two of the reward below it are gone", 0.0, "reward"]))
	game.devices.beacon_gone.connect(func(b: Devices.Beacon, broken: bool) -> void:
		if broken and b.by.state.team == soldier.state.team:
			_alerts.push_front(["%s beacon is broken" % ("Your" if b.by == soldier else b.by.state.name + "'s"), false, 0.0]))
	game.support_called.connect(_on_support)
	game.support_ended.connect(func(sup: Support, by: Soldier) -> void:
		if by:
			_alerts.push_front(["%s shot down the %s" % ["You" if by == soldier else by.state.name, "gun drone" if game.level.indoors else "helicopter"], by.state.team == soldier.state.team, 0.0]))
	game.support_hit.connect(func(by: Soldier, down: bool) -> void:
		if by == soldier:
			_hit_lethal = down
			_hit_head = false
			_hit_plate = false
			_hit = 1.0
			_hit_age = 0.0
			Sfx.play_ui("killmarker" if down else "hitmarker", -8))
	game.support_hurt.connect(func(sup: Support) -> void:
		if sup.owner == soldier:
			_shot_at = 1.0
			Sfx.play_ui("impact_metal", -6))
	input.nothing_to_call.connect(func(kind: int) -> void:
		if game.practice:
			notice("There is no support to call in on the live range")
			return
		if not soldier.earns(kind):
			notice("With a quiet step you earn no recon sweeps")
			return
		notice("%s: %d kills in a row earns one" % [Support.name_of(kind, game.level.indoors), Support.kills_for(kind)]))
	var map := Minimap.new()
	map.setup(p_match, s, p_input)
	_finds = map
	add_child(map)
	if game.royale:
		var field := RoyaleHud.new()
		field.setup(self, view, map)
		add_child(field)
		map.watch(view)
		_map = BigMap.new()
		_map.setup(map, soldier)
		add_child(_map)
	if game.points:
		_down = 44.0
		var points := PointsHud.new()
		points.setup(self)
		add_child(points)
	soldier.damaged.connect(func(amount: float, from: Vector3) -> void:
		_flash = 1.0
		for h: Array in _hurts:
			if h[0].distance_to(from) < 2.5:  # the same enemy again
				h[0] = from
				h[1] = 0.0
				h[2] = minf(100.0, h[2] + amount)
				return
		_hurts.append([from, 0.0, amount]))


func _on_support(sup: Support) -> void:
	var ours := sup.owner.state.team == soldier.state.team
	var what: String = Support.name_of(sup.kind, game.level.indoors)
	var who := "Your" if sup.owner == soldier else sup.owner.state.name + "'s"
	alert("%s %s" % [who, what.to_lower()] if ours else "Enemy %s" % what.to_lower(), ours)
	Sfx.play_ui("radio" if ours else "alarm", -8 if ours else -5)


## News about the round, in the colour of whoever it is good for.
func alert(what: String, good: bool) -> void:
	_alerts.push_front([what, good, 0.0])
	_alerts.resize(mini(_alerts.size(), 3))


## A line about the game itself, near the top.
func notice(what: String) -> void:
	_notice = what
	_notice_age = 0.0


func award(what: String, cash: int, supply := 0) -> void:
	_awards.push_front([what + ("   +%d Supply" % supply if supply else ""), cash, 0.0])
	_awards.resize(mini(_awards.size(), 4))


func spend(what: String, cash: int) -> void:
	award(what, -cash)


func level_up(gun: String, level: int, unlocks: Array) -> void:
	_levels.append(["%s is now level %d" % [gun, level], "Unlocked: " + ", ".join(unlocks) if unlocks else "", 0.0])


func promoted(step: int) -> void:
	_levels.append(["Promoted to %s" % Ranks.title(step), "", 0.0, "reward", Insignia.rank(step)])


func badge_won(id: String, tier: int) -> void:
	var b := Ranks.badge(id)
	_levels.append(["%s badge: %s" % [Ranks.TIERS[tier], b.name], "%s: %d" % [b.about, b.need[tier - 1]], 0.0, "level_up", Insignia.badge(id, tier)])


## The picture of someone's rank, or null for a bot.
func _rank_of(s: Soldier) -> Texture2D:
	var card := Ranks.card_of(s)
	return Insignia.rank(card.rank) if card else null


func _picture(p: Texture2D, at: Vector2, px: float, alpha := 1.0) -> void:
	draw_texture_rect(p, Rect2(at - Vector2.ONE * px / 2, Vector2.ONE * px), false, Color(1, 1, 1, alpha))


func _board_shown() -> bool:
	return _board != null and _board.visible


## The scores of everyone, while their key is held.
func _show_board(delta: float) -> void:
	var on := input.wants_scores() and not game.practice
	if on and _board == null:
		_board = PanelContainer.new()
		var back := StyleBoxFlat.new()
		back.bg_color = Color(.03, .035, .04, .93)
		back.set_corner_radius_all(4)
		back.set_content_margin_all(18)
		_board.add_theme_stylebox_override("panel", back)
		_board.custom_minimum_size.x = 760
		_board.mouse_filter = MOUSE_FILTER_IGNORE
		_board.add_child(Scoreboard.new())
		add_child(_board)
		_board_age = 9.0
	if _board == null:
		return
	if on and not _board.visible:
		_board_age = 9.0
	_board.visible = on
	_board_age += delta
	if on and _board_age > .25:
		_board_age = 0.0
		_board.get_child(0).fill(Scoreboard.squads(game, soldier) if game.royale else Scoreboard.rows(game, soldier))
		_board.reset_size()
	_board.position = ((size - _board.size) / 2).round()


func _ready() -> void:
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # the ranks are drawn much smaller than they are
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # the guns in the feed are drawn much smaller than they are
	for row: Dictionary in Armory.table().weapons:
		_outline(row.id)


func _process(delta: float) -> void:
	var cramped := soldier != null and input.cramped()
	_cramped = _cramped + delta if cramped else 0.0
	if _cramped > .3 and _cramped - delta <= .3:
		notice("No room to lie down here")
	_time += delta
	_show_board(delta)
	if _map:
		_map.visible = input.map_open and not _board_shown()
	var aboard := soldier.ride() != null
	if aboard != _aboard:
		_aboard = aboard
		_ride_time = 0.0
		_blink = 1.0 if soldier.state.alive else 0.0
	_blink = move_toward(_blink, 0.0, delta / .45)
	_ride_time += delta
	_shot_at = move_toward(_shot_at, 0.0, delta * 3)
	_look -= delta
	if _look <= 0.0:
		_look = .1
		_look_around()
	var t := Tuning.feedback()
	_hit = move_toward(_hit, 0, delta / maxf(.01, t.kill_marker_s if _hit_lethal else t.hit_marker_s))
	_hit_age += delta
	_flash = move_toward(_flash, 0, delta * 3.5)
	_heartbeat(delta, t.heartbeat_below)
	_notice_age += delta
	_follow_numbers(delta)
	_meter = move_toward(_meter, 1.0 if soldier.state.energy < 1.0 else 0.0, delta * 5)
	for h: Array in _hurts:
		h[1] += delta
	_hurts = _hurts.filter(func(h: Array) -> bool: return h[1] < 1.4)
	for f: Array in _feed:
		f[5] += delta
	_feed = _feed.filter(func(f: Array) -> bool: return f[5] < 6.0)
	for a: Array in _awards:
		a[2] += delta
	_awards = _awards.filter(func(a: Array) -> bool: return a[2] < t.popup_s)
	if _levels:
		if _levels[0][2] == 0.0:
			Sfx.play_ui(_levels[0][3] if _levels[0].size() > 3 else "level_up", -8)
		_levels[0][2] += delta
		if _levels[0][2] > 4.5:
			_levels.pop_front()
	for a: Array in _alerts:
		a[2] += delta
	_alerts = _alerts.filter(func(a: Array) -> bool: return a[2] < 3.5)
	queue_redraw()


## Lets the numbers move when they change: rounds jump on a shot, and lost health drains a moment later.
func _follow_numbers(delta: float) -> void:
	var st := soldier.state
	_nudge = move_toward(_nudge, 0.0, delta / .1)
	if soldier.weapon.id == _ammo_of and st.ammo < _ammo:
		_nudge = 1.0
	_ammo = st.ammo
	_ammo_of = soldier.weapon.id
	if st.health >= _lost or not st.alive:
		_lost = st.health
		_lost_wait = .35
	else:
		_lost_wait -= delta
		if _lost_wait <= 0.0:
			_lost = move_toward(_lost, st.health, delta * 160)
			if _lost == st.health:
				_lost_wait = .35


## Heard while badly hurt, faster the worse it is.
func _heartbeat(delta: float, below: float) -> void:
	var health := soldier.state.health
	if not soldier.state.alive or health >= below or game.over:
		_beat = 0.0
		return
	_beat -= delta
	if _beat <= 0.0:
		_beat = lerpf(.55, .95, health / below)
		Sfx.play_ui("heartbeat", -6)


## Works out who can be seen and who is being pointed at, ten times a second.
func _look_around() -> void:
	var space := soldier.get_world_3d().direct_space_state
	var eye := soldier.eye()
	for s in _allies():
		_in_sight[s] = space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, s.eye(), Soldier.LAYER_WORLD)).is_empty()
	_pointed = null
	_targets.clear()
	if _aboard:
		_targets = game.soldiers.filter(func(s: Soldier) -> bool:
			return s.state.team != soldier.state.team and s.state.on_foot() and _plain(eye, s.heart(.7)))
	elif soldier.state.alive:
		var reach := NAME_REACH * (soldier.weapon.zoom if soldier.looks_through_scope() else 1.0)
		var ray := PhysicsRayQueryParameters3D.create(eye, eye + soldier.view_basis() * Vector3.FORWARD * reach, Soldier.LAYER_WORLD | Soldier.LAYER_SOLDIER, [soldier.get_rid()])
		var hit := space.intersect_ray(ray)
		if hit and hit.collider is Soldier and game.sees(eye, hit.position):
			_pointed = hit.collider


func _allies() -> Array:
	return game.soldiers.filter(func(s: Soldier) -> bool: return s != soldier and s.state.alive and s.state.team == soldier.state.team)


## Centred words on another layer of the overlay.
func write(on: CanvasItem, at: Vector2, s: String, px: int, color := INK, shadow := true) -> void:
	var f := Lettering.face(px, true)
	at.x -= f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / 2
	if shadow:
		on.draw_string(f, at + Vector2(1, 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0, 0, 0, .6 * color.a))
	on.draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _text(at: Vector2, s: String, px: int, color := INK, align := HORIZONTAL_ALIGNMENT_LEFT, bold := false) -> void:
	var f := Lettering.face(px, bold)
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		at.x -= w / 2
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		at.x -= w
	draw_string(f, at + Vector2(1, 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0, 0, 0, .6 * color.a))
	draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _draw() -> void:
	if soldier == null:
		return
	var st := soldier.state
	var c := size / 2
	_draw_blind(st)
	if _view.watched == null:
		_draw_health(st)  # early, so that its red never covers anything
	_draw_tags()
	_draw_marks()
	if _aboard:
		_draw_gunner(c, st)
		if input.choosing_strike:
			_text(c + Vector2(0, 104), "Let go to call in the %s.  Right click cancels" % Support.name_of(Support.Kind.AIRSTRIKE, game.level.indoors).to_lower() if input.strike_ok else "Point at the ground", 20, INK if input.strike_ok else ENEMY, HORIZONTAL_ALIGNMENT_CENTER)
	elif st.on_foot() and (st.flying() or st.move == PlayerState.Move.DRIVE):
		_draw_grenades(c)
	elif st.on_foot():
		if soldier.looks_through_scope():
			_draw_scope(c)
		if st.move != PlayerState.Move.LADDER:
			if not st.wounded:
				_draw_crosshair(c, st)
		_draw_pointed(c)
		_draw_spotting(c)
		_draw_fuse(c, st)
		_draw_grenades(c)
		_draw_ammo(st)
		_draw_plates(st)
		_draw_energy(c, st)
		_draw_falling(c)
		if input.choosing_strike:
			_text(c + Vector2(0, 104), "Let go to call in the %s.  Right click cancels" % Support.name_of(Support.Kind.AIRSTRIKE, game.level.indoors).to_lower() if input.strike_ok else "Point at the ground", 20, INK if input.strike_ok else ENEMY, HORIZONTAL_ALIGNMENT_CENTER)
	elif not st.alive and _view.watched == null:
		_text(c + Vector2(0, -30), "Killed by %s" % _killer, 34, INK, HORIZONTAL_ALIGNMENT_CENTER, true)
		if _killer_stars:
			_stars(c + Vector2(0, -78 if _killer_card.is_empty() else -168), _killer_stars, 11, GOLD)
		if _killer_card:
			_picture(Insignia.rank(_killer_card.rank), c + Vector2(0, -112), 78)
			_text(c + Vector2(0, 2), Ranks.title(_killer_card.rank), 18, Color(INK, .75), HORIZONTAL_ALIGNMENT_CENTER)
			for i: int in _killer_card.badges.size():
				var b: Array = _killer_card.badges[i]
				_picture(Insignia.badge(b[0], b[1]), c + Vector2((i - (_killer_card.badges.size() - 1) / 2.0) * 52, 78), 46)
		if game.royale == null:
			_text(c + Vector2(0, 8 if _killer_card.is_empty() else 36), "Back in %d" % ceili(st.respawn_in), 22, INK, HORIZONTAL_ALIGNMENT_CENTER)
	_draw_awards(c)
	if _hit > 0:
		_draw_hit(c)
	for h: Array in _hurts:
		var to: Vector3 = h[0] - soldier.global_position
		var a := atan2(-to.x, -to.z) - input.yaw
		var fade: float = 1.0 - h[1] / 1.4
		var wide := .16 + .22 * clampf(h[2] / 60.0, 0, 1)  # more for more damage
		draw_arc(c, 118, -PI / 2 - a - wide, -PI / 2 - a + wide, 20, Color(.90, .18, .12, fade), 8, true)
		var out := Vector2.UP.rotated(-a)
		var side := out.orthogonal() * 9
		draw_colored_polygon(PackedVector2Array([c + out * 138, c + out * 124 + side, c + out * 124 - side]), Color(.90, .18, .12, fade))
	var news: Array = game.level.news() if is_instance_valid(game.level) else ["", false]  # it may be changing
	if news[0]:
		_text(Vector2(48, 62), news[0], 18, GOLD if news[1] else Color(INK, .85), HORIZONTAL_ALIGNMENT_LEFT, true)
	if game.royale == null:
		if game.practice:
			_draw_time_left()
		else:
			_draw_rewards(st)
			_draw_score()
	_draw_feed()
	var line := 262.0 + _down
	for a: Array in _alerts:
		_text(Vector2(c.x, line), a[0], 24, Color(ALLY if a[1] else ENEMY, clampf((3.5 - a[2]) * 2, 0, 1)), HORIZONTAL_ALIGNMENT_CENTER, true)
		line += 32
	if _notice_age < 2.5:
		_text(Vector2(c.x, 230 + _down), _notice, 20, Color(INK, clampf((2.5 - _notice_age) * 2, 0, 1)), HORIZONTAL_ALIGNMENT_CENTER)
	if _blink > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, smoothstep(0, .8, _blink)))


## What the gunner in a helicopter needs: a sight, who can be hit, how long is left, and how
## much more the helicopter can take.
func _draw_gunner(c: Vector2, st: PlayerState) -> void:
	for s: Soldier in _targets:
		if not s.state.on_foot():
			continue
		var feet := s.get_global_transform_interpolated().origin
		if camera.is_position_behind(feet):
			continue
		var low := camera.unproject_position(feet)
		var high := camera.unproject_position(feet + (s.lie() if s.lying() else Vector3.UP * s.height()))
		var r := maxf(13.0, low.distance_to(high) * .62)
		var at := (low + high) / 2
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_polyline(PackedVector2Array([at + d * r - Vector2(d.x * r * .5, 0), at + d * r, at + d * r - Vector2(0, d.y * r * .5)]), Color(ENEMY, .95), 3.5 if s == input.followed else 2.0, true)
	var sup := soldier.ride()
	if sup == null:
		return
	var live := sup.gun_live(game.now())
	var ink := Color(INK, .95 if live else .4)
	draw_arc(c, 27, 0, TAU, 56, Color(0, 0, 0, .4), 4, true)
	draw_arc(c, 27, 0, TAU, 56, ink, 1.6, true)
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(c + d * 20, c + d * 40, ink, 2, true)
	draw_circle(c, 2.0, ink, true, -1, true)
	if st.spin > 0.0 and st.spin < 1.0:
		draw_arc(c, 34, -PI / 2, -PI / 2 + TAU * st.spin, 48, GOLD, 3, true)
	var left := sup.ride_left(game.now())
	var whole := sup.lasts() - Support.ARRIVE
	var at := size - Vector2(56 + 260, 96)
	_text(Vector2(size.x - 56, at.y - 14), "Minigun", 26, INK, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_text(Vector2(at.x, at.y - 14), "%d s" % ceili(left), 26, ENEMY if left < 5.0 else INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	draw_rect(Rect2(at, Vector2(260, 6)), SHADE)
	draw_rect(Rect2(at, Vector2(260 * left / whole, 6)), GOLD)
	var strong := clampf(sup.health / float(Tuning.streaks().helicopter_health), 0, 1)
	draw_rect(Rect2(at + Vector2(0, 14), Vector2(260, 6)), SHADE)
	draw_rect(Rect2(at + Vector2(0, 14), Vector2(260 * strong, 6)), (ENEMY if strong < .4 else ALLY).lerp(Color.WHITE, _shot_at))
	_text(at + Vector2(0, 42), "Gun drone" if game.level.indoors else "Helicopter", 16, Color(INK, .75))
	if _ride_time < 6.0:
		_text(c + Vector2(0, -110), "Fire: %s     Zoom: %s" % [KeyBindings.every("fire"), KeyBindings.every("aim")], 20, Color(INK, clampf((6.0 - _ride_time) * 2, 0, 1)), HORIZONTAL_ALIGNMENT_CENTER)


## White for a hit, gold for one to the head, red for a kill, and red with a gold ring for both.
## It is largest on its first picture and draws in, so it never starts late.
func _draw_hit(c: Vector2) -> void:
	var grow := 1.0 + .45 * (1 - smoothstep(0, .09, _hit_age))
	var shade := Color(0, 0, 0, .5 * _hit)
	var col := Color(ENEMY if _hit_lethal else (RoyaleHud.STEEL if _hit_plate else GOLD if _hit_head else Color.WHITE), minf(1.0, _hit * 1.6))
	var from := 7.0 * grow
	var to := (19.0 if _hit_lethal else (16.0 if _hit_head else 13.0)) * grow
	var thick := 3.5 if _hit_lethal else (3.0 if _hit_head else 2.0)
	for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		draw_line(c + d * (from - 1), c + d * (to + 1), shade, thick + 2, true)
		draw_line(c + d * from, c + d * to, col, thick, true)
	if _hit_lethal and _hit_head:
		draw_arc(c, 30 * grow, 0, TAU, 40, Color(GOLD, col.a), 2.5, true)


## A pointer and name over each teammate. Fainter when something is in the way.
func _draw_tags() -> void:
	for s: Soldier in _allies():
		if s.state.wounded and s.state.team == soldier.state.team:
			continue  # RoyaleHud marks them, with their name
		var at := s.get_global_transform_interpolated().origin + Vector3.UP * (s.height() + .30)
		if camera.is_position_behind(at):
			continue
		var p := camera.unproject_position(at)
		if not Rect2(Vector2.ZERO, size).grow(40).has_point(p):
			continue
		var alpha: float = 1.0 if _in_sight.get(s, false) else .45
		draw_colored_polygon(PackedVector2Array([p + Vector2(-11, -13), p + Vector2(11, -13), p + Vector2(0, 2)]), Color(0, 0, 0, .6 * alpha))
		draw_colored_polygon(PackedVector2Array([p + Vector2(-8, -11), p + Vector2(8, -11), p + Vector2(0, -1)]), Color(ALLY, alpha))
		_text(p + Vector2(0, -20), s.state.name, 19, Color(ALLY, alpha), HORIZONTAL_ALIGNMENT_CENTER, true)


## Enemies a spotter has marked or a recon sweep has found, also behind walls, and the player's own mines when close.
func _draw_marks() -> void:
	var seen := _finds.found.keys()
	for s: Soldier in game.devices.marks:
		if game.devices.marked(s, soldier.state.team) and s not in seen:
			seen.append(s)
	for s: Soldier in seen:
		_diamond(s.get_global_transform_interpolated().origin + Vector3.UP * (s.height() + .3), ENEMY, 8.0)
	for m in game.devices.mines:
		if m.by == soldier and m.at.distance_to(soldier.global_position) < 25.0:
			_diamond(m.at + Vector3.UP * .35, ALLY, 5.0)
	for b in game.devices.beacons:
		if b.by.state.team == soldier.state.team:
			_diamond(b.at + Vector3.UP * 1.1, GOLD, 6.0)


func _diamond(at: Vector3, color: Color, r: float) -> void:
	if camera.is_position_behind(at):
		return
	var p := camera.unproject_position(at)
	for one: Array in [[r + 3, Color(0, 0, 0, .6)], [r, color]]:
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -one[0]), p + Vector2(one[0], 0), p + Vector2(0, one[0]), p + Vector2(-one[0], 0)]), one[1])


## How long an enemy still has to be kept in the sights to be marked.
func _draw_spotting(c: Vector2) -> void:
	var share := game.devices.spotting(soldier)
	if share > 0.0:
		draw_arc(c, 34, -PI / 2, -PI / 2 + TAU * share, 40, Color(ENEMY, .9), 3.0, true)


func _draw_pointed(c: Vector2) -> void:
	if _pointed and _pointed.state.alive and _pointed.state.team != soldier.state.team:
		_text(c + Vector2(0, -44 if soldier.state.aim_amount > .5 else 52), _pointed.state.name, 18, ENEMY, HORIZONTAL_ALIGNMENT_CENTER, true)
		if _stars_of(_pointed):
			_stars(c + Vector2(0, -70 if soldier.state.aim_amount > .5 else 66), _stars_of(_pointed), 7, GOLD)


## Time left on a grenade held with its pin out.
func _draw_fuse(c: Vector2, st: PlayerState) -> void:
	if st.action != PlayerState.Act.COOK:
		return
	var left: float = st.fuse / Shop.fuse(soldier.held_kind())
	draw_arc(c, 34, 0, TAU, 48, SHADE, 6, true)
	draw_arc(c, 34, -PI / 2, -PI / 2 + TAU * left, 48, ENEMY if left < .4 else GOLD, 4, true)


## Whether nothing, smoke included, is in the way.
func _plain(from: Vector3, to: Vector3) -> bool:
	return game.sees(from, to)


## Points at any grenade close enough to hurt.
func _draw_grenades(c: Vector2) -> void:
	for g in game.grenades:
		if g.kind != "frag" or (g.thrower != soldier and g.thrower.state.team == soldier.state.team):
			continue
		var to := g.global_position - soldier.global_position
		if to.length() > GRENADE_NEAR:
			continue
		var out := Vector2.UP.rotated(input.yaw - atan2(-to.x, -to.z))
		var at := c + out * 165
		var beat := .5 + .5 * sin(_time * (10 if g.fuse > 1.2 else 24))
		var col := ENEMY.lerp(Color(1, .85, .6), beat)
		draw_circle(at, 25, Color(0, 0, 0, .6), true, -1, true)
		draw_arc(at, 25, 0, TAU, 40, col, 2.5, true)
		var side := out.orthogonal()
		draw_colored_polygon(PackedVector2Array([at + out * 44, at + out * 31 + side * 9, at + out * 31 - side * 9]), col)
		_grenade_icon(at + Vector2(0, 2), 9.5, col)


## Points at any bomb or shell about to land close by.
func _draw_falling(c: Vector2) -> void:
	for f: Support.Falling in game.falling:
		if f.by.state.team == soldier.state.team and (f.by != soldier or f.kind == Support.Kind.BARRAGE):
			continue
		var to: Vector3 = f.at - soldier.global_position
		if Vector2(to.x, to.z).length() > 13.0:
			continue
		var out := Vector2.UP.rotated(input.yaw - atan2(-to.x, -to.z))
		var side := out.orthogonal()
		var col := ENEMY.lerp(Color(1, .85, .6), .5 + .5 * sin(_time * 22))
		draw_colored_polygon(PackedVector2Array([c + out * 196, c + out * 172 + side * 15, c + out * 172 - side * 15]), col)


## What kills in a row earn: a box each, lit once it can be called in, over a bar that fills.
func _draw_rewards(st: PlayerState) -> void:
	var wide := 58.0
	var gap := 8.0
	var x := size.x - 56 - 4 * wide - 3 * gap
	var y := size.y - 262
	for kind in 4:
		var box := Rect2(x + kind * (wide + gap), y, wide, wide)
		var held: int = st.rewards[kind]
		var need := Support.kills_for(kind)
		var ink := GOLD if held else Color(INK, .45)
		draw_rect(box, Color(0, 0, 0, .55 if held else .35))
		draw_rect(box, Color(ink, .9 if held else .25), false, 2.0 if held else 1.0)
		_reward_icon(kind, box.get_center() + Vector2(0, -3), ink)
		_text(box.position + Vector2(6, 17), KeyBindings.short(KeyBindings.REWARDS[kind]), 14, ink, HORIZONTAL_ALIGNMENT_LEFT, true)
		_text(box.end - Vector2(6, 6), "x%d" % held if held > 1 else ("" if held or not soldier.earns(kind) else str(need)), 14, ink, HORIZONTAL_ALIGNMENT_RIGHT, true)
		var before := Support.kills_for(kind - 1) if kind else 0
		var full := 0.0 if not soldier.earns(kind) else clampf((st.streak - before) / float(maxi(1, need - before)), 0, 1)
		draw_rect(Rect2(box.position + Vector2(0, wide + 4), Vector2(wide, 4)), SHADE)
		draw_rect(Rect2(box.position + Vector2(0, wide + 4), Vector2(wide * full, 4)), GOLD)
	var better := Match.trade_for(soldier)
	if better >= 0:
		_text(Vector2(size.x - 56, y - 32), "%s   Two for: %s" % [KeyBindings.key("trade"), Support.name_of(better, game.level.indoors).to_lower()], 17, GOLD, HORIZONTAL_ALIGNMENT_RIGHT, true)
	if st.streak > 1:
		_text(Vector2(size.x - 56, y - 10), "%d in a row" % st.streak, 17, INK, HORIZONTAL_ALIGNMENT_RIGHT, true)


func _reward_icon(kind: int, at: Vector2, ink: Color) -> void:
	var poly := func(points: Array) -> void:
		draw_colored_polygon(PackedVector2Array(points.map(func(p: Array) -> Vector2: return at + Vector2(p[0], p[1]))), ink)
	match kind:
		Support.Kind.RECON:
			for r: float in [5.0, 10.0, 15.0]:
				draw_arc(at + Vector2(0, 9), r, -PI * .85, -PI * .15, 20, ink, 2.0, true)
			draw_circle(at + Vector2(0, 9), 2.6, ink, true, -1, true)
		Support.Kind.AIRSTRIKE:
			poly.call([[0, -16], [3, -6], [16, 5], [16, 9], [3, 5], [2, 11], [7, 15], [-7, 15], [-2, 11], [-3, 5], [-16, 9], [-16, 5], [-3, -6]])
		Support.Kind.HELICOPTER:
			draw_line(at + Vector2(-17, -8), at + Vector2(13, -8), ink, 2.0, true)
			draw_line(at + Vector2(-3, -8), at + Vector2(-3, -3), ink, 2.0)
			poly.call([[-14, 4], [-10, -3], [3, -3], [6, 1], [17, 0], [18, -5], [20, -5], [19, 4], [6, 6], [2, 9], [-10, 9]])
			draw_line(at + Vector2(-13, 13), at + Vector2(4, 13), ink, 2.0, true)
		Support.Kind.BARRAGE:
			for p: Vector2 in [Vector2(-10, 2), Vector2(0, -5), Vector2(10, 4)]:
				draw_circle(at + p + Vector2(0, 5), 3.6, ink, true, -1, true)
				draw_rect(Rect2(at + p + Vector2(-3.6, -4), Vector2(7.2, 9)), ink)
				poly.call([[p.x - 3.6, p.y + 6], [p.x + 3.6, p.y + 6], [p.x, p.y + 14]])
				draw_line(at + p + Vector2(0, -7), at + p + Vector2(0, -13), Color(ink, ink.a * .6), 1.5)


func _grenade_icon(at: Vector2, r: float, color: Color) -> void:
	draw_circle(at, r, color, true, -1, true)
	draw_rect(Rect2(at + Vector2(-r * .34, -r * 1.45), Vector2(r * .68, r * .6)), color)
	draw_line(at + Vector2(r * .2, -r * 1.4), at + Vector2(r * 1.05, -r * .75), color, r * .28, true)


## A smoke grenade, or a flash grenade with holes in its side.
func _can_icon(at: Vector2, r: float, color: Color, holes: bool) -> void:
	draw_rect(Rect2(at + Vector2(-r * .62, -r * .95), Vector2(r * 1.24, r * 2.0)), color)
	draw_rect(Rect2(at + Vector2(-r * .30, -r * 1.55), Vector2(r * .60, r * .5)), color)
	draw_line(at + Vector2(r * .2, -r * 1.5), at + Vector2(r * 1.05, -r * .75), color, r * .28, true)
	if holes:
		for y: float in [-.35, .5]:
			for x: float in [-.28, .28]:
				draw_circle(at + Vector2(x, y) * r, r * .17, Color(0, 0, 0, .8), true, -1, true)
	else:
		draw_rect(Rect2(at + Vector2(-r * .62, r * .1), Vector2(r * 1.24, r * .3)), Color(0, 0, 0, .7))


func _mine_icon(at: Vector2, r: float, color: Color) -> void:
	draw_rect(Rect2(at + Vector2(-r * 1.1, r * .1), Vector2(r * 2.2, r * .8)), color)
	draw_rect(Rect2(at + Vector2(-r * .5, -r * .4), Vector2(r, r * .4)), color)


## White after a flash, clearing slowly.
func _draw_blind(st: PlayerState) -> void:
	if st.blind > 0.0 and st.alive:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, .97 * pow(clampf(st.blind / 1.8, 0, 1), .8)))


## How often the gun in someone's hand has been started over, see Shop.
func _stars_of(s: Soldier) -> int:
	return int(s.weapon.build.get("stars", 0))


## A star with the number beside it, if more than one, round a place.
func _stars(at: Vector2, n: int, r: float, color: Color) -> void:
	if n > 1:
		at.x -= r
		_text(at + Vector2(r * 1.4, r * .75), str(n), roundi(r * 2.1), color, HORIZONTAL_ALIGNMENT_LEFT, true)
	var shape := PackedVector2Array()
	for i in 10:
		shape.append(at + Vector2.UP.rotated(i * PI / 5) * (r if i % 2 == 0 else r * .42))
	draw_colored_polygon(shape, color)


func _draw_crosshair(c: Vector2, st: PlayerState) -> void:
	var alpha := 1.0 - clampf(st.aim_amount * 2.2, 0, 1)
	if st.sprinting or alpha <= 0 or st.busy():
		return
	# The gap shows the real shot cone.
	var gap := tan(deg_to_rad(soldier.current_spread() + (soldier.weapon.pellet_spread if soldier.weapon.pellets > 1 else 0.0))) / tan(deg_to_rad(camera.fov) / 2) * size.y / 2
	gap = maxf(gap, 5)
	var ink := INK
	if _pointed and _pointed.state.alive:
		ink = ALLY if _pointed.state.team == st.team else ENEMY
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(c + d * (gap - 1), c + d * (gap + 11), Color(0, 0, 0, .5 * alpha), 4)
		draw_line(c + d * gap, c + d * (gap + 10), Color(ink, .95 * alpha), 2)


## Dark tube around a round view, with the aiming marks of a fixed-power scope.
func _draw_scope(c: Vector2) -> void:
	var r := size.y * .44
	var dark := Color(.004, .004, .006)
	draw_arc(c, r + size.x / 2, 0, TAU, 128, dark, size.x, true)
	for i in 10:  # soft shadow at the rim
		draw_arc(c, r - i * 3.0, 0, TAU, 128, Color(dark, .55 * pow(1 - i / 10.0, 2)), 4.0, true)
	var strong := soldier.weapon.zoom > 4
	var ink := Color(.02, .02, .02, .92)
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN, Vector2.UP]:
		var thick := .52 if strong else .30
		draw_line(c + d * r * thick, c + d * r, ink, 5)
		draw_line(c + d * (10 if strong else 16), c + d * r * thick, ink, 1.5, true)
		if strong and d != Vector2.UP:
			for i in range(1, 6):
				var at := c + d * r * .085 * i
				var side := d.orthogonal() * (6 if i % 2 else 10)
				draw_line(at - side, at + side, ink, 1.5, true)
	draw_circle(c, 2.2 if strong else 3.2, Color(.95, .10, .06), true, -1, true)


func _draw_awards(c: Vector2) -> void:
	var y := c.y + 120
	for a: Array in _awards:
		var fade := clampf((Tuning.feedback().popup_s - a[2]) * 2, 0, 1)
		var pop := roundi(10 * (1 - smoothstep(0, .12, a[2])))
		if a[1] == 0:  # found, not earned
			_text(Vector2(c.x + 90, y), "+ " + a[0], 20, Color(INK, fade))
			y += 30
			continue
		_text(Vector2(c.x + 90, y), ("+%s" if a[1] >= 0 else "−%s") % Money.text(absi(a[1])), 24 + pop, Color(GOLD if a[1] >= 0 else INK, fade), HORIZONTAL_ALIGNMENT_LEFT, true)
		_text(Vector2(c.x + 180, y), a[0], 20, Color(INK, fade))
		y += 30
	if _levels:
		var l: Array = _levels[0]
		var fade := clampf(minf(l[2] * 5, (4.5 - l[2]) * 2), 0, 1)
		_text(Vector2(c.x, 150 + _down), l[0], 28, Color(GOLD, fade), HORIZONTAL_ALIGNMENT_CENTER, true)
		_text(Vector2(c.x, 182 + _down), l[1], 20, Color(INK, fade), HORIZONTAL_ALIGNMENT_CENTER)
		if l.size() > 4:
			var wide := Lettering.face(28, true).get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
			_picture(l[4], Vector2(c.x - wide / 2 - 46, 150 + _down), 64 + 26 * (1 - smoothstep(0, .18, l[2])), fade)


func _draw_ammo(st: PlayerState) -> void:
	var p := size - Vector2(56, 58)
	if soldier.weapon.unarmed():
		_text(p, "Unarmed", 30, Color(INK, .75), HORIZONTAL_ALIGNMENT_RIGHT, true)
		_draw_grenade_row(st, p)
		return
	var low := st.ammo <= soldier.weapon.magazine / 4
	_text(p - Vector2(78, 4 * _nudge), str(st.ammo), 68, ENEMY if low else INK, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_text(p, "/ %d" % st.reserve, 30, Color(INK, .75), HORIZONTAL_ALIGNMENT_RIGHT, true)
	_text(p + Vector2(0, 28), soldier.weapon.display_name + ("   Bipod set" if st.mount == 1.0 else ""), 18, Color(INK, .75), HORIZONTAL_ALIGNMENT_RIGHT)
	var other := soldier.guns[1 - st.slot]
	if not other.unarmed():
		_text(p + Vector2(0, -74), "%d   %s   %d" % [2 - st.slot, other.display_name, st.stowed_ammo], 17, Color(INK, .7), HORIZONTAL_ALIGNMENT_RIGHT)
	_draw_grenade_row(st, p)
	if st.reloading():
		var w := 130.0
		var at := Vector2(size.x / 2 - w / 2, size.y / 2 + 70)
		draw_rect(Rect2(at, Vector2(w, 4)), SHADE)
		draw_rect(Rect2(at, Vector2(w * (1 - st.reload_left / st.reload_total), 4)), INK)
	elif low:
		_text(size / 2 + Vector2(0, 80), "Reload  R" if st.reserve > 0 else "No ammo" if other.unarmed() else "No ammo.  %d for %s" % [2 - st.slot, other.display_name], 20, INK, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_grenade_row(st: PlayerState, p: Vector2) -> void:
	for i in st.grenades:
		_grenade_icon(p + Vector2(-8 - i * 26, -106), 8, Color(INK, .9))
	var at := p + Vector2(-8 - st.grenades * 26 - 10, -106)
	var rows := [[st.specials, soldier.special_kind(), "special"], [st.flashes, "flash", "use"]]
	var ids := soldier.device_ids()
	for i in ids.size():
		rows.append([st.devices.get(ids[i], 0), {"sapper": "mine"}.get(ids[i], ids[i]), ["device", "device_2"][i]])
	for one: Array in rows:
		for i: int in one[0]:
			if i:
				at.x -= 24
			if one[1] == "mine":
				_mine_icon(at, 8, Color(INK, .9))
			elif one[1] == "beacon":
				_mine_icon(at, 8, GOLD)
				draw_line(at + Vector2(4, -3), at + Vector2(4, -14), GOLD, 2.0, true)
			else:
				_can_icon(at, 8, GOLD if one[1] == "decoy" else Color(INK, .9), one[1] == "flash")
		if one[0]:
			var key := KeyBindings.short(one[2])
			_text(at + Vector2(-16, 7), key, 15, Color(INK, .7), HORIZONTAL_ALIGNMENT_RIGHT, true)
			at.x -= 46 + Lettering.STRONG.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x


## The plates fitted, and those still carried with the key that fits one.
func _draw_plates(st: PlayerState) -> void:
	if game.royale or not soldier.has_tool("plates") and st.plates == 0 and st.armor <= 0.0:
		return
	var at := Vector2(56, size.y - 116)  # above the health
	for i in 2:
		var share := clampf(st.armor / Royale.PLATE - i, 0, 1)
		draw_rect(Rect2(at + Vector2(i * 92, 0), Vector2(88, 7)), SHADE)
		draw_rect(Rect2(at + Vector2(i * 92, 0), Vector2(88 * share, 7)), RoyaleHud.STEEL)
	var held := "%d plate%s" % [st.plates, "" if st.plates == 1 else "s"] if st.plates else "No plates.  Take them from enemies you drop"
	_text(at + Vector2(0, -12), "%s   %s" % [KeyBindings.key("plate"), held] if soldier.can_fit() else held, 18, INK if soldier.can_fit() else Color(INK, .7))


## Energy left for thrusting; hidden while it is full.
func _draw_energy(c: Vector2, st: PlayerState) -> void:
	if _meter <= 0.0:
		return
	var at := c + Vector2(-60, 150)
	var low: bool = st.energy < Tuning.movement().energy_min
	draw_rect(Rect2(at, Vector2(120, 4)), Color(SHADE, SHADE.a * _meter))
	draw_rect(Rect2(at, Vector2(120 * st.energy, 4)), Color(ENEMY if low else ALLY, _meter))


func _draw_health(st: PlayerState) -> void:
	var hurt := maxf(0.0, 1.0 - st.health / PlayerState.MAX_HEALTH)
	var t := Tuning.feedback()
	var strong: float = .62 * hurt + t.hurt_flash * _flash * _flash
	if st.alive and st.health < t.heartbeat_below:
		strong += .10 * maxf(0, sin(_time * 7))
	if strong > 0.012:
		var red := Color(.45, .02, .01, minf(strong, .62))
		var clear := Color(red, 0)
		var m := size * Vector2(.20, .26)
		var s := size
		for q: Array in [
			[Vector2.ZERO, Vector2(s.x, 0), Vector2(s.x - m.x, m.y), m],
			[Vector2(0, s.y), s, s - m, Vector2(m.x, s.y - m.y)],
			[Vector2.ZERO, Vector2(0, s.y), Vector2(m.x, s.y - m.y), m],
			[Vector2(s.x, 0), s, s - m, Vector2(s.x - m.x, m.y)]]:
			draw_polygon(PackedVector2Array(q), PackedColorArray([red, red, clear, clear]))
	var at := Vector2(56, size.y - 62)
	var most := soldier.max_health()
	draw_rect(Rect2(at, Vector2(220, 7)), SHADE)
	draw_rect(Rect2(at, Vector2(220 * minf(1.0, _lost / most), 7)), Color(ENEMY, .75))
	draw_rect(Rect2(at, Vector2(220 * st.health / most, 7)), INK if st.health > 35 else ENEMY)
	for i in range(1, 4):  # quarters
		draw_rect(Rect2(at + Vector2(220 * i / 4.0 - 1, 0), Vector2(2, 7)), Color(0, 0, 0, .55))
	_text(at + Vector2(0, -12), "%d" % ceili(st.health), 34, INK, HORIZONTAL_ALIGNMENT_LEFT, true)


func _draw_time_left() -> void:
	var s := ceili(game.seconds_left())
	_text(Vector2(size.x / 2, 54), "%d:%02d" % [s / 60, s % 60], 30, INK, HORIZONTAL_ALIGNMENT_CENTER, true)


func _draw_score() -> void:
	var c := Vector2(size.x / 2, 54)
	var mine := soldier.state.team
	_text(c + Vector2(-26, 0), str(game.score[mine]), 36, ALLY, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_text(c + Vector2(26, 0), str(game.score[1 - mine]), 36, ENEMY, HORIZONTAL_ALIGNMENT_LEFT, true)
	_text(c + Vector2(-26, 24), Sides.ALL[game.sides[mine]].short, 16, ALLY, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(c + Vector2(26, 24), Sides.ALL[game.sides[1 - mine]].short, 16, ENEMY)
	_text(c + Vector2(0, 48), "First to %d" % game.score_limit, 16, Color(INK, .75), HORIZONTAL_ALIGNMENT_CENTER)


## Who got whom, the newest on top: names with the gun between them, and a ring for a hit to the head. What is about
## the player has an edge of its own.
func _draw_feed() -> void:
	var y := 48.0
	for f: Array in _feed:
		var a := clampf((6.0 - f[5]) * 1.5, 0, 1)
		var parts := []  # [what it is, how wide], from left to right
		if f[6]:
			parts.append(["stars", 30 if f[6] > 1 else 18])
		if f[7]:
			parts.append([f[7], 25])
		parts.append([f[0], Lettering.STRONG.get_string_size(f[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x, _side_ink(f[2], a)])
		var gun := _outline(f[9])
		if gun:
			parts.append([gun, gun.get_width() / 4.0])
			if f[4] == "headshot":
				parts.append(["head", 18])
		elif f[4] in ["grenade", "mine"]:
			parts.append(["#" + f[4], 22])
		else:
			parts.append([f[4], Lettering.PLAIN.get_string_size(f[4], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x, Color(INK, .8 * a)])
		if f[8]:
			parts.append([f[8], 25])
		parts.append([f[1], Lettering.STRONG.get_string_size(f[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x, _side_ink(f[3], a)])
		var wide := 10.0 * (parts.size() + 1)
		for p: Array in parts:
			wide += p[1]
		var x := size.x - 46 - wide + 26 * (1 - smoothstep(0, .12, f[5]))
		draw_rect(Rect2(x, y - 19, wide, 27), Color(0, 0, 0, .42 * a))
		if f[10]:
			draw_rect(Rect2(x, y - 19, 3, 27), Color(GOLD, a))
		for p: Array in parts:
			x += 10
			var middle := Vector2(x + p[1] / 2.0, y - 5.5)
			if p[0] is Texture2D and p[0] == gun:
				var box := Rect2(Vector2(x, middle.y - gun.get_height() / 8.0), gun.get_size() / 4.0)
				draw_texture_rect(gun, Rect2(box.position + Vector2(1, 1.5), box.size), false, Color(0, 0, 0, .6 * a))
				draw_texture_rect(gun, box, false, Color(INK, a))
			elif p[0] is Texture2D:
				_picture(p[0], middle, 25, a)
			elif p[0] == "stars":
				_stars(Vector2(x + 9 if f[6] == 1 else x + 14, middle.y), f[6], 7, Color(GOLD, a))
			elif p[0] == "head":
				draw_arc(middle, 7.0, 0, TAU, 28, Color(GOLD, a), 2.0, true)
				draw_circle(middle, 2.6, Color(GOLD, a), true, -1, true)
			elif p[0] == "#grenade":
				_grenade_icon(middle + Vector2(-1, 2), 7, Color(INK, a))
			elif p[0] == "#mine":
				_mine_icon(middle, 9, Color(INK, a))
			else:
				_text(Vector2(x, y), p[0], 16 if p[0] == f[4] else 18, p[2], HORIZONTAL_ALIGNMENT_LEFT, p[0] != f[4])
			x += p[1]
		y += 31


func _side_ink(team: int, alpha: float) -> Color:
	return Color(ALLY if team == soldier.state.team else ENEMY, alpha)


## The outline of a gun, see tools/make_feed.gd. Null if it has none, and then the list says it in words.
func _outline(gun: String) -> Texture2D:
	if gun == "":
		return null
	if not _outlines.has(gun):
		var path := "res://textures/feed/%s.png" % gun
		_outlines[gun] = load(path) if ResourceLoader.exists(path) else null
	return _outlines[gun]
