class_name Royale
extends RefCounted
## The rules of Closing Ground: squads fly in, jump, look for guns, and fight inside an area that shrinks
## to nothing. Whoever is shot is wounded first and can be helped up; whoever is out can be called back by radio. The last
## squad with anyone alive wins.
##
## The flight, the areas and what lies where at the start all follow from the round's `salt` and the tick, so
## every computer works them out for itself. What happens to things later is told by the signals below.

signal loot_taken(l: Loot, by: Soldier)
signal loot_put(l: Loot)
signal armed(s: Soldier, slot: int)  ## has another gun there
signal collected(s: Soldier, what: String)
signal marked(m: Mark)  ## for the squad of whoever marked it, and nobody else
signal went_down(s: Soldier, by: Soldier, how: String)  ## is wounded
signal helped_up(s: Soldier, by: Soldier)
signal called(c: Call)  ## by radio, for everyone to hear
signal squad_out(squad: int, place: int)
signal area_news(what: String)  ## "closing" or "closed"

const SQUAD := 3
const SQUADS := 8
const TICKS := 60.0
const FLYERS := 4  ## helicopters, two squads in each
const FORMATION := [Vector3(0, 0, 0), Vector3(34, 5, 26), Vector3(-36, -4, 30), Vector3(4, 8, 62)]  ## to the right, up and behind
const DOOR := Vector3(1.0, -1.41, -.235)  ## where the feet of someone sitting on the edge of the floor hang, from the middle of the helicopter
const MOST_ARMOR := 100.0
const MOST_FRAGS := 4
const PLATE := 50.0
const REACH := 2.4  ## metres to a gun that can be picked up
const MARK_REACH := 800.0  ## metres to a place that can be marked, far enough to pick one from the helicopter
const MARK_WITHIN := .035  ## radians from the middle of the view to an enemy or a thing meant by a mark
const OUTRIGHT := ["fall", "car", "car_blast", "bled"]  ## what kills at once, where others would be wounded
const GRACE := 30  ## ticks nothing hurts someone who has just gone down, so that one burst does not do both
const TOUCH := 1.3  ## and to what is picked up by walking over it
const CELL := 8.0
const LOW_CELL := 30.0
const CROWDED := 12  ## places for things near one without a name that make it worth landing at
const NEXT_LANDING := 60.0  ## metres from there to the next such place
const CHOOSERS := 2  ## bots that may choose where to go in one tick
## Seconds before an area starts to close, seconds it takes, radius after it, and what a second outside costs.
const AREAS := [[85.0, 60.0, 250.0, 2.0], [35.0, 40.0, 170.0, 4.0], [30.0, 35.0, 100.0, 7.0], [30.0, 30.0, 28.0, 10.0], [20.0, 45.0, 0.0, 14.0]]
const FIRST_RADIUS := 560.0
const RARE := {"rpg7": .3, "m82": .4, "m249": .5}  ## how often next to other guns
const NAMES := {"ammo": "Ammo", "armor": "Armor plate", "frag": "Frag grenades", "tag": "Tag"}


class Loot:
	var id := 0
	var kind := "gun"  ## gun, ammo, armor, frag, or the tag of someone who is out
	var at := Vector3.ZERO
	var gun := ""
	var build := {}
	var ammo := 0  ## in the gun; for a tag, the id of whose it is
	var reserve := 0

	func title() -> String:
		return Armory.weapon(gun).name if kind == "gun" else NAMES[kind]

	func pack() -> Array:
		return [id, kind, at, gun, build, ammo, reserve]


## Stands beside a building. Whoever holds the key there calls for something, and everyone hears who and where.
class Radio:
	var id := 0
	var kind := "back"  ## what it calls: back, for those of the squad who are out; sweep, supply or lamp, see `_call`
	var place := ""
	var at := Vector3.ZERO
	var used := false  ## each works once


class Call:
	var radio: Radio
	var by: Soldier
	var tick := 0
	var over := Vector3.ZERO  ## where it comes to, if anything does
	var back: Array[Soldier] = []
	var out := 0  ## how many of them have jumped, or whether the supplies are down; only the host counts

	func pack() -> Array:
		return ["called", radio.id, by.state.id, tick, over, back.map(func(s: Soldier) -> int: return s.state.id)]


## What someone has pointed out to their squad. It stays where it was put, also when the enemy there walks on.
class Mark:
	var by: Soldier
	var kind := "place"  ## place, enemy or thing
	var at := Vector3.ZERO
	var loot := -1  ## the id of the thing
	var ends := 0  ## the tick it is gone

	func pack() -> Array:
		return ["mark", by.state.id, kind, at, loot, ends]


## Who brought someone down, for when they die of it.
class Down:
	var by: Soldier
	var head := false
	var how := "shot"
	var tick := 0


