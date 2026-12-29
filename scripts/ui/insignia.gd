class_name Insignia
extends RefCounted
## The pictures of ranks and badges, drawn from shapes as SVG the first time each is needed.
## They are the game's own, and follow no army's. A rank is a six-sided plate: its metal says which
## group of three ranks it is in, the slanted bars which of the three, the arcs over them the group
## again, and the dots below the grade. A badge is a round coin of its tier's metal.

const PX := 256
## Light and dark metal, and what lies on it: steel, bronze, gold and red for the ranks.
const PLATES := [["b9c3ca", "59646c", "e6ecef"], ["e0a067", "74421f", "ffd9b0"], ["ffdf85", "8f6717", "fff0bf"], ["ffd873", "a3201c", "ffe9a8"]]
## The same for badges: not won yet, bronze, silver, gold.
const COINS := [["4a5054", "2b3033", "6d757a"], ["dd9a60", "6d3d1c", "ffdcb8"], ["dfe6ea", "66727a", "ffffff"], ["ffdc7a", "90640f", "fff3cc"]]

## What is on each badge, in a box of 64, with INK for the light colour.
const SIGNS := {
	"kills": '<path d="M25 33 V27 Q25 16 32 12 Q39 16 39 27 V33 Z" fill="INK"/><path d="M24 35.5 H40 V48 H24 Z" fill="INK"/><rect x="22" y="49.5" width="20" height="3" fill="INK"/>',
	"headshots": '<circle cx="32" cy="32" r="11" fill="none" stroke="INK" stroke-width="3.4"/><circle cx="32" cy="32" r="3.8" fill="INK"/><path d="M32 14 V23 M32 41 V50 M14 32 H23 M41 32 H50" stroke="INK" stroke-width="3.4"/>',
	"long_shots": '<path d="M15 44 L27 24 L34 35 L38 29 L49 44 Z" fill="INK"/><circle cx="42" cy="20" r="3.6" fill="INK"/>',
	"run": '<path d="M36 13 L20 36 H30 L27 51 L44 27 H34 Z" fill="INK"/>',
	"melee": '<path d="M45 15 Q47 27 32 39 L26 33 Z" fill="INK"/><path d="M21 32 L33 44" stroke="INK" stroke-width="3.6"/><path d="M26 39 L18 47" stroke="INK" stroke-width="5.4" stroke-linecap="round"/>',
	"grenades": '<ellipse cx="31" cy="38" rx="10.5" ry="12" fill="INK"/><path d="M20 34 H42 M20 41 H42 M31 27 V50" stroke="DARK" stroke-width="1.8"/><rect x="26.5" y="17" width="9" height="8" fill="INK"/><path d="M34 18.5 Q45 19 44 32" fill="none" stroke="INK" stroke-width="3.2"/>',
	"support": '<path d="M32 52 Q23 44 23 35 Q23 28 28 24 H36 Q41 28 41 35 Q41 44 32 52 Z" fill="INK"/><path d="M29 23 L22 12 H28 L32 17 L36 12 H42 L35 23 Z" fill="INK"/>',
	"helicopters": '<path d="M14 20 H42" stroke="INK" stroke-width="3"/><path d="M28 20 V26" stroke="INK" stroke-width="3"/><path d="M17 33 Q19 25 29 25 H34 L38 29 L50 28 V22 H53 V33 L38 35 Q35 40 29 40 H22 Q17 39 17 33 Z" fill="INK"/><path d="M18 45 H38" stroke="INK" stroke-width="3"/>',
	"assists": '<circle cx="25" cy="32" r="9" fill="none" stroke="INK" stroke-width="4.4"/><circle cx="39" cy="32" r="9" fill="none" stroke="INK" stroke-width="4.4"/>',
	"points": '<path d="M22 14 V51" stroke="INK" stroke-width="3.6"/><path d="M24 15 H46 L40 23.5 L46 32 H24 Z" fill="INK"/>',
	"wins": '<path d="M22 15 H42 V26 Q42 36 32 37 Q22 36 22 26 Z" fill="INK"/><path d="M22 18 H16 Q16 28 24 29 M42 18 H48 Q48 28 40 29" fill="none" stroke="INK" stroke-width="2.8"/><path d="M32 36 V44" stroke="INK" stroke-width="4"/><rect x="24" y="43" width="16" height="5" fill="INK"/>',
	"unhurt": '<path d="M32 13 L47 18 V31 Q47 43 32 51 Q17 43 17 31 V18 Z" fill="INK"/><path d="M25 31 L30.5 37 L40 25" fill="none" stroke="DARK" stroke-width="4"/>',
}

