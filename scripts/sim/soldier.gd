class_name Soldier
extends CharacterBody3D
## Runs one player's rules: movement, health and gun. Takes a PlayerCommand each
## tick and updates a PlayerState. People and bots use exactly the same code.

signal fired(from: Vector3, hits: Array)
signal kicked(up: float, side: float)  ## radians; whoever aims decides how to apply it
signal damaged(amount: float, from: Vector3)
signal flinched  ## hurt by someone, as everyone sees it
signal landed(speed: float)
signal reload_started(empty: bool)
signal dry_fired
signal struck(at: Vector3, normal: Vector3, kind: String)  ## a melee swing; kind "none" hit nothing
signal moved(how: String)  ## jump, slide, thrust, wall, mantle, ladder or prone begins
signal crashed(hit: Impact)  ## the car they drive ran into something
signal action_started(act: PlayerState.Act)

const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.2
const PRONE_HEIGHT := .7
const PRONE_EYE := .38  ## height of the eye when lying down, propped on the elbows
const LIE_LENGTH := 1.5  ## from the eye back to the boots
const LIE_RADIUS := .20  ## of the body
const LIE_HEAD := .15  ## and of the head
const LIE_HIPS := .85  ## metres behind the eye at which the legs begin
const HINGE := Vector3(0, -.16, -.56)  ## where a bipod's legs hang from, seen from the eye of someone aiming
const LEGS := Vector2(.06, .42)  ## the shortest and longest drop from there that they can stand on
const RADIUS := 0.35
const EYE_BELOW_TOP := 0.14
const HEAD_ZONE := 0.32
const HEAD := .165  ## radius of the head with its helmet, see head()
const LEG_ZONE := 0.42  ## share of height
const CLICK_MEMORY := 0.12  ## a click this much too early still counts
const SWITCH_TIME := [.70, .48]  ## to bring up the rifle, the pistol
const SWITCH_AT := .45  ## share of that spent putting the old gun away
const MELEE_MEMORY := .25
const PLATE_TIME := 1.1  ## to fit one
const MINE_TIME := .9  ## to lay one
const THROW_LOFT := .14  ## radians above the line of sight
const GUNNER_ZOOM := 2.4  ## aiming the minigun in a helicopter
const GUNNER_AIM_TIME := .18

const REGEN_DELAY := 5.0
const REGEN_RATE := 40.0

const LAYER_WORLD := 1
const LAYER_SOLDIER := 2
const LAYER_BOUNDS := 4  ## stops people, not bullets
const LAYER_LEAVES := 64  ## stops the eyes of bots, nothing else

var state := PlayerState.new()
var weapon: WeaponStats  ## the gun in hand
var guns: Array[WeaponStats] = []  ## rifle, then pistol or rocket launcher
var next_weapon: WeaponStats  ## rifle to swap in at the next spawn
var next_sidearm: WeaponStats
var kit := {}  ## what goes with the guns, see Shop
var next_kit := {}  ## the same, from the next spawn on
var game: Node  ## the Match, which owns scoring
var born := 0  ## the tick of the last spawn
var life := 0  ## counts spawns, so late messages about an earlier life can be told apart
var left_at := Vector3.INF  ## where the ground was when they got into a helicopter; INF if they were in the air
var left_yaw := 0.0
var seen_at := -1.0  ## the match tick a player elsewhere was looking at; -1 is now

var _shape := CapsuleShape3D.new()
var _collider := CollisionShape3D.new()
var _was_firing := false
var _click := 0.0
var _burst_left := 0  ## shots still to come from one click
var _melee_ask := 0.0
var _had_sprint_down := false
var _shown_eye := Vector3.ZERO  ## where the player saw this tick from
var _height_before := 0.0  ## of the eye, a tick ago
var _aim_step := 0.0  ## change in aim on the last tick
var _had_grenade_down := false
var _rng := RandomNumberGenerator.new()


func setup(p_match: Node, id: int, p_name: String, team: int, bot: bool, p_weapon: WeaponStats, p_sidearm: WeaponStats) -> void:
	game = p_match
	weapon = p_weapon
	guns = [p_weapon, p_sidearm]
	state.id = id
	state.name = p_name
	state.team = team
	state.is_bot = bot
	name = "Soldier%d" % id
	_rng.randomize()


func _ready() -> void:
	collision_layer = LAYER_SOLDIER
	collision_mask = LAYER_WORLD | LAYER_SOLDIER | LAYER_BOUNDS
	floor_max_angle = deg_to_rad(46)
	floor_snap_length = 0.35
	_shape.radius = RADIUS
	_collider.shape = _shape
	add_child(_collider)
	_set_height(STAND_HEIGHT)
	add_to_group("pushes")  # plants give way: see Growth
	set_meta("pushes", .75)


func height() -> float:
	return lerpf(lerpf(STAND_HEIGHT, CROUCH_HEIGHT, state.crouch_amount), PRONE_HEIGHT, state.prone_amount)


func eye_height() -> float:
	return lerpf(height() - EYE_BELOW_TOP, PRONE_EYE, state.prone_amount)


func eye() -> Vector3:
	return feet() + Vector3.UP * eye_height()


## Where the feet are. A driver's own place is the middle of the car.
func feet() -> Vector3:
	if state.move == PlayerState.Move.DRIVE:
		return global_position + Basis(Vector3.UP, state.lie_yaw) * Car.SEATS[0]
	return global_position


## How far they stand in water, from 0 to 1 at the thighs. Jumping up in it, one is no freer until clear of it.
func wading() -> float:
	var deep: float = game.level.water - global_position.y
	return clampf(deep / .6, 0.0, 1.0) if state.on_floor else float(deep > 0.0)


## Whether bullets meet a body on the ground rather than one that stands or crouches.
func lying() -> bool:
	return state.prone_amount > .5


## At the wheel of a car, behind its armour: nothing that is shot, thrown or swung gets at them.
func sheltered() -> bool:
	return state.move == PlayerState.Move.DRIVE


## From under the head to the boots when lying down, or zero.
func lie() -> Vector3:
	return Basis(Vector3.UP, state.lie_yaw) * Vector3(0, state.lie_rise, LIE_LENGTH) if lying() else Vector3.ZERO


## Middle of the head as SoldierView draws it, which leans forward and, in a crouch, is above height().
func head() -> Vector3:
	if lying():
		return feet() + Basis(Vector3.UP, state.lie_yaw) * Vector3(0, PRONE_EYE + .065, -.03)
	var low := state.crouch_amount
	var at := Vector3(.03 + state.aim_amount * lerpf(.01, .08, low), lerpf(1.665, 1.205, low), lerpf(-.09, -.21, low))
	if state.move == PlayerState.Move.SLIDE:
		at = Vector3(0, 1.055, .01)
	elif state.sprinting:
		at = Vector3(-.02, 1.61, -.30)
	else:
		var going := 0.0 if state.in_car() else clampf(Vector2(velocity.x, velocity.z).length() / 1.5, 0.0, 1.0)
		at += Vector3(0, .06 * low, -.04 * (1.0 - low)) * going + Vector3(-.07 * state.pitch, .1 * minf(state.pitch, 0.0), .24 * clampf(state.pitch, -.6, .6))
	return feet() + Basis(Vector3.UP, state.yaw) * at