var game: Match
var downs := {}  ## Soldier -> Down, for those who are wounded; only the host knows
var radios: Array[Radio] = []  ## those that work in this round
var on_air: Array[Call] = []  ## calls of the last minute
var tags := {}  ## id of someone who is out -> the one of their squad who carries their tag
var foresees := {}  ## squad -> which of `areas` the lighthouse has shown it
var coming := {}  ## id of someone who is out -> the Call that brings them back
var marks := {}  ## Soldier -> the Mark they made last
var from := Vector3.ZERO  ## where the first helicopter is at tick 0
var along := Vector3.FORWARD
var over_land := 0.0  ## seconds into the flight from which people may jump
var off_land := 0.0  ## and by when all have to
var areas := []  ## [tick it starts to close, tick it is closed, middle before, middle after, radius before, radius after, cost]
var loot := {}  ## id -> Loot
var places := {}  ## squad -> where it finished
var cars: Array[Car] = []
var plans := {}  ## squad -> where its bots mean to land, see RoyaleBrain
var calls := {}  ## squad -> the tick from which one of its bots may point out an enemy again
var landings: Array[Vector3] = []  ## places worth landing at: those with a name, and where much can lie without one

var _choosing := Vector2i(-1, 0)  ## the tick, and how many have chosen in it
var _grid := {}  ## Vector2i -> {id: Loot}
var _low: PackedVector3Array = []  ## see `low_spots`
var _low_grid := {}  ## Vector2i -> PackedVector3Array, in squares of LOW_CELL
var _next := 0
var _was_closing := false
var _mark_wait := {}  ## Soldier -> the tick from which they may mark again


func _init(p_match: Match) -> void:
	game = p_match
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([game.salt, "flight"])
	_plan_flight(rng)
	rng.seed = hash([game.salt, "areas"])
	_plan_areas(rng)
	rng.seed = hash([game.salt, "loot"])
	_lay_out(rng)
	_find_landings()
	rng.seed = hash([game.salt, "cars"])
	for spot: Transform3D in game.level.car_spots:
		if rng.randf() < .8:
			cars.append(Car.new(self, cars.size(), spot.origin, spot.basis.get_euler().y))
	rng.seed = hash([game.salt, "radios"])
	_set_up_radios(rng)


func _set_up_radios(rng: RandomNumberGenerator) -> void:
	var back := game.level.radio_spots.filter(func(r: Array) -> bool: return r[0] == "back")
	while back.size() > int(Tuning.royale().radios):
		back.remove_at(rng.randi() % back.size())
	for r: Array in back + game.level.radio_spots.filter(func(o: Array) -> bool: return o[0] != "back"):
		var radio := Radio.new()
		radio.id = radios.size()
		radio.kind = r[0]
		radio.place = r[1]
		radio.at = r[2]
		radios.append(radio)


## Who plays: people first, in the order given, then bots until every squad is full. `people` are roster rows whose
## team is 0 or 1; unless they play `together`, the two never share a squad. See Session.start_round.
static func roster(people: Array, together: bool, side: String) -> Array:
	var out := []
	var filled := []
	filled.resize(SQUADS)
	filled.fill(0)
	for p: Dictionary in people:
		var row := p.duplicate()
		var k: int = 0 if together else p.team
		while filled[k] >= SQUAD:
			k += 1 if together else 2
		filled[k] += 1
		row.team = k
		var kit := {"finishes": {}}
		for g: Array in p.guns.slice(0, 2):
			if g[1].get("finish"):
				kit.finishes[g[0]] = g[1].finish
		for key: String in ["gear", "card"]:
			if p.guns.size() > 2 and p.guns[2].has(key):
				kit[key] = p.guns[2][key]
		row.guns = [["", {}], ["", {}], kit]
		out.append(row)
	var used := [0, 0]
	for k in SQUADS:
		for i in SQUAD - filled[k]:
			var names: Array = Sides.ALL[_side(k, side)].names
			out.append({"name": names[used[k % 2]], "team": k, "bot": true, "guns": [["", {}], ["", {}]]})
			used[k % 2] += 1
	return out


static func _side(squad: int, side: String) -> String:
	return side if squad % 2 == 0 else Sides.other(side)


## The uniform of each squad.
static func uniforms(side: String) -> Array:
	return range(SQUADS).map(func(k: int) -> String: return _side(k, side))


# --- The flight -------------------------------------------------------------

func _plan_flight(rng: RandomNumberGenerator) -> void:
	var t := Tuning.royale()
	var level := game.level
	along = Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU)
	var side := along.cross(Vector3.UP)
	var through := side * rng.randf_range(-.35, .35) * level.half.x
	var first := INF
	var last := -INF
	for i in range(-150, 151):  # along the line, 4 m at a time
		var p := through + along * i * 4.0
		if level.inland(p) > 0.0:
			first = minf(first, i * 4.0)
			last = maxf(last, i * 4.0)
	if first == INF:  # a level with no coast
		first = -level.half.x
		last = level.half.x
	var lead: float = t.flight_lead * t.flight_speed
	from = through + along * (first - lead) + Vector3.UP * float(t.flight_height_m)
	over_land = maxf(1.0, (lead - 30.0) / t.flight_speed)
	off_land = (lead + last - first - 15.0) / t.flight_speed


## Which helicopter someone flies in, and which of its six places they have.
func berth(s: Soldier) -> Array:
	var mates := game.soldiers.filter(func(o: Soldier) -> bool: return o.state.team == s.state.team)
	return [int(s.state.team / 2.0) % FLYERS, s.state.team % 2, mates.find(s) % SQUAD]