static var _made := {}


static func rank(step: int) -> Texture2D:
	return _picture("rank %d" % step, func() -> String: return _rank(step))


static func badge(id: String, tier: int) -> Texture2D:
	return _picture("badge %s %d" % [id, tier], func() -> String: return _badge(id, tier))


## One for a menu, `px` units wide.
static func shown(picture: Texture2D, px: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = picture
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.custom_minimum_size = Vector2(px, px)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func _picture(key: String, svg: Callable) -> Texture2D:
	if not _made.has(key):
		var image := Image.new()
		var body: String = svg.call()
		image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">%s</svg>' % body, PX / 64.0)
		image.generate_mipmaps()
		_made[key] = ImageTexture.create_from_image(image)
	return _made[key]


static func _metal(light: String, dark: String) -> String:
	return '<defs><linearGradient id="m" x1="0" y1="0" x2="0.5" y2="1"><stop offset="0" stop-color="#%s"/><stop offset="1" stop-color="#%s"/></linearGradient></defs>' % [light, dark]


static func _rank(step: int) -> String:
	var grades := int(Ranks.table().grades)
	var n := step / grades
	var group := mini(n / 3, PLATES.size() - 1)
	var c: Array = PLATES[group]
	var ink := "#" + str(c[2])
	var out := _metal(c[0], c[1])
	out += '<path d="M32 1.5 L58.5 16.7 V47.3 L32 62.5 L5.5 47.3 V16.7 Z" fill="#0c0e10"/>'
	out += '<path d="M32 3.5 L56.7 17.7 V46.3 L32 60.5 L7.3 46.3 V17.7 Z" fill="url(#m)"/>'
	out += '<path d="M32 8.2 L52.6 20 V44 L32 55.8 L11.4 44 V20 Z" fill="#%s"/>' % ("5a1210" if group == 3 else "1a1f23")
	if group == 3:  # the highest has a star of its own
		var star := ""
		for i in 16:
			var p := Vector2(32, 29) + Vector2.UP.rotated(i * PI / 8) * float([16.5, 6.0, 10.5, 6.0][i % 4])
			star += "%s%.2f %.2f " % ["L" if i else "M", p.x, p.y]
		out += '<path d="%sZ" fill="%s"/><circle cx="32" cy="29" r="3.4" fill="#5a1210"/>' % [star, ink]
	else:
		var bars := n % 3 + 1
		var top := 19.0 + group * 5.0
		for i in bars:
			var x := 32.0 + (i - (bars - 1) / 2.0) * 9.0
			var lean := (42.0 - top) * .16
			out += '<path d="M%.2f 42 L%.2f %.2f H%.2f L%.2f 42 Z" fill="%s"/>' % [x - 2.6 - lean, x - 2.6 + lean, top, x + 2.6 + lean, x + 2.6 - lean, ink]
		for i in group:
			var y := 20.5 - i * 5.0
			var w := 12.0 - i * 3.5
			out += '<path d="M%.2f %.2f Q32 %.2f %.2f %.2f" fill="none" stroke="%s" stroke-width="2.6"/>' % [32 - w, y, y - 5.5, 32 + w, y, ink]
	for i in step % grades + 1:
		out += '<circle cx="%.2f" cy="48.2" r="2.1" fill="%s"/>' % [32 + (i - (step % grades) / 2.0) * 6.2, ink]
	return out


static func _badge(id: String, tier: int) -> String:
	var c: Array = COINS[tier]
	var out := _metal(c[0], c[1])
	out += '<circle cx="32" cy="32" r="30.5" fill="#0c0e10"/><circle cx="32" cy="32" r="28.8" fill="url(#m)"/>'
	out += '<circle cx="32" cy="32" r="24" fill="#%s"/>' % ("1d2124" if tier else "202427")
	return out + str(SIGNS[id]).replace("INK", "#" + str(c[2])).replace("DARK", "#1d2124")