## A point in the middle of a body on the ground: 0 at the shoulders, 1 at the boots.
func along_body(share: float) -> Vector3:
	return global_position + lie() * lerpf(.2, 1.0, share) + Vector3.UP * LIE_RADIUS


## What to aim at: the chest, or another share of the height of someone upright.
func heart(share := .68) -> Vector3:
	return along_body(.1) if lying() else feet() + Vector3.UP * height() * share


## How much higher the ground is at the boots of a body lying there, or INF if there is no room for it.
func room_to_lie(feet: Vector3, yaw: float) -> float:
	var back := Basis(Vector3.UP, yaw) * Vector3.BACK
	var boots := feet + back * LIE_LENGTH
	var space := get_world_3d().direct_space_state
	var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(boots + Vector3.UP * .7, boots + Vector3.DOWN * .5, LAYER_WORLD))
	if ground.is_empty() or ground.normal.y < .7:
		return INF
	var from := feet + back * .3 + Vector3.UP * .3
	var to: Vector3 = ground.position + Vector3.UP * .3
	var body := CapsuleShape3D.new()
	body.radius = .14
	body.height = from.distance_to(to) + body.radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body
	q.transform = Transform3D(Basis(Quaternion(Vector3.UP, (to - from).normalized())), (from + to) / 2)
	q.collision_mask = LAYER_WORLD
	return ground.position.y - feet.y if space.intersect_shape(q, 1).is_empty() else INF


## Whether there is something under the gun for its bipod to stand on.
func _can_mount() -> bool:
	if not weapon.bipod or state.prone_amount < 1.0 or state.busy() or state.reloading() or Vector2(velocity.x, velocity.z).length() > .15:
		return false
	var from := eye()
	var over := from + view_basis() * Vector3(HINGE.x, 0, HINGE.z)
	var hinge := from + view_basis() * HINGE
	var space := get_world_3d().direct_space_state
	if space.intersect_ray(PhysicsRayQueryParameters3D.create(from, over, LAYER_WORLD)):
		return false
	var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(over, hinge + Vector3.DOWN * LEGS.y, LAYER_WORLD))
	return not ground.is_empty() and ground.normal.y > .7 and hinge.y - ground.position.y > LEGS.x


func view_basis() -> Basis:
	return Basis.from_euler(Vector3(state.pitch, state.yaw, 0))


func max_health() -> float:
	return PlayerState.MAX_HEALTH


## Whether they brought this from a resupply stop, see Operation.
func has_tool(id: String) -> bool:
	return id in kit.get("tools", [])


## Whether they chose this for the operation, see Devices.
func has_specialty(id: String) -> bool:
	return id in kit.get("specialties", [])


## The specialties with something to throw or lay. The first is on the device key, the second on the other.
func device_ids() -> Array:
	return kit.get("specialties", []).filter(func(id: String) -> bool: return Devices.rule(id).has("carried"))


## Frags given up for specialties.
func _frags_given() -> int:
	var sum := 0
	for id: String in kit.get("specialties", []):
		sum += int(Devices.rule(id).get("frags", 0))
	return sum


## The device whose key is down, if one is left.
func _asked_device(cmd: PlayerCommand) -> String:
	var ids := device_ids()
	for i in ids.size():
		if [cmd.device, cmd.device_2][i] and state.devices.get(ids[i], 0) > 0:
			return ids[i]
	return ""


## How far off bots notice their shots.
func heard_from() -> float:
	return weapon.heard_from * (float(Devices.rule("spotter").loud) if has_specialty("spotter") else 1.0)


## Whether kills in a row can bring them this kind of reward.
func earns(kind: int) -> bool:
	return kind != Support.Kind.RECON or not has_specialty("quiet")


## What it carries in place of one frag: "smoke" or "flash", or "frag" if nothing.
func special_kind() -> String:
	return "smoke" if has_tool("pouch") else kit.get("throw", "frag")


## The kind of grenade in the hand.
func held_kind() -> String:
	if state.special_held:
		return "decoy" if state.decoy_held else "flash" if state.flash_held else special_kind()
	return "frag"


func spawn(at: Vector3, yaw: float) -> void:
	life += 1
	if next_weapon:
		guns[0] = next_weapon
		next_weapon = null
	if next_sidearm:
		guns[1] = next_sidearm
		next_sidearm = null
	if next_kit:
		next_kit["tools"] = kit.get("tools", [])
		next_kit["specialties"] = kit.get("specialties", [])
		kit = next_kit
		next_kit = {}
	weapon = guns[0]
	state.slot = 0
	state.stowed_ammo = guns[1].magazine
	state.stowed_reserve = guns[1].reserve
	state.specials = 1 if Shop.grenade(special_kind()) else 0
	state.special_held = false
	state.flash_held = false
	state.decoy_held = false
	state.laying = ""
	state.devices = {}
	for id: String in device_ids():
		state.devices[id] = int(Devices.rule(id).carried)
	state.flashes = 1 if has_tool("pouch") else 0
	state.plates = Match.PLATES if has_tool("plates") else 0
	state.armor = kit.get("fitted", 0) * Royale.PLATE
	state.blind = 0.0
	state.grenades = maxi(0, int(Armory.equipment("frag").carried) - (0 if has_tool("pouch") else state.specials) - _frags_given())
	state.action = PlayerState.Act.NONE
	state.action_left = 0.0
	_melee_ask = 0.0
	_burst_left = 0
	state.health = max_health()
	state.alive = true
	state.damaged_by.clear()
	state.since_damage = 99.0
	state.ammo = weapon.magazine
	state.reserve = weapon.reserve
	state.reload_left = 0.0
	state.fire_cooldown = 0.0
	state.aim_amount = 0.0
	state.crouch_amount = 0.0
	state.bloom = 0.0
	state.spray = 0
	state.since_shot = 9.0
	state.reload_loaded = false
	_aim_step = 0.0
	state.sprinting = false
	state.sprint_wait = 0.0
	_ride_with(0)
	state.reset_movement(at.y)
	state.yaw = yaw
	state.pitch = 0.0
	velocity = Vector3.ZERO
	_set_height(STAND_HEIGHT)
	_collider.disabled = false
	global_position = at
	fit_layers()
	state.position = at
	state.eye_before = eye()
	_height_before = eye_height()
	reset_physics_interpolation()


## With nothing in the hands, in a helicopter's door.
func fly_in() -> void:
	_empty_hands()
	state.move = PlayerState.Move.RIDE
	state.yaw = game.royale.door_yaw(self)
	fit_layers()
	global_position = game.royale.rider_at(self, game.tick)
	reset_physics_interpolation()


## Out of a helicopter that has come for them, the way it flies, which is the way they look.
func jump_in() -> void:
	_empty_hands()
	state.move = PlayerState.Move.FALL
	state.move_time = 0.0
	velocity = Basis(Vector3.UP, state.yaw) * Vector3.FORWARD * float(Tuning.royale().flight_speed) * .5 + Vector3.DOWN * 2.0
	fit_layers()
	reset_physics_interpolation()


func _empty_hands() -> void:
	for i in 2:
		guns[i] = WeaponStats.from_table("")
	weapon = guns[state.slot]
	state.ammo = 0
	state.reserve = 0
	state.stowed_ammo = 0
	state.stowed_reserve = 0
	state.grenades = 0
	state.specials = 0
	state.armor = 0.0
	state.on_floor = false


## Whether a car is solid for them. Those on the ground are driven over, and can crawl under a parked one.
func meets_cars() -> bool:
	return state.down == 0.0 and not lying()


