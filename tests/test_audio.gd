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
