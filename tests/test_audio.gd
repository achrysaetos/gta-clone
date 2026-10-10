extends RefCounted


func test_footsteps_follow_gait(h: GameHarness) -> void:
	var steps := [0]
	h.player.rig.footstep.connect(func(_s): steps[0] += 1)
	await h.seconds(1.0)
	h.check_eq(steps[0], 0, "no footsteps while standing")
	await h.hold("move_forward", 2.0)
	h.note("%d footsteps in 2 s of running" % steps[0])
	h.check(steps[0] >= 4 and steps[0] <= 12, "footstep cadence plausible for running")


func test_ambience_and_wanted_stinger(h: GameHarness) -> void:
	var amb: AudioStreamPlayer = h.world.get_node("Ambience")
	h.check(amb.playing, "city ambience playing")
	var before := Sfx.get_child_count()
	h.world.law.commit(h.player, "theft", h.player.global_position)
	Events.crime_reported.emit(Game.entity("npc_guard"), {"id": 999, "actor": h.player, "actor_id": "player", "stars": 1, "position": h.player.global_position, "type": "theft", "severity": 1.0, "victim_faction": "", "time": 0.0})
	await h.step(1)
	h.check(Sfx.get_child_count() > before, "wanted change played a stinger")


## Streams of `cue` played in the world; `near` limits it to sounds within 1 m of that node.
func _spawned(h: GameHarness, cue: String, near: Node3D = null) -> Array:
	var seen := []
	h.world.child_entered_tree.connect(func(n):
		if n is AudioStreamPlayer3D and Sfx._cue_of_stream.get(n.stream) == cue:
			if near == null or n.position.distance_to(near.global_position) < 1.0:
				seen.append(n.stream))
	return seen


func test_every_cue_plays_on_its_bus(h: GameHarness) -> void:
	for name in Sfx.CUES:
		var row: Dictionary = Sfx.CUES[name]
		h.check(AudioServer.get_bus_index(row["bus"]) >= 0, "%s: bus %s exists" % [name, row["bus"]])
		for at in [null, h.player.global_position]:
			var p: Node = Sfx.play(name, at)
			if not h.check(p != null and p.stream != null, "%s plays (%s)" % [name, "flat" if at == null else "positional"]):
				continue
			h.check_eq(str(p.bus), row["bus"], "%s routed" % name)
			if row.get("loop", false):
				h.check(p.stream is AudioStreamSynchronized or p.stream.loop, "%s loops" % name)
			p.queue_free()
	var master := 0
	var limited := range(AudioServer.get_bus_effect_count(master)).any(func(i): return AudioServer.get_bus_effect(master, i) is AudioEffectHardLimiter)
	h.check(limited, "master bus has a limiter")
	for bus in Sfx.BUSES:
		h.check_eq(AudioServer.get_bus_send(AudioServer.get_bus_index(bus)), StringName(Sfx.BUSES[bus]), "%s sends to %s" % [bus, Sfx.BUSES[bus]])


func test_players_built_by_other_systems_land_on_cue_buses(h: GameHarness) -> void:
	h.check_eq(str(h.world.get_node("Ambience").bus), "Ambience", "world ambience on the Ambience bus")
	var car: Car = Game.entity("car_player")
	var engine := car.find_children("*", "AudioStreamPlayer3D", false, false).filter(func(n): return n.stream == Sfx.stream("engine"))
	h.check(engine.size() == 1 and str(engine[0].bus) == "SFX", "car engine on the SFX bus")
	h.check(Sfx.stream("engine").loop, "engine stream loops")


func test_footsteps_follow_the_ground(h: GameHarness) -> void:
	var steps := _spawned(h, "step", h.player)
	var wood: Array = Sfx._streams["step"]["wood"]
	var concrete: Array = Sfx._streams["step"]["concrete"]
	await h.hold("move_forward", 1.5)
	h.check(steps.size() >= 2 and steps.all(func(s): return s in concrete), "street footsteps sound like concrete (%d)" % steps.size())
	h.player.global_position = Vector3(-12.6, 0.1, -13.6)
	await h.step(5)
	steps.clear()
	h.check_eq(Sfx.surface_at(h.player.global_position), "wood", "shop interior reads as wood")
	h.steer(Vector3.FORWARD)
	await h.seconds(1.0)
	h.release_all()
	h.check(steps.size() >= 2 and steps.all(func(s): return s in wood), "shop footsteps sound like wood (%d)" % steps.size())


func test_ambience_turns_from_day_to_night(h: GameHarness) -> void:
	var city: AudioStreamSynchronized = Sfx.stream("city")
	await h.set_hour(13.0)
	await h.step(2)
	h.check(city.get_sync_stream_volume(0) > city.get_sync_stream_volume(1) + 20.0, "midday: day bed up, night bed down")
	await h.set_hour(2.0)
	await h.step(2)
	h.check(city.get_sync_stream_volume(1) > city.get_sync_stream_volume(0) + 20.0, "2 am: night bed up, day bed down")
	h.check(city.get_sync_stream_volume(2) < -10.0, "crowd murmur thins out at night")