## What a body bumps into depends on whether it falls, drives or walks. Only Closing Ground needs this.
func fit_layers() -> void:
	if game.royale == null:
		return
	var st := state
	collision_mask = LAYER_WORLD if st.flying() else LAYER_WORLD | LAYER_BOUNDS | (Car.LAYER if meets_cars() else 0) | (0 if st.in_car() else LAYER_SOLDIER)
	var driving := st.move == PlayerState.Move.DRIVE
	_shape.radius = Car.RADIUS if driving else RADIUS
	floor_snap_length = .6 if driving else .35
	_collider.disabled = not st.on_foot() or st.move == PlayerState.Move.SEAT
	for c: Car in game.royale.cars:
		if st.in_car() and st.car == c.id + 1:
			add_collision_exception_with(c.body)
		else:
			remove_collision_exception_with(c.body)
	for o in game.soldiers:  # whoever is met by a car is met by its body, not by the driver in it
		if o != self:
			if driving:
				o.add_collision_exception_with(self)
			else:
				o.remove_collision_exception_with(self)
	_set_height(height())


## Takes a gun into a slot in place of what is there.
func hold(p_slot: int, gun: WeaponStats, ammo: int, reserve: int) -> void:
	guns = [gun if p_slot == 0 else guns[0], gun if p_slot == 1 else guns[1]]
	if p_slot != state.slot:
		state.stowed_ammo = ammo
		state.stowed_reserve = reserve
		return
	weapon = gun
	state.ammo = ammo
	state.reserve = reserve
	state.reload_left = 0.0
	state.aim_amount = 0.0
	state.fire_cooldown = 0.0
	state.sprint_lock = .45  # while it comes up
	_burst_left = 0
	_click = 0.0


## Into a car: the driver's body becomes the middle of it, anyone else's rides along.
func sit(car: int, seat: int, at: Vector3, yaw: float) -> void:
	state.action = PlayerState.Act.NONE
	state.action_left = 0.0
	state.reload_left = 0.0
	state.aim_amount = 0.0
	state.sprinting = false
	state.crouch_amount = 1.0 if seat == 0 else 0.0  # the others stand in the hatch
	state.reset_movement(at.y)
	state.car = car
	state.seat = seat
	state.lie_yaw = yaw
	state.move = PlayerState.Move.DRIVE if seat == 0 else PlayerState.Move.SEAT
	state.on_floor = true
	velocity = Vector3.ZERO
	global_position = at
	state.position = at
	fit_layers()
	reset_physics_interpolation()


## Thrown off their feet. They lie there for some seconds, and can do nothing until then.
func knock_down(push: Vector3, seconds: float) -> void:
	if holds_live_grenade():
		_throw(Vector3.ZERO)
	state.action = PlayerState.Act.NONE
	state.action_left = 0.0
	state.reload_left = 0.0
	state.aim_amount = 0.0
	state.sprinting = false
	state.move = PlayerState.Move.NORMAL
	state.crouch_amount = 1.0
	state.on_floor = false
	state.coyote = 0.0
	state.down = seconds
	velocity = push
	fit_layers()


## Wounded: lies there, can only crawl, and has as long to live as `health` lasts.
func go_down() -> void:
	if state.in_car():
		game.royale.cars[state.car - 1].leave(self)
	if state.move == PlayerState.Move.LADDER:
		state.ladder_wait = .6
	knock_down(velocity * .5, 0.0)
	state.health = PlayerState.MAX_HEALTH
	state.armor = 0.0
	state.wounded = true


func get_up(health: float) -> void:
	state.wounded = false
	state.health = health
	state.since_damage = 0.0


## What is left of a command for someone who is wounded.
func _crawling(cmd: PlayerCommand) -> PlayerCommand:
	var out := _only(cmd, ["yaw", "pitch", "seen", "lag", "life", "move", "mark"])
	out.move *= .8 if lying() else .35  # slowly too where there is no room to lie
	out.prone = true
	return out


## And for someone with both hands on something: they kneel there.
func _kneeling(cmd: PlayerCommand) -> PlayerCommand:
	return _only(cmd, ["yaw", "pitch", "seen", "lag", "life", "help"])


func _only(cmd: PlayerCommand, keys: Array) -> PlayerCommand:
	var out := PlayerCommand.new()
	for key: String in keys:
		out.set(key, cmd.get(key))
	out.slot = state.slot
	out.crouch = true
	return out


func stop_tending() -> void:
	state.action = PlayerState.Act.NONE
	state.action_left = 0.0


## All that someone lying there after a blow can do: look about.
func _floored(cmd: PlayerCommand, delta: float) -> PlayerCommand:
	state.down = Mover.down(state.down, delta)
	if state.down == 0.0:
		fit_layers()
	var out := PlayerCommand.new()
	for key: String in ["yaw", "pitch", "seen", "lag", "life"]:
		out.set(key, cmd.get(key))
	out.slot = state.slot
	out.prone = true
	out.crouch = true
	return out


func climb_out(at: Vector3) -> void:
	var yaw := state.yaw
	var pitch := state.pitch
	alight(at, yaw)
	state.pitch = pitch
	state.crouch_amount = 0.0
	fit_layers()


## Standing in the hatch of a car, with the hands free. The place follows from the car, on every computer.
func _step_seat(cmd: PlayerCommand, delta: float) -> void:
	var c: Car = game.royale.cars[state.car - 1]
	var was := global_position
	global_position = c.place() * Car.SEATS[state.seat]
	velocity = (global_position - was) / delta if was.distance_to(global_position) < 3.0 else Vector3.ZERO
	state.on_floor = true
	_step_action(cmd, delta)
	if state.alive:
		_step_weapon(cmd, delta)


func step(cmd: PlayerCommand, delta: float) -> void:
	if not state.alive:
		return
	seen_at = cmd.seen
	if state.down > 0.0:
		cmd = _floored(cmd, delta)
	elif state.wounded:
		cmd = _crawling(cmd)
	elif state.action == PlayerState.Act.TEND:
		cmd = _kneeling(cmd)
	var level: Level = game.level
	var now: float = game.sky_tick(cmd.seen)
	var eye_now := eye()
	if level.carriers:
		level.hold(now)
		if state.rides:  # what they saw, a tick ago and two
			var c := level.carriers[state.rides - 1]
			eye_now = c.at(now - 1) + state.ride_at + Vector3.UP * eye_height()
			state.eye_before += c.at(now - 2)
			global_position = c.at(now) + state.ride_at
	_height_before = eye_height()
	_shown_eye = state.eye_before.lerp(eye_now, cmd.lag)
	# Pressing sprint drops a reload; holding it through one does not.
	var run := cmd.sprint and cmd.move.y > 0.0
	state.sprint_wait = Mover.down(state.sprint_wait, delta)
	if run and not _had_sprint_down:
		state.reload_left = 0.0
		state.sprint_wait = 0.0
		_click = 0.0
	_had_sprint_down = run
	state.yaw = cmd.yaw
	state.pitch = clampf(cmd.pitch, -1.5, 1.5)
	var train: Train = game.level.train if game.level else null
	if train:  # it is where they saw it
		train.place(game.sky_tick(cmd.seen))
	if state.move == PlayerState.Move.ABOARD:
		_step_aboard(cmd, delta)
	elif state.move == PlayerState.Move.RIDE:
		game.royale.carry(self, cmd)
	elif state.move == PlayerState.Move.FALL or state.move == PlayerState.Move.CHUTE:
		Drop.step(self, cmd, delta)
	elif state.move == PlayerState.Move.DRIVE:
		Car.drive(self, cmd, delta)
	elif state.move == PlayerState.Move.SEAT:
		_step_seat(cmd, delta)
	else:
		game.level.mind(self, delta)
		Mover.step(self, cmd, delta)
		if train and train.hits(global_position, game.sky_tick(cmd.seen)):
			game.apply_damage(self, self, PlayerState.MAX_HEALTH * 10, false, "train")
			if not state.alive:
				return
		if level.carriers:
			_change_carrier(now)
		_step_action(cmd, delta)
		if not state.alive:  # held a live grenade too long
			_go_along(now)
			return
		_step_weapon(cmd, delta)
	if cmd.use:
		game.use(self)
	if cmd.mark:
		game.mark(self, cmd.seen)
	if cmd.reward > 0:
		game.use_reward(self, cmd.reward - 1)
	if cmd.trade:
		game.trade(self)
	state.eye_before = eye_now
	if level.carriers:
		if state.rides:
			state.eye_before -= level.carriers[state.rides - 1].at(now - 1)
		_go_along(now)
	state.since_damage += delta
	if state.since_damage > REGEN_DELAY and not state.wounded:
		state.health = minf(max_health(), state.health + REGEN_RATE * delta)
		if state.health == max_health():
			state.damaged_by.clear()
	state.position = global_position
	state.velocity = velocity


