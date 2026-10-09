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
