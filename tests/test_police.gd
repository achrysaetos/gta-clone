extends RefCounted
## Police (backlog 2.4): patrol cars answer a 2-star wanted level, chase the
## player's car, stand down when the player gets away, and survive save/load.


func _unit(i: int) -> PoliceDriver:
	return Game.entity("npc_officer_%d" % i).get_node("Police")


## The street's foot guard would shoot the car to pieces at 2 stars; these
## tests are about the patrol car, so he is sent off the map.
func _into_car(h: GameHarness) -> Car:
	var guard: Humanoid = Game.entity("npc_guard")
	guard.global_position = Vector3(140, 0.12, 140)
	var car: Car = Game.entity("car_player")
	h.player.global_position = car.exit_position()
	await h.step(2)
	await h.tap("interact")
	h.check(h.player.vehicle == car, "player is in the car")
	return car


## Waits until the unit's car is within `radius` of the player. Returns seconds taken, or -1.
func _await_arrival(h: GameHarness, unit: PoliceDriver, radius: float, timeout: float) -> float:
	var t0 := Game.sim_time
	for i in int(timeout * 60):
		await h.step()
		if unit.car.global_position.distance_to(h.player.global_position) < radius:
			return Game.sim_time - t0
	h.note("unit at %s mode %d, player at %s" % [str(unit.car.global_position), unit.mode, str(h.player.global_position)])
	return -1.0


func test_patrol_car_answers_two_stars_and_chases(h: GameHarness) -> void:
	var p1 := _unit(1)
	var p2 := _unit(2)
	h.check(not p1.car.visible and not p2.car.visible, "patrol cars wait off the map")
	var car := await _into_car(h)
	h.make_wanted(2)
	await h.step(2)
	h.check_eq(p1.mode, PoliceDriver.Mode.RESPOND, "2 stars sends the first unit")
	h.check_eq(p2.mode, PoliceDriver.Mode.PARKED, "the 3-star unit stays parked")
	h.check(p1.car.visible and p1.car.global_position.distance_to(h.player.global_position) > PoliceDriver.MIN_ENTRY_DISTANCE, "it enters at the map edge, out of sight")
	var sirens := false
	for i in 30:
		await h.step()
		sirens = sirens or p1.car.siren_lit()
	h.check(sirens and p1.car.siren_sounding(), "light bar flashes and the siren wails")
	var arrived := await _await_arrival(h, p1, 35.0, 30.0)
	h.note("patrol car came within 35 m in %.1f s" % arrived)
	h.check(arrived > 0.0 and arrived < 25.0, "a patrol car arrives within 25 s")
	if arrived < 0.0:
		return
	h.world.camera.zoom = 26.0
	# A windowed capture can stall long enough for physics to catch up by
	# seconds; the officer would get out and shoot before the getaway starts.
	var t0 := Game.sim_time
	h.tree.paused = true
	await h.shot("police_01_arrival")
	h.tree.paused = false
	h.note("arrival shot took %.2f s of sim time" % (Game.sim_time - t0))
	var from := car.global_position
	var ok := await h.drive_route([Vector3(60.0, 0, LevelMicro.LANE), Vector3(130.0, 0, LevelMicro.LANE)], 25.0, 6.0, 18.0)
	h.check(ok, "the player drove off east")
	var gap := p1.car.global_position.distance_to(car.global_position)
	h.note("gap after a %.0f m getaway: %.1f m (wanted %d)" % [car.global_position.distance_to(from), gap, h.world.law.wanted])
	h.check(gap < 40.0, "the patrol car keeps up with the fleeing car (%.1f m behind)" % gap)
	h.check(h.world.law.wanted >= 2, "still wanted while the police have eyes on")
	h.check(p1.car.health > 0.0, "the patrol car survived the chase")
	await h.shot("police_02_chase")


