class_name ArmoryScreen
extends Control
## Buy guns, choose which rifle and pistol to carry, and fit attachments and upgrades.
## Everything else money buys is on the pages in ShopPages.

signal closed

const INK := Color(.94, .95, .93)
const DIM := Color(.72, .74, .73)
const GOLD := Color(.96, .76, .36)
const GOOD := Color(.55, .85, .60)
const BAD := Color(.98, .60, .45)
const PANEL := Color(.155, .172, .185)
const PICKED := Color(.27, .295, .31)
const ORANGE := Color(.86, .56, .17)

const SLOTS := ["optic", "muzzle", "barrel", "grip", "magazine", "stock", "upgrades", "finish", "prestige"]
const SLOT_NAMES := {"optic": "Sight", "muzzle": "Muzzle", "barrel": "Barrel", "grip": "Grip", "magazine": "Magazine", "stock": "Stock", "upgrades": "Upgrades", "finish": "Finish", "prestige": "Prestige"}
## The guns are listed by kind, in this order: each kind as in data/weapons.json -> its heading.
const KINDS := {"Assault Rifle": "Assault Rifles", "Marksman Rifle": "Marksman Rifles", "Submachine Gun": "Submachine Guns", "Shotgun": "Shotguns", "Light Machine Gun": "Light Machine Guns", "Sniper Rifle": "Sniper Rifles", "Pistol": "Pistols", "Launcher": "Launchers"}
const STANDARD := {"optic": "Iron sights", "muzzle": "Standard muzzle", "barrel": "Standard barrel", "grip": "No grip", "magazine": "Standard magazine", "stock": "Standard stock"}

## Table key -> [name, true if a higher number is better]. Bullet speed is left
## out because shots land instantly in this version.
const EFFECTS := {
	"recoil_vertical_deg": ["Upward recoil", false], "recoil_horizontal_deg": ["Sideways recoil", false],
	"ads_ms": ["Aim time", false], "sprint_to_fire_ms": ["Sprint to fire", false], "reload": ["Reload time", false],
	"hip_spread_deg": ["Hip-fire spread", false], "range": ["Range", true], "mag": ["Magazine size", true],
	"move_mps": ["Movement speed", true], "ads_move_mps": ["Speed while aiming", true],
}
## What the special attachments do in this version of the game.
const SPECIAL := {
	"dot": "Red dot with a clean view", "holo": "Ring and dot with the widest view", "x3": "3x zoom, blocks your side vision",
	"x6": "6x zoom. Beyond 30 m the glint gives you away", "supp": "Enemies only hear you within 10 m, no flash",
	"brake": "Enemies hear you from further away", "flash": "Hides your muzzle flash",
	"bipod": "Lie down (Z) and it stands on the ground: far less recoil. 40% less while crouched and still",
}

var _gun := ""
var _slot := "optic"
var _section := "guns"  ## or a page of ShopPages
var _shop := ShopPages.new(self)
var _sections := HBoxContainer.new()
var _hover := {}  ## a build being considered, shown in the stat bars
var _money: Label
var _guns := VBoxContainer.new()
var _gun_list := ScrollContainer.new()
var _name: Label
var _about: Label
var _setups := HBoxContainer.new()
var _stats := GridContainer.new()
var _action := HBoxContainer.new()
var _tabs := GridContainer.new()
var _options := VBoxContainer.new()
var _note: Label
var _stage := SubViewport.new()
var _turntable := Node3D.new()
var _model: RifleModel
var _spin := .5
var _tilt := .12
var _dragging := false
var _idle := 0.0


