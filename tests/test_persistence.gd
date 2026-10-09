extends RefCounted


func _key(h: GameHarness, code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	await h.step(2)
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)
	await h.step(2)


func test_quicksave_quickload_keys_round_trip(h: GameHarness) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveSystem.path_for("quick")))
	var hydrant: Destructible = Game.entity("prop_hydrant_7")
	hydrant.smash(h.player, Vector3.FORWARD)
	h.player.money = 77
	h.player.global_position = Vector3(3, 0.15, 7.5)
	await h.step(3)
	await _key(h, KEY_F5)
	h.check(FileAccess.file_exists(SaveSystem.path_for("quick")), "F5 wrote the quicksave")
	h.player.money = 0
	h.player.global_position = Vector3(-20, 0.15, -7)
	await _key(h, KEY_F9)
	await h.seconds(0.5)
	h.check_eq(h.player.money, 77, "money restored by F9")
	h.check(h.player.global_position.distance_to(Vector3(3, 0.15, 7.5)) < 0.3, "position restored (%s)" % str(h.player.global_position))
	h.check((Game.entity("prop_hydrant_7") as Destructible).broken, "burst hydrant persists")


func test_save_is_stable_across_round_trip(h: GameHarness) -> void:
	await h.seconds(1.0)
	var a := SaveSystem.snapshot()
	await h.world.rebuild(h.world.world_seed)
	SaveSystem.apply(a)
	await h.step(1)
	var b := SaveSystem.snapshot()
	for id in a["entities"]:
		var sa: Dictionary = a["entities"][id]
		var sb: Dictionary = b["entities"][id]
		for k in sa:
			if k in ["pos", "basis", "rot"]:
				continue
			h.check(str(sa[k]) == str(sb[k]), "%s.%s survives save->load->save" % [id, k])
	h.check_eq(a["entities"].keys().size(), b["entities"].keys().size(), "same entity set")