func test_losing_the_police_clears_wanted_and_they_leave(h: GameHarness) -> void:
	var p1 := _unit(1)
	await _into_car(h)
	h.make_wanted(2)
	var arrived := await _await_arrival(h, p1, 40.0, 30.0)
	h.check(arrived > 0.0, "patrol car came")
	h.player.exit_vehicle()
	h.player.global_position = Vector3(-30, 0.12, -33)
	var t0 := Game.sim_time
	for i in 40 * 60:
		await h.step()
		if h.world.law.wanted == 0:
			break
	var cleared := Game.sim_time - t0
	h.note("wanted cleared %.1f s after the player slipped away" % cleared)
	h.check_eq(h.world.law.wanted, 0, "out of sight long enough, the wanted level drops")
	h.check(cleared < 25.0, "within Law's search time plus late witness reports (%.1f s)" % cleared)
	await h.step(2)
	h.check_eq(p1.mode, PoliceDriver.Mode.RETURN, "the unit heads off")
	h.check(not p1.car.siren_lit(), "siren off")
	for i in 40 * 60:
		await h.step()
		if p1.mode == PoliceDriver.Mode.PARKED:
			break
	if not h.check_eq(p1.mode, PoliceDriver.Mode.PARKED, "and parks off the map again"):
		h.note("unit at %s v%.1f throttle %.2f steer %.2f seated %s route %s; officer at %s state %d routine %s move %s dead %s" % [str(p1.car.global_position), p1.car.forward_speed(), p1.car.throttle, p1.car.steer, p1.body.vehicle != null, str(p1._route), str(p1.body.global_position), p1.brain().state, str(p1.brain().routine), str(p1.body.move_dir), p1.body.dead])
	h.check(not p1.car.visible, "out of the world")


func test_officer_gets_out_at_a_stopped_car(h: GameHarness) -> void:
	var p1 := _unit(1)
	await _into_car(h)
	h.make_wanted(2)
	var arrived := await _await_arrival(h, p1, 12.0, 35.0)
	h.check(arrived > 0.0, "patrol car pulled up")
	for i in 5 * 60:
		await h.step()
		if p1.body.vehicle == null:
			break
	h.check(p1.body.vehicle == null and p1.mode == PoliceDriver.Mode.ON_FOOT, "the officer gets out beside a suspect who stays put")
	await h.step(30)
	h.check(p1.brain().engaged(), "and goes after the suspect on foot")
	await h.shot("police_03_dismount")
	h.world.law.clear()
	for i in 30 * 60:
		await h.step()
		if p1.mode == PoliceDriver.Mode.PARKED:
			break
	h.check(p1.body.vehicle == p1.car, "with the call cleared the officer walks back and gets in")
	if not h.check_eq(p1.mode, PoliceDriver.Mode.PARKED, "and the unit drives off the map"):
		h.note("unit at %s v%.1f throttle %.2f steer %.2f hb %s route %s" % [str(p1.car.global_position), p1.car.forward_speed(), p1.car.throttle, p1.car.steer, p1.car.handbrake, str(p1._route)])


func test_police_survive_save_and_load(h: GameHarness) -> void:
	var p1 := _unit(1)
	await _into_car(h)
	h.make_wanted(2)
	await h.seconds(3.0)
	var at := p1.car.global_position
	SaveSystem.save("test_police")
	await SaveSystem.load_slot("test_police")
	p1 = _unit(1)
	await h.step(2)
	h.check_eq(p1.mode, PoliceDriver.Mode.RESPOND, "the responding unit is still responding")
	h.check(p1.car.visible and p1.car.global_position.distance_to(at) < 1.0, "where it was")
	h.check(p1.body.vehicle == p1.car, "with its officer at the wheel")
	h.check(not _unit(2).car.visible, "the parked unit is still parked")
	var arrived := await _await_arrival(h, p1, 22.0, 30.0)
	h.check(arrived > 0.0, "and it still reaches the player")



