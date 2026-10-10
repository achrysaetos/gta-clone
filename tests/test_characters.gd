extends RefCounted
## Skinned characters: the animation state follows what the body is doing,
## planted feet stay planted, and people look different but stable.


func _rig(body: Humanoid) -> HumanoidRig:
	return body.rig


func _bone(rig: HumanoidRig, bone: String) -> Vector3:
	var sk := rig.skeleton
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin


func _ball(rig: HumanoidRig, side: String) -> Vector3:
	return _bone(rig, "ball_" + side)


## A bone's position in the body's frame: -z ahead, +y up.
func _local(body: Humanoid, bone: String) -> Vector3:
	return body.global_transform.affine_inverse() * _bone(body.rig, bone)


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
	h.player.take_damage(5.0, null, h.player.global_position, Vector3.BACK)
	await h.step(2)
	h.check(rig.tree.get("parameters/hit/active"), "chest hit reaction plays when hurt from the front")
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


func test_punch_throws_a_fist(h: GameHarness) -> void:
	await _start_on_open_road(h)
	var reach := func() -> float: return -minf(_local(h.player, "hand_l").z, _local(h.player, "hand_r").z)
	var rest: float = reach.call()
	var best := rest
	var swung := false
	h.tap("melee")
	for i in 30:
		await h.step()
		best = maxf(best, reach.call())
		swung = swung or h.player.rig.tree.get("parameters/punch/active")
	h.check(swung, "the punch plays when the body swings")
	h.note("fist reach ahead of the body: %.2f m at rest, %.2f m at full extension" % [rest, best])
	h.check(best > rest + 0.2, "a fist shoots forward (%.2f -> %.2f m)" % [rest, best])
	await h.seconds(0.6)
	h.check(not h.player.rig.tree.get("parameters/punch/active"), "and the arms come back")


## How far the chest moves over the hips along a blow travelling along `dir`,
## in the body's own frame so the body turning under the knockback does not count.
## Read when the skeleton has applied its modifiers, as rendered.
func _lean_along(h: GameHarness, dir: Vector3) -> float:
	await _start_on_open_road(h)
	await h.seconds(0.5)
	var body := h.player
	var offset := [Vector3.ZERO]
	var read := func(): offset[0] = _local(body, "spine_03") - _local(body, "pelvis")
	body.rig.skeleton.skeleton_updated.connect(read)
	await h.step(2)
	var before: Vector3 = offset[0]
	body.take_damage(1.0, null, body.global_position, dir)
	var most := -1.0
	for i in 15:
		await h.step()
		most = maxf(most, (offset[0] - before).dot(body.global_basis.inverse() * dir))
	body.rig.skeleton.skeleton_updated.disconnect(read)
	await h.seconds(0.5)
	return most


func test_hit_leans_the_way_the_blow_travels(h: GameHarness) -> void:
	var leans := []
	for dir in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var along: float = await _lean_along(h, dir)
		leans.append("%s %.2f" % [dir, along])
		h.check(along > 0.05, "the chest moves with a blow travelling %s (%.2f m)" % [dir, along])
	h.note("chest travel along the blow: %s" % ", ".join(leans))


func test_aim_pitch_follows_the_target(h: GameHarness) -> void:
	await _start_on_open_road(h)
	h.player.armed = true
	h.press("aim")
	var heights := {}
	for name in ["level", "balcony", "street"]:
		var lift: float = {"level": 1.4, "balcony": 8.0, "street": -1.0}[name]
		h.aim_at(h.player.global_position + Vector3(0, lift, -6))
		await h.seconds(0.5)
		heights[name] = _local(h.player, "hand_r").y
	h.release_all()
	h.aim_at(null)
	h.note("gun hand height: level %.2f, balcony %.2f, street %.2f m" % [heights["level"], heights["balcony"], heights["street"]])
	h.check(heights["balcony"] > heights["level"] + 0.2, "aiming at a balcony raises the arms")
	h.check(heights["street"] < heights["level"] - 0.1, "aiming at the street lowers them")