## Notes which carrier takes them along from here on, if any. Speed is within it, so that
## they walk about in it as on the ground; getting off, they keep what it gave them.
func _change_carrier(now: float) -> void:
	var all: Array[Carrier] = game.level.carriers
	var on := Carrier.under(all, global_position, now) if state.move != PlayerState.Move.ABOARD else 0
	if on != state.rides:
		if state.rides:
			velocity += all[state.rides - 1].speed(now)
		if on:
			velocity -= all[on - 1].speed(now)
		_ride_with(on)
	state.ride_at = global_position - all[on - 1].at(now) if on else Vector3.ZERO


## Takes them, and everything that carries people, back from what they were looking at to the present.
func _go_along(now: float) -> void:
	var present: float = game.sky_tick(-1.0)
	if present != now:
		game.level.hold(present)
	if state.rides:
		global_position = game.level.carriers[state.rides - 1].at(present) + state.ride_at


## In something that moves people do not bump into each other: the host works out each one's steps where
## that one saw it, and the others are somewhere else by then.
func _ride_with(on: int) -> void:
	if on == state.rides:
		return
	state.rides = on
	collision_mask = collision_mask & ~LAYER_SOLDIER if on else collision_mask | LAYER_SOLDIER


## How far what they ride has gone since the tick they were looking at.
func _gone_on() -> Vector3:
	if state.rides == 0:
		return Vector3.ZERO
	var c: Carrier = game.level.carriers[state.rides - 1]
	return c.at(game.sky_tick(-1.0)) - c.at(game.sky_tick(seen_at))


## The helicopter they are the gunner of, or null. On a computer that joined, word of it can
## come a moment after getting in.
func ride() -> Support:
	if state.move == PlayerState.Move.ABOARD and state.alive:
		for i in range(game.supports.size() - 1, -1, -1):
			var sup: Support = game.supports[i]
			if sup.crewed and sup.owner == self:
				return sup
	return null


## Into the gunner's seat. The body is off the ground until `alight`.
func board() -> void:
	left_at = global_position if state.on_floor and state.move == PlayerState.Move.NORMAL and state.rides == 0 else Vector3.INF
	left_yaw = state.yaw
	if holds_live_grenade():
		_throw(Vector3.ZERO)
	state.action = PlayerState.Act.NONE
	state.action_left = 0.0
	state.reload_left = 0.0
	state.aim_amount = 0.0
	state.fire_cooldown = 0.0
	state.sprinting = false
	state.crouch_amount = 0.0
	_burst_left = 0
	_click = 0.0
	_melee_ask = 0.0
	_ride_with(0)
	state.reset_movement(global_position.y)
	state.move = PlayerState.Move.ABOARD
	_set_height(STAND_HEIGHT)
	_collider.disabled = true


## Back on the ground, with everything they carried.
func alight(at: Vector3, yaw: float) -> void:
	_ride_with(0)
	state.reset_movement(at.y)
	state.faced = yaw
	state.yaw = yaw
	state.pitch = 0.0
	state.on_floor = true
	state.aim_amount = 0.0
	state.fire_cooldown = 0.0
	state.sprint_lock = .4  # a trigger still held must not empty the rifle at once
	velocity = Vector3.ZERO
	global_position = at
	state.position = at
	state.eye_before = eye()
	_height_before = eye_height()
	_collider.disabled = false
	reset_physics_interpolation()


## Riding along: the helicopter flies itself, and the gunner turns and fires the minigun.
## All of it follows from what they saw, so their own computer and the host agree.
func _step_aboard(cmd: PlayerCommand, delta: float) -> void:
	var sup := ride()
	_was_firing = cmd.fire
	if sup == null:
		return
	var t := Tuning.streaks()
	var tick: float = game.sky_tick(cmd.seen)
	var aim := sup.hold_aim(state.yaw, state.pitch, tick)
	state.yaw = aim.x
	state.pitch = aim.y
	var from := sup.gunner_eye(tick, aim.x, aim.y)
	velocity = (sup.place(tick + 1) - sup.place(tick)) * Support.TICKS
	global_position = from + Vector3.DOWN * eye_height()
	state.on_floor = false
	var aimed := state.aim_amount
	state.aim_amount = move_toward(aimed, 1.0 if cmd.aim else 0.0, delta / GUNNER_AIM_TIME)
	_aim_step = state.aim_amount - aimed
	var wants := cmd.fire and not state.is_bot and sup.gun_live(tick)
	state.spin = move_toward(state.spin, 1.0 if wants else 0.0, delta / maxf(.01, t.gunner_spin_up))
	state.fire_cooldown = maxf(0.0, state.fire_cooldown - delta) if not wants else state.fire_cooldown - delta
	if not wants or state.spin < 1.0:
		state.fire_cooldown = maxf(0.0, state.fire_cooldown)
		return
	while state.fire_cooldown <= Mover.EPS:
		state.fire_cooldown += 1.0 / clampf(t.gunner_rounds_s, 1.0, 120.0)
		_shoot_minigun(sup, from)


func _shoot_minigun(sup: Support, from: Vector3) -> void:
	var t := Tuning.streaks()
	state.shots_fired += 1
	_rng.seed = hash([game.salt, state.id, state.shots_fired])
	var hurt := {}
	var hit := _trace(from, view_basis() * _off_centre(t.gunner_spread_deg) * Vector3.FORWARD, hurt, t.gunner_damage, t.gunner_near_m)
	if not is_blocking_signals():  # or it is being played again, and was seen already
		game.support_fired.emit(sup, from, hit.point, hit.normal, hit.kind)
	for victim: Soldier in hurt:
		game.apply_damage(victim, self, t.gunner_damage, false, "minigun", from)


