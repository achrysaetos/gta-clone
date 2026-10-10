extends RefCounted
## Guard firefights at 2+ stars: both outcomes are reachable through input.
## A player who stands in the open is WASTED and respawns in control; a player
## who returns fire after being hit downs the guard.

const OPEN_ROAD := Vector3(6.0, 0.05, -1.0)


## Fires into empty sky so the guard witnesses a discharge (2 stars).
func _provoke(h: GameHarness) -> void:
	h.player.global_position = OPEN_ROAD
	await h.step(5)
	h.aim_at(OPEN_ROAD + Vector3(-6, 1.4, -2))
	await h.tap("fire")
	for i in 120:
		await h.step()
		if h.world.law.wanted >= 2:
			break
	h.check_eq(h.world.law.wanted, 2, "discharge witnessed by the guard -> 2 stars")


func test_guard_wastes_idle_player_who_respawns_in_control(h: GameHarness) -> void:
	var guard: Humanoid = Game.entity("npc_guard")
	var hits := []
	Events.damaged.connect(func(t, _a, s, _p): if t == h.player and s == guard: hits.append(Game.sim_time))
	await _provoke(h)
	var t0 := Game.sim_time
	for i in 600:
		await h.step()
		if h.player.dead:
			break
	h.check(h.player.dead, "guard downs a player who does not fight back")
	if hits.size() > 0:
		h.note("first guard hit %.2f s after 2 stars, death at %.2f s, %d hits" % [hits[0] - t0, Game.sim_time - t0, hits.size()])
	h.check(hits.size() > 0 and hits[0] - t0 >= 0.8, "guard gives the player a reaction window before the first hit")
	h.check(h.world.hud._banner.text == "WASTED", "WASTED banner shown")
	await h.shot("firefight_01_wasted")

	await h.seconds(3.5)
	h.check(not h.player.dead, "player respawned")
	h.check_eq(h.player.hp, h.player.max_hp, "hp restored")
	h.check(h.player.global_position.distance_to(h.world.spawn_points["hospital"]) < 1.0, "respawned at the hospital")
	h.check_eq(h.world.law.wanted, 0, "wanted cleared on respawn")
	h.check(h.world.hud._banner.text == "", "banner cleared")
	await h.step(10)
	var before := h.player.global_position
	await h.hold("move_forward", 1.0)
	h.check(h.player.global_position.distance_to(before) > 2.0, "movement input moves the respawned player (%.2f m)" % h.player.global_position.distance_to(before))
	var ammo := h.player.ammo
	h.aim_at(h.player.global_position + Vector3(0, 1.4, 8))
	await h.tap("fire")
	h.check(h.player.ammo < ammo, "respawned player can fire")
	h.check(h.player.collision_layer == Layers.ACTOR, "respawned player is hittable again")
	await h.shot("firefight_02_respawned")


func test_player_who_returns_fire_downs_the_guard(h: GameHarness) -> void:
	var guard: Humanoid = Game.entity("npc_guard")
	var hit := [false]
	Events.damaged.connect(func(t, _a, s, _p): if t == h.player and s == guard: hit[0] = true)
	await _provoke(h)
	for i in 300:
		await h.step()
		if hit[0]:
			break
	h.check(hit[0] and not h.player.dead, "player is hit first and still standing")
	h.press("fire")
	for i in 600:
		h.aim_at(guard.global_position + Vector3.UP * 1.2)
		await h.step()
		if guard.dead or h.player.dead:
			break
	h.release("fire")
	h.note("guard dead=%s, player hp %.0f, wanted %d" % [guard.dead, h.player.hp, h.world.law.wanted])
	h.check(guard.dead, "returning fire downs the guard")
	h.check(not h.player.dead, "a player who answers the first hit survives")
	await h.shot("firefight_03_guard_down")


func test_guard_pulls_a_stopped_driver_out(h: GameHarness) -> void:
	var car: Car = Game.entity("car_player")
	await h.walk_to(car.exit_position(), 10.0, 0.8)
	await h.tap("interact")
	h.check(h.player.vehicle == car, "in the car")
	var guard: Humanoid = Game.entity("npc_guard")
	guard.global_position = car.global_transform * Vector3(-3.5, 0, 0)
	guard.velocity = Vector3.ZERO
	var busted := []
	Events.player_busted.connect(func(): busted.append(true))
	h.make_wanted(1)
	await h.seconds(5.0)
	h.check(not busted.is_empty(), "a guard reaching a stopped car arrests its driver")


## Shots into the shop's side wall from point blank, where nobody walks between.
func _volley(h: GameHarness) -> Array:
	h.player.global_position = Vector3(-14.0, 0.15, -7.6)
	await h.step(5)
	var hits := []
	for i in 6:
		while not h.player.can_fire():
			await h.step()
		var hit: Dictionary = h.player.fire_at(Vector3(-14.0, 1.4, -10.0))
		hits.append(hit.get("position"))
	return hits


func test_the_same_shots_land_in_the_same_places(h: GameHarness) -> void:
	var first := await _volley(h)
	h.check(first.all(func(p): return p != null), "every shot hits the shop wall")
	await h.world.rebuild(h.world.world_seed)
	for i in 7:
		randf()
	var second := await _volley(h)
	h.note("first shot at %s" % first[0])
	h.check(first.any(func(p): return p != first[0]), "the shots spread")
	h.check(first == second, "a rebuilt world fires the same spread whatever else drew random numbers")
