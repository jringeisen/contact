extends Node3D
## Checks wading: how fast, who hears it, what it keeps one from doing, and grenades in it.
## Run: godot --headless --fixed-fps 60 --path . res://tests/water.tscn

class Hand:
	var cmd := PlayerCommand.new()
	func command(_d: float) -> PlayerCommand:
		return cmd

const WET := Vector3(4, -.85, 7.6)  ## a stretch of open water in Undertow, towards -x
const DRY := Vector3(-24.6, .05, 14.4)

var game: Match
var level: Level
var hand := Hand.new()
var s: Soldier
var failures := 0
var splashes := []


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	failures += 0 if ok else 1


func tick(n := 1) -> void:
	for i in n:
		await game.ticked


func flat() -> float:
	return Vector2(s.velocity.x, s.velocity.z).length()


## Goes that way for a while and returns the speed at the end.
func go(at: Vector3, yaw: float, sprint: bool, crouch := false, ticks := 60) -> float:
	hand.cmd = PlayerCommand.new()
	hand.cmd.yaw = yaw
	s.spawn(at, yaw)
	await tick(10)
	splashes.clear()
	hand.cmd.move = Vector2(0, 1)
	hand.cmd.sprint = sprint
	hand.cmd.crouch = crouch
	await tick(ticks)
	return flat()


func _ready() -> void:
	level = Levels.make("market")
	add_child(level)
	game = Match.new()
	game.level = level
	add_child(game)
	Tuning.reload()
	s = game.add_soldier("A", 0, false)
	game.brains[s] = hand
	game.waded.connect(func(_by: Soldier, loud: bool) -> void: splashes.append(loud))
	while not level.walkable() or LevelSurvey.of(level) == null:
		await get_tree().physics_frame
	for f: String in ["pace", "tricks", "ears", "grenade", "ways"]:
		await call(f)
	print("%d failures" % failures)
	get_tree().quit(1 if failures else 0)


func pace() -> void:
	var share: float = Tuning.movement().wade_scale
	for sprint: bool in [false, true]:
		var dry := await go(DRY, 0, sprint)
		check(splashes.is_empty(), "no splashes on dry ground")
		var wet := await go(WET, PI / 2, sprint)
		check(absf(wet / dry - share) < .02, "%s %.2f m/s in water, %.2f on land" % ["sprint" if sprint else "run", wet, dry])
		check(splashes.size() >= 2 and false not in splashes, "and it is loud (%d splashes in a second)" % splashes.size())
	await go(WET, PI / 2, false, true, 120)
	check(splashes.size() >= 1 and true not in splashes, "crouched it is quiet (%d small splashes in two seconds, %.2f m/s)" % [splashes.size(), flat()])


func tricks() -> void:
	await go(WET, PI / 2, true)
	hand.cmd.slide = true
	await tick()
	hand.cmd.slide = false
	await tick(3)
	check(s.state.move == PlayerState.Move.NORMAL, "no slide in water")
	await go(WET, PI / 2, false, true)
	hand.cmd.move = Vector2.ZERO
	hand.cmd.prone = true
	await tick(60)
	check(s.state.prone_amount == 0.0, "nobody lies down in it")
	# Hopping along is no way round it.
	await go(WET, PI / 2, true)
	var from := s.global_position
	for i in 60:
		hand.cmd.jump = i % 5 == 0
		await tick()
	hand.cmd.jump = false
	var hop := Vector2(s.global_position.x - from.x, s.global_position.z - from.z).length()
	check(hop < 7.0 * Tuning.movement().wade_scale * 1.15, "jumping along is no quicker: %.2f m in a second" % hop)
	# Out of the water by a slipway, and up on to the stage without one.
	s.spawn(Vector3(-10.6, -.85, 17.4), PI / 2)
	hand.cmd = PlayerCommand.new()
	hand.cmd.yaw = PI / 2
	hand.cmd.move = Vector2(0, 1)
	await tick(10)
	hand.cmd.jump = true
	await tick()
	hand.cmd.jump = false
	await tick(50)
	check(s.global_position.y > -.05, "one can climb out on to the stage (%.2f)" % s.global_position.y)


class Ear extends BotBrain:
	var told := 0
	func hear(_at: Vector3, _team: int, _reach := 0.0) -> void:
		told += 1
	func command(_d: float) -> PlayerCommand:
		return PlayerCommand.new()


func ears() -> void:
	var foe := game.add_soldier("Bot", 1, true)
	var ear := Ear.new(foe, game, .5)
	game.brains[foe] = ear
	for quiet: bool in [true, false]:
		foe.spawn(Vector3(9, -.85, 9.8), 0)
		ear.told = 0
		await go(WET, PI / 2, false, quiet)
		check((ear.told == 0) == quiet, "%s: a bot is told %d times" % ["crouched" if quiet else "running", ear.told])
	foe.state.alive = false


func grenade() -> void:
	var fell := [0]
	game.throw_grenade(s, Vector3(3, 1.5, 8.6), Vector3(-6, 1, 0), 3.0)
	var g: Grenade = game.grenades.back()
	g.plunged.connect(func() -> void: fell[0] += 1)
	var from := g.global_position
	await tick(120)
	check(fell[0] == 1, "a grenade splashes once")
	check(from.distance_to(g.global_position) < 5.5, "and stops soon: %.1f m" % from.distance_to(g.global_position))


## Bots take the dry way round where it is quicker.
func ways() -> void:
	var map := get_world_3d().navigation_map
	var wet := 0.0
	var long := 0.0
	var path := NavigationServer3D.map_get_path(map, Vector3(-31, 0, -18), Vector3(4, 0, -13.8), true)
	for i in path.size() - 1:
		var d := path[i].distance_to(path[i + 1])
		long += d
		wet += d if (path[i].y + path[i + 1].y) / 2 < level.water - .3 else 0.0
	check(path.size() > 1 and wet < 1.0, "from the quay to the shop dry-shod: %.0f m, %.0f in water" % [long, wet])
	check(level.survey.spawn_spots.all(func(o: LevelSurvey.Spot) -> bool: return o.at.y > level.water), "nobody comes back in the water (%d places)" % level.survey.spawn_spots.size())