func test_footsteps_land_on_foot_contact(h: GameHarness) -> void:
	await _start_on_open_road(h)
	var rig := h.player.rig
	var events := []
	rig.footstep.connect(func(_s): events.append(true))
	h.steer(Vector3.RIGHT)
	var feet := []
	var steps := []
	for i in 180:
		events.clear()
		await h.step()
		var floor_y := h.player.global_position.y
		feet.append({"l": _bone(rig, "foot_l").y - floor_y, "r": _bone(rig, "foot_r").y - floor_y})
		if not events.is_empty() and i >= 60:
			steps.append(i)
	h.release_all()
	var running := feet.slice(50)
	var low := {"l": running.map(func(f): return f["l"]).min(), "r": running.map(func(f): return f["r"]).min()}
	var off := []
	for i in steps:
		# The foot that lands nearest this tick, and when it touches down.
		var best := 99
		for side in ["l", "r"]:
			for j in range(i - 8, mini(i + 9, feet.size())):
				if feet[j][side] - low[side] <= 0.02 and feet[j - 1][side] - low[side] > 0.02 and absi(j - i) < absi(best):
					best = j - i
		if absi(best) > 3:
			off.append("tick %d: nearest touchdown %+d ticks" % [i, best])
	h.note("%d footsteps in 2 s of running; off by more than 3 ticks: %s" % [steps.size(), off])
	h.check(steps.size() >= 3, "running makes footsteps (%d)" % steps.size())
	h.check(off.is_empty(), "every footstep sounds within 50 ms of a foot touching down")


func test_surrender_then_cuffed(h: GameHarness) -> void:
	var suspect: Humanoid = Game.entity("npc_ped_1")
	var guard: Humanoid = Game.entity("npc_guard")
	suspect.global_position = guard.global_position + Vector3(-7, 0, 0)
	await h.step(2)
	var crime: Dictionary = h.world.law.commit(suspect, "theft", suspect.global_position)
	Events.crime_reported.emit(guard, crime)
	var brain: NpcBrain = suspect.get_node("Brain")
	for i in 20 * 60:
		await h.step()
		if brain.state == NpcBrain.State.SURRENDER:
			break
	h.check_eq(brain.state, NpcBrain.State.SURRENDER, "the suspect gives up as the guard closes in")
	await h.seconds(0.4)
	h.check_eq(suspect.rig.state(), "surrender", "surrender pose")
	var head := _local(suspect, "Head").y
	h.check(_local(suspect, "hand_l").y > head and _local(suspect, "hand_r").y > head, "hands above the head")
	for i in 20 * 60:
		await h.step()
		if suspect.restrained:
			break
	h.check(suspect.restrained, "the guard makes the arrest")
	await h.seconds(0.4)
	h.check_eq(suspect.rig.state(), "cuffed", "cuffed pose while restrained")
	var hips := _local(suspect, "pelvis").z
	h.check(_local(suspect, "hand_l").z > hips and _local(suspect, "hand_r").z > hips, "hands behind the back")
	await h.seconds(NpcBrain.DETAIN_TIME + 0.5)
	h.check_eq(suspect.rig.state_name(), "move", "free to walk once let go")


func test_uniforms_and_builds(h: GameHarness) -> void:
	var uniformed := {"npc_guard": "police", "npc_cook": "cook", "npc_shopkeeper": "shopkeeper"}
	for body in h.tree.get_nodes_in_group("humanoid"):
		if body.persist_id.begins_with("npc_officer"):
			uniformed[body.persist_id] = "police"
	for id in uniformed:
		var row: Dictionary = HumanoidRig.UNIFORMS[uniformed[id]]
		var outfit: Vector4 = Game.entity(id).rig.mesh.get_instance_shader_parameter("outfit")
		h.check_eq(Vector2(outfit.x, outfit.y), Vector2(HumanoidRig.GARMENTS[row["garment"]], HumanoidRig.HATS[row.get("hat", "")]),
			"%s wears the %s uniform" % [id, uniformed[id]])
	var builds := {}
	var outfits := {}
	var residents := 0
	for body in h.tree.get_nodes_in_group("humanoid"):
		if not body.persist_id.begins_with("res_"):
			continue
		residents += 1
		var rig: HumanoidRig = body.rig
		builds[rig.build_name] = builds.get(rig.build_name, 0) + 1
		var style: Vector4 = rig.mesh.get_instance_shader_parameter("style")
		outfits[str([style.y, style.z, rig.mesh.get_instance_shader_parameter("outfit")])] = true
		h.check_eq(rig.skeleton.get_children().filter(func(c): return c is MeshInstance3D).size(), 1, "%s keeps one body mesh" % body.persist_id)
	h.note("%d residents: builds %s, %d outfits" % [residents, builds, outfits.size()])
	h.check(builds.size() == 3, "all three builds walk the streets")
	h.check(builds.get("athletic", 0) * 3 < residents, "most residents have ordinary proportions")
	h.check(outfits.size() >= 5, "residents wear at least five different outfits (%d)" % outfits.size())