func flyer(i: int, tick: float) -> Transform3D:
	var side := along.cross(Vector3.UP)
	var f: Vector3 = FORMATION[i]
	var s := tick / TICKS
	var at := from + along * (s * float(Tuning.royale().flight_speed) - f.z) + side * f.x + Vector3.UP * (f.y + sin(s * .9 + i * 2.0) * .5)
	var lean := Basis(Vector3.BACK, sin(s * .7 + i) * .03) * Basis(Vector3.RIGHT, -.07 + sin(s * .5 + i) * .015)
	return Transform3D(Basis.looking_at(along) * lean, at)


## Where the feet of someone riding are.
func rider_at(s: Soldier, tick: float) -> Vector3:
	var b := berth(s)
	var out := -1.0 if b[1] == 0 else 1.0
	return flyer(b[0], tick) * (DOOR * Vector3(out, 1, 1) + Vector3(0, 0, -.55 + b[2] * .55))


## The way someone looks out of the door.
func door_yaw(s: Soldier) -> float:
	var out := along.cross(Vector3.UP) * (-1.0 if berth(s)[1] == 0 else 1.0)
	return atan2(-out.x, -out.z)


func may_jump(tick: float) -> bool:
	return tick / TICKS >= over_land


## A tick in a helicopter. Follows from what the player saw, so their own computer and the host agree.
func carry(s: Soldier, cmd: PlayerCommand) -> void:
	var tick: float = game.sky_tick(cmd.seen)
	var speed := along * float(Tuning.royale().flight_speed)
	s.velocity = speed
	s.global_position = rider_at(s, tick)
	s.state.on_floor = false
	if tick / TICKS >= off_land or (cmd.jump and may_jump(tick)):
		var out := Basis(Vector3.UP, door_yaw(s)) * Vector3.FORWARD
		s.global_position += out * 1.3
		s.velocity = speed * .5 + out * 5.0 + Vector3.DOWN * 2.0
		s.state.move = PlayerState.Move.FALL
		s.state.move_time = 0.0
		s.fit_layers()
		s.moved.emit("leap")


# --- The area ---------------------------------------------------------------

func _plan_areas(rng: RandomNumberGenerator) -> void:
	var tick: float = off_land * TICKS
	var middle := Vector3.ZERO
	var wide := FIRST_RADIUS
	var pace: float = Tuning.royale().area_pace
	for a: Array in AREAS:
		var to := middle
		# Inside the area before it, on dry land, and none of it far out at sea.
		for i in 60:
			var reach: float = (300.0 if wide == FIRST_RADIUS else wide - a[2]) * sqrt(rng.randf()) * .9
			to = middle + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * reach
			if game.level.inland(to) > minf(a[2] * .45, 90.0) + 25.0:
				break
			to = middle
		var begins: float = tick + a[0] * pace * TICKS
		var closed: float = begins + a[1] * pace * TICKS
		areas.append([begins, closed, middle, to, wide, a[2], a[3]])
		tick = closed
		middle = to
		wide = a[2]


func _area(tick: float) -> Array:
	return areas[_area_index(tick)]


func _area_index(tick: float) -> int:
	for i in areas.size():
		if tick < areas[i][1]:
			return i
	return areas.size() - 1


## [middle, radius] of the area after the next one, if a squad has seen it from the lighthouse, or nothing.
func foreseen(team: int, tick: float) -> Array:
	var i: int = foresees.get(team, -1)
	return [areas[i][3], areas[i][5]] if i > _area_index(tick) else []


## [middle, radius] of the area that is safe now.
func area(tick: float) -> Array:
	var a := _area(tick)
	var k := clampf((tick - a[0]) / (a[1] - a[0]), 0, 1)
	return [a[2].lerp(a[3], k), lerpf(a[4], a[5], k)]


## [middle, radius, seconds until it begins to close or is closed, closing now]
func next_area(tick: float) -> Array:
	var a := _area(tick)
	var closing: bool = tick >= a[0]
	return [a[3], a[5], maxf(0.0, ((a[1] if closing else a[0]) - tick) / TICKS), closing]


## Metres to the edge of what is safe, below 0 outside.
func safe_by(at: Vector3, tick: float) -> float:
	var a := area(tick)
	return a[1] - Vector2(at.x - a[0].x, at.z - a[0].z).length()


# --- What lies about --------------------------------------------------------

func _lay_out(rng: RandomNumberGenerator) -> void:
	var guns := Armory.for_sale()
	for spot: Vector3 in game.level.loot_spots:
		if rng.randf() > float(Tuning.royale().loot_share):
			continue
		var l := Loot.new()
		var pick := rng.randf()
		l.kind = "gun" if pick < .48 else ("ammo" if pick < .70 else ("armor" if pick < .90 else "frag"))
		if l.kind == "gun":
			for i in 8:
				l.gun = guns[rng.randi() % guns.size()]
				if rng.randf() < RARE.get(l.gun, 1.0):
					break
			var fitted := {}
			if rng.randf() < .45:
				for slot: String in Armory.slots(l.gun):
					var parts := Armory.fitting(l.gun, slot)
					if rng.randf() < .4 and parts:
						fitted[slot] = parts[rng.randi() % parts.size()].id
			l.build = {"attachments": fitted, "marks": {}}
			var w := WeaponStats.from_table(l.gun, l.build)
			l.ammo = w.magazine
			l.reserve = mini(w.reserve, w.magazine * 2)
		l.at = spot
		l.id = _next
		_next += 1
		_keep(l)


