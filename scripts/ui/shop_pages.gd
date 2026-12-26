class_name ShopPages
extends RefCounted
## The armory's pages for what money buys besides guns (see Shop): a gun's finish and
## prestige, the soldier's gear, and supplies. Draws into the ArmoryScreen it belongs to.
## A card for something not bought yet only shows it; the button under the picture pays.

const SECTIONS := {"guns": "Guns", "soldier": "Soldier", "supplies": "Supplies"}
const SUPPLIES := {"throw": "Second grenade", "boosts": "Round boosts"}
## How the soldier is shown for each kind of gear: size, height in the middle, and which way he is turned.
const VIEWS := {"helmet": [2.0, 1.66, -1.2], "face": [2.1, 1.60, -1.35], "gloves": [1.15, .98, -1.1], "patch": [1.7, 1.42, -2.75]}

var _a: ArmoryScreen
var _pick := ""  ## looked at but not bought
var _kind := {"soldier": "helmet", "supplies": "throw"}  ## what is open on each page
var _sure := false  ## asked once whether to start the gun over
var _shown: Node3D  ## in place of a gun
var _shown_as := ""
var _side: String = Settings.side  ## whose soldier is shown


func _init(screen: ArmoryScreen) -> void:
	_a = screen


static func stars(id: String) -> String:
	var n := Profile.stars(id)
	return "" if n == 0 else (", 1 star" if n == 1 else ", %d stars" % n)


func forget() -> void:
	_pick = ""
	_sure = false


func clear_stage() -> void:
	if _shown:
		_shown.queue_free()
	_shown = null
	_shown_as = ""


# --- A gun's finish and prestige --------------------------------------------------

func gun_note() -> String:
	if _a._slot == "finish":
		return "Only changes how your %s looks. Others see it too." % Armory.weapon(_a._gun).name
	return "At level %d you can pay to start a gun over. You lose its level, attachments and upgrades, and keep a star that other players see." % Armory.max_level()


## The button under the picture. False leaves the usual one there.
func gun_action() -> bool:
	if _a._slot == "prestige":
		return false
	if _pick == "":
		return false
	_buy_button(int(Shop.finish(_pick).price), func() -> bool: return Profile.buy_finish(_a._gun, _pick))
	return true


func gun_options() -> void:
	if _a._slot == "prestige":
		_prestige()
		return
	var gun := _a._gun
	var on: String = Profile.build(gun).get("finish", "")
	_option("Factory finish", "As it left the factory", 0, on == "", true, func() -> void: Profile.paint(gun, ""), _with_finish(""))
	for f: Dictionary in Shop.table().finishes:
		_option(f.name, f.blurb, int(f.price), on == f.id, f.id in Profile.painted.get(gun, []), func() -> void: Profile.paint(gun, f.id), _with_finish(f.id), f.id, Profile.owns(gun))
	if _pick:
		_a._show_model(_with_finish(_pick).call())


func _with_finish(finish: String) -> Callable:
	return func() -> Dictionary:
		var b: Dictionary = Profile.build(_a._gun).duplicate(true)
		b.finish = finish
		return b


func _prestige() -> void:
	var gun := _a._gun
	var n := Profile.stars(gun)
	var price := Shop.star_price(n)
	var level := Profile.level(gun)
	var rows := [[["Stars on this gun", 19, _a.INK], [str(n), 22, _a.GOLD, true]],
			[["Its level", 19, _a.INK], ["%d of %d" % [level, Armory.max_level()], 19, _a.INK, true]],
			[["Price of the next star", 19, _a.INK], [Money.text(price), 19, _a.GOLD, true]]]
	for row: Array in rows:
		_a._options.add_child(_a._card([row], false, func() -> void: pass, false))
	if not Profile.owns(gun):
		return
	var why := ""
	if level < Armory.max_level():
		why = "Reach level %d first." % Armory.max_level()
	elif Profile.money < price:
		why = "Earn %s more first." % Money.text(price - Profile.money)
	var b := _a._button("Yes, go back to level 1 for %s" % Money.text(price) if _sure else "Start over for a star", _a.ORANGE if why == "" else _a.PANEL, func() -> void:
		if not _sure:
			_sure = true
		else:
			_sure = false
			if Profile.start_over(gun):
				Sfx.play_ui("reward", -6)
		_a._refresh(), 20)
	b.disabled = why != ""
	b.custom_minimum_size.y = 54
	_a._options.add_child(b)
	if why:
		_a._options.add_child(_a._label(why, 18, _a.DIM))
	elif _sure:
		_a._options.add_child(_a._label("This cannot be undone. Finishes stay.", 18, _a.BAD))