## Switching guns, grenades and melee. Starting one drops any reload under way.
func _step_action(cmd: PlayerCommand, delta: float) -> void:
	_melee_ask = MELEE_MEMORY if cmd.melee or (weapon.unarmed() and cmd.fire and not _was_firing) else maxf(0.0, _melee_ask - delta)
	var flash := cmd.flash and state.flashes > 0
	var device := _asked_device(cmd)
	var decoy := device == "decoy"
	var special := flash or decoy or cmd.special and state.specials > 0
	var pull := (cmd.grenade or special) and not _had_grenade_down
	var lay := device != "" and not decoy and not _had_grenade_down
	_had_grenade_down = cmd.grenade or cmd.special or cmd.flash or cmd.device or cmd.device_2
	if state.move == PlayerState.Move.LADDER:  # both hands are on it
		_melee_ask = 0.0
		return
	if not state.busy():
		if cmd.help and state.on_floor and game.royale and game.royale.task(self):
			_begin(PlayerState.Act.TEND, game.royale.tend_time(self))
		elif _melee_ask > 0.0:
			_melee_ask = 0.0
			_begin(PlayerState.Act.MELEE, Armory.equipment("melee").time_s)
		elif pull and (special or state.grenades > 0):
			state.special_held = special
			state.decoy_held = decoy and not flash
			state.flash_held = flash
			state.fuse = Shop.fuse(held_kind())
			_begin(PlayerState.Act.COOK, Armory.equipment("frag").pin_s + state.fuse)
		elif lay and game.devices.place_for(self):
			state.laying = device
			_begin(PlayerState.Act.MINE, Devices.rule(device).get("lay_s", MINE_TIME))
		elif cmd.plate and can_fit():
			_begin(PlayerState.Act.PLATE, PLATE_TIME)
		elif cmd.slot != state.slot:
			var up := guns[cmd.slot].draw_time
			if has_specialty("two_rifles"):
				up = SWITCH_TIME[0] * float(Devices.rule("two_rifles").swap)
			_begin(PlayerState.Act.SWITCH, up if up > 0.0 else SWITCH_TIME[cmd.slot])
		return
	var before := state.action_time()
	state.action_left = maxf(0.0, state.action_left - delta)
	var now := state.action_time()
	match state.action:
		PlayerState.Act.SWITCH:
			var at := state.action_total * SWITCH_AT
			if before < at and now >= at:
				_swap()
		PlayerState.Act.COOK:
			var pin: float = Armory.equipment("frag").pin_s
			if now >= pin:
				state.fuse -= delta
				if state.fuse <= 0.0:
					_blow_up_in_hand()
				elif not _keeps_hold(cmd):
					_begin(PlayerState.Act.THROW, Armory.equipment("frag").throw_s)
			return
		PlayerState.Act.THROW:  # the arm swings first; the grenade leaves the hand on the way
			var at: float = Armory.equipment("frag").release_s
			if before < at:
				state.fuse -= delta
				if state.fuse <= 0.0:
					_blow_up_in_hand()
				elif now >= at:
					_throw(view_basis() * Basis(Vector3.RIGHT, THROW_LOFT) * Vector3.FORWARD * Armory.equipment("frag").throw_mps + velocity * .5)
		PlayerState.Act.MELEE:
			var at: float = Armory.equipment("melee").hit_at_s
			if before < at and now >= at:
				_strike()
		PlayerState.Act.PLATE:
			if state.action_left == 0.0:
				state.plates -= 1
				state.armor = minf(Royale.MOST_ARMOR, state.armor + Royale.PLATE)
		PlayerState.Act.TEND:
			if not cmd.help or not game.royale.task(self):
				state.action_left = 0.0
			elif state.action_left == 0.0:
				game.tended(self)
		PlayerState.Act.MINE:
			if state.action_left == 0.0 and game.devices.lay(self):
				state.devices[state.laying] -= 1
	if state.action_left == 0.0:
		state.action = PlayerState.Act.NONE


## Whether the key of the grenade in the hand is still down.
func _keeps_hold(cmd: PlayerCommand) -> bool:
	match held_kind():
		"frag": return cmd.grenade
		"decoy": return cmd.device if device_ids()[0] == "decoy" else cmd.device_2
	return cmd.flash if state.flash_held else cmd.special


## Whether there is a plate to fit by hand, and room for most of it. In Closing Ground they go on by themselves.
func can_fit() -> bool:
	return game.royale == null and state.plates > 0 and Royale.has_room(state)


func _begin(act: PlayerState.Act, time: float) -> void:
	state.action = act
	state.action_total = time
	state.action_left = time
	state.reload_left = 0.0
	_burst_left = 0
	action_started.emit(act)


func _swap() -> void:
	state.slot = 1 - state.slot
	weapon = guns[state.slot]
	var ammo := state.ammo
	var reserve := state.reserve
	state.ammo = state.stowed_ammo
	state.reserve = state.stowed_reserve
	state.stowed_ammo = ammo
	state.stowed_reserve = reserve
	state.fire_cooldown = 0.0
	state.bloom = 0.0
	state.spray = 0
	_click = 0.0


func _spend_grenade() -> void:
	if state.special_held and state.decoy_held:
		state.devices["decoy"] -= 1
	elif state.special_held and state.flash_held:
		state.flashes -= 1
	elif state.special_held:
		state.specials -= 1
	else:
		state.grenades -= 1


func _blow_up_in_hand() -> void:
	_spend_grenade()
	state.action = PlayerState.Act.NONE
	state.action_left = 0.0
	game.go_off(held_kind(), eye() + view_basis() * Vector3(-.2, -.1, -.4), self)


## Whether there is a grenade in the hand, pin out or not.
func holds_grenade() -> bool:
	return state.action == PlayerState.Act.COOK or (state.action == PlayerState.Act.THROW and state.action_time() < Armory.equipment("frag").release_s)


## Whether a grenade with its pin out is still in the hand.
func holds_live_grenade() -> bool:
	var frag := Armory.equipment("frag")
	return (state.action == PlayerState.Act.COOK and state.fuse > 0.0 and state.action_time() >= frag.pin_s) or (state.action == PlayerState.Act.THROW and state.action_time() < frag.release_s)


func _throw(speed: Vector3) -> void:
	_spend_grenade()
	# From the left hand, unless that is inside a wall.
	var from := eye()
	var hand := from + view_basis() * Vector3(-.13, .055, -.50)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, hand, LAYER_WORLD))
	game.throw_grenade(self, (from if hit else hand) + _gone_on(), speed, state.fuse, held_kind())


## Hits the nearest enemy within reach in front.
func _strike() -> void:
	var rule := Armory.equipment("melee")
	var space := get_world_3d().direct_space_state
	var ahead := Basis(Vector3.UP, state.yaw) * Vector3.FORWARD
	var victim: Soldier = null
	var nearest: float = rule.reach_m
	for s: Soldier in game.soldiers:
		if s.state.team == state.team or not s.state.on_foot() or s.state.in_car():  # up there, or behind armour
			continue
		var their: Vector3 = game.where(s, seen_at)[0]
		var to := their - global_position
		var flat := Vector3(to.x, 0, to.z)
		if flat.length() > nearest or absf(to.y) > 1.3 or ahead.dot(flat.normalized()) < cos(deg_to_rad(rule.half_angle_deg)):
			continue
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye(), their + Vector3.UP * s.height() * .7, LAYER_WORLD)).is_empty():
			victim = s
			nearest = flat.length()
	if victim:
		struck.emit(victim.global_position + Vector3.UP * victim.height() * .75 - ahead * RADIUS, -ahead, "body")
		game.apply_damage(victim, self, rule.damage * (.5 if weapon.unarmed() else 1.0), false, "melee")
		return
	var look := view_basis() * Vector3.FORWARD
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye(), eye() + look * 1.3, LAYER_WORLD))
	if hit:
		struck.emit(hit.position, hit.normal, hit.collider.get_meta("surface", "hard"))
	else:
		struck.emit(eye() + look, -look, "none")