func test_weapon_in_hand(h: GameHarness) -> void:
	await _start_on_open_road(h)
	var rig := h.player.rig
	var apart := {}
	for id in ["pistol", "shotgun", "smg", "bat"]:
		h.player.give_weapon(id)
		await h.seconds(0.5)
		h.check(rig.held == id and rig.gun.is_visible_in_tree() and rig.gun.get_child_count() == 1, "the %s is in hand" % id)
		apart[id] = _bone(rig, "hand_l").distance_to(_bone(rig, "hand_r"))
		var forearm := (_bone(rig, "hand_r") - _bone(rig, "lowerarm_r")).normalized()
		var along := (-rig.gun.global_basis.z).normalized().dot(forearm)
		h.check(along > 0.8, "the %s points along the forearm (cos %.2f)" % [id, along])
		if HumanoidRig.HOLDS[id].has("carry"):
			h.check(apart[id] < 0.2, "the %s is held in both hands (%.2f m apart)" % [id, apart[id]])
	h.note("hands apart: %s" % [apart])
	var swung := false
	h.tap("melee")
	for i in 20:
		await h.step()
		swung = swung or rig.tree.get("parameters/punch_hand/current_state") == "Sword_Attack" and rig.tree.get("parameters/punch/active")
	h.check(swung, "the bat swings")
	h.player.select_weapon("fists")
	await h.seconds(0.6)
	h.check(not rig.gun.is_visible_in_tree(), "nothing in hand with bare fists")
	h.check(_bone(rig, "hand_l").distance_to(_bone(rig, "hand_r")) > 0.3, "and the hands come apart")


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


## Stands `people` in a row facing the camera, east of `at`, with their brains paused.
func _line_up(h: GameHarness, people: Array, at: Vector3, gap := 1.2) -> void:
	for i in people.size():
		var p: Humanoid = people[i]
		p.get_node("Brain").process_mode = Node.PROCESS_MODE_DISABLED
		if p.inside:
			p.set_inside(false)
		p.sitting = false
		p.move_dir = Vector3.ZERO
		p.velocity = Vector3.ZERO
		p.global_position = at + Vector3(gap * (i + 1), 0, 0)
		p.rotation.y = 0.0