func test_three_stars_brings_a_second_car_that_rams(h: GameHarness) -> void:
	var car := await _into_car(h)
	h.make_wanted(3)
	await h.step(2)
	h.check(_unit(1).mode == PoliceDriver.Mode.RESPOND and _unit(2).mode == PoliceDriver.Mode.RESPOND, "3 stars sends both units")
	h.note("units entered at %s and %s" % [str(_unit(1).car.global_position), str(_unit(2).car.global_position)])
	h.check(_unit(1).car.global_position.distance_to(_unit(2).car.global_position) > PoliceDriver.ENTRY_CLEARANCE, "at different entries")
	var rammed := false
	for i in 40 * 60:
		await h.step()
		for k in [1, 2]:
			if car in _unit(k).car.get_colliding_bodies():
				rammed = true
		if rammed:
			break
	if not h.check(rammed, "a patrol car rams the suspect's car at 3 stars"):
		for k in [1, 2]:
			var u := _unit(k)
			h.note("unit %d mode %d at %s v%.1f seated %s; officer %s state %d hp %.0f" % [k, u.mode, str(u.car.global_position), u.car.speed(), u.body.vehicle == u.car, str(u.body.global_position), u.brain().state, u.body.hp])
		h.note("player car at %s health %.0f, player hp %.0f dead %s wanted %d" % [str(car.global_position), car.health, h.player.hp, h.player.dead, h.world.law.wanted])
	await h.step(20)
	await h.shot("police_04_ram")


## A returning unit that nosed into a turning car's path: each waits for the
## other until the patrol car backs out.
func test_returning_unit_backs_out_of_a_standoff(h: GameHarness) -> void:
	var p1 := _unit(1)
	var turner: TrafficDriver = Game.entity("npc_driver_3").get_node("Driver")
	var e := turner.graph.edge_index("north_in>west_out")
	turner.edge = e
	turner.next_edge = turner.graph.edge_index("west_out>west_exit")
	turner.car.global_transform = Transform3D(Basis.looking_at(Vector3(0.95, 0, -0.3)), Vector3(34.13, 0.3, 2.82))
	turner.car.linear_velocity = Vector3.ZERO
	turner.claim = turner.graph.edges[e]["junction"]
	await h.step()
	p1._show(true)
	p1.car.global_transform = Transform3D(Basis.looking_at(Vector3(0.98, 0, -0.19)), Vector3(33.41, 0.3, 0.89))
	p1.car.linear_velocity = Vector3.ZERO
	p1._set_mode(PoliceDriver.Mode.RETURN)
	for i in 30 * 60:
		await h.step()
		if p1.mode == PoliceDriver.Mode.PARKED:
			break
	h.check_eq(p1.mode, PoliceDriver.Mode.PARKED, "the unit gets out of the standoff and parks")
	h.check(turner.car.global_position.distance_to(Vector3(34.13, 0, 2.82)) > 10.0, "and the turning car drives on")


## Backlog 4.6g: the measured deadlock. A van yielding to the siren on the
## east road stopped in its lane; the patrol car stopped behind it, backed
## off, came back, and shuttled there for 20 s.
func test_responding_unit_gets_past_a_yielding_car(h: GameHarness) -> void:
	var p1 := _unit(1)
	var van: TrafficDriver = Game.entity("npc_driver_2").get_node("Driver")
	Game.entity("npc_guard").global_position = Vector3(140, 0.12, 140)
	h.player.global_position = Vector3(6, 0.12, -1)
	van.edge = van.graph.edge_index("west_entry>west_in")
	van.next_edge = van.graph.edge_index("west_in>west_out")
	van.car.global_transform = Transform3D(Basis.looking_at(Vector3.LEFT), Vector3(97.5, 0.3, -LevelMicro.LANE))
	van.car.linear_velocity = Vector3.ZERO
	h.make_wanted(2)
	await h.step()
	p1.car.global_transform = Transform3D(Basis.looking_at(Vector3.LEFT), Vector3(108.0, 0.5, -LevelMicro.LANE))
	p1.car.linear_velocity = Vector3.LEFT * 6.0
	var passed_at := -1.0
	var in_lane_stop := 0.0
	var t0 := Game.sim_time
	for i in 12 * 60:
		await h.step()
		if van.car.speed() < 0.5 and absf(van.car.global_position.z + LevelMicro.LANE) < 1.0:
			in_lane_stop += 1.0 / 60.0
		if p1.car.global_position.x < van.car.global_position.x - 5.0:
			passed_at = Game.sim_time - t0
			break
	h.note("van at %s v%.1f yielding %s; unit at %s mode %d; passed after %.1f s" % [str(van.car.global_position), van.car.speed(), van.yielding(), str(p1.car.global_position), p1.mode, passed_at])
	h.check(passed_at > 0.0 and passed_at < 5.0, "the patrol car gets past the yielding van within 5 s")
	h.check(in_lane_stop < 0.5, "the van does not stand in its lane (%.1f s stopped in lane)" % in_lane_stop)


