extends SceneTree
## Paints over the makers' names, logos and proof stamps in the pictures of the guns in models/guns. Calibers, serial
## numbers and the letters at the switches stay. tools/make_guns.py brings the marks back, so run this after it, once,
## and then import again: each run saves the JPEGs anew, which costs them a little.
## Run: godot --headless --path . -s res://tools/plain_guns.gd [-- gun ...]

const FOLDER := "res://models/guns/"
const KINDS := ["base", "normal", "orm"]
const GLOCK := [
	[.400, .026, .432, .053], [.816, .035, .853, .078], [.821, .086, .844, .112], [.821, .126, .842, .178],
	[.680, .006, .698, .053], [.687, .375, .710, .402], [.050, .487, .095, .608], [.277, .605, .331, .670],
	[.283, .766, .401, .797], [.288, .303, .326, .344, "from", -.062, -.0155],
]
## Each mark as left, top, right and bottom, in parts of the picture's size, since the pictures of a gun differ in size.
## "all" paints every dot, for lettering too faint to tell apart; "round" flattens all of a disc; "from" lays rough cloth or plastic from so far away over it, as a smooth spot would show.
const MARKS := {
	"glock_0": GLOCK,
	"glock18_0": GLOCK,
	"deagle_0": [[.296, .182, .331, .356], [.247, .268, .281, .449]],
	"deagle_1": [[.124, .208, .148, .305], [.7617, .3867, .8047, .4297, "round"], [.7617, .6504, .8047, .6934, "round"]],
	"scar_0": [[.503, .089, .580, .105]],
	"m4_0": [[.5558, .4085, .5888, .4640]],
	"m16_0": [[.7335, .5155, .7560, .5560], [.7800, .7375, .8295, .7705], [.8030, .8800, .8310, .8990]],
	"mp5_0": [[.1210, .0135, .1590, .0232]],
	"m249_0": [[.7495, .1450, .7612, .2250, "all"]],
}
const STANDS_OUT := 5.0 / 255.0  ## how far from its surroundings a dot must be to belong to a mark
const WIDER := 2  ## dots painted round each of those, as the edges of a mark are soft


func _init() -> void:
	var wanted := OS.get_cmdline_user_args()
	for sheet: String in MARKS:
		if not wanted.is_empty() and not wanted.has(sheet.get_slice("_", 0)):
			continue
		for kind: String in KINDS:
			var path := ProjectSettings.globalize_path("%s%s_%s.jpg" % [FOLDER, sheet, kind])
			var picture := Image.load_from_file(path)
			picture.convert(Image.FORMAT_RGB8)
			var painted := 0
			for mark: Array in MARKS[sheet]:
				painted += _paint(picture, mark)
			picture.save_jpg(path, .96)
			print("%s %s: %d dots painted" % [sheet, kind, painted])
	quit()


func _paint(picture: Image, mark: Array) -> int:
	var size := Vector2(picture.get_size())
	var from := Vector2i((Vector2(mark[0], mark[1]) * size).round())
	var to := Vector2i((Vector2(mark[2], mark[3]) * size).round())
	var area := Rect2i(from, to - from)
	var was := picture.get_region(area.grow(1))
	was.convert(Image.FORMAT_RGBF)  # in 8 bits, evening out rounds down a little each time and ends up darker
	var how: String = mark[4] if mark.size() > 4 else ""
	if how == "from":
		return _lay_over(picture, area, Vector2i((Vector2(mark[5], mark[6]) * size).round()))
	if how == "round":
		return _flatten(picture, area)
	var out := {}
	for y in area.size.y:
		for x in area.size.x:
			var here := was.get_pixel(x + 1, y + 1)
			var plain := _between(was, x + 1, y + 1)
			if how == "all" or maxf(absf(here.r - plain.r), maxf(absf(here.g - plain.g), absf(here.b - plain.b))) > STANDS_OUT:
				for v in range(-WIDER, WIDER + 1):
					for u in range(-WIDER, WIDER + 1):
						var p := Vector2i(x + u, y + v)
						if Rect2i(Vector2i.ZERO, area.size).has_point(p):
							out[p] = true
	# From the edges of every stroke inwards, so that what lies between the strokes stays as it was.
	for p: Vector2i in out:
		was.set_pixelv(p + Vector2i.ONE, _between(was, p.x + 1, p.y + 1))
	for i in 60:
		for p: Vector2i in out:
			var q := p + Vector2i.ONE
			was.set_pixelv(q, (was.get_pixel(q.x - 1, q.y) + was.get_pixel(q.x + 1, q.y) + was.get_pixel(q.x, q.y - 1) + was.get_pixel(q.x, q.y + 1)) / 4.0)
	var grain := _grain(was, out)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for p: Vector2i in out:
		var c := was.get_pixelv(p + Vector2i.ONE)
		picture.set_pixelv(area.position + p, Color(c.r + rng.randfn(0.0, grain.r), c.g + rng.randfn(0.0, grain.g), c.b + rng.randfn(0.0, grain.b)))
	return out.size()


## How uneven the area is where nothing was painted, so that the painted dots can be as rough.
func _grain(was: Image, painted: Dictionary) -> Color:
	var sum := Vector3.ZERO
	var count := 0
	for y in was.get_height() - 2:
		for x in was.get_width() - 3:
			if painted.has(Vector2i(x, y)) or painted.has(Vector2i(x + 1, y)):
				continue
			var a := was.get_pixel(x + 1, y + 1)
			var b := was.get_pixel(x + 2, y + 1)
			sum += Vector3(absf(a.r - b.r), absf(a.g - b.g), absf(a.b - b.b)).min(Vector3.ONE * STANDS_OUT)
			count += 1
	sum *= .8 / maxi(count, 1)
	return Color(sum.x, sum.y, sum.z)


## What a dot would be if the picture ran on evenly from the edges of the area.
func _between(was: Image, x: int, y: int) -> Color:
	var right := was.get_width() - 1
	var low := was.get_height() - 1
	var across := was.get_pixel(0, y).lerp(was.get_pixel(right, y), float(x) / right)
	var down := was.get_pixel(x, 0).lerp(was.get_pixel(x, low), float(y) / low)
	return across.lerp(down, .5)


func _flatten(picture: Image, area: Rect2i) -> int:
	var dots: Array[Vector2i] = []
	var reds: Array[float] = []
	var greens: Array[float] = []
	var blues: Array[float] = []
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if (Vector2(x + .5, y + .5) - Vector2(area.get_center())).length() < area.size.x / 2.0:
				var c := picture.get_pixel(x, y)
				dots.append(Vector2i(x, y))
				reds.append(c.r)
				greens.append(c.g)
				blues.append(c.b)
	for all: Array[float] in [reds, greens, blues]:
		all.sort()
	var middle := dots.size() / 2
	for p in dots:
		picture.set_pixelv(p, Color(reds[middle], greens[middle], blues[middle]))
	return dots.size()


func _lay_over(picture: Image, area: Rect2i, away: Vector2i) -> int:
	var cloth := picture.get_region(Rect2i(area.position + away, area.size))
	var soft := maxf(3.0, area.size.x / 12.0)
	for y in area.size.y:
		for x in area.size.x:
			var edge := minf(minf(x, area.size.x - 1 - x), minf(y, area.size.y - 1 - y))
			var p := area.position + Vector2i(x, y)
			picture.set_pixelv(p, picture.get_pixelv(p).lerp(cloth.get_pixel(x, y), clampf(edge / soft, 0.0, 1.0)))
	return area.get_area()
