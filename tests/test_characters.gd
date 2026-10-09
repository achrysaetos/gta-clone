extends RefCounted
## Skinned characters: the animation state follows what the body is doing,
## planted feet stay planted, and people look different but stable.


func _rig(body: Humanoid) -> HumanoidRig:
	return body.rig


func _ball(rig: HumanoidRig, side: String) -> Vector3:
	var sk: Skeleton3D = rig.find_child("Skeleton3D", true, false)
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("ball_" + side)).origin


## Stands the player at the west end of the main road, facing a long clear run east.
func _start_on_open_road(h: GameHarness) -> void:
	h.player.global_position = Vector3(-30, 0.1, 0)
	h.player.velocity = Vector3.ZERO
	await h.seconds(0.3)


## Horizontal speed of whichever foot is down, as a fraction of body speed,
## sampled while the player runs east.
func _planted_slip(h: GameHarness, sprint: bool, frames: int) -> float:
	await _start_on_open_road(h)
	h.steer(Vector3.RIGHT)
	if sprint:
		h.press("sprint")
	await h.seconds(1.0)
	var rig := _rig(h.player)
	var samples := []
	for i in frames:
		await h.step()
		var l := _ball(rig, "l")
		var r := _ball(rig, "r")
		samples.append({"foot": l if l.y < r.y else r, "side": "l" if l.y < r.y else "r", "body": h.player.global_position})
	h.release_all()
	var floor_y: float = samples.map(func(s): return s["foot"].y).min()
	var slip := 0.0
	var moved := 0.0
	for i in range(1, samples.size()):
		var a: Dictionary = samples[i - 1]
		var b: Dictionary = samples[i]
		if a["side"] != b["side"] or b["foot"].y > floor_y + 0.04:
			continue
		var d: Vector3 = b["foot"] - a["foot"]
		var m: Vector3 = b["body"] - a["body"]
		slip += Vector2(d.x, d.z).length()
		moved += Vector2(m.x, m.z).length()
	return slip / maxf(moved, 0.001)


func test_animation_state_follows_intent(h: GameHarness) -> void:
	var rig := _rig(h.player)
	await _start_on_open_road(h)
	h.check_eq(rig.state(), "idle", "idle at rest")
	h.steer(Vector3.RIGHT)
	await h.seconds(1.0)
	h.check_eq(rig.state(), "run", "running at run speed (%.1f m/s)" % h.player.get_real_velocity().length())
	h.press("sprint")
	await h.seconds(1.0)
	h.check_eq(rig.state(), "sprint", "sprinting when sprint is held")
	h.release_all()
	await h.seconds(1.0)
	h.check_eq(rig.state(), "idle", "back to idle after stopping")
	h.player.sitting = true
	await h.seconds(0.5)
	h.check_eq(rig.state(), "seated", "seated when sitting")
	h.player.sitting = false
	await h.seconds(0.5)
	h.check_eq(rig.state(), "idle", "stands up again")
	var car: Car = Game.entity("car_player")
	h.player.enter_vehicle(car)
	await h.seconds(0.5)
	h.check_eq(rig.state(), "driving", "driving pose in a car")
	h.player.exit_vehicle()
	await h.seconds(0.5)
	h.player.take_damage(500.0, null, h.player.global_position, Vector3.FORWARD)
	await h.seconds(0.5)
	h.check_eq(rig.state(), "dead", "dead when dead")
	h.press("move_forward")
	await h.seconds(0.5)
	h.check_eq(rig.state(), "dead", "a dead body does not get up to run")


func test_aim_and_hit_layers(h: GameHarness) -> void:
	var rig := _rig(h.player)
	h.player.armed = true
	h.aim_at(h.player.global_position + Vector3(0, 0, -10))
	h.press("aim")
	await h.seconds(0.3)
	h.check_eq(rig.tree.get("parameters/aim/blend_amount"), 1.0, "aim pose layered on while aiming armed")
	h.check(rig.gun.is_visible_in_tree(), "pistol in hand")
	h.player.take_damage(5.0, null, h.player.global_position, Vector3.FORWARD)
	await h.step(2)
	h.check(rig.tree.get("parameters/hit/active"), "hit reaction plays when hurt")
	h.release("aim")
	h.player.armed = false
	await h.seconds(0.3)
	h.check_eq(rig.tree.get("parameters/aim/blend_amount"), 0.0, "aim pose off when not aiming")
	h.check(not rig.gun.is_visible_in_tree(), "pistol hidden when unarmed")


