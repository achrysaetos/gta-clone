extends RefCounted
## Car fires (backlog 3.4): a wreck burns, explodes, spreads fire and scars the street.


const BIN_AT := Vector3(9, 0.12, 6.2)


func _bin() -> Destructible:
	for id in Game.entities():
		var e = Game.entity(id)
		if e is Destructible and e.kind == "trash_bin" and e.global_position.distance_to(BIN_AT) < 0.5:
			return e
	return null


func _park(car: Car, at: Vector3) -> void:
	car.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2), at)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO


func _shader_flames(flames: Node3D) -> bool:
	var tongues := flames.get_node_or_null("Tongues") as CPUParticles3D
	return tongues != null and ((tongues.mesh as PrimitiveMesh).material as ShaderMaterial).shader == Fx.FIRE_SHADER and flames.has_node("Smoke")


func _flame_share(h: GameHarness, point: Vector3, half := 60) -> float:
	await h.tree.process_frame
	await RenderingServer.frame_post_draw
	var img := h.tree.root.get_texture().get_image()
	var c := Vector2i(h.world.camera.unproject_position(point))
	var hot := 0
	for y in range(c.y - half * 2, c.y + half / 2):
		for x in range(c.x - half, c.x + half):
			var p := img.get_pixel(clampi(x, 0, img.get_width() - 1), clampi(y, 0, img.get_height() - 1))
			if p.r > 0.75 and p.g > 0.2 and p.g < 0.8 and p.b < 0.35:
				hot += 1
	return hot / float(half * 2 * half * 5 / 2)


