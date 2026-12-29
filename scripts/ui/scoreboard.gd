class_name Scoreboard
extends VBoxContainer
## Everyone in the round, by team, with rank, badges, kills and deaths. Shown while Tab is held and
## on the screen after the round.

const INK := Color(.94, .95, .93)


## What it shows, apart from the round, which may be over and gone:
## [{side, score, people: [{name, card, kills, deaths, you}]}], the player's team first.
static func rows(m: Match, player: Soldier) -> Array:
	var out := []
	for team: int in [player.state.team, 1 - player.state.team]:
		var all := m.soldiers.filter(func(s: Soldier) -> bool: return s.state.team == team)
		all.sort_custom(func(a: Soldier, b: Soldier) -> bool:
			if a.state.kills != b.state.kills:
				return a.state.kills > b.state.kills
			return a.state.deaths < b.state.deaths if a.state.deaths != b.state.deaths else a.state.id < b.state.id)
		out.append({"side": Sides.ALL[m.sides[team]].name, "score": m.score[team], "people": all.map(func(s: Soldier) -> Dictionary:
			return {"name": s.state.name, "card": Ranks.card_of(s), "kills": s.state.kills, "deaths": s.state.deaths, "you": s == player})})
	return out


## For Closing Ground: the player's squad, then the others by how far they got. Nobody's cards but their own
## squad's, so that it all fits.
static func squads(m: Match, player: Soldier) -> Array:
	var out := []
	var own := player.state.team
	var order := range(Royale.SQUADS)
	order.sort_custom(func(a: int, b: int) -> bool:
		if (a == own) != (b == own):
			return a == own
		return m.royale.places.get(a, 0) * 100 + a < m.royale.places.get(b, 0) * 100 + b)
	for k: int in order:
		var all := m.royale.squad(k)
		var place: int = m.royale.places.get(k, 0)
		var title: String = "Your squad" if k == own else "Squad %d" % (k + 1)
		var fate := "winners" if place == 1 else Menu._nth(place) if place else "%d left" % all.filter(func(s: Soldier) -> bool: return s.state.alive).size()
		out.append({"title": "%s, %s" % [title, fate], "small": k != own, "people": all.map(func(s: Soldier) -> Dictionary:
			return {"name": s.state.name, "card": Ranks.card_of(s), "kills": s.state.kills, "alive": s.state.alive, "you": s == player})})
	return out


## Squads other than one's own take a line each.
func _squad(t: Dictionary) -> void:
	var words := []
	for p: Dictionary in t.people:
		words.append("%s %d" % [p.name, p.kills] if p.kills else p.name)
	_row([[t.title, 0], [", ".join(words), 380]], Color(INK, .85), 16)


func fill(teams: Array) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	add_theme_constant_override("separation", 3)
	for i in teams.size():
		var t: Dictionary = teams[i]
		if t.get("small", false):
			_squad(t)
			continue
		var color: Color = [Hud.ALLY, Hud.ENEMY][i]
		if i:
			var gap := Control.new()
			gap.custom_minimum_size.y = 8
			add_child(gap)
		if t.has("title"):
			_row([[t.title, 0], ["Kills", 70], ["", 76]], color, 18)
			for p: Dictionary in t.people:
				_row([[p.name, 0], [str(p.kills), 70], ["" if p.alive else "out", 76]], Hud.GOLD if p.you else INK, 19, p.card, p.you)
			continue
		_row([["%s   %d" % [t.side, t.score], 0], ["Kills", 70], ["Deaths", 76]], color, 18)
		for p: Dictionary in t.people:
			_row([[p.name, 0], [str(p.kills), 70], [str(p.deaths), 76]], Hud.GOLD if p.you else INK, 19, p.card, p.you)


func _row(cells: Array, color: Color, px: int, card := {}, you := false) -> void:
	var back := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, .10 if you else .035)
	style.content_margin_left = 8
	style.content_margin_right = 12
	back.add_theme_stylebox_override("panel", style)
	add_child(back)
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 32
	row.add_theme_constant_override("separation", 8)
	back.add_child(row)
	if card:
		row.add_child(Insignia.shown(Insignia.rank(card.rank), 30))
	else:
		var none := Control.new()
		none.custom_minimum_size.x = 30
		row.add_child(none)
	for i in cells.size():
		var l := Label.new()
		l.text = cells[i][0]
		l.add_theme_font_size_override("font_size", px)
		l.add_theme_color_override("font_color", color)
		l.size_flags_vertical = SIZE_SHRINK_CENTER
		if i == 0:
			l.size_flags_horizontal = SIZE_EXPAND_FILL
			l.clip_text = true
			l.custom_minimum_size.x = 190
		else:
			l.custom_minimum_size.x = cells[i][1]
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(l)
		if i == 0:
			for b: Array in card.get("badges", []):
				row.add_child(Insignia.shown(Insignia.badge(b[0], b[1]), 28))
	for c: Node in [back] + row.get_children():
		c.mouse_filter = MOUSE_FILTER_IGNORE
