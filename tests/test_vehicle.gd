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