func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back := ColorRect.new()
	back.color = Color(.075, .085, .095)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 44 if side in ["left", "right"] else 28)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 22)
	margin.add_child(page)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 28)
	page.add_child(top)
	var title := _label("Armory", 44)
	top.add_child(title)
	_sections.add_theme_constant_override("separation", 8)
	_sections.size_flags_horizontal = SIZE_EXPAND_FILL
	_sections.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(_sections)
	_money = _label("", 32, GOLD)
	top.add_child(_money)
	var done := _button("Back", PANEL, close)
	done.custom_minimum_size = Vector2(130, 48)
	top.add_child(done)

	var body := HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 30)
	page.add_child(body)
	_guns.custom_minimum_size.x = 270
	_guns.add_theme_constant_override("separation", 10)
	_guns.size_flags_horizontal = SIZE_EXPAND_FILL
	_gun_list.custom_minimum_size.x = 284
	_gun_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_gun_list.follow_focus = true
	_gun_list.add_child(_guns)
	body.add_child(_gun_list)

	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 10)
	body.add_child(middle)
	_build_stage(middle)
	_name = _label("", 32)
	middle.add_child(_name)
	_about = _label("", 18, DIM)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.custom_minimum_size.y = 52
	middle.add_child(_about)
	_setups.add_theme_constant_override("separation", 8)
	middle.add_child(_setups)
	_stats.columns = 6
	_stats.add_theme_constant_override("h_separation", 12)
	_stats.add_theme_constant_override("v_separation", 9)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	middle.add_child(gap)
	middle.add_child(_stats)
	_action.add_theme_constant_override("separation", 16)
	_action.custom_minimum_size.y = 54
	middle.add_child(_action)

	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 440
	right.add_theme_constant_override("separation", 10)
	body.add_child(right)
	_tabs.columns = 4
	_tabs.add_theme_constant_override("h_separation", 6)
	_tabs.add_theme_constant_override("v_separation", 6)
	right.add_child(_tabs)
	_note = _label("", 17, DIM)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_note)
	_options.add_theme_constant_override("separation", 8)
	right.add_child(_options)


func _build_stage(parent: Control) -> void:
	var frame := SubViewportContainer.new()
	frame.stretch = true
	frame.size_flags_vertical = SIZE_EXPAND_FILL
	frame.custom_minimum_size.y = 240
	# A pool of light on a dark wall behind what is shown.
	var wall := PanelContainer.new()
	wall.size_flags_vertical = SIZE_EXPAND_FILL
	var pool := GradientTexture2D.new()
	pool.gradient = Gradient.new()
	pool.gradient.set_color(0, Color(.20, .225, .25))
	pool.gradient.set_color(1, Color(.035, .04, .048))
	pool.fill = GradientTexture2D.FILL_RADIAL
	pool.fill_from = Vector2(.5, .46)
	pool.fill_to = Vector2(1.05, .46)
	pool.width = 256
	pool.height = 256
	var paint := StyleBoxTexture.new()
	paint.texture = pool
	wall.add_theme_stylebox_override("panel", paint)
	parent.add_child(wall)
	wall.add_child(frame)
	frame.add_child(_stage)
	_stage.transparent_bg = true
	_stage.own_world_3d = true
	_stage.msaa_3d = Viewport.MSAA_4X
	_stage.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.75, .8, .9)
	env.ambient_light_energy = .75
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var world := WorldEnvironment.new()
	world.environment = env
	_stage.add_child(world)
	# The main light is warm and from the front, and two cold ones from behind draw the edges.
	for l: Array in [[Vector3(-42, 55, 0), 4.6, Color(1, .93, .82)], [Vector3(-28, -125, 0), 5.0, Color(.72, .84, 1)], [Vector3(-50, -50, 0), 3.0, Color(.72, .84, 1)]]:
		var lamp := DirectionalLight3D.new()
		lamp.rotation_degrees = l[0]
		lamp.light_energy = l[1]
		lamp.light_color = l[2]
		_stage.add_child(lamp)
	_stage.add_child(_turntable)
	var cam := Camera3D.new()
	_stage.add_child(cam)
	cam.position = Vector3(1.6, 0, 0)
	cam.rotation.y = PI / 2
	cam.near = .05
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 49
	frame.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			_dragging = e.pressed
		elif e is InputEventMouseMotion and _dragging:
			_spin += e.relative.x * .008
			_tilt = clampf(_tilt + e.relative.y * .005, -.7, .7)
			_idle = 0.0)


func open() -> void:
	_gun = Profile.equipped
	_slot = "optic"
	_section = "guns"
	_shop.forget()
	_hover = {}
	_spin = .35
	_tilt = .12
	_idle = 0.0
	show()
	_refresh()