## Backlog 4.3.6: a car nobody drives, stalled in the lane, is passed in
## the oncoming lane.
func test_responding_unit_passes_a_stalled_car(h: GameHarness) -> void:
	var p1 := _unit(1)
	var stalled: Car = Game.entity("car_civ_1")
	Game.entity("npc_guard").global_position = Vector3(140, 0.12, 140)
	h.player.global_position = Vector3(6, 0.12, -1)
	stalled.global_transform = Transform3D(Basis.looking_at(Vector3.LEFT), Vector3(90.0, 0.5, -LevelMicro.LANE))
	stalled.linear_velocity = Vector3.ZERO
	h.make_wanted(2)
	await h.step()
	p1.car.global_transform = Transform3D(Basis.looking_at(Vector3.LEFT), Vector3(108.0, 0.5, -LevelMicro.LANE))
	p1.car.linear_velocity = Vector3.LEFT * 6.0
	var passed_at := -1.0
	var t0 := Game.sim_time
	for i in 12 * 60:
		await h.step()
		if p1.car.global_position.x < stalled.global_position.x - 5.0:
			passed_at = Game.sim_time - t0
			break
	h.note("stalled car at %s; unit at %s; passed after %.1f s" % [str(stalled.global_position), str(p1.car.global_position), passed_at])
	h.check(passed_at > 0.0 and passed_at < 6.0, "the patrol car passes the stalled car within 6 s")
	h.check(stalled.global_position.distance_to(Vector3(90.0, 0.0, -LevelMicro.LANE)) < 1.0, "without shoving it out of the way")


func _junction_box() -> Rect2:
	return Rect2(LevelMicro.CROSS_X.x, LevelMicro.ROAD_Z.x, LevelMicro.CROSS_X.y - LevelMicro.CROSS_X.x, LevelMicro.ROAD_Z.y - LevelMicro.ROAD_Z.x).grow(2.0)


func _in_box(c: Car) -> bool:
	return _junction_box().has_point(Vector2(c.global_position.x, c.global_position.z))


## A northbound car 14 m from the stop line and a patrol car coming along the
## main street from the west, timed to reach the intersection together.
func _junction_race(h: GameHarness, mode: PoliceDriver.Mode) -> Array:
	for n in h.tree.get_nodes_in_group("npc"):
		if n.persist_id != "npc_driver_3" and not n.has_node("Police"):
			n.process_mode = Node.PROCESS_MODE_DISABLED
			n.global_position = Vector3(-40, LevelMicro.CURB, -30)
			if n.vehicle:
				n.vehicle.process_mode = Node.PROCESS_MODE_DISABLED
				n.vehicle.global_position = Vector3(-60 - n.get_index(), 0.5, 60)
	var north: TrafficDriver = Game.entity("npc_driver_3").get_node("Driver")
	north.edge = north.graph.edge_index("north_entry>north_in")
	north.next_edge = north.graph.edge_index("north_in>north_out")
	var s := north.graph.length(north.edge) - 14.0
	north.car.global_transform = Transform3D(Basis.looking_at(Vector3.FORWARD), north.graph.point_at(north.edge, s) + Vector3.UP * 0.3)
	north.car.linear_velocity = Vector3.FORWARD * TrafficDriver.CRUISE
	var p1 := _unit(1)
	p1._show(true)
	p1.car.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(4.0, 0.5, LevelMicro.LANE))
	p1.car.linear_velocity = Vector3.RIGHT * 12.0
	p1._set_mode(mode)
	return [north, p1]