func test_shot_up_car_burns_explodes_and_ignites_a_bin(h: GameHarness) -> void:
	var car: Car = Game.entity("car_civ_1")
	var neighbor: Car = Game.entity("car_player")
	var bin := _bin()
	_park(car, Vector3(9, 0.5, 3.4))
	_park(neighbor, Vector3(3.5, 0.5, 3.4))
	h.player.global_position = Vector3(9, 0.15, -7.5)
	await h.set_hour(19.2)
	var blasts := []
	var witnessed := []
	var heard := []
	Events.exploded.connect(func(v, at, cause): blasts.append([v, at, cause, Game.sim_time]))
	Events.crime_witnessed.connect(func(w, c): if c["type"] == "arson": witnessed.append(w))
	Events.noise.connect(func(_at, _r, kind, _s): if kind == "explosion": heard.append(kind))
	await h.step(5)
	h.aim_at(car.global_position + Vector3.UP * 0.8)
	h.press("fire")
	var wrecked_at := -1.0
	for i in 8 * 60:
		await h.step()
		if car.disabled():
			wrecked_at = Game.sim_time
			break
	h.release("fire")
	h.check(wrecked_at > 0.0, "sustained fire wrecks the car (health %.0f)" % car.health)
	if wrecked_at < 0.0:
		return
	h.check(car.fire.burning(), "a wreck catches fire")
	h.player.global_position = Vector3(9, 0.15, -14.0)
	h.world.camera.target = car
	h.world.camera.zoom = 18.0
	h.world.camera.yaw = 225.0
	h.world.camera.snap()
	while car.fire.time < CarFire.FUSE - 0.1:
		await h.step()
	h.check(blasts.is_empty(), "the fire burns a while before the tank goes")
	var ped: Humanoid = Game.entity("npc_ped_1")
	(ped.get_node("Brain") as NpcBrain).routine = []
	ped.global_position = car.global_position + Vector3(-1.0, -0.35, -4.5)
	ped.velocity = Vector3.ZERO
	ped.move_dir = Vector3.ZERO
	var ped_from := ped.global_position
	var hp0 := ped.hp
	var neighbor_hp := neighbor.health
	h.check(_shader_flames(car.fire._flames), "the wreck burns with shader flame tongues, not additive puffs")
	if h.windowed():
		var share := await _flame_share(h, car.global_position + Vector3.UP)
		h.note("flame share over the wreck: %.3f" % share)
		h.check(share > 0.08, "the burning wreck reads orange (%.3f)" % share)
	await h.shot("car_fire_01_burning")
	for i in 120:
		await h.step()
		if not blasts.is_empty():
			break
	h.check_eq(blasts.size(), 1, "the wreck explodes once")
	if blasts.is_empty():
		return
	await h.step(6)
	await h.shot("car_fire_02_blast")
	h.note("exploded %.1f s after the wreck" % (blasts[0][3] - wrecked_at))
	h.check(absf(blasts[0][3] - wrecked_at - CarFire.FUSE) < 0.2, "explosion comes FUSE seconds after the wreck")
	h.check(blasts[0][2] == h.player, "the explosion is pinned on whoever wrecked the car")
	h.check(not heard.is_empty(), "the blast is a noise the world can hear")
	await h.step(14)
	h.check(ped.hp < hp0, "the blast hurts a bystander (%.0f -> %.0f)" % [hp0, ped.hp])
	h.check(ped.global_position.distance_to(car.global_position) > ped_from.distance_to(car.global_position), "and throws them back")
	h.check(neighbor.health < neighbor_hp, "a car 5.5 m away is damaged (%.0f -> %.0f)" % [neighbor_hp, neighbor.health])
	h.check(not car.has_part("BumperFront") and not car.has_part("BumperRear"), "the blast strips the bumpers")
	h.check(car.fire._scorch != null and car.fire._scorch.is_inside_tree(), "a scorch mark is left on the road")
	for i in 6 * 60:
		await h.step()
		if bin.burning:
			break
	h.check(bin.burning, "the fire spreads to the trash bin 2.8 m away")
	h.check(not witnessed.is_empty(), "someone witnessed the arson")
	await h.seconds(2.0)
	await h.shot("car_fire_03_aftermath")
	SaveSystem.save("test_car_fire")
	await SaveSystem.load_slot("test_car_fire")
	car = Game.entity("car_civ_1")
	await h.step(2)
	h.check(car.fire.exploded and car.disabled(), "the husk is still a husk after loading")
	h.check(car.fire._scorch != null, "the scorch mark persists")
	h.check(not car.has_part("BumperFront"), "lost parts stay lost")
	h.check(car._paint_mats[0].albedo_color.v < 0.1, "the paint is burnt black")


func test_damage_shows_smoke_dents_and_lost_bumper(h: GameHarness) -> void:
	var car: Car = Game.entity("car_player")
	var target: Car = Game.entity("car_civ_1")
	_park(target, Vector3(22, 0.5, 4.0))
	target.freeze = true
	_park(car, Vector3(-36, 0.5, 4.0))
	h.player.global_position = car.exit_position()
	await h.step(2)
	await h.tap("interact")
	h.check(h.player.vehicle == car, "in the car")
	h.check(not car._smoke.emitting and car.has_part("BumperFront"), "an undamaged car is clean")
	var paint0 := car._paint_mats[0].albedo_color
	h.press("move_forward")
	for i in 6 * 60:
		await h.step()
		if not car.has_part("BumperFront"):
			break
	h.release_all()
	h.note("health after ramming a parked car: %.0f" % car.health)
	h.check(not car.has_part("BumperFront"), "a hard frontal hit knocks the front bumper off")
	h.check(car.has_part("BumperRear"), "the rear bumper stays on")
	h.check(car.health < Car.SMOKE_HEALTH, "the crash hurt the car (%.0f)" % car.health)
	await h.step(10)
	h.check(car._smoke.emitting, "a damaged car smokes")
	h.check(car._paint_mats[0].albedo_color.v < paint0.v, "its panels darken")
	h.world.camera.zoom = 14.0
	h.world.camera.yaw = 135.0
	h.world.camera.snap()
	await h.shot("car_damage_01")
