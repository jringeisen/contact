class_name WeaponStats
extends Resource
## Every number that defines one gun as it is currently built: the row from the
## weapon table with its attachments and upgrades applied.

const HEARD_FROM := 32.0  ## metres at which bots notice normal gunfire
const HEARD_SUPPRESSED := 10.0  # GUESS
const PING_RADIUS := 40.0  # GUESS

# Share of a reload after which the rounds are in the gun. These are the moments the
# magazine or shell goes home in FirstPersonView._pose_reload and _pose_shells.
const LOADED_AT := .61
const LOADED_AT_EMPTY := .474
const LOADED_AT_SHELL := .62
const LOADED_AT_ROCKET := .70

@export var id := ""
@export var slot := "primary"
@export var display_name := ""
@export var build := {}
@export var fire_mode := "auto"  ## auto, burst, semi (one shot per click) or pump
@export var damage_steps: Array = []  ## [{to_m, damage}], last to_m is null
@export var head_multiplier := 1.4
@export var limb_multiplier := 1.0
@export var rounds_per_minute := 720.0
@export var burst := 1  ## shots per click in burst mode
@export var burst_gap := 0.0  ## seconds between bursts
@export var pellets := 1  ## per shot, each with the damage given above
@export var pellet_spread := 0.0  ## degrees, half angle
@export var loads_singly := false  ## reload times are for one shell, and firing interrupts
@export var draw_time := 0.0  ## seconds to bring it up, or 0 for the usual time
@export var rocket := {}  ## how its rocket flies and goes off; empty for a gun
@export var magazine := 30
@export var reserve := 120
@export var reload_time := 2.1
@export var reload_empty_time := 2.7
@export var aim_time := 0.25
@export var sprint_to_fire := 0.21
@export var walk_speed := 5.0
@export var aim_walk_speed := 2.9
@export var hip_spread := 2.25  ## degrees, half angle
@export var aim_spread := 0.06  ## degrees, half angle
@export var recoil_up := 0.42  ## degrees per shot
@export var recoil_side := 0.16
@export var recoil_pattern: Array = [[1.0, 0.0]]  ## [up, side] for each shot held, as shares of those two; the second half repeats
@export var zoom := 1.0
@export var heard_from := HEARD_FROM
@export var ping_radius := PING_RADIUS  ## metres at which firing shows on the enemy minimap; 0 is never
@export var shows_flash := true
@export var braced_recoil := 1.0  ## recoil multiplier when crouched and still, or lying down with the bipod set
@export var bipod := false  ## has legs to stand on
@export var glint_beyond := INF  ## enemies further than this notice the scope

# GUESS: not in the design table yet, so tuned here by feel.
@export var bloom_per_shot := 0.28  ## degrees added per shot from the hip


static func from_table(p_id: String, p_build := {}) -> WeaponStats:
	var w := WeaponStats.new()
	w.fill(p_id, p_build)
	return w