func test_planted_feet_do_not_skate(h: GameHarness) -> void:
	var run := await _planted_slip(h, false, 90)
	var sprint := await _planted_slip(h, true, 60)
	h.note("planted-foot slip: run %.0f%%, sprint %.0f%% of body travel" % [run * 100.0, sprint * 100.0])
	h.check(run < 0.2, "running feet stay planted (slip %.0f%%)" % (run * 100.0))
	h.check(sprint < 0.2, "sprinting feet stay planted (slip %.0f%%)" % (sprint * 100.0))


func test_people_look_different_and_stay_that_way(h: GameHarness) -> void:
	var looks := {}
	var distinct := {}
	for body in h.tree.get_nodes_in_group("humanoid"):
		if body.persist_id == "" or body == h.player:
			continue
		var rig: HumanoidRig = body.rig
		h.check_eq(rig.mesh.mesh.get_surface_count(), 1, "%s is one surface" % body.persist_id)
		var params := [rig.body]
		for p in ["skin_color", "shirt_color", "pants_color", "hair_color", "style"]:
			params.append(rig.mesh.get_instance_shader_parameter(p))
		looks[body.persist_id] = params
		if body.persist_id.begins_with("res_"):
			distinct[str(params)] = true
	h.note("%d people, %d distinct resident looks" % [looks.size(), distinct.size()])
	h.check(distinct.size() >= 6, "at least 6 visually distinct residents (%d)" % distinct.size())
	SaveSystem.save("test_looks")
	await SaveSystem.load_slot("test_looks")
	await h.step(2)
	var changed := []
	for id in looks:
		var body: Humanoid = Game.entity(id)
		var params := [body.rig.body]
		for p in ["skin_color", "shirt_color", "pants_color", "hair_color", "style"]:
			params.append(body.rig.mesh.get_instance_shader_parameter(p))
		if str(params) != str(looks[id]):
			changed.append(id)
	h.check(changed.is_empty(), "looks unchanged after save/load %s" % [changed])




func test_poses_close_up(h: GameHarness) -> void:
	if not h.windowed():
		h.note("windowed only: renders the poses and the crowd for review")
		return
	await _start_on_open_road(h)
	h.world.camera.zoom = 6.0
	h.world.camera.snap()
	h.player.armed = true
	h.aim_at(h.player.global_position + Vector3(4, 0, -6))
	h.press("aim")
	await h.seconds(0.6)
	await h.shot("characters_aim_close")
	h.release_all()
	h.aim_at(null)
	h.player.armed = false
	h.steer(Vector3.RIGHT)
	await h.seconds(0.8)
	await h.shot("characters_run_close")
	h.release_all()
	h.player.global_position = Vector3(0, 0.15, 7.55)
	h.player.rotation.y = 0.0
	h.player.sitting = true
	await h.seconds(0.8)
	await h.shot("characters_seated_close")
	h.player.sitting = false
	h.player.enter_vehicle(Game.entity("car_player"))
	h.world.camera.snap()
	await h.seconds(0.8)
	await h.shot("characters_driving_close")
	h.player.exit_vehicle()
	h.world.camera.zoom = 22.0
	h.world.camera.snap()
	await h.seconds(1.0)
	await h.shot("characters_default_zoom")
	h.world.camera.zoom = 34.0
	h.world.camera.snap()
	await h.seconds(0.5)
	var calls := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	h.note("draw calls with the crowd at overview zoom: %d" % calls)
	h.check(calls < 600, "draw calls %d under 600 with the crowd on screen" % calls)
	await h.shot("characters_overview")
	h.player.global_position = Vector3(-4.0, 0.15, 6.0)
	h.world.camera.zoom = 6.0
	h.world.camera.snap()
	var guard: Humanoid = Game.entity("npc_guard")
	guard.global_position = Vector3(-2.5, 0.15, 6.0)
	guard.take_damage(500.0, null, guard.global_position, Vector3.RIGHT)
	await h.seconds(0.15)
	await h.shot("characters_hit_dying_close")
	await h.seconds(2.5)
	await h.shot("characters_dead_close")