func _step_weapon(cmd: PlayerCommand, delta: float) -> void:
	# Time left over from one shot counts towards the next, so the rate is right on average
	# although shots only happen on ticks.
	if state.fire_cooldown > 0.0:
		state.fire_cooldown -= delta
		if state.fire_cooldown < Mover.EPS:
			state.fire_cooldown = minf(state.fire_cooldown, 0.0)
	state.since_shot = minf(state.since_shot + delta, 9.0)
	state.bloom = move_toward(state.bloom, 0.0, delta * Tuning.gunplay().bloom_recover)
	state.mount = move_toward(state.mount, 1.0, delta / Tuning.gunplay().mount_time) if _can_mount() else move_toward(state.mount, 0.0, delta / .15)
	var climbing := state.move == PlayerState.Move.LADDER
	if climbing:
		_burst_left = 0
	state.sprint_lock = weapon.sprint_to_fire if state.sprinting or climbing else Mover.down(state.sprint_lock, delta)

	var clicked := cmd.fire and not _was_firing
	if state.reloading():
		state.reload_left = Mover.down(state.reload_left, delta)
		if not state.reload_loaded and state.reload_total - state.reload_left >= weapon.loaded_at(state.reload_total, state.ammo == 0) - Mover.EPS:
			_load()
		if weapon.loads_singly and clicked and state.ammo > 0:
			state.reload_left = 0.0
		elif state.reload_left <= 0.0:
			state.reload_left = 0.0
			if weapon.loads_singly and state.ammo < weapon.magazine and state.reserve > 0:
				_start_reload(weapon.reload_time)
	elif not state.busy() and not climbing and state.ammo < weapon.magazine and state.reserve > 0 and (cmd.reload or (state.ammo == 0 and state.fire_cooldown <= 0.0 and not state.sprinting)):
		_start_reload(weapon.reload_empty_time if state.ammo == 0 else weapon.reload_time)

	var can_aim := cmd.aim and not climbing and not state.sprinting and not state.reloading() and not state.busy()
	var aimed := state.aim_amount
	state.aim_amount = move_toward(aimed, 1.0 if can_aim else 0.0, delta / weapon.aim_time)
	if absf(state.aim_amount - roundf(state.aim_amount)) < .001:
		state.aim_amount = roundf(state.aim_amount)
	_aim_step = state.aim_amount - aimed

	# A click in a sprint waits for the gun to come up, however short it was.
	_click = state.sprint_lock + CLICK_MEMORY if clicked else maxf(0.0, _click - delta)
	var wants_shot := _click > 0.0 or _burst_left > 0 or (cmd.fire and weapon.fire_mode == "auto")
	if wants_shot and cmd.sprint:  # run, not sprint, until the shooting is over
		state.sprint_wait = Tuning.movement().sprint_resume
	if wants_shot and state.fire_cooldown <= 0.0 and state.sprint_lock == 0.0 and not state.reloading() and not state.busy():
		if state.ammo > 0:
			_click = 0.0
			_shoot()
			if weapon.fire_mode == "burst":
				_burst_left = (_burst_left if _burst_left > 0 else weapon.burst) - 1
				if state.ammo == 0:
					_burst_left = 0
				if _burst_left == 0:
					state.fire_cooldown = weapon.burst_gap
		else:
			_click = 0.0
			if not _was_firing and not weapon.unarmed():
				dry_fired.emit()
	_was_firing = cmd.fire
	if state.fire_cooldown < 0.0:  # not firing on, so there is nothing to make up for
		state.fire_cooldown = 0.0


func _start_reload(time: float) -> void:
	state.reload_total = time
	state.reload_left = time
	state.reload_loaded = false
	reload_started.emit(state.ammo == 0)


## The rounds go into the gun, part-way through the movement.
func _load() -> void:
	state.reload_loaded = true
	var take := mini(1 if weapon.loads_singly else weapon.magazine, mini(weapon.magazine - state.ammo, state.reserve))
	state.ammo += take
	state.reserve -= take


## Whether a click now would fire on the next tick.
func ready_to_shoot() -> bool:
	return (state.on_foot() and state.ammo > 0 and state.fire_cooldown <= 0.0 and state.sprint_lock == 0.0
			and not state.sprinting and not state.reloading() and not state.busy())


## Height of the eye between the last two ticks, as the position on screen is.
func shown_eye_height() -> float:
	return lerpf(_height_before, eye_height(), Engine.get_physics_interpolation_fraction())


## Aim as it stands between ticks, so that zooming is smooth at any frame rate.
func shown_aim() -> float:
	return clampf(state.aim_amount + _aim_step * Engine.get_physics_interpolation_fraction(), 0.0, 1.0)


func _shoot() -> void:
	state.ammo -= 1
	state.shots_fired += 1
	state.fire_cooldown += 60.0 / weapon.rounds_per_minute
	if state.since_shot > Tuning.gunplay().recoil_reset:
		state.spray = 0
	state.since_shot = 0.0

	# The same shot flies the same way on every computer in the match.
	_rng.seed = hash([game.salt, state.id, state.shots_fired])
	var from := _shown_eye
	var middle := view_basis() * _off_centre(current_spread())
	var hits := []
	if weapon.rocket:
		game.launch_rocket(self, from, middle * Vector3.FORWARD)
	var hurt := {}  ## victim -> [damage, headshot], so a shotgun's pellets land as one blow
	for i in 0 if weapon.rocket else weapon.pellets:
		var dir := middle * _off_centre(weapon.pellet_spread) if weapon.pellets > 1 else middle
		hits.append(_trace(from, dir * Vector3.FORWARD, hurt))
	for victim: Soldier in hurt:
		game.apply_damage(victim, self, hurt[victim][0], hurt[victim][1])
	fired.emit(from, hits)

	state.bloom = minf(state.bloom + weapon.bloom_per_shot, Tuning.gunplay().bloom_max_deg)
	var brace := lerpf(lerpf(1.0, 0.75, state.crouch_amount), Tuning.gunplay().prone_recoil, state.prone_amount)
	if state.prone_amount > 0.0:  # a bipod only helps once it stands on the ground
		brace *= lerpf(1.0, weapon.braced_recoil * Tuning.gunplay().mounted_recoil, state.mount)
	elif state.crouch_amount == 1.0 and velocity.length() < 0.2:
		brace *= weapon.braced_recoil
	# The same path every time, give or take a little, so that it can be learnt.
	var kick := weapon.recoil_for(state.spray)
	state.spray += 1
	var stray: float = Tuning.gunplay().recoil_random
	kicked.emit(deg_to_rad(kick.x * _rng.randf_range(1.0 - stray, 1.0 + stray)) * brace,
			-deg_to_rad(kick.y + weapon.recoil_side * _rng.randf_range(-stray, stray)) * brace)


