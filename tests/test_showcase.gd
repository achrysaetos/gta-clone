extends RefCounted
## Fixed camera views for visual review. Assertions cover what the shots
## depend on; the PNGs (windowed runs with --shots) are the review artifact.


func test_views(h: GameHarness) -> void:
	h.world.camera.zoom = 34.0
	h.world.camera.snap()
	await h.seconds(0.5)
	await h.shot("view_overview")
	h.world.camera.zoom = 12.0
	h.world.camera.snap()
	await h.seconds(0.3)
	await h.shot("view_closeup_player")
	h.world.camera.rotate_step(1)
	await h.seconds(1.0)
	await h.shot("view_rotated")
	Game.sim_time = (20.5 - World.START_HOUR) / 24.0 * World.DAY_SECONDS
	h.world.camera.zoom = 26.0
	await h.seconds(1.0)
	h.check(h.world.hour() > 20.0, "clock advanced to night")
	var lit := h.tree.get_nodes_in_group("street_light").filter(func(l): return l.get_node("Light").light_energy > 0.0)
	h.check(lit.size() > 0, "street lights on at night (%d)" % lit.size())
	await h.shot("view_night")


func test_combat_feedback(h: GameHarness) -> void:
	var lamp: Destructible = Game.entity("prop_lamp_post_1")
	h.player.global_position = Vector3(2.0, 0.15, -7.5)
	await h.step(5)
	h.aim_at(lamp.global_position + Vector3.UP * 1.2)
	h.press("fire")
	for i in 90:
		await h.step()
		if lamp.broken:
			break
	await h.shot("view_combat")
	h.release("fire")
	h.check(lamp.broken, "sustained fire breaks a lamp post")
	h.check(h.player.ammo < Humanoid.GUN["mag"], "shots consumed ammo (%d left)" % h.player.ammo)
	await h.seconds(1.0)
	h.check_eq(h.world.law.wanted, 2, "gunfire witnessed and reported -> 2 stars")


func test_buildings_never_hide_the_player(h: GameHarness) -> void:
	h.player.global_position = Vector3(-4.0, 0.15, -7.5)
	h.world.camera.rotate_step(1)
	await h.seconds(1.0)
	var to_cam := h.world.camera.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(h.player.global_position + Vector3.UP, h.player.global_position + Vector3.UP + to_cam * 80.0, Layers.WORLD)
	var hit := h.world.get_world_3d().direct_space_state.intersect_ray(q)
	h.check(not hit.is_empty(), "scenario: a building does stand between camera and player")
	if hit:
		h.check(not h.world._occluder_root(hit.collider).visible, "that building is hidden")
	await h.shot("view_occluded_player")


func test_engaged_guard_is_never_hidden(h: GameHarness) -> void:
	var guard: Humanoid = Game.entity("npc_guard")
	h.player.global_position = Vector3(-6.0, 0.15, -7.0)
	guard.global_position = Vector3(8.0, 0.15, 9.0)
	h.make_wanted(1)
	await h.step(3)
	var to_cam := h.world.camera.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(guard.global_position + Vector3.UP, guard.global_position + Vector3.UP + to_cam * 80.0, Layers.WORLD)
	var hit := h.world.get_world_3d().direct_space_state.intersect_ray(q)
	h.check(not hit.is_empty(), "scenario: a building stands between camera and guard")
	h.check(guard.get_node("Brain").engaged(), "guard is engaged")
	if hit:
		h.check(not h.world._occluder_root(hit.collider).visible, "the building hiding the engaged guard is hidden")


func test_midday_street_life(h: GameHarness) -> void:
	await h.set_hour(12.7)
	h.world.camera.zoom = 30.0
	h.player.global_position = Vector3(-4, 0.15, 7.5)
	h.world.camera.snap()
	await h.seconds(6.0)
	var out := h.tree.get_nodes_in_group("npc").filter(func(n): return not n.inside and not n.dead).size()
	h.note("%d NPCs outdoors at %.1f h" % [out, h.world.hour()])
	h.check(out >= 10, "the street is populated at midday")
	await h.shot("view_midday_street")


func test_fire_at_dusk(h: GameHarness) -> void:
	await h.set_hour(19.6)
	for id in Game.entities():
		var e = Game.entity(id)
		if e is Destructible and e.kind == "trash_bin" and e.global_position.distance_to(Vector3(-5.6, 0.12, -8.2)) < 0.5:
			e.ignite()
	h.player.global_position = Vector3(-2, 0.15, -6.5)
	h.world.camera.zoom = 16.0
	h.world.camera.snap()
	await h.seconds(5.0)
	await h.shot("view_fire_dusk")
