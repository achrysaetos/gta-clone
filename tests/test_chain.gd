extends RefCounted
## The milestone interaction chain, driven entirely through player input:
## steal in the shop -> shopkeeper witnesses and reports -> security responds
## -> escape by car through the street -> lose the pursuit -> the world has
## changed -> save, rebuild and load -> the changes persist.

const SHOP_INSIDE := Vector3(-13.3, 0.05, -12.5)
const HIDEOUT := Vector3(20.0, 0.0, -38.0)
## The escape cuts through the cones at the lot entrance, so it leaves damage to persist.
const CONED_ENTRANCE := Vector3(25.0, 0.0, -32.6)


func test_theft_witness_pursuit_escape_persist(h: GameHarness) -> void:
	var door: Door = Game.entity("door_shop")
	var keeper: Humanoid = Game.entity("npc_shopkeeper")
	var guard: Humanoid = Game.entity("npc_guard")
	var watch: Pickup = Game.entity("pickup_watch_1")
	var law: Law = h.world.law
	var outcomes := []
	Events.player_busted.connect(func(): outcomes.append("busted"))

	h.check(await h.walk_to(door.interact_position() + Vector3(0, 0, 1.0), 8.0), "reached shop door")
	h.check(h.focus() == door, "door is the interaction focus")
	await h.tap("interact")
	await h.seconds(0.6)
	h.check(door.is_open, "door opened by interact")
	h.check(await h.walk_to(Vector3(-13.5, 0, -10.5), 4.0), "walked through doorway")
	h.check(await h.walk_to(SHOP_INSIDE, 8.0), "reached the counter")
	await h.seconds(0.3)
	h.check(h.focus() == watch, "watch is the focus at the counter (got %s)" % str(h.focus()))
	var labels: Array = watch.interact_options(h.player).map(func(o): return o["label"])
	h.check(labels.any(func(l): return l.begins_with("Steal")), "steal offered: %s" % str(labels))
	await h.shot("chain_01_at_counter")

	await h.tap("interact_alt")
	h.check("watch" in h.player.inventory, "watch in inventory after stealing")
	h.check(watch.taken, "watch pickup marked taken")
	await h.seconds(0.4)
	var keeper_brain: NpcBrain = keeper.get_node("Brain")
	h.check(keeper_brain.remembers("saw_theft", "player"), "shopkeeper remembers seeing the theft")
	h.check(h.world.factions.is_hostile("shop", "player"), "shop faction now hostile to player")
	await h.seconds(3.0)
	h.check_eq(law.wanted, 1, "wanted level after report")
	var guard_state: int = guard.get_node("Brain").state
	h.check(guard_state in [NpcBrain.State.RESPOND, NpcBrain.State.PURSUE], "guard responding (state %d)" % guard_state)
	await h.shot("chain_02_reported")

	h.press("sprint")
	h.check(await h.walk_to(Vector3(-13.5, 0, -10.5), 6.0), "back at doorway")
	var car: Car = Game.entity("car_player")
	h.check(await h.walk_to(car.exit_position(), 8.0, 0.8), "reached car")
	h.release("sprint")
	h.check(outcomes.is_empty(), "player reached the car without being arrested")
	h.note("guard %.1f m away when entering the car" % guard.global_position.distance_to(h.player.global_position))
	await h.tap("interact")
	h.check(h.player.vehicle == car, "player is driving")
	var props_before := _broken_props()
	h.check(await h.drive_route([Vector3(28, 0, 2.5), Vector3(31, 0, -6), Vector3(31, 0, -28), CONED_ENTRANCE, HIDEOUT, Vector3(29, 0, -50), Vector3(29, 0, -110)], 60.0), "drove east, through the lot, and far up the cross street")
	await h.shot("chain_03_hideout")
	var escaped := false
	for i in 40:
		await h.seconds(1.0)
		if law.wanted == 0:
			escaped = true
			break
	h.check(escaped, "pursuit lost (wanted %d, guard state %d)" % [law.wanted, guard.get_node("Brain").state])
	h.check(not h.player.dead and h.player.vehicle == car, "player escaped alive in the car")
	var broken := _broken_props()
	h.note("props broken during escape: %s" % str(broken.filter(func(id): return id not in props_before)))
	h.check(broken.size() > props_before.size(), "the escape left the street damaged")
	h.check(Game.world.factions.get_standing("shop", "player") <= Factions.HOSTILE, "the shop holds the theft against the player")

	h.check(SaveSystem.save("test_chain") == OK, "saved")
	var car_pos := car.global_position
	await h.world.rebuild(h.world.world_seed)
	await h.step(5)
	h.check(not (Game.entity("pickup_watch_1") as Pickup).taken, "fresh rebuild restores the watch (control)")
	h.check(await SaveSystem.load_slot("test_chain"), "loaded")
	await h.step(5)
	h.check((Game.entity("pickup_watch_1") as Pickup).taken, "watch still gone after load")
	h.check("watch" in h.player.inventory, "player still carries the watch after load")
	h.check(h.world.factions.is_hostile("shop", "player"), "shop still hostile after load")
	h.check((Game.entity("npc_shopkeeper").get_node("Brain") as NpcBrain).remembers("saw_theft", "player"), "shopkeeper memory persisted")
	h.check_eq(_broken_props(), broken, "broken props persisted")
	h.check(Game.entity("car_player").global_position.distance_to(car_pos) < 0.5, "car position persisted")
	h.check(h.player.vehicle == Game.entity("car_player"), "player back in the car after load")
	await h.shot("chain_04_after_load")


func _broken_props() -> Array:
	var out := []
	for id in Game.entities():
		var e = Game.entity(id)
		if e is Destructible and e.broken:
			out.append(id)
	out.sort()
	return out
