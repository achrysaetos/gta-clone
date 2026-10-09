extends RefCounted


func _bin() -> Destructible:
	for id in Game.entities():
		var e = Game.entity(id)
		if e is Destructible and e.kind == "trash_bin" and e.global_position.distance_to(Vector3(-5.6, 0.12, -8.2)) < 0.5:
			return e
	return null


func _neighbor_box() -> Destructible:
	for id in Game.entities():
		var e = Game.entity(id)
		if e is Destructible and e.kind == "newspaper_box":
			return e
	return null


func test_arson_spreads_burns_out_and_persists(h: GameHarness) -> void:
	var bin := _bin()
	var box := _neighbor_box()
	h.check(bin != null and box != null, "scenario props exist")
	if bin == null or box == null:
		return
	h.player.inventory.append("lighter")
	h.player.global_position = bin.global_position + Vector3(-0.9, 0.05, 0.2)
	await h.step(3)
	h.check(h.focus() == bin, "the bin is the focus")
	var crimes := []
	Events.crime_committed.connect(func(c): crimes.append(c["type"]))
	await h.tap("interact_alt")
	h.check(bin.burning, "the bin is on fire")
	h.check("arson" in crimes, "setting it alight is arson")
	h.player.global_position += Vector3(6, 0, 3)
	var spread_at := -1.0
	for i in 25 * 60:
		await h.step()
		if box.burning and spread_at < 0.0:
			spread_at = i / 60.0
			break
	h.note("fire spread %.1f m to the newspaper box after %.1f s" % [bin.global_position.distance_to(box.global_position), spread_at])
	h.check(spread_at > 0.0, "fire spread to the neighboring newspaper box")
	SaveSystem.save("test_fire")
	await SaveSystem.load_slot("test_fire")
	bin = _bin()
	h.check(bin.burning, "a fire still burns after loading")
	await h.seconds(32.0)
	h.check(bin.broken and not bin.burning, "the bin burned out into wreckage")
	SaveSystem.save("test_fire2")
	await SaveSystem.load_slot("test_fire2")
	h.check(_bin().broken and not _bin().burning, "burnt out state persists")


func test_fire_hurts_and_scares(h: GameHarness) -> void:
	var bin := _bin()
	bin.ignite()
	h.player.global_position = bin.global_position + Vector3(0.7, 0.05, 0)
	var hp0 := h.player.hp
	await h.seconds(2.0)
	h.check(h.player.hp < hp0, "standing in fire hurts (%.0f -> %.0f)" % [hp0, h.player.hp])
	var ped: Humanoid = Game.entity("npc_ped_1")
	ped.global_position = bin.global_position + Vector3(-4, 0, 0)
	await h.seconds(1.0)
	h.check_eq(ped.get_node("Brain").state, NpcBrain.State.FLEE, "a passer-by flees the fire")