func _find_landings() -> void:
	for n: Array in game.level.names():
		landings.append(n[1])
	for spot: Vector3 in game.level.loot_spots:
		if spots_near(spot) >= CROWDED and landings.all(func(p: Vector3) -> bool: return _flat(p, spot) > NEXT_LANDING):
			landings.append(Vector3(spot.x, game.level.floor_at(spot), spot.z))


## In how many places near one something can lie.
func spots_near(at: Vector3) -> int:
	return Array(game.level.loot_spots).filter(func(p: Vector3) -> bool: return _flat(p, at) < 55.0).size()


## The places where something can lie that are not up in a house. Kept, as asking how high the ground is under each of them
## takes some 2 ms, and a bot in the air asks again and again.
func low_spots() -> PackedVector3Array:
	if _low.is_empty():
		for p: Vector3 in game.level.loot_spots:
			if p.y <= game.level.floor_at(p) + 6.0:
				_low.append(p)
				var c := Vector2i(floori(p.x / LOW_CELL), floori(p.z / LOW_CELL))
				var there: PackedVector3Array = _low_grid.get(c, PackedVector3Array())
				there.append(p)
				_low_grid[c] = there
	return _low


## Those of them within a distance, however high.
func low_spots_near(at: Vector3, reach: float) -> PackedVector3Array:
	low_spots()
	var out: PackedVector3Array = []
	for x in range(floori((at.x - reach) / LOW_CELL), floori((at.x + reach) / LOW_CELL) + 1):
		for y in range(floori((at.z - reach) / LOW_CELL), floori((at.z + reach) / LOW_CELL) + 1):
			for p: Vector3 in _low_grid.get(Vector2i(x, y), PackedVector3Array()):
				if _flat(p, at) < reach:
					out.append(p)
	return out


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CELL), floori(at.z / CELL))


func _keep(l: Loot) -> void:
	loot[l.id] = l
	if l.kind == "tag":
		tags.erase(l.ammo)
	_next = maxi(_next, l.id + 1)
	_grid.get_or_add(_cell(l.at), {})[l.id] = l


## Whether one more bot may choose where to go in this tick. Looking through all that lies about takes a while,
## and a whole helicopter of them lands at once.
func may_choose() -> bool:
	if _choosing.x != game.tick:
		_choosing = Vector2i(game.tick, 0)
	_choosing.y += 1
	return _choosing.y <= CHOOSERS


## Everything within a distance, up or down included.
func near(at: Vector3, reach: float) -> Array[Loot]:
	var out: Array[Loot] = []
	var c := _cell(at)
	var n := ceili(reach / CELL)
	for x in range(c.x - n, c.x + n + 1):
		for y in range(c.y - n, c.y + n + 1):
			for l: Loot in _grid.get(Vector2i(x, y), {}).values():
				if l.at.distance_to(at) <= reach:
					out.append(l)
	return out


## The gun that a press of the use key would pick up: the one looked at most directly, or null.
func in_reach(s: Soldier) -> Loot:
	if s.state.move != PlayerState.Move.NORMAL or not s.state.alive:
		return null
	var best: Loot
	var least := INF
	var look := s.view_basis() * Vector3.FORWARD
	for l in near(s.global_position, REACH + .6):
		var to := l.at - s.eye()
		if l.kind != "gun" or absf(l.at.y - s.global_position.y) > 1.2:
			continue
		var off := look.angle_to(to) + l.at.distance_to(s.global_position) * .15
		if off < least:
			least = off
			best = l
	return best if best and game.clear(s.eye(), best.at + Vector3.UP * .25) else null


## Host: takes one away, for good.
func take(l: Loot, by: Soldier) -> void:
	drop_out(l.id)
	took(l, by)
	loot_taken.emit(l, by)


## What everyone remembers of something being taken.
func took(l: Loot, by: Soldier) -> void:
	if l.kind == "tag":
		tags[l.ammo] = by


func drop_out(id: int) -> void:
	var l: Loot = loot.get(id)
	if l:
		loot.erase(id)
		_grid[_cell(l.at)].erase(id)


## Host: puts something on the ground below a place.
func put(l: Loot, at: Vector3) -> void:
	var hit := game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * .5, at + Vector3.DOWN * 60.0, Soldier.LAYER_WORLD))
	l.at = (hit.position if hit else at) + Vector3.UP * .04
	l.id = _next
	_keep(l)
	loot_put.emit(l)


## Someone who joined: hears of one put down.
func show(row: Array) -> void:
	var l := Loot.new()
	l.id = row[0]
	l.kind = row[1]
	l.at = row[2]
	l.gun = row[3]
	l.build = row[4]
	l.ammo = row[5]
	l.reserve = row[6]
	_keep(l)
	loot_put.emit(l)


## Host: the use key was pressed. Gets out of a car, picks up a gun, or gets into a car.
func use(s: Soldier) -> void:
	if task(s):
		return  # the same key, held
	if s.state.in_car():
		cars[s.state.car - 1].leave(s)
		return
	var l := in_reach(s)
	if l:
		_arm(s, l)
		return
	var c := car_near(s)
	if c:
		c.enter(s)