## Works out every number afresh, so a change to the table reaches a gun already in hand.
func fill(p_id: String, p_build := {}) -> void:
	var w := self
	if p_id == "":  # bare hands
		w.id = ""
		w.display_name = "Unarmed"
		w.fire_mode = "semi"
		w.magazine = 0
		w.reserve = 0
		w.walk_speed = 5.4
		w.sprint_to_fire = .1
		w.zoom = 1.0
		w.ping_radius = 0.0
		return
	var row := Tuning.gun(Armory.weapon(p_id))
	if row.is_empty():
		push_error("No weapon '%s' in %s" % [p_id, Armory.PATH])
		return
	w.damage_steps = []
	w.heard_from = HEARD_FROM
	w.ping_radius = PING_RADIUS
	w.shows_flash = true
	w.bipod = "bipod" in p_build.get("attachments", {}).values()
	w.recoil_pattern = row.get("recoil_pattern", [[1.0, 0.0]])
	var sum := Armory.modifiers(p_build)
	var final := func(key: String) -> float: return row[key] * Armory.scale(sum, key)
	w.id = p_id
	w.slot = row.slot
	w.bloom_per_shot = row.get("bloom_per_shot_deg", w.bloom_per_shot)
	w.build = p_build.duplicate(true)
	w.display_name = row.name
	w.fire_mode = row.fire_mode
	var reach := Armory.scale(sum, "range")
	for s: Dictionary in row.damage_steps:
		w.damage_steps.append({"to_m": null if s.to_m == null else s.to_m * reach, "damage": s.damage})
	w.head_multiplier = row.head_mult
	w.limb_multiplier = row.limb_mult
	w.rounds_per_minute = row.rpm
	w.burst = int(row.get("burst", 1))
	w.burst_gap = row.get("burst_gap_s", 0.0)
	w.pellets = int(row.pellets)
	w.pellet_spread = final.call("pellet_spread_deg")
	w.loads_singly = row.get("reload_style", "") == "per_shell"
	w.draw_time = row.get("draw_s", 0.0)
	w.rocket = row.get("rocket", {})
	w.magazine = int(floorf(final.call("mag") + .5))
	w.reserve = int(row.reserve)
	w.reload_time = row.reload_tactical_s * Armory.scale(sum, "reload")
	w.reload_empty_time = row.reload_empty_s * Armory.scale(sum, "reload")
	w.aim_time = final.call("ads_ms") / 1000.0
	w.sprint_to_fire = final.call("sprint_to_fire_ms") / 1000.0
	w.walk_speed = final.call("move_mps")
	w.aim_walk_speed = final.call("ads_move_mps")
	w.hip_spread = final.call("hip_spread_deg") / 2.0  # GUESS: the table gives the full cone
	w.aim_spread = row.get("ads_spread_deg", .12) / 2.0
	w.recoil_up = final.call("recoil_vertical_deg")
	w.recoil_side = final.call("recoil_horizontal_deg")
	w.zoom = row.default_zoom
	for a: String in p_build.get("attachments", {}).values():
		var part := Armory.attachment(a)
		var special: Dictionary = part.special
		w.zoom = part.get("zoom", w.zoom)
		if special.has("hidden_on_minimap_when_firing"):
			w.heard_from = HEARD_SUPPRESSED
			w.ping_radius = 0.0
		w.heard_from *= 1.0 + special.get("minimap_ping_radius_pct", 0.0) / 100.0
		w.ping_radius *= 1.0 + special.get("minimap_ping_radius_pct", 0.0) / 100.0
		w.shows_flash = w.shows_flash and special.get("muzzle_flash", true) and not special.has("hidden_on_minimap_when_firing")
		w.braced_recoil = special.get("braced_recoil_multiplier", w.braced_recoil)
		w.glint_beyond = special.get("glint_beyond_m", w.glint_beyond)


## Nothing in the hands; see Royale.
func unarmed() -> bool:
	return id == ""


## [up, side] in degrees for the nth shot held down, from 0.
func recoil_for(n: int) -> Vector2:
	var size := recoil_pattern.size()
	var half := size / 2
	var step: Array = recoil_pattern[n if n < size else half + (n - size) % (size - half)]
	return Vector2(step[0] * recoil_up, step[1] * recoil_side)


## Time into a reload at which the rounds count.
func loaded_at(total: float, empty: bool) -> float:
	if rocket:
		return total * LOADED_AT_ROCKET
	return total * (LOADED_AT_SHELL if loads_singly else (LOADED_AT_EMPTY if empty else LOADED_AT))


func damage_at(distance: float) -> float:
	for s: Dictionary in damage_steps:
		if s.to_m == null or distance <= s.to_m:
			return s.damage
	return 0.0


## Magnification of the whole view at full aim.
func aim_zoom() -> float:
	return zoom if scoped() else maxf(1.2, zoom * 1.08)


## Magnified scopes fill the view; other sights are looked through on the gun.
func scoped() -> bool:
	return zoom >= 2.5
