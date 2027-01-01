class_name Lettering
## The typefaces of everything on the screen: Barlow for words, and Barlow Condensed for headings and large numbers.
## Letters that they lack, as in some players' names, come from the computer's own fonts. Signs in the levels keep theirs.

const PLAIN := preload("res://fonts/Barlow-Medium.ttf")
const STRONG := preload("res://fonts/Barlow-SemiBold.ttf")
const NARROW := preload("res://fonts/BarlowCondensed-SemiBold.ttf")
const LARGE := 24  ## from this size on, strong words are in the narrow typeface

static var _theme: Theme
static var _large: FontVariation


## For a screen and all that is in it.
static func theme() -> Theme:
	if _theme == null:
		_theme = Theme.new()
		_theme.default_font = PLAIN
		_theme.set_font("font", "Button", STRONG)
	return _theme


## The font for words of that size drawn by hand.
static func face(px: int, strong: bool) -> Font:
	if not strong:
		return PLAIN
	return large() if px >= LARGE else STRONG


## For headings and numbers. Every digit is equally wide, so that a number does not shake as it counts.
static func large() -> Font:
	if _large == null:
		_large = FontVariation.new()
		_large.base_font = NARROW
		_large.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	return _large