func test_outfits_and_combat_close_up(h: GameHarness) -> void:
	if not h.windowed():
		h.note("windowed only: renders builds, uniforms, punch, hit, aim pitch, surrender and cuffs")
		return
	await _start_on_open_road(h)
	var at := h.player.global_position
	h.player.rotation.y = 0.0
	var residents := h.tree.get_nodes_in_group("humanoid").filter(func(b): return b.persist_id.begins_with("res_"))
	var row := []
	for sex in ["male", "female"]:
		for b in ["regular", "heavy", "athletic"]:
			var pick: Array = residents.filter(func(r): return r.rig.body == sex and r.rig.build_name == b)
			if not pick.is_empty():
				row.append(pick[0])
	_line_up(h, row, at + Vector3(-4.5, 0, 0))
	h.world.camera.zoom = 7.0
	h.world.camera.snap()
	await h.seconds(0.5)
	h.note("lineup: %s" % [row.map(func(r): return "%s %s %s" % [r.persist_id, r.rig.body, r.rig.build_name])])
	await h.shot("characters2_builds_lineup")

	var uniformed := [Game.entity("npc_guard"), Game.entity("npc_cook"), Game.entity("npc_shopkeeper")]
	_line_up(h, uniformed + row.slice(0, 3), at + Vector3(-4.5, 0, 0))
	await h.seconds(0.4)
	await h.shot("characters2_uniforms_close")
	h.world.camera.zoom = 22.0
	h.world.camera.snap()
	await h.seconds(0.3)
	await h.shot("characters2_uniforms_default_zoom")

	h.world.camera.zoom = 6.0
	h.world.camera.snap()
	for p in uniformed + row:
		p.global_position += Vector3(0, 0, -30)
	h.player.armed = true
	h.press("aim")
	h.aim_at(at + Vector3(3, 8, -4))
	await h.seconds(0.6)
	await h.shot("characters2_aim_up_close")
	h.release_all()
	h.aim_at(null)
	h.player.armed = false
	await h.seconds(0.4)
	h.tap("melee")
	await h.seconds(0.2)
	await h.shot("characters2_punch_close")
	await h.seconds(0.6)
	h.player.take_damage(1.0, null, h.player.global_position, Vector3.RIGHT)
	await h.seconds(0.08)
	await h.shot("characters2_hit_from_left_close")
	await h.seconds(0.6)
	var ped: Humanoid = Game.entity("npc_ped_1")
	_line_up(h, [ped], at + Vector3(-0.2, 0, 0), 1.2)
	ped.get_node("Brain").state = NpcBrain.State.SURRENDER
	h.player.restrained = true
	var cam_fwd := -h.world.camera.get_viewport().get_camera_3d().global_basis.z
	var side := Vector3(cam_fwd.z, 0, -cam_fwd.x).normalized()
	h.player.rotation.y = atan2(-side.x, -side.z)
	ped.rotation.y = atan2(cam_fwd.x, cam_fwd.z)
	h.world.camera.zoom = 4.0
	h.world.camera.snap()
	await h.seconds(0.6)
	h.note("player %s, suspect %s" % [h.player.rig.state(), ped.rig.state()])
	await h.shot("characters2_cuffed_and_surrender_close")
	h.player.restrained = false
	ped.global_position += Vector3(0, 0, -30)
	for id in ["shotgun", "smg", "pistol", "bat"]:
		h.player.give_weapon(id)
		await h.seconds(0.5)
		await h.shot("characters2_hold_" + id)
	h.tap("melee")
	await h.seconds(0.25)
	await h.shot("characters2_hold_bat_swing")


## Walks `body` east for `secs` with its brain paused; returns how far it went and
## how far its left foot swung forward and back relative to the body.
func _lead(h: GameHarness, body: Humanoid, secs: float, shot := "") -> Dictionary:
	body.gait = Humanoid.Gait.WALK
	body.move_dir = Vector3.RIGHT
	h.world.camera.target = body
	h.world.camera.zoom = 4.0
	h.world.camera.snap()
	await h.seconds(0.6)
	var start := body.global_position
	var swing := []
	for i in int(secs * 60):
		await h.step()
		swing.append(_local(body, "ball_l").z)
		if i == 20 and shot != "":
			await h.shot(shot)
	body.move_dir = Vector3.ZERO
	return {"travel": body.global_position.distance_to(start), "swing": swing.max() - swing.min()}


func test_detained_bodies_walk(h: GameHarness) -> void:
	var suspect: Humanoid = Game.entity("npc_ped_1")
	var brain: NpcBrain = suspect.get_node("Brain")
	_line_up(h, [suspect], Vector3(-34, 0.1, 0))
	await h.set_hour(13.0)
	h.world.hud._help_t = 0.0
	await h.step(2)
	suspect.restrained = true
	var led: Dictionary = await _lead(h, suspect, 1.0, "polishA_cuffed_walk")
	var hips := _local(suspect, "pelvis").z
	h.note("cuffed: travelled %.2f m, left foot swing %.2f m" % [led["travel"], led["swing"]])
	h.check_eq(suspect.rig.state(), "cuffed", "cuffed while led")
	h.check(led["travel"] > 1.0, "the cuffed body travels (%.2f m)" % led["travel"])
	h.check(led["swing"] > 0.2, "its legs walk (foot swing %.2f m)" % led["swing"])
	h.check(_local(suspect, "hand_l").z > hips and _local(suspect, "hand_r").z > hips, "hands stay behind the back while walking")
	suspect.restrained = false
	brain.state = NpcBrain.State.SURRENDER
	led = await _lead(h, suspect, 1.0, "polishA_surrender_walk")
	var head := _local(suspect, "Head").y
	h.note("surrendering: travelled %.2f m, left foot swing %.2f m" % [led["travel"], led["swing"]])
	h.check_eq(suspect.rig.state(), "surrender", "surrendering while walking")
	h.check(led["swing"] > 0.2, "its legs walk (foot swing %.2f m)" % led["swing"])
	h.check(_local(suspect, "hand_l").y > head and _local(suspect, "hand_r").y > head, "hands stay raised while walking")