## Backlog 4.3.8: without a siren the patrol car waits its turn.
func test_returning_unit_waits_for_a_held_junction(h: GameHarness) -> void:
	var cars := _junction_race(h, PoliceDriver.Mode.RETURN)
	var north: TrafficDriver = cars[0]
	var p1: PoliceDriver = cars[1]
	var shared := false
	for i in 8 * 60:
		await h.step()
		shared = shared or _in_box(north.car) and _in_box(p1.car)
	var holders := []
	for d in h.tree.get_nodes_in_group("junction_user"):
		holders.append("%s:%s@%s" % [d.body.persist_id, d.claim, str(d.car.global_position)])
	h.note("unit v%.1f throttle %.2f hb %s; claims %s" % [p1.car.forward_speed(), p1.car.throttle, p1.car.handbrake, str(holders)])
	h.check(not shared, "the returning unit never shares the intersection with the car that holds it")
	h.check(north.car.global_position.z < -15.0, "the northbound car crossed (z %.1f)" % north.car.global_position.z)
	h.check(p1.car.global_position.x > LevelMicro.CROSS_X.x, "and the unit went on after it (x %.1f)" % p1.car.global_position.x)


## Backlog 4.3.8: with the siren on the patrol car takes the junction and
## traffic waits for it.
func test_siren_unit_takes_the_junction(h: GameHarness) -> void:
	h.player.global_position = Vector3(70, 0.12, 7.5)
	Game.entity("npc_guard").global_position = Vector3(140, 0.12, 140)
	h.make_wanted(2)
	var cars := _junction_race(h, PoliceDriver.Mode.RESPOND)
	var north: TrafficDriver = cars[0]
	var p1: PoliceDriver = cars[1]
	var shared := false
	var unit_first := false
	for i in 6 * 60:
		await h.step()
		shared = shared or _in_box(north.car) and _in_box(p1.car)
		if _in_box(p1.car) and not _in_box(north.car) and north.car.global_position.z > LevelMicro.ROAD_Z.y:
			unit_first = true
	h.check(unit_first, "the patrol car is in the intersection while the northbound car waits short of it")
	h.check(not shared, "they never share the intersection")
	h.check(p1.car.global_position.x > 45.0, "the patrol car crossed (x %.1f)" % p1.car.global_position.x)


func _security_shots() -> Array:
	var shots := []
	Events.noise.connect(func(_at, _r, kind, src): if kind == "gunshot" and src is Humanoid and src.faction == "security": shots.append(src.persist_id))
	return shots


## Backlog 4.3.1: at 2 stars a stopped driver who has not fired is pulled
## from the car and BUSTED, not shot.
func test_two_stars_busts_a_stopped_driver(h: GameHarness) -> void:
	var car := await _into_car(h)
	var shots := _security_shots()
	var busted := []
	Events.player_busted.connect(func(): busted.append(Game.sim_time))
	h.make_wanted(2)
	var hp0 := h.player.hp
	var car_hp0 := car.health
	for i in 45 * 60:
		await h.step()
		if not busted.is_empty():
			break
	h.check(not busted.is_empty(), "the officer arrests the driver")
	h.check(shots.is_empty(), "without firing a shot (%d shots)" % shots.size())
	h.check(h.player.hp == hp0 and car.health == car_hp0, "nobody hurt the player or the car (hp %.0f, car %.0f)" % [h.player.hp, car.health])
	await h.step(10)
	await h.shot("police_05_busted")


## A suspect who fires at 2 stars draws fire.
func test_two_stars_suspect_who_fires_draws_fire(h: GameHarness) -> void:
	var car := await _into_car(h)
	var shots := _security_shots()
	h.make_wanted(2)
	var p1 := _unit(1)
	for i in 40 * 60:
		await h.step()
		if p1.body.vehicle == null:
			break
	h.check(p1.body.vehicle == null, "the officer got out")
	h.player.exit_vehicle()
	h.player.global_position = car.exit_position()
	await h.step(2)
	h.aim_at(p1.body.global_position + Vector3(0, 6, 0))
	await h.tap("fire")
	for i in 4 * 60:
		await h.step()
		if not shots.is_empty():
			break
	h.check(not shots.is_empty(), "the officer shoots back")


