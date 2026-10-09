extends RefCounted
## Civilians learn about crimes by seeing them or being told.


func _stage(h: GameHarness) -> Array:
	await h.set_hour(4.0)
	var a: Humanoid = Game.entity("npc_ped_1")
	var b: Humanoid = Game.entity("npc_ped_2")
	for n in [a, b]:
		(n.get_node("Brain") as NpcBrain).routine = []
		n.velocity = Vector3.ZERO
		n.move_dir = Vector3.ZERO
	a.global_position = Vector3(-6, 0.15, 7.5)
	b.global_position = Vector3(30, 0.15, 7.5)
	h.player.global_position = Vector3(-3.5, 0.15, 7.5)
	await h.step(3)
	h.world.law.commit(h.player, "assault", h.player.global_position, "civilian")
	await h.step(2)
	return [a, b]


func test_only_witnesses_know_at_first(h: GameHarness) -> void:
	var pair := await _stage(h)
	var a: NpcBrain = pair[0].get_node("Brain")
	var b: NpcBrain = pair[1].get_node("Brain")
	h.check(a.hostile_to("player"), "the witness turned against the player")
	h.check(not b.hostile_to("player"), "someone across town has no idea yet")
	h.check_eq(h.world.factions.get_standing("civilian", "player"), 0.0, "civilians do not share a hive mind")


func test_word_spreads_when_neighbors_meet(h: GameHarness) -> void:
	var pair := await _stage(h)
	var a: Humanoid = pair[0]
	var b: Humanoid = pair[1]
	h.player.global_position = Vector3(-40, 0.15, -30)
	await h.seconds(9.0)
	h.check_eq(a.get_node("Brain").state, NpcBrain.State.ROUTINE, "the witness calmed down")
	b.global_position = a.global_position + Vector3(1.5, 0, 0)
	b.velocity = Vector3.ZERO
	await h.seconds(1.0)
	var bb: NpcBrain = b.get_node("Brain")
	h.check(bb.memory.any(func(m): return m["kind"] == "heard_assault" and m["subject"] == "player"), "the neighbor heard about the assault")
	h.check_eq(bb.opinions.get("player", 0.0), -30.0, "hearsay carries half the grievance (assault: 2 x 30 x 0.5)")
	SaveSystem.save("test_rumor")
	await SaveSystem.load_slot("test_rumor")
	var again: NpcBrain = Game.entity("npc_ped_2").get_node("Brain")
	h.check_eq(again.opinions.get("player", 0.0), -30.0, "opinions persist")


func test_rumors_fade_with_each_retelling(h: GameHarness) -> void:
	var pair := await _stage(h)
	var a: NpcBrain = pair[0].get_node("Brain")
	var b: NpcBrain = pair[1].get_node("Brain")
	var told: Dictionary = a.memory.filter(func(m): return m["subject"] == "player")[0]
	h.check(b.hear(told, a), "first retelling lands")
	var second: Dictionary = b.memory[-1]
	var c: NpcBrain = Game.entity("res_00").get_node("Brain")
	c.hear(second, b)
	var heard_c: Array = c.memory.filter(func(m): return m["subject"] == "player")
	h.check(heard_c.size() == 1 and is_equal_approx(heard_c[0]["strength"], 0.25), "third-hand story is a quarter as strong")
	h.check(not b.hear(told, a), "nobody hears the same story twice")