func _arm(s: Soldier, l: Loot) -> void:
	if s.state.busy():
		return
	var st := s.state
	var slot := st.slot
	for i in [st.slot, 1 - st.slot]:
		if s.guns[i].unarmed():
			slot = i
			break
	take(l, s)
	var old := s.guns[slot]
	if not old.unarmed():
		var held := slot == st.slot
		_put_gun(old, st.ammo if held else st.stowed_ammo, st.reserve if held else st.stowed_reserve, s.global_position)
	var build := l.build.duplicate()
	if s.kit.get("finishes", {}).has(l.gun):  # bought for this gun, so it comes with them
		build.finish = s.kit.finishes[l.gun]
	s.hold(slot, WeaponStats.from_table(l.gun, build), l.ammo, l.reserve)
	armed.emit(s, slot)


func _put_gun(g: WeaponStats, ammo: int, reserve: int, at: Vector3) -> void:
	var l := Loot.new()
	l.gun = g.id
	l.build = g.build
	l.ammo = ammo
	l.reserve = reserve
	put(l, at)


## Whether walking over something would do any good.
func wants(s: Soldier, l: Loot) -> bool:
	var st := s.state
	match l.kind:
		"ammo":
			for i in 2:
				if not s.guns[i].unarmed() and (st.reserve if i == st.slot else st.stowed_reserve) < s.guns[i].reserve:
					return true
			return false
		"armor":
			return has_room(st) or st.plates < int(Tuning.royale().plates_most)
		"frag":
			return st.grenades < MOST_FRAGS
		"tag":
			var of := game.soldiers[l.ammo]
			return of.state.team == st.team and not of.state.alive
	return false


## Whether most of another plate would fit on.
static func has_room(st: PlayerState) -> bool:
	return st.armor <= MOST_ARMOR - PLATE * .5


## A plate that is carried goes on by itself once nobody has hit them for a while. It leaves the hands free, and the
## wait keeps it from making someone tougher in the middle of a fight.
func _fit_spare(st: PlayerState) -> void:
	if st.plates > 0 and has_room(st) and st.since_damage > float(Tuning.royale().plate_wait_s):
		st.plates -= 1
		st.armor = minf(MOST_ARMOR, st.armor + PLATE)


func _collect(s: Soldier, l: Loot) -> void:
	var st := s.state
	take(l, s)
	match l.kind:
		"ammo":
			for i in 2:
				var g := s.guns[i]
				if i == st.slot:
					st.reserve = maxi(st.reserve, mini(g.reserve, st.reserve + g.magazine * 2))
				else:
					st.stowed_reserve = maxi(st.stowed_reserve, mini(g.reserve, st.stowed_reserve + g.magazine * 2))
		"armor":
			if has_room(st):
				st.armor = minf(MOST_ARMOR, st.armor + PLATE)
			else:
				st.plates += 1
		"frag":
			st.grenades = mini(MOST_FRAGS, st.grenades + 2)
	collected.emit(s, l.kind)


# --- Pointing things out ----------------------------------------------------

## Host: marks what someone looks at. An enemy in plain view comes before a thing, and that before the place behind it.
func mark(s: Soldier, seen := -1.0) -> void:
	if game.tick < _mark_wait.get(s, 0) or not s.state.alive:
		return
	var eye := s.eye()
	var look := s.view_basis() * Vector3.FORWARD
	var m := Mark.new()
	m.by = s
	var least := INF
	for o in game.soldiers:
		if o.state.team == s.state.team or not o.state.on_foot():
			continue
		var was: Array = game.where(o, seen)  # where whoever marks them saw them
		var heart: Vector3 = was[0] + Vector3.UP * (.3 if o.state.prone_amount > .5 else was[1] * .6)
		var to := heart - eye
		var off := look.angle_to(to) - atan(.5 / maxf(.5, to.length()))
		if off < MARK_WITHIN and off < least and game.sees(eye, heart) and not behind_car(s, o, heart):
			least = off
			m.kind = "enemy"
			m.at = heart
	if s.state.is_bot and m.kind != "enemy":
		return  # the enemy it meant has just gone behind something
	if m.kind == "place":
		var hit := game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + look * MARK_REACH, Soldier.LAYER_WORLD))
		if hit.is_empty():
			return  # the sky
		m.at = hit.position
		for l in near(hit.position, 3.0):
			var to := l.at + Vector3.UP * .1 - eye
			var off := look.angle_to(to) - atan(.35 / maxf(.5, to.length()))
			if off < MARK_WITHIN and off < least and game.clear(eye, l.at + Vector3.UP * .2):
				least = off
				m.kind = "thing"
				m.at = l.at
				m.loot = l.id
	m.ends = game.tick + roundi(float(Tuning.royale().mark_s) * TICKS)
	_mark_wait[s] = game.tick + roundi(float(Tuning.royale().mark_wait_s) * TICKS)
	point_out(m)


## Whether a car hides a place on someone from someone else. The ones they sit in themselves do not count.
func behind_car(from: Soldier, other: Soldier, at: Vector3) -> bool:
	var skip: Array[RID] = []
	for s: Soldier in [from, other]:
		if s.state.in_car():
			skip.append(cars[s.state.car - 1].body.get_rid())
	return not game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from.eye(), at, Car.LAYER, skip)).is_empty()


