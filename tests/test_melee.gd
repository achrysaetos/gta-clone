extends RefCounted
## Fists and the weight of a hit: a punch hurts, staggers and knocks back,
## the law calls it a brawl (not an armed assault), and bystanders who see it
## run and report it.

const SPOT := Vector3(0, LevelMicro.CURB, 7.5)


## Puts the player 1 m from a standing pedestrian, facing them.
func _square_off(h: GameHarness) -> Humanoid:
	await h.set_hour(4.0)
	var ped: Humanoid = Game.entity("npc_ped_2")
	(ped.get_node("Brain") as NpcBrain).routine = []
	ped.global_position = SPOT
	ped.velocity = Vector3.ZERO
	ped.move_dir = Vector3.ZERO
	h.player.global_position = SPOT + Vector3(-1.0, 0, 0)
	h.player.rotation.y = -PI / 2
	h.player.velocity = Vector3.ZERO
	h.world.camera.target = h.player
	h.world.camera.snap()
	await h.step(3)
	return ped


func test_punch_hurts_knocks_back_and_is_a_brawl(h: GameHarness) -> void:
	var ped := await _square_off(h)
	var crimes := []
	Events.crime_committed.connect(func(c): if c["actor"] == h.player: crimes.append(c["type"]))
	var flinches := []
	ped.hurt.connect(func(_a, _d, kind): flinches.append(kind))
	var from := ped.global_position
	await h.tap("melee")
	await h.step(2)
	await h.shot("melee_01_punch")
	await h.step(10)
	h.note("ped hp %.0f, knocked %.2f m, crimes %s" % [ped.hp, ped.global_position.distance_to(from), str(crimes)])
	h.check(ped.hp < ped.max_hp, "the punch hurt (hp %.0f)" % ped.hp)
	h.check_eq(flinches, ["melee"], "the body reported one melee hit for the rig to play")
	h.check(ped.global_position.distance_to(from) > 0.3, "and knocked them back (%.2f m)" % ped.global_position.distance_to(from))
	h.check("brawl" in crimes and not "assault" in crimes, "a punch is a brawl, not an assault (%s)" % str(crimes))


func test_unarmed_fire_throws_a_punch(h: GameHarness) -> void:
	var ped := await _square_off(h)
	h.player.armed = false
	await h.tap("fire")
	h.check(ped.hp < ped.max_hp, "with no gun, fire punches (hp %.0f)" % ped.hp)


func test_punch_misses_someone_behind(h: GameHarness) -> void:
	var ped := await _square_off(h)
	h.player.rotation.y = PI / 2
	await h.step(2)
	await h.tap("melee")
	h.check_eq(ped.hp, ped.max_hp, "a punch thrown the other way does not land")


func test_bystander_flees_and_reports_a_brawl(h: GameHarness) -> void:
	var ped := await _square_off(h)
	var witness: Humanoid = Game.entity("npc_ped_1")
	(witness.get_node("Brain") as NpcBrain).routine = []
	witness.global_position = SPOT + Vector3(6.0, 0, 0)
	witness.velocity = Vector3.ZERO
	witness.move_dir = Vector3.ZERO
	witness.rotation.y = PI / 2
	await h.step(3)
	var reported := []
	Events.crime_reported.connect(func(r, c): if r == witness: reported.append(c["type"]))
	var levels := []
	Events.wanted_changed.connect(func(l): levels.append(l))
	var start := witness.global_position.distance_to(ped.global_position)
	await h.tap("melee")
	await h.seconds(1.5)
	var fled := witness.global_position.distance_to(ped.global_position) - start
	await h.seconds(6.0)
	h.note("witness ran %.1f m, reported %s, wanted levels %s" % [fled, str(reported), str(levels)])
	h.check(fled > 2.0, "the bystander ran from the fight (%.1f m)" % fled)
	h.check("brawl" in reported, "and reported the brawl (%s)" % str(reported))
	h.check_eq(levels.max(), 1, "a brawl is one star, never two")


func test_gunshot_leaves_blood_and_shakes_the_camera_of_the_hit_player(h: GameHarness) -> void:
	var ped := await _square_off(h)
	var before := h.tree.get_nodes_in_group("blood_decal").size()
	h.aim_at(ped.global_position + Vector3.UP * 1.2)
	await h.tap("fire")
	await h.step(2)
	h.check(ped.hp < ped.max_hp, "the shot hit")
	h.check_eq(h.tree.get_nodes_in_group("blood_decal").size(), before + 1, "and left one blood stain")
	h.world.camera._trauma = 0.0
	h.player.take_damage(34.0, ped, h.player.global_position + Vector3.UP, Vector3.FORWARD)
	h.check(h.world.camera._trauma >= Humanoid.SHAKE["hurt_min"], "being shot shakes the player's camera (%.2f)" % h.world.camera._trauma)
	await h.step(6)
	await h.shot("melee_02_blood")


func test_a_hit_staggers_a_running_player(h: GameHarness) -> void:
	await h.set_hour(4.0)
	h.player.global_position = SPOT
	h.press("move_forward")
	await h.seconds(1.0)
	var running := Vector2(h.player.velocity.x, h.player.velocity.z).length()
	h.player.take_damage(10.0, null, h.player.global_position, Vector3.UP)
	await h.step(8)
	var staggered := Vector2(h.player.velocity.x, h.player.velocity.z).length()
	h.release("move_forward")
	h.check(staggered < running * 0.6, "a hit slows a running body for a moment (%.1f -> %.1f m/s)" % [running, staggered])


## Close-up captures of each hit surface the frame after the shot. Headless,
## it still checks that the shot at the pedestrian landed.
func test_hit_effects_closeup(h: GameHarness) -> void:
	var ped := await _square_off(h)
	var car: Car = Game.entity("car_player")
	h.player.global_position = car.global_position + Vector3(0, 0, 4.5)
	h.player.global_position.y = LevelMicro.CURB
	ped.global_position = h.player.global_position + Vector3(-4.0, 0, 0.5)
	for n in h.tree.get_nodes_in_group("npc"):
		n.get_node("Brain").process_mode = Node.PROCESS_MODE_DISABLED
	h.world.camera.zoom = IsoCamera.ZOOM_MIN
	h.world.camera.snap()
	await h.step(3)
	var targets := {"metal": car.global_position + Vector3.UP * 0.8, "flesh": ped.global_position + Vector3.UP * 1.2, "stone": _nearest_wall(h)}
	for surface in targets:
		h.aim_at(targets[surface])
		await h.step(8)
		var hp := ped.hp
		h.press("fire")
		await h.step(1)
		await h.shot("fx_%s" % surface)
		h.release("fire")
		await h.step(20)
		if surface == "flesh":
			h.check(ped.hp < hp, "the shot at the pedestrian hit")


func _nearest_wall(h: GameHarness) -> Vector3:
	var eye := h.player.global_position + Vector3.UP * Humanoid.MUZZLE_HEIGHT
	var best := eye + Vector3(-10, 0, 0)
	for i in 16:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0)
		var q := PhysicsRayQueryParameters3D.create(eye, eye + dir * 15.0, Layers.WORLD)
		var hit := h.player.get_world_3d().direct_space_state.intersect_ray(q)
		if hit and hit.position.distance_to(eye) < best.distance_to(eye):
			best = hit.position
	return best
