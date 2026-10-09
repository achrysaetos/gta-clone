extends RefCounted


func test_world_boots_with_core_entities(h: GameHarness) -> void:
	h.check(h.player != null, "player spawned")
	for id in ["player", "law", "factions", "car_player", "door_shop", "npc_shopkeeper", "npc_guard", "pickup_watch_1"]:
		h.check(Game.entity(id) != null, "entity %s registered" % id)
	var nm: NavigationMesh = h.world.nav.navigation_mesh
	h.check(nm.get_polygon_count() > 20, "navmesh baked (%d polys)" % nm.get_polygon_count())


func test_player_moves_with_input(h: GameHarness) -> void:
	var start := h.player.global_position
	await h.hold("move_forward", 1.0)
	var moved := h.player.global_position.distance_to(start)
	h.check(moved > 3.0, "player moved %.2f m in 1 s of forward input" % moved)
	h.note("moved %.2f m" % moved)


func test_player_steps_up_curb_from_road(h: GameHarness) -> void:
	h.player.global_position = Vector3(-20, 0.05, -3.0)
	await h.step(5)
	for i in 120:
		h.steer(Vector3.FORWARD)
		await h.step()
	h.release_all()
	h.check(h.player.global_position.z < -6.0, "walked from road onto north sidewalk (z=%.2f)" % h.player.global_position.z)
	h.check(h.player.global_position.y > 0.1, "standing on the raised sidewalk (y=%.2f)" % h.player.global_position.y)


func test_player_can_leave_hostile_shop(h: GameHarness) -> void:
	var door: Door = Game.entity("door_shop")
	h.world.factions.adjust("shop", "player", -100.0)
	h.player.global_position = Vector3(-13.5, 0.1, -11.0)
	await h.step(5)
	h.check(not door.locked_for(h.player), "door not locked from inside")
	h.player.global_position = Vector3(-13.5, 0.15, -7.5)
	await h.step(5)
	h.check(door.locked_for(h.player), "door locked against hostile player outside")


func test_navmesh_routes_around_props(h: GameHarness) -> void:
	var box: Destructible = Game.entity("prop_newspaper_box_11")
	if not h.check(box != null, "newspaper box entity exists"):
		return
	var p: Vector3 = box.global_position
	var map := h.world.get_world_3d().navigation_map
	var path := NavigationServer3D.map_get_path(map, p + Vector3(3, 0, 0), p + Vector3(-3, 0, 0), true)
	var through := false
	for i in path.size() - 1:
		for t in 10:
			var q: Vector3 = path[i].lerp(path[i + 1], t / 10.0)
			through = through or Vector2(q.x - p.x, q.z - p.z).length() < 0.3
	h.check(not through, "a path past the newspaper box does not go through it")
