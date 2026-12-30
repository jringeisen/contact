extends Node
## Whether every gun, surface and event has its sound, and how loud each one is.
## Run: godot --headless --path . res://tests/sounds.tscn

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	fails += int(not ok)


func _ready() -> void:
	for gun_id: String in Armory.table().weapons.map(func(row: Dictionary) -> String: return row.id):
		var gun := WeaponStats.from_table(gun_id)
		check(Sfx.VOICES.has(gun_id) and there(Sfx.shot_of(gun)), "%s fires %s" % [gun_id, Sfx.shot_of(gun)])
		for what: String in ["mag_out", "mag_in", "rack", "close"]:
			check(there(Sfx.handling(what, gun)), "   %s: %s" % [what, Sfx.handling(what, gun)])
	# Whatever the code asks for by name.
	var asked := RegEx.create_from_string("(?:play_ui|play_at|_add_sound)\\([^\"\\n]*\"([a-z_0-9]+)\"[,)]")
	var names := {}
	for folder: String in ["res://scripts", "res://scripts/view", "res://scripts/ui"]:
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".gd"):
				for m in asked.search_all(FileAccess.get_file_as_string(folder.path_join(file))):
					names[m.get_string(1)] = true
	for n: String in names:
		if n != "metal":  # a surface, not a sound
			check(there(n), "asked for in the code: " + n)
	for kind: String in ["hard", "metal", "wood", "dirt", "gravel", "water", "body"]:
		check((there("impact_" + kind) or kind == "water") and (kind == "body" or there(Sfx.step_on(kind))), "impacts and steps on " + kind)

	for about: Array in IslandAir.THINGS + IslandAir.STEADY:
		check(there(about[0]) and IslandMotion.new(null).get(about[1]) is Array, "on the island: %s at its %s" % [about[0], about[1]])

	var twice := 0
	for sound: String in Sfx._takes:
		var last := ""
		for i in 50:
			var now := Sfx.take(sound)
			twice += int(now == last and Sfx._takes[sound].size() > 1)
			last = now
	check(twice == 0, "no take is heard twice running")

	# Steps are how an enemy is heard coming, so no surface and no take may give one away.
	var steps: Array[float] = []
	for kind: String in ["hard", "metal", "wood", "dirt", "water", "snow", "grass", "leaves", "gravel", "mud", "sand"]:
		var each: Array[float] = []
		for t: String in Sfx._takes[Sfx.step_on(kind)]:
			each.append(loudness(t))
		steps.append_array(each)
		print("      steps on %s: %.1f to %.1f dB" % [kind, each.min(), each.max()])
	check(steps.max() - steps.min() < 6.0, "all steps are within %.1f dB" % (steps.max() - steps.min()))
	var quiet := loudness("shot_quiet_0")
	for sound: String in Sfx._takes:
		if sound.begins_with("shot_") and sound not in ["shot_quiet", "shot_far"]:
			var each: Array = Sfx._takes[sound].map(loudness)
			check(each.max() - each.min() < 3.0 and each.min() > quiet + 5, "%s: %.1f to %.1f dB, %d takes" % [sound, each.min(), each.max(), each.size()])
	for sound: String in Sfx._streams:
		if peak(sound) > .999:
			check(false, sound + " is clipped")
	print("%d failures" % fails)
	get_tree().quit(int(fails > 0))


func there(sound: String) -> bool:
	return Sfx._streams.has(Sfx.take(sound))


func samples(sound: String) -> PackedVector2Array:
	var s: AudioStreamWAV = Sfx._streams[sound]
	var play := s.instantiate_playback()
	play.start()
	return play.mix_audio(1.0, int(s.get_length() * AudioServer.get_mix_rate()))


## The loudest fifth of a second.
func loudness(sound: String) -> float:
	var x := samples(sound)
	var span := int(AudioServer.get_mix_rate() * .2)
	var sum := 0.0
	var most := 0.0
	for i in x.size():
		sum += x[i].x * x[i].x
		if i >= span:
			sum -= x[i - span].x * x[i - span].x
		most = maxf(most, sum)
	return 10 * log(most / span + 1e-12) / log(10)


func peak(sound: String) -> float:
	var most := 0.0
	for v in samples(sound):
		most = maxf(most, absf(v.x))
	return most