func point_out(m: Mark) -> void:
	marks[m.by] = m
	marked.emit(m)


## Those of a squad that still hold. A thing that has been taken is no longer worth one.
func marks_of(team: int) -> Array[Mark]:
	var out: Array[Mark] = []
	for m: Mark in marks.values():
		if m.by.state.team == team and game.now() < m.ends and (m.kind != "thing" or loot.has(m.loot)):
			out.append(m)
	return out


# --- Wounded ----------------------------------------------------------------

func _others_up(s: Soldier) -> bool:
	return game.soldiers.any(func(o: Soldier) -> bool: return o != s and o.state.team == s.state.team and o.state.alive and not o.state.wounded)


## Whether someone at the end of their health would lie there wounded rather than die: only while another of the
## squad is up, and not where nobody could get to them.
func may_be_wounded(s: Soldier, how: String) -> bool:
	return not s.state.wounded and not s.state.flying() and not how in OUTRIGHT and s.wading() < .4 and _others_up(s)


func note_down(s: Soldier, by: Soldier, head: bool, how: String) -> void:
	var d := Down.new()
	d.by = by
	d.head = head
	d.how = how
	d.tick = game.tick
	downs[s] = d
	went_down.emit(s, by, how)


func just_fell(s: Soldier) -> bool:
	return downs.has(s) and game.tick < downs[s].tick + GRACE


## Whoever of the squad this one would help up, or is helping: the nearest in reach.
func tends(s: Soldier) -> Soldier:
	if not s.state.alive or s.state.wounded or s.state.in_car() or s.state.flying():
		return null
	var best: Soldier
	# A little further once begun, so that it does not stop for a step they crawl.
	var least: float = Tuning.royale().help_reach_m * (1.4 if s.state.action == PlayerState.Act.TEND else 1.0)
	for o in game.soldiers:
		if o != s and o.state.team == s.state.team and o.state.alive and o.state.wounded:
			var d := o.global_position.distance_to(s.global_position)
			if d < least:
				least = d
				best = o
	return best


func tend_time(s: Soldier) -> float:
	return Tuning.royale().help_s if tends(s) else Tuning.royale().radio_s


## Who is helping this one up, or null.
func helper_of(s: Soldier) -> Soldier:
	for o in game.soldiers:
		if o.state.action == PlayerState.Act.TEND and o.state.team == s.state.team and tends(o) == s:
			return o
	return null


## Host: the key has been held for long enough.
func tended(s: Soldier) -> void:
	var o := tends(s)
	if o:
		downs.erase(o)
		o.get_up(Tuning.royale().helped_up_health)
		helped_up.emit(o, s)
		return
	var r := radio_for(s)
	if r:
		_call(r, s)


## Their time runs out, but not while someone is helping.
func _bleed(delta: float) -> void:
	for s in game.soldiers:
		if s.state.alive and s.state.wounded and helper_of(s) == null:
			s.state.health -= PlayerState.MAX_HEALTH * delta / maxf(1.0, Tuning.royale().bleed_s)
			if s.state.health <= 0.0:
				s.state.health = 0.0
				game.apply_damage(s, s, 1.0, false, "bled")
				if game.over:
					return


# --- Radios -----------------------------------------------------------------

## What holding the key would do here: a wounded Soldier, a Radio, or null.
func task(s: Soldier) -> Object:
	var o := tends(s)
	return o if o else radio_for(s)


## The radio someone stands at, whether or not it would do anything for them.
func radio_near(s: Soldier) -> Radio:
	if not s.state.alive or s.state.wounded or s.state.in_car() or s.state.flying():
		return null
	var reach: float = Tuning.royale().radio_reach_m * (1.2 if s.state.action == PlayerState.Act.TEND else 1.0)
	for r in radios:
		if r.at.distance_to(s.global_position) < reach:
			return r
	return null


func radio_for(s: Soldier) -> Radio:
	var r := radio_near(s)
	return r if r and not r.used and would_do(r, s) else null


func would_do(r: Radio, s: Soldier) -> bool:
	match r.kind:
		"back":
			return may_call() and not to_call(s.state.team).is_empty()
		"lamp":
			var i := _area_index(game.tick) + 1
			return i < areas.size() and areas[i][5] > 0.0
	return true


## Nobody comes back once the third area begins to close.
func may_call() -> bool:
	return game.tick < calls_end()


func calls_end() -> float:
	return areas[2][0]


## Those of a squad whose tags it carries.
func to_call(team: int) -> Array[Soldier]:
	var out: Array[Soldier] = []
	for id: int in tags:
		var s := game.soldiers[id]
		if s.state.team == team and not s.state.alive and not coming.has(id):
			out.append(s)
	return out


