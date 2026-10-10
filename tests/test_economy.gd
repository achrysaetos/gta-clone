extends RefCounted


func _res(h: GameHarness) -> Array:
	return h.tree.get_nodes_in_group("npc").filter(func(n): return n.persist_id.begins_with("res_"))


func test_lunch_rush_fills_the_till(h: GameHarness) -> void:
	var till0 := h.world.economy.balance("shop")
	var cash0 := 0
	for n in _res(h):
		cash0 += n.money
	await h.set_hour(11.8)
	await h.seconds(0.9 / 24.0 * World.DAY_SECONDS)
	var till1 := h.world.economy.balance("shop")
	var cash1 := 0
	for n in _res(h):
		cash1 += n.money
	h.note("till %d -> %d, residents' cash %d -> %d" % [till0, till1, cash0, cash1])
	h.check(till1 > till0, "residents bought food at lunch")
	h.check(cash1 < cash0 + 35 * 24, "spending came out of residents' pockets")


func test_robbing_the_register_takes_the_till(h: GameHarness) -> void:
	h.world.economy.deposit("shop", 45)
	var till := h.world.economy.balance("shop")
	var cash: Pickup = Game.entity("pickup_cash_1")
	h.check(cash.interact_options(h.player).any(func(o): return o["label"].contains("$%d" % till)), "prompt shows the till amount")
	var before := h.player.money
	cash.interact(h.player, "interact_alt")
	h.check_eq(h.player.money - before, till, "stole the whole till")
	h.check_eq(h.world.economy.balance("shop"), 0, "till emptied")
	SaveSystem.save("test_till")
	await SaveSystem.load_slot("test_till")
	h.check_eq(h.world.economy.balance("shop"), 0, "empty till persists")


func test_hungry_resident_detours_to_the_shop(h: GameHarness) -> void:
	await h.set_hour(15.0)
	var walker: Humanoid = null
	var shop: Vector3 = LevelMicro.data()["places"]["shop"]["pos"]
	for n in _res(h):
		if not n.inside and n.get_node("Brain").schedule[Population.current(n.get_node("Brain").schedule, 15.0)]["do"] == "stroll":
			if walker == null or n.global_position.distance_to(shop) < walker.global_position.distance_to(shop):
				walker = n
	h.check(walker != null, "found a strolling resident")
	if walker == null:
		return
	walker.hunger = 90.0
	walker.money = 20
	var till := h.world.economy.balance("shop")
	for i in 40 * 60:
		await h.step()
		if walker.hunger < 60.0:
			break
	h.note("%s hunger %.0f money %d, till %d -> %d" % [walker.display_name, walker.hunger, walker.money, till, h.world.economy.balance("shop")])
	h.check(walker.hunger < 60.0, "ate within 40 s")
	h.check(h.world.economy.balance("shop") > till, "paid the shop")


func test_no_food_when_every_vendor_is_gone(h: GameHarness) -> void:
	await h.set_hour(15.0)
	for v in h.tree.get_nodes_in_group("vendor"):
		v.die(null, false)
	for n in _res(h):
		n.hunger = 90.0
	var till := h.world.economy.balance("shop")
	await h.seconds(20.0)
	h.check_eq(h.world.economy.balance("shop"), till, "nobody can buy with the shopkeeper dead")
	h.check(_res(h).all(func(n): return n.hunger >= 90.0), "so everyone stays hungry")