func close() -> void:
	if visible:
		hide()
		closed.emit()


func _process(delta: float) -> void:
	if not visible:
		return
	# Sways gently when nobody is turning it.
	_idle += delta
	_turntable.rotation = Vector3(0, _spin + sin(maxf(0, _idle - 1.0) * .5) * .25, 0)
	_turntable.basis = Basis(Vector3.BACK, _tilt) * _turntable.basis


func _refresh() -> void:
	_money.text = Money.text(Profile.money)
	_hover = {}
	_show_sections()
	_stats.visible = _section == "guns"
	_setups.visible = _section == "guns"
	if _section != "guns":
		_shop.show_page(_section)
		return
	_list_guns()
	_show_gun()
	_show_stats()
	_show_tabs()
	_show_options()


func _show_sections() -> void:
	_clear(_sections)
	for id: String in ShopPages.SECTIONS:
		var b := _button(ShopPages.SECTIONS[id], PICKED if id == _section else PANEL, func() -> void:
			_section = id
			_shop.forget()
			_refresh())
		b.custom_minimum_size = Vector2(120, 48)
		_sections.add_child(b)


func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _label(text: String, px: int, color := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	if px >= Lettering.LARGE:
		l.add_theme_font_override("font", Lettering.large())
	return l


func _button(text: String, color: Color, action: Callable, px := 19) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", px)
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var s := StyleBoxFlat.new()
		s.set_corner_radius_all(2)
		s.content_margin_left = 14
		s.content_margin_right = 14
		s.bg_color = color.lightened(.10) if state == "hover" else color
		if state == "focus":
			s.draw_center = false
			s.set_border_width_all(2)
			s.border_color = INK
		b.add_theme_stylebox_override(state, s)
	var ink := Color(.08, .07, .05) if color == ORANGE else INK
	for n: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(n, ink)
	b.add_theme_color_override("font_disabled_color", DIM)
	b.pressed.connect(action)
	return b


## Button holding rows of labels: each row is a list of [text, size, colour].
func _card(rows: Array, picked: bool, action: Callable, enabled := true) -> Button:
	var b := _button("", PICKED if picked else PANEL, action)
	b.disabled = not enabled
	if picked:
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			var s: StyleBoxFlat = b.get_theme_stylebox(state)
			s.border_width_left = 4
			s.border_color = ORANGE
	var box := VBoxContainer.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	box.offset_left = 16
	box.offset_right = -14
	box.add_theme_constant_override("separation", 1)
	b.add_child(box)
	for row: Array in rows:
		var line := HBoxContainer.new()
		line.mouse_filter = MOUSE_FILTER_IGNORE
		line.add_theme_constant_override("separation", 14)
		for part: Array in row:
			var l := _label(part[0], part[1], part[2])
			if part.size() > 3:  # pushed to the right edge
				l.size_flags_horizontal = SIZE_EXPAND_FILL
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			line.add_child(l)
		box.add_child(line)
	box.minimum_size_changed.connect(func() -> void: b.custom_minimum_size.y = 18 + box.get_combined_minimum_size().y)
	return b


func _list_guns() -> void:
	_clear(_guns)
	for kind: String in KINDS:
		_guns.add_child(_label(KINDS[kind], 16, DIM))
		for id: String in Armory.for_sale().filter(func(gun: String) -> bool: return Armory.weapon(gun).class == kind):
			var row := Armory.weapon(id)
			var state: Array
			if id == Profile.carried(id):
				state = ["Carrying, level %d%s" % [Profile.level(id), ShopPages.stars(id)], 17, GOOD]
			elif Profile.owns(id):
				state = ["Owned, level %d%s" % [Profile.level(id), ShopPages.stars(id)], 17, DIM]
			else:
				state = [Money.text(Armory.price(id)), 17, GOLD if Profile.money >= Armory.price(id) else DIM]
			var card := _card([[[row.name, 21, INK]], [state]], id == _gun, func() -> void:
				_gun = id
				_shop.forget()
				if _slot not in _slots():
					_slot = "optic"
				_refresh())
			card.set_meta("gun", id)
			_guns.add_child(card)
	_show_picked()


## The list is longer than the screen. Its size is only known a frame later.
func _show_picked() -> void:
	await get_tree().process_frame
	for card: Node in _guns.get_children():
		if card.get_meta("gun", "") == _gun:
			_gun_list.ensure_control_visible(card)


func _kind() -> String:
	return "launcher" if Armory.launcher(_gun) else ("pistol" if Armory.sidearm(_gun) else "gun")


## The places something can be fitted on this gun.
func _slots() -> Array:
	return SLOTS.filter(func(slot: String) -> bool: return slot in ["upgrades", "finish", "prestige"] or Armory.fitting(_gun, slot))


func _show_gun() -> void:
	var row := Armory.weapon(_gun)
	_name.text = row.name
	_about.text = "%s.  %s" % [row.class, row.blurb]
	if _gun != Profile.carried(_gun):
		_about.text += "\nGreen and red show how it compares with your %s." % Armory.weapon(Profile.carried(_gun)).name
	_show_model(Profile.build(_gun))
	_show_setups()
	_clear(_action)
	if Profile.owns(_gun) and _slot in ["finish", "prestige"] and _shop.gun_action():
		return
	if not Profile.owns(_gun):
		var price := Armory.price(_gun)
		var short := price - Profile.money
		var buy := _button("Buy for %s" % Money.text(price), ORANGE if short <= 0 else PANEL, func() -> void:
			if Profile.buy(_gun):
				Sfx.play_ui("level_up", -8)
			_refresh(), 22)
		buy.disabled = short > 0
		buy.custom_minimum_size = Vector2(230, 54)
		_action.add_child(buy)
		if short > 0:
			_action.add_child(_label("Earn %s more to buy this." % Money.text(short), 18, DIM))
		return
	if _gun == Profile.carried(_gun):
		_action.add_child(_label("You are carrying this %s." % _kind(), 18, GOOD))
	else:
		var use := _button("Carry this %s" % _kind(), ORANGE, func() -> void:
			Profile.equip(_gun)
			_refresh(), 22)
		use.custom_minimum_size = Vector2(230, 54)
		_action.add_child(use)
	var level := Profile.level(_gun)
	var xp := int(Profile.xp.get(_gun, 0))
	var text := "Level %d, the highest" % level
	if level < Armory.max_level():
		text = "Level %d. %s XP to level %d" % [level, Money.text(Armory.xp_at(level + 1) - xp).trim_prefix("$"), level + 1]
	var progress := _label(text, 18, DIM)
	progress.size_flags_horizontal = SIZE_EXPAND_FILL
	progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_action.add_child(progress)


## The saved setups of a gun to turn to, and one more to open.
func _show_setups() -> void:
	_clear(_setups)
	if not Profile.owns(_gun) or _kind() == "launcher":
		return
	var have := Profile.setup_count(_gun)
	for n in have:
		var on := n == Profile.setup_at(_gun)
		var b := _button("Setup %d" % (n + 1), PICKED if on else PANEL, func() -> void:
			if Profile.use_setup(_gun, n):
				Sfx.play_ui("mag_in", -10)
			_refresh(), 17)
		if on:
			b.add_theme_color_override("font_color", GOOD)
		b.name = "setup_%d" % (n + 1)
		b.custom_minimum_size.y = 38
		_setups.add_child(b)
	var price := Profile.setup_price(_gun)
	if price < 0:
		return
	var more := _button("Open setup %d for %s" % [have + 1, Money.text(price)], PANEL, func() -> void:
		if Profile.buy_setup(_gun):
			Sfx.play_ui("level_up", -8)
		_refresh(), 17)
	more.name = "open_setup"
	more.custom_minimum_size.y = 38
	more.add_theme_color_override("font_color", GOLD)
	more.disabled = Profile.money < price
	_setups.add_child(more)
	_setups.add_child(_label("Keeps other attachments and upgrades ready.", 16, DIM))


func _show_model(build: Dictionary) -> void:
	_shop.clear_stage()
	if _model:
		_model.queue_free()
	_model = RifleModel.new(true, _gun, build)
	_turntable.add_child(_model)
	var fit := minf(1.0, 1.05 / (.40 - _model.muzzle_z))  # the longest are shown a little smaller
	_model.scale = Vector3.ONE * fit
	_model.position = Vector3(0, .02, -(_model.muzzle_z + .36) / 2 * fit)
	if Armory.launcher(_gun):  # long at both ends
		_model.scale = Vector3.ONE * .85
		_model.position = Vector3(0, .02, -(_model.muzzle_z + .44) / 2 * .85)
	elif Armory.sidearm(_gun):  # small, so show it closer
		_model.scale = Vector3.ONE * 2.7
		_model.position = Vector3(0, .13, -(_model.muzzle_z + .11) / 2 * 2.7)


func _hits(damage: float) -> String:
	var hits := ceili(PlayerState.MAX_HEALTH / damage)
	return "%d %s" % [hits, "hit" if hits == 1 else "hits"]


## Each stat: [name, value text, bar length 0 to 1, number where higher is better].
func _measure(w: WeaponStats) -> Array:
	var far := w.damage_at(50) * w.pellets
	var kick := w.recoil_up + w.recoil_side * .5
	var blow := w.damage_at(0) * w.pellets
	return [
		["Damage", "%d (%s)" % [blow, _hits(blow)], blow / 145.0],
		["Fire rate", "%d / min" % w.rounds_per_minute, w.rounds_per_minute / 1100.0],
		["Damage at 50 m", "%d (%s)" % [far, _hits(far)], far / 145.0],
		["Recoil control", "%d" % roundi(100 / (1 + kick)), 1 / (1 + kick)],
		["Blast reaches", "%.0f m" % w.rocket.radius_m, w.rocket.radius_m / 10.0] if w.rocket else ["Full damage to", "%d m" % roundi(w.damage_steps[0].to_m), w.damage_steps[0].to_m / 100.0],
		["Aim time", "%.2f s" % w.aim_time, 1 - w.aim_time / .6],
		["Sprint to fire", "%.2f s" % w.sprint_to_fire, 1 - w.sprint_to_fire / .5],
		["Movement", "%.1f m/s" % w.walk_speed, (w.walk_speed - 3.5) / 2.0],
		["Hip-fire", "%d" % roundi(100 - w.hip_spread * 16), 1 - w.hip_spread * .16],
		["Magazine", "%d" % w.magazine, w.magazine / 50.0],
		["Reload", ("%.1f s a shell" if w.loads_singly else "%.1f s") % w.reload_time, 1 - w.reload_time * (w.magazine if w.loads_singly else 1) / 5.0],
	]


func _show_stats() -> void:
	_clear(_stats)
	# Shows the option under the pointer, or else this rifle against the one carried.
	var now := _measure(Profile.stats(_gun if _hover else Profile.carried(_gun)))
	var next := _measure(WeaponStats.from_table(_gun, _hover) if _hover else Profile.stats(_gun))
	for i in now.size():
		var change: float = next[i][2] - now[i][2]
		var color := INK if absf(change) < .0005 else (GOOD if change > 0 else BAD)
		var l := _label(next[i][0], 16, DIM)
		l.custom_minimum_size.x = 112
		_stats.add_child(l)
		var bar := StatBar.new()
		bar.now = clampf(now[i][2], .02, 1)
		bar.next = clampf(next[i][2], .02, 1)
		bar.custom_minimum_size = Vector2(60, 20)
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		_stats.add_child(bar)
		var v := _label(next[i][1], 16, color)
		v.custom_minimum_size.x = 92
		_stats.add_child(v)


class StatBar extends Control:
	var now := 0.0
	var next := 0.0

	func _draw() -> void:
		var h := 6.0
		var y := (size.y - h) / 2
		draw_rect(Rect2(0, y, size.x, h), Color(1, 1, 1, .10))
		draw_rect(Rect2(0, y, size.x * minf(now, next), h), INK)
		if absf(now - next) > .0005:
			var x := size.x * minf(now, next)
			draw_rect(Rect2(x, y, size.x * absf(now - next), h), GOOD if next > now else BAD)


func _show_tabs() -> void:
	_clear(_tabs)
	var fitted: Dictionary = Profile.build(_gun).attachments
	for slot: String in _slots():
		var b := _button(SLOT_NAMES[slot], PICKED if slot == _slot else PANEL, func() -> void:
			_slot = slot
			_shop.forget()
			_refresh(), 17)
		b.custom_minimum_size = Vector2(104, 42)
		if fitted.has(slot):
			b.add_theme_color_override("font_color", GOLD)
		_tabs.add_child(b)
	if not Profile.owns(_gun):
		_note.text = "Buy this %s to fit attachments. They unlock as you level it up." % _kind()
	elif _slot in ["finish", "prestige"]:
		_note.text = _shop.gun_note()
	elif _slot == "upgrades":
		_note.text = "Pick one of each pair. You can change your mind at any time."
	else:
		_note.text = "%d of %d attachment spots filled." % [fitted.size(), Armory.slots(_gun).size()]


func _show_options() -> void:
	_clear(_options)
	if _slot in ["finish", "prestige"]:
		_shop.gun_options()
		return
	if _slot == "upgrades":
		for m: Dictionary in Armory.table().marks:
			var mark := str(int(m.mark))
			var on: bool = Profile.build(_gun).marks.get(mark, "") == m.id
			_option(m, "", on, int(m.level), func() -> void:
				Profile.choose_mark(_gun, int(m.mark), "" if on else m.id)
				_refresh(), _with("marks", mark, "" if on else m.id))
		return
	var fitted: String = Profile.build(_gun).attachments.get(_slot, "")
	var plain: String = "Factory %dx scope" % Armory.weapon(_gun).default_zoom if _slot == "optic" and Armory.weapon(_gun).default_zoom > 1 else STANDARD[_slot]
	_option({"name": plain, "mods": {}}, "", fitted == "", 1, func() -> void:
		Profile.unfit(_gun, _slot)
		_refresh(), _with("attachments", _slot, ""))
	var rows := Armory.fitting(_gun, _slot)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.unlock_level < b.unlock_level)
	for a: Dictionary in rows:
		_option(a, SPECIAL.get(a.id, ""), fitted == a.id, int(a.unlock_level), func() -> void:
			Profile.fit(_gun, a.id)
			Sfx.play_ui("mag_in", -10)
			_refresh(), _with("attachments", _slot, a.id))