func _call(r: Radio, s: Soldier) -> void:
	var c := Call.new()
	c.radio = r
	c.by = s
	c.tick = game.tick
	c.over = r.at
	if r.kind == "supply":
		c.over = _supply_place(r.at)
	if r.kind != "back":
		hear_call(c)
		return
	c.back = to_call(s.state.team)
	# The area may have gone from there by the time they land.
	var then := area(game.tick + (float(Tuning.royale().back_after_s) + 20.0) * TICKS)
	var off: Vector3 = (c.over - then[0]) * Vector3(1, 0, 1)
	c.over = Vector3(then[0].x, c.over.y, then[0].z) + off.limit_length(maxf(0.0, then[1] * .8))
	plans[s.state.team] = c.over
	hear_call(c)


func unpack_call(row: Array) -> void:
	var c := Call.new()
	c.radio = radios[row[1]]
	c.by = game.soldiers[row[2]]
	c.tick = row[3]
	c.over = row[4]
	for id: int in row[5]:
		c.back.append(game.soldiers[id])
	hear_call(c)


func hear_call(c: Call) -> void:
	c.radio.used = true
	on_air.append(c)
	if c.radio.kind == "lamp":
		foresees[c.by.state.team] = mini(_area_index(c.tick) + 1, areas.size() - 1)
	for s in c.back:
		tags.erase(s.state.id)
		coming[s.state.id] = c
	called.emit(c)


## Someone has jumped who had been called for.
func came(s: Soldier) -> void:
	coming.erase(s.state.id)
	tags.erase(s.state.id)


## The tick at which those called for begin to jump.
func back_at(c: Call) -> float:
	return c.tick + float(Tuning.royale().back_after_s) * TICKS


## Where the helicopter is that brings them. It is only for show: they begin in the air beside it.
func returner(c: Call, tick: float) -> Transform3D:
	var t := Tuning.royale()
	var way := Vector3.FORWARD.rotated(Vector3.UP, hash([game.salt, c.tick]) % 628 / 100.0)
	return Transform3D(Basis.looking_at(way), c.over + Vector3.UP * float(t.back_height_m) + way * float(t.flight_speed) * (tick - back_at(c)) / TICKS)


## Open ground 60 to 120 m from the radio, where it is safe for a while after it is down.
func _supply_place(from_: Vector3) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([game.salt, game.tick, "supply"])
	var then := game.tick + (float(Tuning.royale().supply_falls_s) + 25.0) * TICKS
	var best := from_
	for i in 60:
		var p := from_ + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(60.0, 120.0)
		p.y = game.level.floor_at(p)
		if game.level.inland(p) > 12.0 and game.open_sky(p + Vector3.UP) and absf(game.level.floor_at(p + Vector3.RIGHT * 2) - p.y) < .6 and absf(game.level.floor_at(p + Vector3.BACK * 2) - p.y) < .6:
			best = p
			if safe_by(p, then) > 10.0:
				break
	return best


func supply_down(c: Call) -> float:
	return c.tick + float(Tuning.royale().supply_falls_s) * TICKS


## Where the crate hangs under its parachute, or stands.
func supply_at(c: Call, tick: float) -> Vector3:
	var left := clampf((supply_down(c) - tick) / maxf(1.0, supply_down(c) - c.tick), 0.0, 1.0)
	return c.over + Vector3(sin(tick * .012) * 1.5 * minf(1.0, left * 6.0), left * float(Tuning.royale().supply_height_m), cos(tick * .009) * 1.5 * minf(1.0, left * 6.0))


## A rare gun with something in every place it takes, and what one needs to live longer.
func _unpack_supplies(c: Call) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([game.salt, c.tick, "crate"])
	var gun := Loot.new()
	gun.gun = ["m82", "m249"][rng.randi() % 2]
	var fitted := {}
	for slot: String in Armory.slots(gun.gun):
		var parts := Armory.fitting(gun.gun, slot)
		if parts:
			fitted[slot] = parts[rng.randi() % parts.size()].id
	gun.build = Armory.allowed(gun.gun, {"attachments": fitted, "marks": {}})
	var w := WeaponStats.from_table(gun.gun, gun.build)
	gun.ammo = w.magazine
	gun.reserve = w.reserve
	var all: Array[Loot] = [gun]
	for kind: String in ["armor", "armor", "armor", "armor", "frag", "ammo"]:
		var l := Loot.new()
		l.kind = kind
		all.append(l)
	for i in all.size():
		put(all[i], c.over + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / all.size()) * 1.3 + Vector3.UP)


## Whether a squad has just had those near the radar marked; then the radar, or else INF.
func sweeping(team: int, tick: float) -> Vector3:
	for c in on_air:
		if c.radio.kind == "sweep" and c.by.state.team == team and tick < c.tick + float(Tuning.royale().sweep_s) * TICKS:
			return c.radio.at
	return Vector3.INF


func _bring_back() -> void:
	for c in on_air:
		if c.radio.kind == "supply" and c.out == 0 and game.tick >= supply_down(c):
			c.out = 1
			_unpack_supplies(c)
		if c.out >= c.back.size() or game.tick < back_at(c) + c.out * 22:
			continue
		var s := c.back[c.out]
		c.out += 1
		if s.state.alive or not squad(s.state.team).any(func(o: Soldier) -> bool: return o.state.alive):
			coming.erase(s.state.id)  # a squad that is all out stays out
			continue
		var h := returner(c, game.tick)
		game.come_back(s, h * Vector3(2.6 if c.out % 2 else -2.6, -2.0, 0), h.basis.get_euler().y)


