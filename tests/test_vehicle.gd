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


func test_headlights_at_night_and_brake_lights(h: GameHarness) -> void:
	var car: Car = Game.entity("car_player")
	await h.set_hour(13.0)
	h.check(not car.headlights_on(), "a parked car's lights are off")
	await _enter_car(h)
	if h.player.vehicle != car:
		return
	await h.step(2)
	h.check(not car.headlights_on(), "no headlights at midday")
	await h.set_hour(22.0)
	await h.step(2)
	h.check(car.headlights_on(), "headlights come on at night")
	h.press("move_forward")
	await h.seconds(1.5)
	h.check(not car.brake_lights_on(), "brake lights stay dark while accelerating")
	h.release("move_forward")
	h.press("move_back")
	await h.step(6)
	h.check(car.brake_lights_on(), "brake lights glow while braking")
	await h.shot("vehicle_night_brake")
	h.release_all()
	await h.seconds(1.5)
	h.check(not car.brake_lights_on(), "and go dark once the car is stopped and released")


func test_city_has_several_car_models(h: GameHarness) -> void:
	var models := {}
	for c in h.tree.get_nodes_in_group("car"):
		models[c.model] = true
		var hubs: Dictionary = AssetMeta.get_asset(Car.MODELS[c.model]["asset"])["wheel_hubs_godot"]
		var hub := AssetMeta.vec(hubs["Front_Left"])
		var at: Vector3 = c.wheels["fl"].position
		h.check(Vector2(at.x - hub.x, at.z - hub.z).length() < 0.01, "%s wheels sit on the %s hubs from AssetMeta" % [c.persist_id, c.model])
	h.note("models in the city: %s" % str(models.keys()))
	h.check(models.size() >= 3, "at least three car models drive the streets")


func _clear_main_street(h: GameHarness) -> void:
	for n in h.tree.get_nodes_in_group("npc"):
		n.process_mode = Node.PROCESS_MODE_DISABLED
		n.global_position = Vector3(-40, LevelMicro.CURB, -30)
		if n.vehicle:
			n.vehicle.process_mode = Node.PROCESS_MODE_DISABLED
			n.vehicle.global_position = Vector3(-60 - n.get_index() * 5.0, 0.5, 60)


## Full left lock for 0.8 s from 15 m/s on the main street, with or without
## the handbrake. Returns [peak yaw rate (rad/s), peak sideways speed].
func _lock_turn(h: GameHarness, car: Car, handbrake: bool) -> Array:
	car.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(-90, 0.45, LevelMicro.LANE))
	car.linear_velocity = Vector3.RIGHT * 15.0
	car.angular_velocity = Vector3.ZERO
	h.press("move_forward")
	await h.step(20)
	h.release("move_forward")
	h.press("move_left")
	if handbrake:
		h.press("handbrake")
	var peak := 0.0
	var slide := 0.0
	for i in 48:
		await h.step()
		peak = maxf(peak, car.angular_velocity.y)
		slide = maxf(slide, absf(car.global_basis.x.dot(car.linear_velocity)))
	h.release_all()
	return [peak, slide]


func test_handbrake_turn_swings_the_tail(h: GameHarness) -> void:
	_clear_main_street(h)
	var car := await _enter_car(h)
	if h.player.vehicle != car:
		return
	var plain := await _lock_turn(h, car, false)
	var drift := await _lock_turn(h, car, true)
	h.note("peak yaw rate: %.2f rad/s plain, %.2f rad/s with the handbrake; sideways speed %.1f vs %.1f m/s" % [plain[0], drift[0], plain[1], drift[1]])
	h.check(drift[0] > plain[0] * 1.4, "the handbrake swings the car round faster (%.2f vs %.2f rad/s)" % [drift[0], plain[0]])
	h.check(drift[1] > Car.SKID_SLIDE, "the tail slides out (%.1f m/s sideways)" % drift[1])
	var marks := h.world.get_node_or_null("SkidMarks") as SkidMarks
	h.check(marks != null and marks.showing() >= 6, "the slide leaves tire marks (%d)" % (marks.showing() if marks else 0))
	if marks == null:
		return
	h.world.camera.target = car
	h.world.camera.zoom = 16.0
	h.world.camera.snap()
	await h.step(2)
	await h.shot("vehicle_skid_marks")
	var draws := 0.0
	for i in 4:
		await _lock_turn(h, car, true)
		draws = maxf(draws, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	h.note("five handbrake turns: %d marks pooled, %d showing; draw calls max %d" % [marks._decals.size(), marks.showing(), draws])
	h.check(marks._decals.size() <= SkidMarks.POOL, "marks are pooled (%d of %d)" % [marks._decals.size(), SkidMarks.POOL])
	if h.windowed():
		h.check(draws < 600, "draw calls stay under 600 with the marks down (%d)" % draws)
	await h.seconds(SkidMarks.HOLD + SkidMarks.FADE + 0.5)
	h.check(marks.showing() == 0, "the marks fade away (%d left)" % marks.showing())


## Full lock is narrower at speed, and the body pitches and rolls with the
## load: nose up under throttle, nose down under the brakes, out of a turn.
func test_steering_tightens_with_speed_and_the_body_leans(h: GameHarness) -> void:
	_clear_main_street(h)
	var car := await _enter_car(h)
	if h.player.vehicle != car:
		return
	car.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(-110, 0.45, LevelMicro.LANE))
	car.linear_velocity = Vector3.ZERO
	await h.step(10)
	await h.hold("move_left", 0.6)
	var lock_at_rest := absf(car.steering)
	await h.step(30)
	var squat := 0.0
	h.press("move_forward")
	for i in 150:
		await h.step()
		squat = maxf(squat, car._visual.rotation.x)
	var v := car.forward_speed()
	h.press("move_left")
	var roll := 0.0
	var lock_at_speed := 0.0
	for i in 30:
		await h.step()
		roll = minf(roll, car._visual.rotation.z)
		lock_at_speed = maxf(lock_at_speed, absf(car.steering))
	h.release("move_left")
	h.release("move_forward")
	h.press("move_back")
	var dive := 0.0
	while car.forward_speed() > 1.0:
		await h.step()
		dive = minf(dive, car._visual.rotation.x)
	h.release_all()
	h.note("full lock %.2f rad at rest, %.2f rad at %.1f m/s; pitch +%.3f accelerating, %.3f braking; roll %.3f in a left turn" % [lock_at_rest, lock_at_speed, v, squat, dive, roll])
	h.check(lock_at_rest > Car.MAX_STEER * 0.9, "full lock at rest (%.2f rad)" % lock_at_rest)
	h.check(lock_at_speed < lock_at_rest * 0.6, "full lock at %.0f m/s is at most 60%% of it (%.2f rad)" % [v, lock_at_speed])
	h.check(squat > 0.01, "the nose lifts under throttle (%.3f rad)" % squat)
	h.check(dive < -0.02, "the nose dips under the brakes (%.3f rad)" % dive)
	h.check(roll < -0.01, "the body rolls out of a left turn (%.3f rad)" % roll)
	await h.seconds(1.0)
	h.check(car._visual.rotation.length() < 0.01, "and settles at rest (%.3f rad)" % car._visual.rotation.length())
