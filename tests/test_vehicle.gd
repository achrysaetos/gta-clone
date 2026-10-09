extends RefCounted


func _enter_car(h: GameHarness) -> Car:
	var car: Car = Game.entity("car_player")
	await h.walk_to(car.exit_position(), 10.0, 0.8)
	await h.tap("interact")
	h.check(h.player.vehicle == car, "entered car")
	return car


func test_car_accelerates_turns_and_brakes(h: GameHarness) -> void:
	var car := await _enter_car(h)
	if h.player.vehicle != car:
		return
	var start := car.global_position
	h.press("move_forward")
	await h.seconds(2.0)
	var v2 := car.forward_speed()
	h.note("speed after 2 s: %.1f m/s (%.0f km/h), moved %.1f m" % [v2, v2 * 3.6, car.global_position.distance_to(start)])
	h.check(v2 > 11.0, "reaches > 11 m/s in 2 s")

	var yaw0 := car.global_rotation.y
	h.press("move_left")
	var max_tilt := 0.0
	for i in 60:
		await h.step()
		max_tilt = maxf(max_tilt, car.global_basis.y.angle_to(Vector3.UP))
	h.release("move_left")
	var turned := angle_difference(yaw0, car.global_rotation.y)
	h.note("full-lock left for 1 s at speed: yaw %.2f rad, peak tilt %.2f rad, speed %.1f" % [turned, max_tilt, car.forward_speed()])
	h.check(turned > 0.5, "left steer turns the car counter-clockwise")
	h.check(max_tilt < 0.25, "no rollover tendency")

	var brake_from := car.global_position
	var v0 := car.forward_speed()
	h.release("move_forward")
	h.press("move_back")
	var frames := 0
	while car.forward_speed() > 0.5 and frames < 600:
		await h.step()
		frames += 1
	h.release_all()
	var dist := car.global_position.distance_to(brake_from)
	h.note("braking from %.1f m/s: %.1f m in %.2f s" % [v0, dist, frames / 60.0])
	h.check(dist < v0 * v0 / (2.0 * 8.0) + 1.0, "brakes at >= ~8 m/s^2")
	h.check(car.global_basis.y.angle_to(Vector3.UP) < 0.2, "car upright after maneuvers")


func test_brushing_past_someone_is_not_a_hit(h: GameHarness) -> void:
	var car := await _enter_car(h)
	if h.player.vehicle != car:
		return
	var guard: Humanoid = Game.entity("npc_guard")
	(guard.get_node("Brain") as NpcBrain).routine = []
	guard.global_position = car.global_transform * Vector3(-1.6, 0.0, 0.5)
	guard.velocity = Vector3.ZERO
	guard.move_dir = Vector3.ZERO
	await h.step(2)
	var hp0 := guard.hp
	h.press("move_forward")
	for i in 90:
		await h.step()
		var to := car.global_position - guard.global_position
		to.y = 0
		guard.move_dir = to.normalized() if car.speed() > 3.2 else Vector3.ZERO
	h.release("move_forward")
	h.check_eq(guard.hp, hp0, "someone stepping into the side of a car pulling away is shoved, not hurt")


func test_running_someone_down_hurts(h: GameHarness) -> void:
	var car := await _enter_car(h)
	if h.player.vehicle != car:
		return
	var ped: Humanoid = Game.entity("npc_ped_1")
	(ped.get_node("Brain") as NpcBrain).routine = []
	ped.global_position = car.global_transform * Vector3(0.0, 0.0, -14.0)
	ped.velocity = Vector3.ZERO
	await h.step(2)
	var hp0 := ped.hp
	await h.hold("move_forward", 2.5)
	h.check(ped.hp < hp0, "driving straight into someone hurts them (%.0f -> %.0f)" % [hp0, ped.hp])
