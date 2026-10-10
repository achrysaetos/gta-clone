extends RefCounted


func _res(h: GameHarness) -> Array:
	return h.tree.get_nodes_in_group("npc").filter(func(n): return n.persist_id.begins_with("res_"))


func test_lunch_rush_fills_the_till(h: GameHarness) -> void:
	var till0 := h.world.economy.balance("shop") + h.world.economy.balance("diner")
	var cash0 := 0
	for n in _res(h):
		cash0 += n.money
	await h.set_hour(11.8)
	await h.seconds(0.9 / 24.0 * World.DAY_SECONDS)
	var till1 := h.world.economy.balance("shop") + h.world.economy.balance("diner")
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
	h.check(h.world.economy.balance("shop") + h.world.economy.balance("diner") > till, "paid for it")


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


func _stroller(h: GameHarness, hour: float, skip: Node = null) -> Humanoid:
	for n in _res(h):
		var brain: NpcBrain = n.get_node("Brain")
		if n != skip and not n.inside and brain.schedule[Population.current(brain.schedule, hour)]["do"] == "stroll":
			return n
	return null


## Backlog 4.4b: the hunger errand buys where it walks, from that vendor.
func test_hungry_resident_pays_the_vendor_where_it_eats(h: GameHarness) -> void:
	await h.set_hour(15.0)
	var walker := _stroller(h, 15.0)
	h.check(walker != null, "found a strolling resident")
	if walker == null:
		return
	walker.global_position = Vector3(-30, LevelMicro.CURB, -7)
	walker.velocity = Vector3.ZERO
	walker.hunger = 90.0
	walker.money = 20
	var diner: Vector3 = LevelMicro.data()["places"]["diner"]["pos"]
	var shop_till := h.world.economy.balance("shop")
	var diner_till := h.world.economy.balance("diner")
	var paid := []
	for i in 40 * 60:
		await h.step()
		if walker.money < 20 and paid.is_empty():
			paid.append(walker.global_position)
		if walker.hunger < 60.0:
			break
	h.note("%s paid at %s; shop %d -> %d, diner %d -> %d" % [walker.display_name, str(paid), shop_till, h.world.economy.balance("shop"), diner_till, h.world.economy.balance("diner")])
	h.check(walker.hunger < 60.0, "ate within 40 s")
	h.check(not paid.is_empty() and paid[0].distance_to(diner) < 3.0, "at the diner, the nearer food place")
	h.check(h.world.economy.balance("diner") == diner_till + 20 - walker.money, "and the diner got the money")


## Backlog 4.4c: a lunch row sends the resident to the food place nearest
## it, and not at all when it cannot get there within the slot.
func test_lunch_goes_to_the_food_place_within_reach(h: GameHarness) -> void:
	await h.set_hour(15.0)
	var places: Dictionary = LevelMicro.data()["places"]
	var near := _stroller(h, 15.0)
	var far := _stroller(h, 15.0, near)
	near.get_node("Brain").schedule = [{"at": 0.0, "do": "stroll", "place": "stroll"}, {"at": 15.1, "do": "shop", "place": "shop"}, {"at": 16.0, "do": "stroll", "place": "stroll"}]
	far.get_node("Brain").schedule = [{"at": 0.0, "do": "stroll", "place": "stroll"}, {"at": 15.1, "do": "shop", "place": "diner"}, {"at": 15.4, "do": "stroll", "place": "stroll"}]
	await h.set_hour(15.06)
	near.global_position = Vector3(-26, LevelMicro.CURB, -7)
	near.hunger = 70.0
	near.money = 20
	far.global_position = Vector3(46, LevelMicro.CURB, -8)
	far.hunger = 30.0
	while h.world.hour() < 15.1:
		await h.step()
	var far_from: float = far.global_position.distance_to(places["diner"]["pos"])
	var visited := ""
	var far_plan := []
	for i in int(0.8 / 24.0 * World.DAY_SECONDS * 60):
		await h.step()
		if i == 30:
			far_plan = [far.get_node("Brain")._meal, far.get_node("Brain")._strolling_instead]
		for p in ["shop", "diner"]:
			if visited == "" and near.global_position.distance_to(places[p]["pos"]) < 1.0:
				visited = p
	var far_to: float = far.global_position.distance_to(places["diner"]["pos"])
	h.note("near resident went to %s, hunger now %.0f; far resident %.1f m -> %.1f m from the diner" % [visited, near.hunger, far_from, far_to])
	h.check_eq(visited, "diner", "the lunch row takes the nearer food place")
	h.check(near.hunger < 70.0, "and the resident eats there")
	h.check_eq(far_plan, ["", true], "a resident too far away for a 0.3 h slot strolls instead of setting off")