## Backlog 4.7b: claims queue in arrival order, so a returning unit at the
## stop line of a busy junction is not starved by a stream of cross traffic.
func test_returning_unit_gets_through_a_busy_junction(h: GameHarness) -> void:
	h.player.global_position = Vector3(-40, LevelMicro.CURB, -30)
	Game.entity("npc_guard").global_position = Vector3(140, 0.12, 140)
	var stream := [[3, "north", 4.0], [4, "south", 16.0], [1, "north", 28.0], [2, "south", 36.0]]
	for row in stream:
		var d: TrafficDriver = Game.entity("npc_driver_%d" % row[0]).get_node("Driver")
		d.edge = d.graph.edge_index("%s_entry>%s_in" % [row[1], row[1]])
		d.next_edge = d.graph.edge_index("%s_in>%s_out" % [row[1], row[1]])
		var s: float = d.graph.length(d.edge) - row[2]
		var dir := d.graph.dir_at(d.edge, s)
		d.car.global_transform = Transform3D(Basis.looking_at(dir), d.graph.point_at(d.edge, s) + Vector3.UP * 0.3)
		d.car.linear_velocity = dir * TrafficDriver.CRUISE
		d.claim = ""
		d.obstacle = 0.0
	var leader: TrafficDriver = Game.entity("npc_driver_3").get_node("Driver")
	leader.claim = leader.graph.edges[leader.next_edge]["junction"]
	var p1 := _unit(1)
	p1._show(true)
	p1.car.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(LevelMicro.CROSS_X.x - 9.0, 0.5, LevelMicro.LANE))
	p1.car.linear_velocity = Vector3.ZERO
	p1._set_mode(PoliceDriver.Mode.RETURN)
	var t0 := Game.sim_time
	var entered := -1.0
	var order := []
	var was_in := {}
	for i in 20 * 60:
		await h.step()
		for d in h.tree.get_nodes_in_group("traffic_driver"):
			var inside := _in_box(d.car)
			if inside and not was_in.get(d, false):
				order.append("%s@%.1f" % [d.body.persist_id, Game.sim_time - t0])
			was_in[d] = inside
		if _in_box(p1.car):
			entered = Game.sim_time - t0
			break
	h.note("unit entered at %.1f s; traffic before it: %s" % [entered, str(order)])
	h.check(entered > 0.0, "the unit enters the busy junction")
	h.check(order.size() <= 1, "only the car already at the line goes first; later arrivals queue behind the unit (%d went first)" % order.size())
	h.check(entered < 10.0, "the unit is through within 10 s (%.1f s)" % entered)


## goals-1: a patrol car spots a suspect only in the outfit the report
## describes, as security on foot does (Law.recognizes).
func test_patrol_car_passes_a_suspect_in_other_clothes(h: GameHarness) -> void:
	Game.entity("npc_guard").global_position = Vector3(140, 0.12, 140)
	h.player.global_position = Vector3(40, 0.12, 7.5)
	await h.step(2)
	h.make_wanted(2)
	var career: Career = h.world.economy.career
	h.player.inventory.append("hoodie")
	career.wear(h.player, "hoodie")
	h.check(not h.world.law.recognizes("player", h.player), "the report describes other clothes")
	var p1 := _unit(1)
	p1._show(true)
	p1.car.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(-30.0, 0.5, LevelMicro.LANE))
	p1._set_mode(PoliceDriver.Mode.RESPOND)
	var in_view := 0
	var seen := 0
	for i in 12 * 60:
		await h.step()
		h.player.global_position = Vector3(40, 0.12, 7.5)
		if p1._spot(h.player):
			in_view += 1
		if p1._seen:
			seen += 1
	h.note("unit had the player in view %d frames, took them for the suspect %d" % [in_view, seen])
	h.check(in_view > 60, "the unit drove up with the player in plain view (%d frames)" % in_view)
	h.check_eq(seen, 0, "it never takes someone in a grey hoodie for the suspect")
	h.check_eq(career.outfit_of(h.player), "hoodie", "still wearing the hoodie")
