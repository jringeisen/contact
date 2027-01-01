extends SceneTree
## Draws the muzzle flashes, from nothing but noise: textures/fire/muzzle.png. No screen needed.
## Run: godot --headless --path . --script res://tools/make_flash.gd, then import (lossless, with mipmaps).
##
## Four rows of four, 128 pixels each: stars as seen from ahead of a rifle, ragged balls as seen from ahead of any
## other gun, long tongues from the side, and wide fans from the side. From the side the muzzle is at the left.
## `Effects` (scripts/view/effects.gd) picks from them by the kind of gun.

const CELL := 128
const FINE := 2  ## drawn this many times larger, then made smaller

var _noise := FastNoiseLite.new()


func _init() -> void:
	var sheet := Image.create_empty(CELL * 4, CELL * 4, false, Image.FORMAT_RGBA8)
	_noise.fractal_octaves = 4
	_noise.frequency = 1.0
	for row in 4:
		for column in 4:
			_noise.seed = row * 4 + column + 11
			var rng := RandomNumberGenerator.new()
			rng.seed = row * 40 + column + 3
			var cell := Image.create_empty(CELL * FINE, CELL * FINE, false, Image.FORMAT_RGBA8)
			var arms := _arms(rng, column) if row == 0 else []
			for y in CELL * FINE:
				for x in CELL * FINE:
					var at := (Vector2(x, y) + Vector2(.5, .5)) / (CELL * FINE)
					var hot := _ahead(at * 2.0 - Vector2.ONE, arms) if row < 2 else _aside(at, .17 if row == 2 else .40, row == 3)
					var edge := minf(minf(at.x, 1.0 - at.x), minf(at.y, 1.0 - at.y))  # nothing may reach the next picture
					cell.set_pixel(x, y, _colour(hot * smoothstep(.01, .06, edge)))
			cell.resize(CELL, CELL, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(cell, Rect2i(0, 0, CELL, CELL), Vector2i(column, row) * CELL)
	sheet.save_png("res://textures/fire/muzzle.png")
	quit()


## The ways the gas leaves the slots of a flash hider: [angle, how far, how thick].
func _arms(rng: RandomNumberGenerator, which: int) -> Array:
	var count := [5, 4, 6, 3][which] as int
	var arms := []
	for i in count:
		arms.append([TAU * i / count + rng.randf_range(-.22, .22), rng.randf_range(.62, .95), rng.randf_range(.09, .15)])
	return arms


## How hot it is at a place, -1 to 1 each way, seen from ahead.
func _ahead(at: Vector2, arms: Array) -> float:
	var torn := _noise.get_noise_2d(at.x * 2.6, at.y * 2.6)
	var far := at.length() * (1.0 + torn * .5)
	if arms.is_empty():
		var ragged := .62 + .5 * _noise.get_noise_2d(cos(at.angle()) * 1.4 + 9.0, sin(at.angle()) * 1.4)
		return pow(maxf(0.0, 1.0 - far / ragged), 1.15) * 1.25
	var hot := pow(maxf(0.0, 1.0 - far / .42), 1.3) * 1.2
	for a: Array in arms:
		var along := at.dot(Vector2.from_angle(a[0]))
		if along > 0.0:
			var off := absf(at.cross(Vector2.from_angle(a[0]))) * (1.0 + torn * .6)
			var k := along / (a[1] as float)
			hot = maxf(hot, pow(maxf(0.0, 1.0 - k), .8) * pow(maxf(0.0, 1.0 - off / ((a[2] as float) * (1.15 - k * .9))), 1.2) if k < 1.0 else 0.0)
	return hot


## The same from the side, 0 to 1 each way: the gas comes out at the left and is `wide` at most.
func _aside(at: Vector2, wide: float, fan: bool) -> float:
	var k := (at.x - .05) / .88
	if k <= 0.0 or k >= 1.0:
		return 0.0
	var torn := _noise.get_noise_2d(at.x * 3.0, at.y * 7.0)
	var half := wide * (sqrt(k) * 1.1 if fan else .45 + .9 * sin(k * PI)) * (1.0 - k * k * .6) * (1.0 + torn * .9)
	var across := absf(at.y - .5 + .06 * k * _noise.get_noise_2d(at.x * 2.0, 40.0)) / maxf(half, .004)
	return pow(maxf(0.0, 1.0 - across), 1.1) * pow(1.0 - k, .7) * smoothstep(0.0, .05, k) * (1.25 + torn)


## White where it is hottest, then yellow, orange and a dull red.
func _colour(hot: float) -> Color:
	var h := clampf(hot, 0.0, 1.0)
	var c := Color(1, .28, .06).lerp(Color(1, .58, .20), smoothstep(.08, .34, h)).lerp(Color(1, .86, .56), smoothstep(.3, .6, h)).lerp(Color(1, 1, .94), smoothstep(.55, .85, h))
	return Color(c, smoothstep(0.0, .55, h))