func test_gunfire_near_people_panics_the_crowd(h: GameHarness) -> void:
	var panic := _spawned(h, "crowd_panic")
	Sfx._crowd_t = -INF
	h.aim_at(h.player.global_position + Vector3(0, 0, 8))
	await h.tap("fire")
	await h.step(2)
	h.check_eq(panic.size(), 1, "a gunshot among pedestrians sets off one crowd panic")
	await h.tap("fire")
	h.check_eq(panic.size(), 1, "panic is rate limited")


func test_attached_loop_follows_its_body(h: GameHarness) -> void:
	var car: Car = Game.entity("car_player")
	var siren := Sfx.attach("siren", car)
	await h.step(3)
	h.check(siren.playing and siren.get_parent() == car, "siren loops on the car")
	h.check(siren.stream.loop, "siren stream loops")
	h.check_eq(str(siren.bus), "SFX", "siren on the SFX bus")


func test_tires_skid_only_when_sliding(h: GameHarness) -> void:
	var car: Car = Game.entity("car_player")
	var skid: Array = car.find_children("*", "AudioStreamPlayer3D", false, false).filter(func(n): return n.stream == Sfx.stream("skid"))
	if not h.check_eq(skid.size(), 1, "the car carries a skid loop"):
		return
	car.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-40, 0.5, LevelMicro.LANE))
	h.player.global_position = car.exit_position()
	await h.step(2)
	await h.tap("interact")
	var straight := false
	h.press("move_forward")
	for i in 150:
		await h.step()
		straight = straight or skid[0].playing
	h.note("cruising at %.1f m/s" % car.forward_speed())
	h.check(not straight, "no skid while accelerating in a straight line")
	var turned := false
	h.press("handbrake")
	h.press("move_left")
	for i in 60:
		await h.step()
		turned = turned or skid[0].playing
	h.release_all()
	h.check(turned, "a handbrake turn skids")
	for i in 240:
		await h.step()
	h.check(not skid[0].playing, "the skid stops once the car settles")


func test_music_crossfades_with_the_day_and_the_heat(h: GameHarness) -> void:
	var fade: float = Sfx.CUES["music_day"]["fade"]
	await h.set_hour(13.0)
	await h.seconds(fade + 0.5)
	h.check_eq(Sfx.bed_gain("music_day"), 1.0, "day music at full by noon")
	h.check(Sfx.bed("music_day").playing and str(Sfx.bed("music_day").bus) == "Music", "day music plays on the Music bus")
	h.check(not Sfx.bed("music_chase").playing and not Sfx.bed("music_night").playing, "only one music bed at noon")
	h.make_wanted(1)
	await h.seconds(fade * 0.5)
	var day := Sfx.bed_gain("music_day")
	var chase := Sfx.bed_gain("music_chase")
	h.check(day > 0.1 and day < 0.9 and chase > 0.1 and chase < 0.9, "day and chase overlap mid-fade (%.2f, %.2f)" % [day, chase])
	h.check(Sfx.bed("music_day").playing and Sfx.bed("music_chase").playing, "both beds audible during the crossfade")
	await h.seconds(fade * 0.5 + 0.5)
	h.check_eq(Sfx.bed_gain("music_chase"), 1.0, "chase music takes over while wanted")
	h.check(not Sfx.bed("music_day").playing, "day music stops once faded out")
	h.world.law.clear()
	await h.set_hour(23.0)
	await h.seconds(fade + 0.5)
	h.check_eq(Sfx.bed_gain("music_night"), 1.0, "night music once the heat is off after dark")
	h.check(not Sfx.bed("music_chase").playing, "chase music stops when the case closes")


func test_rain_bed_follows_the_wet_streets(h: GameHarness) -> void:
	var weather: Weather = Game.entity("weather")
	await h.step(2)
	h.check(not Sfx.bed("rain").playing, "no rain sound on a dry day")
	weather.raining = true
	await h.seconds(1.0)
	h.check(Sfx.bed("rain").playing and str(Sfx.bed("rain").bus) == "Ambience", "rain loop plays on the Ambience bus")
	h.check(Sfx.bed("rain").stream.loop, "rain stream loops")
	h.check(absf(Sfx.bed_gain("rain") - weather.wet) < 0.05 and weather.wet > 0.05, "rain swells with the soak (%.2f, wet %.2f)" % [Sfx.bed_gain("rain"), weather.wet])
	weather.raining = false
	weather.wet = 0.0
	await h.step(2)
	h.check(not Sfx.bed("rain").playing, "rain sound stops when the streets are dry")