## A random turn within a cone, evenly spread over its area.
func _off_centre(half_angle: float) -> Basis:
	var off := deg_to_rad(half_angle) * sqrt(_rng.randf())
	return Basis(Vector3.BACK, _rng.randf() * TAU) * Basis(Vector3.RIGHT, off)


## Distance along a ray to a ball, or INF if it misses.
static func _meet_ball(from: Vector3, dir: Vector3, middle: Vector3, radius: float) -> float:
	var to := from - middle
	var half := to.dot(dir)
	var under := half * half - to.length_squared() + radius * radius
	var t := -half - sqrt(under) if under >= 0.0 else -1.0
	return t if t >= 0.0 else INF


## Distance along a ray to a body on the ground, whose boots are `lay` away from under its head.
static func _meet_lying(from: Vector3, dir: Vector3, feet: Vector3, lay: Vector3, more := 0.0) -> float:
	var wide := LIE_RADIUS + more
	var a := feet + lay * .2 + Vector3.UP * LIE_RADIUS
	var b := feet + lay + Vector3.UP * LIE_RADIUS
	var best := minf(_meet_ball(from, dir, feet + Vector3.UP * PRONE_EYE, LIE_HEAD + more), minf(_meet_ball(from, dir, a, wide), _meet_ball(from, dir, b, wide)))
	var along := (b - a).normalized()
	var rel := from - a
	var d := dir - along * dir.dot(along)
	var r := rel - along * rel.dot(along)
	var k := d.length_squared()
	if k > 1e-9:
		var half := r.dot(d)
		var under := half * half - k * (r.length_squared() - wide * wide)
		if under >= 0.0:
			var t := (-half - sqrt(under)) / k
			var at := (rel + dir * t).dot(along)
			if t >= 0.0 and at >= 0.0 and at <= a.distance_to(b):
				best = minf(best, t)
	return best


## Distance along a ray to a body, or INF if it misses. An upright one is a capsule;
## `lay` is zero then, and otherwise as lie() gives it. `more` makes it that much wider all round.
## `head` is the middle of the head, which can stick out of the capsule.
static func _meet_body(from: Vector3, dir: Vector3, feet: Vector3, tall: float, lay := Vector3.ZERO, more := 0.0, head := Vector3.INF) -> float:
	var best := _meet_ball(from, dir, head, HEAD + more) if head.is_finite() else INF
	if lay != Vector3.ZERO:
		return minf(best, _meet_lying(from, dir, feet, lay, more))
	var wide := RADIUS + more
	var rel := from - feet
	var low := RADIUS
	var high := tall - RADIUS
	# The straight part.
	var a := dir.x * dir.x + dir.z * dir.z
	if a > 1e-9:
		var half := rel.x * dir.x + rel.z * dir.z
		var under := half * half - a * (rel.x * rel.x + rel.z * rel.z - wide * wide)
		if under >= 0.0:
			var t := (-half - sqrt(under)) / a
			var y := rel.y + dir.y * t
			if t >= 0.0 and y >= low and y <= high:
				best = minf(best, t)
	# The round ends.
	for y: float in [low, high]:
		var to := rel - Vector3(0, y, 0)
		var half := to.dot(dir)
		var under := half * half - to.length_squared() + wide * wide
		if under >= 0.0:
			var t := -half - sqrt(under)
			if t >= 0.0:
				best = minf(best, t)
	return best


## Follows one bullet or pellet; adds what it does to `hurt`. With `flat` it does that much
## damage wherever it hits, instead of what the gun in hand does. A miss by less than `near`
## metres still counts, unless a wall is between.
func _trace(from: Vector3, dir: Vector3, hurt: Dictionary, flat := 0.0, near := 0.0) -> Dictionary:
	var far: float = game.level.eye_reach  # whatever can be seen can be hit
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * far, LAYER_WORLD))
	var reach := from.distance_to(hit.position) if hit else far
	# Bodies are worked out here rather than by the physics engine, because a player
	# elsewhere shoots at where they saw someone, which is a moment ago.
	var victim: Soldier = null
	var feet := Vector3.ZERO
	var tall := 0.0
	var missed := false
	var lay := Vector3.ZERO
	var brow := Vector3.ZERO
	for s: Soldier in game.soldiers:
		if s == self or not s.state.on_foot() or s.sheltered():
			continue
		var was: Array = game.where(s, seen_at)
		var d := _meet_body(from, dir, was[0], was[1], was[2], 0.0, was[3])
		var beside := d == INF
		if beside and near > 0.0 and s.state.team != state.team:
			d = _meet_body(from, dir, was[0], was[1], was[2], near, was[3])
			if d < reach and not game.clear(from, was[0] + (was[2] * .28 + Vector3.UP * LIE_RADIUS if was[2] else Vector3.UP * was[1] * .7)):
				d = INF
		if d < reach:
			reach = d
			victim = s
			missed = beside
			feet = was[0]
			tall = was[1]
			lay = was[2]
			brow = was[3]
	for sup: Support in game.supports:
		if sup.owner.state.team == state.team:
			continue
		var d := sup.meet(from, dir, seen_at if seen_at >= 0.0 else game.now())
		if d < reach:
			game.hurt_support(sup, flat if flat > 0.0 else weapon.damage_at(d), self)
			return {"point": from + dir * d, "normal": -dir, "kind": "air"}
	if game.royale:
		for c: Car in game.royale.cars:
			var d := c.meet(from, dir)
			if d < reach:
				if not state.in_car() or state.car != c.id + 1:  # the roof they stand in only stops it
					game.hurt_car(c, flat if flat > 0.0 else weapon.damage_at(d), self)
				return {"point": from + dir * d, "normal": -dir, "kind": "metal"}
	if victim:
		var at := from + dir * reach
		var core := Vector3(feet.x, clampf(at.y, feet.y + RADIUS, feet.y + tall - RADIUS), feet.z)
		var behind := (at - feet).dot(lay.normalized())  # how far down a lying body
		if lay != Vector3.ZERO:
			core = Geometry3D.get_closest_point_to_segment(at, feet, feet + lay) + Vector3.UP * LIE_RADIUS
		if not missed and at.distance_to(brow) < HEAD + .01:
			core = brow
		if victim.state.team != state.team:
			var head: bool = at.y > feet.y + tall - HEAD_ZONE
			var legs: bool = at.y < feet.y + tall * LEG_ZONE
			if lay != Vector3.ZERO:
				head = at.distance_to(feet + Vector3.UP * PRONE_EYE) < LIE_HEAD + .01
				legs = behind > LIE_HIPS
			if at.distance_to(brow) < HEAD + .01:
				head = true
				legs = false
			var amount := weapon.damage_at(reach)
			amount *= weapon.head_multiplier if head else (weapon.limb_multiplier if legs else 1.0)
			var sum: Array = hurt.get(victim, [0.0, false])
			hurt[victim] = [sum[0] + amount, sum[1] or (head and weapon.pellets == 1)]
		var normal := (at - core).normalized()
		return {"point": core + normal * (LIE_RADIUS if lay else RADIUS) if missed else at, "normal": normal, "kind": "body"}
	if hit.is_empty():
		return {"point": from + dir * far, "normal": -dir, "kind": "none"}
	return {"point": hit.position, "normal": hit.normal, "kind": hit.collider.get_meta("surface", "hard")}


## How much closer things look when fully aimed.
func aim_zoom() -> float:
	return GUNNER_ZOOM if state.move == PlayerState.Move.ABOARD else weapon.aim_zoom()


