extends SceneTree
## Draws the cloth of the player's own sleeve for the Russian side, textures/sleeve_russia.png: square
## patches in the colors of models/spetsnaz_color.png. Nothing is cut from anyone's picture. It repeats at its edges.
## Run: godot --headless --path . -s res://tools/make_pixel_sleeve.gd

const SIZE := 512  ## pixels
const CELLS := 40  ## squares across
## Light green lies under the rest: color, how large the patches are, and above what value of the noise they lie.
const COATS := [[Color8(60, 78, 46), .10, .16], [Color8(74, 54, 45), .12, .24], [Color8(36, 39, 32), .14, .36]]
const UNDER := Color8(112, 116, 84)


func _init() -> void:
	var out := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cells: Array[Color] = []
	for y in CELLS:
		for x in CELLS:
			var c := UNDER
			for i in COATS.size():
				if _noise(i, x, y) > COATS[i][2]:
					c = COATS[i][0]
			cells.append(c)
	for y in SIZE:
		for x in SIZE:
			var c := cells[y * CELLS / SIZE * CELLS + x * CELLS / SIZE]
			var weave := 1.0 + (.05 if (x / 2 + y / 2) % 2 else -.05) + rng.randf_range(-.04, .04)
			out.set_pixel(x, y, Color(c.r * weave, c.g * weave, c.b * weave))
	out.save_png("res://textures/sleeve_russia.png")
	quit()


## Smooth noise that repeats after CELLS: round a ring one way, and blended across the seam the other.
func _noise(coat: int, x: int, y: int) -> float:
	var n := FastNoiseLite.new()
	n.seed = 20 + coat
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = COATS[coat][1]
	n.fractal_octaves = 2
	var a := TAU * x / CELLS
	var r := CELLS / TAU
	var v := float(y) / CELLS
	var high := float(CELLS)
	var here := n.get_noise_3d(r * cos(a), r * sin(a), v * high)
	var before := n.get_noise_3d(r * cos(a), r * sin(a), (v - 1) * high)
	return lerpf(here, before, smoothstep(.75, 1.0, v))
