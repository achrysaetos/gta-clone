extends RefCounted


func test_q_uses_the_right_healing_item(h: GameHarness) -> void:
	h.player.inventory.assign(["soda", "medkit", "watch"])
	h.player.hp = 96.0
	await h.tap("use_item")
	h.check_eq(h.player.inventory, ["medkit", "watch"] as Array[String], "small wound: the soda is used, the medkit kept")
	h.check_eq(h.player.hp, 100.0, "healed to full")
	h.player.hp = 40.0
	await h.tap("use_item")
	h.check_eq(h.player.inventory, ["watch"] as Array[String], "big wound: the medkit is used")
	h.check_eq(h.player.hp, 90.0, "medkit heals 50")
	await h.tap("use_item")
	h.check_eq(h.player.inventory, ["watch"] as Array[String], "nothing to heal with: inventory unchanged")
	h.check("Gold Watch" in h.world.hud._items.text, "HUD lists carried items")


func test_searching_a_body_is_looting(h: GameHarness) -> void:
	await h.set_hour(4.0)
	var victim: Humanoid = Game.entity("npc_ped_1")
	var witness: Humanoid = Game.entity("npc_ped_2")
	victim.global_position = Vector3(-6, 0.15, 7.5)
	witness.global_position = Vector3(-1.0, 0.15, 7.5)
	witness.rotation.y = PI / 2
	(witness.get_node("Brain") as NpcBrain).routine = []
	victim.money = 25
	victim.inventory.assign(["chips"])
	victim.die(null, false)
	h.player.global_position = Vector3(-4.5, 0.15, 7.5)
	h.player.money = 0
	await h.step(3)
	h.check(h.focus() == victim, "the body is the interaction focus (got %s)" % str(h.focus()))
	var witnessed := []
	Events.crime_witnessed.connect(func(w, c): witnessed.append([w, c["type"]]))
	await h.tap("interact")
	h.check_eq(h.player.money, 25, "took the cash")
	h.check("chips" in h.player.inventory, "took the chips")
	h.check(victim.interact_options(h.player).is_empty(), "an emptied body offers nothing")
	h.check(witnessed.any(func(x): return x[0] == witness and x[1] == "looting"), "the bystander saw the looting")
	SaveSystem.save("test_loot")
	await SaveSystem.load_slot("test_loot")
	var again: Humanoid = Game.entity("npc_ped_1")
	h.check(again.dead and again.money == 0 and again.inventory.is_empty(), "the looted body stays dead and empty after load")