## Whoever is out leaves a tag, and the tags they carried themselves.
func _leave_tags(s: Soldier, at: Vector3, n: int) -> void:
	for id: int in [s.state.id] + tags.keys().filter(func(k: int) -> bool: return tags[k] == s):
		var l := Loot.new()
		l.kind = "tag"
		l.ammo = id
		put(l, _beside(s, at, n))
		n += 1


# --- Cars -------------------------------------------------------------------

## A car close enough to get into, with a seat free that their own squad may use.
func car_near(s: Soldier) -> Car:
	if s.state.move != PlayerState.Move.NORMAL or not s.state.alive:
		return null
	for c in cars:
		if not c.gone and c.beside(s.global_position) and c.free_seat(s) >= 0:
			return c
	return null


# --- The round --------------------------------------------------------------

## Host: one tick, after everyone has moved.
func step(delta: float) -> void:
	for c in cars:
		c.step(delta)
	if game.tick % 6 == 0:
		_bleed(6.0 / TICKS)
		if game.over:
			return
		for s in game.soldiers:
			if s.state.alive and not s.state.wounded:
				_fit_spare(s.state)
			if s.state.alive and not s.state.wounded and s.state.move in [PlayerState.Move.NORMAL, PlayerState.Move.SLIDE]:
				for l in near(s.global_position, TOUCH):
					if l.kind != "gun" and wants(s, l):
						_collect(s, l)
	_bring_back()
	if game.tick % roundi(TICKS) == 0:
		var cost: float = _area(game.tick)[6] * float(Tuning.royale().area_hurt)
		for s in game.soldiers:
			if s.state.on_foot() and not s.state.flying() and safe_by(s.global_position, game.tick) < 0.0:
				game.apply_damage(s, s, cost, false, "area", s.eye())
				if game.over:
					return
	news()


## Says when the area begins to close and when it has.
func news() -> void:
	var closing: bool = next_area(game.now())[3]
	if closing != _was_closing:
		_was_closing = closing
		area_news.emit("closing" if closing else "closed")
	if on_air and game.now() > on_air[0].tick + 60.0 * TICKS:
		on_air.pop_front()


func squad(team: int) -> Array:
	return game.soldiers.filter(func(s: Soldier) -> bool: return s.state.team == team)


func squads_left() -> int:
	var seen := {}
	for s in game.soldiers:
		if s.state.alive:
			seen[s.state.team] = true
	return seen.size()


func people_left() -> int:
	return game.soldiers.filter(func(s: Soldier) -> bool: return s.state.alive).size()


## Host: someone has died. Leaves what they carried, and may end the round.
func fell(s: Soldier) -> void:
	var st := s.state
	var at := s.feet()
	var n := 0
	for i in 2:
		var g := s.guns[i]
		if not g.unarmed():
			_put_gun(g, st.ammo if i == st.slot else st.stowed_ammo, st.reserve if i == st.slot else st.stowed_reserve, _beside(s, at, n))
			n += 1
	for what: Array in [["armor", st.armor >= PLATE * .5], ["armor", st.plates > 0], ["armor", st.plates > 1], ["frag", st.grenades > 0], ["ammo", n > 0]]:
		if what[1]:
			var l := Loot.new()
			l.kind = what[0]
			put(l, _beside(s, at, n))
			n += 1
	if _others_up(s):
		_leave_tags(s, at, n)
	else:  # nobody is left to help those who lie there
		for o: Soldier in squad(st.team):
			if o.state.alive and o.state.wounded:
				game.apply_damage(o, o, PlayerState.MAX_HEALTH * 10, false, "bled")
	if places.has(st.team) or squad(st.team).any(func(o: Soldier) -> bool: return o.state.alive):
		return
	var left := squads_left()
	places[st.team] = left + 1
	squad_out.emit(st.team, left + 1)
	var people := game.soldiers.any(func(o: Soldier) -> bool: return o.state.alive and not o.state.is_bot)
	var played := game.soldiers.any(func(o: Soldier) -> bool: return not o.state.is_bot)
	if left <= 1 or (played and not people and _watched_out()):
		var winner := -1
		for o in game.soldiers:
			if left == 1 and o.state.alive:
				winner = o.state.team
				places[winner] = 1
		game.over = true
		game.finished.emit(winner)


## Whether no squad with a person in it is left, so that nobody wants to see the rest.
func _watched_out() -> bool:
	for s in game.soldiers:
		if not s.state.is_bot and squad(s.state.team).any(func(o: Soldier) -> bool: return o.state.alive):
			return false
	return true


func _beside(s: Soldier, at: Vector3, n: int) -> Vector3:
	var out := Vector3.FORWARD.rotated(Vector3.UP, n * 1.9 + s.state.yaw) * .7
	return at + out if game.clear(at + Vector3.UP * .5, at + Vector3.UP * .5 + out) else at


## Somewhere on the ground near a place, for the safety net.
func ground_near(at: Vector3) -> Vector3:
	var p := Vector3(at.x, 0, at.z)
	for i in 100:
		if game.level.inland(p) > 5.0:
			break
		p = p.move_toward(Vector3.ZERO, 5.0)
	p.y = game.level.floor_at(p) + .1
	return p