# --- Soldier and supplies ---------------------------------------------------------

func show_page(section: String) -> void:
	for box: Node in [_a._guns, _a._action, _a._tabs, _a._options]:
		_a._clear(box)
	_a._note.add_theme_color_override("font_color", _a.DIM)
	var kinds: Dictionary = Shop.table().gear_kinds if section == "soldier" else SUPPLIES
	for kind: String in kinds:
		_a._guns.add_child(_a._card([[[kinds[kind], 21, _a.INK]], [[_state(section, kind), 17, _a.DIM]]], kind == _kind[section], func() -> void:
			_kind[section] = kind
			forget()
			_a._refresh()))
	_a._name.text = kinds[_kind[section]]
	if section == "soldier":
		_gear(_kind.soldier)
	elif _kind.supplies == "throw":
		_throws()
	else:
		_boosts()


func _state(section: String, kind: String) -> String:
	if section == "soldier":
		return Shop.gear(Profile.worn[kind]).name if Profile.worn.has(kind) else "Standard issue"
	if kind == "throw":
		return Shop.grenade(Profile.throws).get("name", "Frag grenade")
	return "Nothing for the next round" if Profile.boosts.is_empty() else ", ".join(Profile.boosts.map(func(b: String) -> String: return Shop.boost(b).name))


func _gear(kind: String) -> void:
	_a._about.text = "Looks only. You wear it on both sides, and other players see it."
	_a._note.text = "Your own gloves show in your hands during a round." if kind == "gloves" else ""
	var on: String = Profile.worn.get(kind, "")
	_option("Standard issue", "What the side gives everyone", 0, on == "", true, func() -> void: Profile.wear(kind, ""), _dressed(kind, ""))
	for g: Dictionary in Shop.gear_of(kind):
		_option(g.name, "", int(g.price), on == g.id, g.id in Profile.gear, func() -> void: Profile.wear(kind, g.id), _dressed(kind, g.id), g.id)
	if _pick:
		_buy_button(int(Shop.gear(_pick).price), func() -> bool: return Profile.buy_gear(_pick))
	else:
		var other := _a._button("Show the %s soldier" % Sides.ALL[Sides.other(_side)].name, _a.PANEL, func() -> void:
			_side = Sides.other(_side)
			_a._refresh())
		other.custom_minimum_size = Vector2(230, 54)
		_a._action.add_child(other)
	var worn := Profile.worn.duplicate()
	if _pick:
		worn[kind] = _pick
	_show_soldier(kind, worn)


func _dressed(kind: String, id: String) -> Callable:
	return func() -> Dictionary:
		var worn := Profile.worn.duplicate()
		worn.erase(kind)
		if id:
			worn[kind] = id
		return worn


func _show_soldier(kind: String, worn: Dictionary) -> void:
	var body: SoldierBody
	if _shown_as == _side + kind:
		body = _shown.get_child(0)
	else:
		_empty_stage()
		_shown = Node3D.new()
		body = SoldierBody.new(_side)
		_shown.add_child(body)
		_a._turntable.add_child(_shown)
		_shown_as = _side + kind
		_a._spin = VIEWS[kind][2]
		_a._idle = 0.0
	_shown.scale = Vector3.ONE * VIEWS[kind][0]
	_shown.position.y = -VIEWS[kind][1] * VIEWS[kind][0]
	body.wear(worn)


func _empty_stage() -> void:
	clear_stage()
	if _a._model:
		_a._model.queue_free()
		_a._model = null


func _throws() -> void:
	_a._about.text = "Carried in place of one of your two frag grenades, and thrown with F."
	_a._note.text = "You pay each time you throw one. Without the money for it you get a frag grenade instead."
	_choice("frag", "Frag grenade", "Two frag grenades, as always", 0)
	for kind: String in Shop.table().grenades:
		var row := Shop.grenade(kind)
		_choice(kind, row.name, row.blurb, int(row.price))
	_show_grenade(Profile.throws)