## The current build with one thing changed.
func _with(group: String, key: String, value: String) -> Dictionary:
	var b: Dictionary = Profile.build(_gun).duplicate(true)
	if value:
		b[group][key] = value
	else:
		b[group].erase(key)
	return b


func _option(row: Dictionary, special: String, on: bool, needs: int, action: Callable, preview: Dictionary) -> void:
	var good := []
	var bad := []
	for key: String in row.mods:
		if EFFECTS.has(key):
			var up: bool = row.mods[key] > 0
			(good if up == EFFECTS[key][1] else bad).append("%s %s%d%%" % [EFFECTS[key][0], "+" if up else "−", absi(int(row.mods[key]))])
	var owned := Profile.owns(_gun)
	var open := owned and Profile.level(_gun) >= needs
	var state := ["Fitted" if _slot != "upgrades" else "Chosen", 16, GOOD, true] if on and owned else ["" if open else "Level %d" % needs, 16, DIM, true]
	if not owned and needs == 1:
		state[0] = ""
	var lines := [[[row.name, 19, INK if open else DIM], state]]
	if special:
		lines.append([[special, 16, INK if open else DIM]])
	for part: Array in [[good, GOOD], [bad, BAD]]:
		for i in range(0, part[0].size(), 2):
			lines.append([[",  ".join(part[0].slice(i, i + 2)), 16, part[1] if open else (part[1] as Color).darkened(.25)]])
	var card := _card(lines, on and owned, action, open)
	card.mouse_entered.connect(func() -> void:
		_hover = preview
		_show_stats()
		_show_model(preview))
	card.mouse_exited.connect(func() -> void:
		_hover = {}
		_show_stats()
		_show_model(Profile.build(_gun)))
	_options.add_child(card)