## True once a magnified scope is up to the eye.
func looks_through_scope() -> bool:
	return weapon.scoped() and state.on_foot() and state.aim_amount > 0.86


## Half angle of the shot cone, in degrees.
func current_spread() -> float:
	var moving := clampf(Vector2(velocity.x, velocity.z).length() / weapon.walk_speed, 0.0, 1.3)
	var t := Tuning.gunplay()
	var hip: float = weapon.hip_spread * (t.hip_still + t.hip_moving * moving) * lerpf(lerpf(1.0, t.hip_crouched, state.crouch_amount), t.hip_prone * lerpf(1.0, t.hip_mounted, state.mount), state.prone_amount) + state.bloom
	if not state.on_floor:
		hip += t.hip_air_deg
	return lerpf(hip, weapon.aim_spread, state.aim_amount)


## Called by the match. Returns true if this killed the soldier. With `only_wounds` they go down instead.
func take_damage(amount: float, from: Vector3, past_armor := false, only_wounds := false) -> bool:
	if not state.alive:
		return false
	if state.armor > 0.0 and not past_armor:
		var held := minf(state.armor, amount)
		state.armor -= held
		amount -= held
		if amount <= 0.0:
			state.since_damage = 0.0
			damaged.emit(held, from)
			flinched.emit()
			return false
	state.health -= amount
	state.since_damage = 0.0
	damaged.emit(amount, from)
	if state.health > 0.0:
		flinched.emit()
		return false
	if only_wounds:
		go_down()
		return false
	state.health = 0.0
	state.alive = false
	state.wounded = false
	state.deaths += 1
	state.reload_left = 0.0
	if holds_live_grenade():
		_throw(Vector3.ZERO)  # a grenade with its pin out falls from the hand
	state.action = PlayerState.Act.NONE
	_collider.set_deferred("disabled", true)
	return true


func can_stand() -> bool:
	return fits(global_position, STAND_HEIGHT, LAYER_WORLD)


## Whether a body this tall has room with its feet there.
func fits(feet: Vector3, tall: float, mask := LAYER_WORLD | LAYER_BOUNDS) -> bool:
	var probe := CapsuleShape3D.new()
	probe.radius = RADIUS - 0.03
	probe.height = tall - 0.1
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = probe
	q.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * (tall / 2 + 0.04))
	q.collision_mask = mask
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func fit_height() -> void:
	_set_height(height())


func _set_height(h: float) -> void:
	_shape.height = h
	_collider.position.y = h / 2


## Everything that decides what this soldier's next tick does, for a computer that is
## guessing ahead of the host to check its guess against, or to start over from.
func save() -> Array:
	var st := state
	var seated := st.move == PlayerState.Move.SEAT  # a guest's place is the car's, so there is nothing to agree on
	return [Vector3.ZERO if seated else st.ride_at if st.rides else global_position, Vector3.ZERO if seated else velocity, st.on_floor, st.crouch_amount, st.sprinting, st.slot, st.ammo, st.reserve,
		st.stowed_ammo, st.stowed_reserve, st.grenades, st.action, st.action_left, st.action_total, st.fuse,
		st.aim_amount, st.reload_left, st.reload_total, st.fire_cooldown, st.sprint_lock, st.bloom, st.shots_fired,
		_was_firing, _click, _burst_left, _melee_ask, _had_grenade_down,
		_had_sprint_down, st.reload_loaded, st.spray, st.since_shot, Vector3.ZERO if seated else st.eye_before, st.sprint_wait, st.specials, st.special_held,
		st.flashes, st.flash_held, st.decoy_held, st.devices.duplicate(), st.laying, st.plates] + st.movement()


const MOVES_AT := 41  ## where the movement begins in what `save` gives


func load_save(d: Array) -> void:
	var st := state
	var before := global_position
	var seated: bool = d[MOVES_AT + PlayerState.MOVEMENT.find("move")] == PlayerState.Move.SEAT
	if not seated:
		velocity = d[1]
		st.velocity = d[1]
		st.eye_before = d[31]
	st.on_floor = d[2]
	st.crouch_amount = d[3]
	st.sprinting = d[4]
	st.slot = d[5]
	st.ammo = d[6]
	st.reserve = d[7]
	st.stowed_ammo = d[8]
	st.stowed_reserve = d[9]
	st.grenades = d[10]
	st.action = d[11]
	st.action_left = d[12]
	st.action_total = d[13]
	st.fuse = d[14]
	st.aim_amount = d[15]
	st.reload_left = d[16]
	st.reload_total = d[17]
	st.fire_cooldown = d[18]
	st.sprint_lock = d[19]
	st.bloom = d[20]
	st.shots_fired = d[21]
	_was_firing = d[22]
	_click = d[23]
	_burst_left = d[24]
	_melee_ask = d[25]
	_had_grenade_down = d[26]
	_had_sprint_down = d[27]
	st.reload_loaded = d[28]
	st.spray = d[29]
	st.since_shot = d[30]
	st.sprint_wait = d[32]
	st.specials = d[33]
	st.special_held = d[34]
	st.flashes = d[35]
	st.flash_held = d[36]
	st.decoy_held = d[37]
	st.devices = d[38].duplicate()
	st.laying = d[39]
	st.plates = d[40]
	var rode := st.rides
	st.load_movement(d.slice(MOVES_AT))
	var rides := st.rides if st.rides >= 0 and st.rides <= game.level.carriers.size() else 0
	st.rides = rode
	_ride_with(rides)
	if not seated:
		global_position = d[0] + (game.level.carriers[st.rides - 1].at(game.sky_tick(-1.0)) if st.rides else Vector3.ZERO)
		st.position = global_position
	var far := before.distance_to(global_position) > 3.0
	weapon = guns[st.slot]
	_set_height(height())
	_collider.disabled = not st.on_foot()
	fit_layers()
	if far:  # into a helicopter or out of it, not a step
		reset_physics_interpolation()


## Whether a saved moment is too far from another to be the same one.
static func differs(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return true
	for i in a.size():
		if a[i] is Vector3:
			if a[i].distance_to(b[i]) > (.02 if i == 0 else .15):
				return true
		elif a[i] is float:
			if absf(a[i] - b[i]) > .01:
				return true
		elif a[i] != b[i]:
			return true
	return false


## Moves someone who is played on another computer.
func place(at: Vector3, alive: bool) -> void:
	if alive != state.alive or global_position.distance_to(at) > 3.0:
		global_position = at
		reset_physics_interpolation()
	global_position = at
	state.position = at
	state.alive = alive
	_collider.disabled = not state.on_foot()
	_set_height(height())
	fit_layers()


## The guns and kit carried, plainly enough to send: [[id, build], [id, build], kit].
func loadout() -> Array:
	return guns.map(func(g: WeaponStats) -> Array: return [g.id, g.build]) + [kit]


## Carries these from the next spawn on. Boosts are only given at the start of a round.
func carry_next(p_loadout: Array) -> void:
	var now := loadout()
	next_weapon = null if p_loadout[0] == now[0] else WeaponStats.from_table(p_loadout[0][0], p_loadout[0][1])
	next_sidearm = null if p_loadout[1] == now[1] else WeaponStats.from_table(p_loadout[1][0], p_loadout[1][1])
	if p_loadout.size() > 2:
		next_kit = game.fair(p_loadout[2]).duplicate()
