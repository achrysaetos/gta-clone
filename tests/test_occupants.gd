extends RefCounted
## People in cars (backlog 2.10): a shot through the window can hit whoever
## sits there, and a driver who bails out gets on with their day.


## Stops traffic car 1 by standing in its lane, then returns it.
func _stopped_traffic_car(h: GameHarness) -> TrafficDriver:
	var d: TrafficDriver = Game.entity("npc_driver_1").get_node("Driver")
	h.player.global_position = Vector3(-30, 0.05, LevelMicro.LANE)
	for i in 900:
		await h.step()
		if d.car.speed() < 0.3 and d.car.global_position.distance_to(h.player.global_position) < 10.0:
			break
	return d


func test_shot_through_the_window_hits_the_driver(h: GameHarness) -> void:
	var d := await _stopped_traffic_car(h)
	var driver := d.body
	h.player.global_position = d.car.global_transform * Vector3(-3.5, 0, 0.25)
	h.player.global_position.y = 0.05
	await h.step(2)
	var seated_hits := []
	Events.damaged.connect(func(t, _a, s, _p): if t == driver and s == h.player and driver.vehicle == d.car: seated_hits.append(true))
	h.aim_at(driver.global_position + driver.global_basis.y * Humanoid.SEATED_CHEST)
	await h.tap("fire")
	h.note("driver hp %.0f after one shot through the window, car health %.0f" % [driver.hp, d.car.health])
	h.check(seated_hits.size() == 1, "one shot through the side window hit the driver in the seat")


func test_guard_can_shoot_a_player_sitting_in_a_car(h: GameHarness) -> void:
	var car: Car = Game.entity("car_player")
	h.player.enter_vehicle(car)
	var guard: Humanoid = Game.entity("npc_guard")
	guard.global_position = car.global_transform * Vector3(-8.0, 0, 0)
	guard.global_position.y = 0.15
	guard.velocity = Vector3.ZERO
	h.make_wanted(3)
	for i in 8 * 60:
		await h.step()
		if h.player.hp < h.player.max_hp:
			break
	h.check(h.player.hp < h.player.max_hp, "the guard's shots reach the player through the car (hp %.0f)" % h.player.hp)


func test_dead_driver_lets_go_of_the_pedal(h: GameHarness) -> void:
	var d: TrafficDriver = Game.entity("npc_driver_2").get_node("Driver")
	await h.seconds(1.5)
	d.body.take_damage(500.0, h.player, d.body.global_position, Vector3.FORWARD)
	await h.seconds(6.0)
	h.check(d.body.dead and d.body.vehicle == d.car, "the dead driver stays slumped in the seat")
	h.check(d.car.speed() < 0.5, "and the car rolls to a stop (%.1f m/s)" % d.car.speed())


func test_bailed_driver_resumes_a_routine(h: GameHarness) -> void:
	var d: TrafficDriver = Game.entity("npc_driver_2").get_node("Driver")
	var brain: NpcBrain = d.body.get_node("Brain")
	await h.seconds(1.0)
	d.car.health = 30.0
	await h.seconds(1.0)
	h.check(d.body.vehicle == null, "driver left the wrecked car")
	for i in 15 * 60:
		await h.step()
		if brain.state == NpcBrain.State.ROUTINE:
			break
	h.check_eq(brain.state, NpcBrain.State.ROUTINE, "the fright passes")
	var from := d.body.global_position
	var travelled := 0.0
	var last := from
	for i in 15 * 60:
		await h.step()
		travelled += d.body.global_position.distance_to(last)
		last = d.body.global_position
	h.note("after the fright: walked %.1f m in 15 s, now %s" % [travelled, str(d.body.global_position.snapped(Vector3.ONE * 0.1))])
	h.check(travelled > 10.0, "the driver walks on rather than standing idle (%.1f m in 15 s)" % travelled)