func _choice(kind: String, title: String, blurb: String, price: int) -> void:
	var on := Profile.throws == kind
	var lines := [[[title, 19, _a.INK], ["Carrying" if on else ("Free" if price == 0 else "%s a throw" % Money.text(price)), 16, _a.GOOD if on else (_a.DIM if price == 0 else _a.GOLD), true]], [[blurb, 16, _a.INK]]]
	if on and price:
		lines.append([["%s a throw" % Money.text(price), 16, _a.GOLD]])
	var card := _a._card(lines, on, func() -> void:
		Profile.choose_throw(kind)
		_a._refresh())
	card.mouse_entered.connect(_show_grenade.bind(kind))
	card.mouse_exited.connect(func() -> void: _show_grenade(Profile.throws))
	_a._options.add_child(card)


func _show_grenade(kind: String) -> void:
	if _shown_as == "can" + kind:
		return
	_empty_stage()
	var g := GrenadeModel.new()
	g.kind = kind
	_shown = g
	_shown_as = "can" + kind
	_shown.scale = Vector3.ONE * 4.2
	_a._turntable.add_child(_shown)


func _boosts() -> void:
	_show_soldier("gloves", Profile.worn)
	_a._about.text = "These make you stronger for one round. They are used up when the next round starts, even if you leave it early."
	_a._note.text = "Bots and other players do not get them unless they buy their own."
	for b: Dictionary in Shop.table().boosts:
		var bought: bool = b.id in Profile.boosts
		var can: bool = Profile.money >= int(b.price)
		_a._options.add_child(_a._card([[[b.name, 19, _a.INK], ["Ready" if bought else "Buy for %s" % Money.text(int(b.price)), 17, _a.GOOD if bought else (_a.GOLD if can else _a.DIM), true]], [[b.blurb, 16, _a.INK]]], bought, func() -> void:
			if Profile.buy_boost(b.id):
				Sfx.play_ui("level_up", -8)
			_a._refresh(), can and not bought))


## A card for a finish or a piece of gear. `look` gives what to show on the stage while the
## pointer is over it.
func _option(title: String, blurb: String, price: int, on: bool, owned: bool, use: Callable, look: Callable, id := "", can := true) -> void:
	var state := ["On" if on else ("Owned" if price else ""), 16, _a.GOOD if on else _a.DIM, true] if owned else [Money.text(price), 17, _a.GOLD if Profile.money >= price else _a.DIM, true]
	var lines := [[[title, 19, _a.INK], state]]
	if blurb:
		lines.append([[blurb, 16, _a.DIM]])
	var card := _a._card(lines, id == _pick if _pick else on, func() -> void:
		if owned:
			forget()
			use.call()
			Sfx.play_ui("mag_in", -10)
		else:
			_pick = id
		_a._refresh(), can)
	card.mouse_entered.connect(func() -> void: _preview(look.call()))
	card.mouse_exited.connect(func() -> void: _preview(_now()))
	_a._options.add_child(card)


func _preview(look: Dictionary) -> void:
	if _a._section == "guns":
		_a._show_model(look)
	else:
		_show_soldier(_kind.soldier, look)


## What the stage shows with the pointer elsewhere.
func _now() -> Dictionary:
	if _a._section == "guns":
		return _with_finish(_pick).call() if _pick else Profile.build(_a._gun)
	return _dressed(_kind.soldier, _pick).call() if _pick else Profile.worn


func _buy_button(price: int, buy: Callable) -> void:
	var short := price - Profile.money
	var b := _a._button("Buy for %s" % Money.text(price), _a.ORANGE if short <= 0 else _a.PANEL, func() -> void:
		if buy.call():
			Sfx.play_ui("level_up", -8)
			forget()
		_a._refresh(), 22)
	b.disabled = short > 0
	b.custom_minimum_size = Vector2(230, 54)
	_a._action.add_child(b)
	if short > 0:
		_a._action.add_child(_a._label("Earn %s more to buy this." % Money.text(short), 18, _a.DIM))