## Gun hand height over the body as rendered, sampled each tick for `ticks`.
func _hand_heights(h: GameHarness, ticks: int) -> Array:
	var rig := h.player.rig
	var heights := []
	var read := func(): heights.append(_local(h.player, "hand_r").y)
	rig.skeleton.skeleton_updated.connect(read)
	await h.step(ticks)
	rig.skeleton.skeleton_updated.disconnect(read)
	return heights


func test_shots_kick_and_reload(h: GameHarness) -> void:
	await _start_on_open_road(h)
	var rig := h.player.rig
	h.player.give_weapon("pistol")
	h.aim_at(h.player.global_position + Vector3(0, 1.4, -8))
	h.press("aim")
	await h.seconds(0.5)
	var rest: float = (await _hand_heights(h, 2)).back()
	var kicks := []
	for i in 3:
		h.tap("fire")
		var lift: float = (await _hand_heights(h, 12)).max() - rest
		kicks.append(snappedf(lift, 0.01))
		await h.seconds(0.3)
	h.note("gun hand lift after each of 3 shots: %s m" % [kicks])
	h.check(kicks.all(func(k): return k > 0.03), "every shot kicks the gun hand up (%s m)" % [kicks])
	h.tap("reload")
	await h.seconds(0.3)
	var low: float = (await _hand_heights(h, 2)).back()
	h.note("gun hand %.2f m high aiming, %.2f m reloading" % [rest, low])
	h.check_eq(rig.state(), "reload", "the reload pose plays while the body reloads")
	h.check(low < rest - 0.15, "the gun comes down to reload (%.2f -> %.2f m)" % [rest, low])
	await h.seconds(Items.weapon("pistol")["reload"] + 0.5)
	h.check(rig.state() != "reload", "and ends with the reload")
	h.release_all()
	h.aim_at(null)


## Aims the player `degrees` to the right of its facing and returns the states the rig passed through.
func _turn_states(h: GameHarness, degrees: float, moving: bool) -> Dictionary:
	await _start_on_open_road(h)
	h.player.rotation.y = 0.0
	h.player.armed = true
	if moving:
		h.steer(Vector3.FORWARD)
	await h.seconds(0.6)
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(degrees))
	h.aim_at(h.player.global_position + ahead * 8.0 + Vector3.UP * 1.4)
	h.press("aim")
	var seen := {}
	var steps := [0]
	var count := func(_s): steps[0] += 1
	h.player.rig.footstep.connect(count)
	for i in 60:
		await h.step()
		seen[h.player.rig.state()] = true
	h.player.rig.footstep.disconnect(count)
	seen["footsteps"] = steps[0]
	h.release_all()
	h.aim_at(null)
	h.player.armed = false
	return seen


func test_turn_in_place(h: GameHarness) -> void:
	var wide: Dictionary = await _turn_states(h, 100.0, false)
	var narrow: Dictionary = await _turn_states(h, 40.0, false)
	var moving: Dictionary = await _turn_states(h, 100.0, true)
	h.note("states: 100 deg at rest %s, 40 deg at rest %s, 100 deg moving %s" % [wide, narrow, moving])
	h.check(wide.has("turn"), "turning 100 degrees at rest steps the feet around")
	h.check(wide["footsteps"] >= 1, "and the feet sound as they step (%d)" % wide["footsteps"])
	h.check(not narrow.has("turn"), "turning 40 degrees at rest does not")
	h.check(not moving.has("turn"), "turning while moving does not")
