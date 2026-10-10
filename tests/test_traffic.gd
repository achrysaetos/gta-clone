extends RefCounted
## Traffic: NPC drivers following the lane graph (backlog 2.3).


func _drivers() -> Array:
	return Game.world.get_tree().get_nodes_in_group("traffic_driver")


func _driver(i: int) -> TrafficDriver:
	return Game.entity("npc_driver_%d" % i).get_node("Driver")


## Every corner of the car's footprint lies on the main street or the cross street.
func _on_road(car: Car) -> bool:
	for c in [Vector3(-0.9, 0, -2.15), Vector3(0.9, 0, -2.15), Vector3(-0.9, 0, 2.15), Vector3(0.9, 0, 2.15)]:
		var p: Vector3 = car.global_transform * c
		var main := absf(p.z) <= LevelMicro.ROAD_Z.y + 0.05
		var cross := p.x >= LevelMicro.CROSS_X.x - 0.05 and p.x <= LevelMicro.CROSS_X.y + 0.05
		if not (main or cross):
			return false
	return true


func _lane_error(d: TrafficDriver) -> float:
	var p := d.graph.point_at(d.edge, d.graph.project(d.edge, d.car.global_position))
	return Vector2(p.x - d.car.global_position.x, p.z - d.car.global_position.z).length()


func test_traffic_drives_a_minute_on_its_lanes(h: GameHarness) -> void:
	var drivers := _drivers()
	h.check_eq(drivers.size(), 4, "traffic cars built from level data")
	var travelled := {}
	var last := {}
	var portals := 0
	var turns := {}
	var worst_lane := 0.0
	var problems := []
	for d in drivers:
		travelled[d] = 0.0
		last[d] = d.car.global_position
	for frame in 3600:
		await h.step()
		for d in drivers:
			var car: Car = d.car
			var moved: float = car.global_position.distance_to(last[d])
			if moved > 5.0:
				portals += 1
			else:
				travelled[d] += moved
			last[d] = car.global_position
			if d.graph.edges[d.edge]["radius"] > 0.0:
				turns[d.graph.edges[d.edge]["key"]] = true
			worst_lane = maxf(worst_lane, _lane_error(d))
			if problems.size() < 6:
				if not _on_road(car):
					problems.append("%s off the road at %s" % [car.persist_id, str(car.global_position)])
				for b in car.get_colliding_bodies():
					if (b is StaticBody3D and b.name != "Ground") or b is Car:
						problems.append("%s hit %s at %s" % [car.persist_id, b.name, str(car.global_position)])
	h.note("60 s: travelled %s m, %d portal hops, turns taken %s, worst lane error %.2f m" % [
		str(drivers.map(func(d): return int(travelled[d]))), portals, str(turns.keys()), worst_lane])
	h.check(problems.is_empty(), "no car left the road or hit anything: %s" % str(problems))
	for d in drivers:
		h.check(travelled[d] > 300.0, "%s kept driving (%.0f m)" % [d.car.persist_id, travelled[d]])
		h.check(d.body.vehicle == d.car, "%s still has its driver" % d.car.persist_id)
	h.check(portals >= 1, "traffic left the map and came back")
	h.check(turns.size() >= 2, "drivers took turns at the intersection")
	h.check(worst_lane < 1.2, "cars track their lanes (worst %.2f m)" % worst_lane)
	_look(h, drivers[1].car)
	await h.shot("traffic_01_minute")


func _place(d: TrafficDriver, key: String, before_end: float, next_key: String) -> void:
	d.edge = d.graph.edge_index(key)
	d.next_edge = d.graph.edge_index(next_key)
	var s := d.graph.length(d.edge) - before_end
	var dir := d.graph.dir_at(d.edge, s)
	d.car.global_transform = Transform3D(Basis.looking_at(dir), d.graph.point_at(d.edge, s) + Vector3.UP * 0.3)
	d.car.linear_velocity = dir * TrafficDriver.CRUISE


func test_crossing_cars_take_turns_at_the_junction(h: GameHarness) -> void:
	var east := _driver(1)
	var north := _driver(3)
	for n in h.tree.get_nodes_in_group("npc"):
		if not n.has_node("Driver"):
			n.process_mode = Node.PROCESS_MODE_DISABLED
			n.global_position = Vector3(-40, LevelMicro.CURB, -30)
	_place(east,"east_entry>east_in", 14.0, "east_in>east_out")
	_place(north, "north_entry>north_in", 14.0, "north_in>north_out")
	var box := Rect2(LevelMicro.CROSS_X.x, LevelMicro.ROAD_Z.x, LevelMicro.CROSS_X.y - LevelMicro.CROSS_X.x, LevelMicro.ROAD_Z.y - LevelMicro.ROAD_Z.x).grow(2.0)
	var inside := func(c: Car): return box.has_point(Vector2(c.global_position.x, c.global_position.z))
	var contact := false
	var shared := false
	for i in 600:
		await h.step()
		contact = contact or north.car in east.car.get_colliding_bodies()
		shared = shared or (inside.call(east.car) and inside.call(north.car))
		if i == 150:
			_look(h, east.car)
			await h.shot("traffic_04_junction")
	h.check(not contact, "crossing cars never touch")
	h.check(not shared, "one car at a time in the intersection")
	h.check(east.car.global_position.x > 45.0, "eastbound car crossed (x %.1f)" % east.car.global_position.x)
	h.check(north.car.global_position.z < -15.0, "northbound car crossed (z %.1f)" % north.car.global_position.z)


## A heavy van that brakes late creeps to the stop line; it must not roll
## onto the junction lane while another car holds the junction.
func test_car_at_the_stop_line_waits_for_a_held_junction(h: GameHarness) -> void:
	var van := _driver(2)
	var holder := _driver(4)
	var j: String = van.graph.edges[van.graph.edge_index("west_in>west_out")]["junction"]
	holder.process_mode = Node.PROCESS_MODE_DISABLED
	holder.claim = j
	_place(van, "west_entry>west_in", 0.3, "west_in>west_out")
	van.car.linear_velocity = van.car.linear_velocity.normalized() * 1.5
	var trespass := false
	for i in 180:
		await h.step()
		trespass = trespass or van.graph.edges[van.edge]["junction"] == j and van.claim != j
	h.check(not trespass, "the van never enters the junction another car holds")
	holder.claim = ""
	for i in 240:
		await h.step()
	h.check(van.car.global_position.x < LevelMicro.CROSS_X.y - 4.0, "once it is free the van drives in (x %.1f)" % van.car.global_position.x)


func test_traffic_stops_for_obstacle_and_resumes(h: GameHarness) -> void:
	var d := _driver(1)
	var car := d.car
	await h.seconds(1.5)
	var bench := Destructible.new()
	bench.kind = "bench"
	bench.position = d.graph.point_at(d.edge, d.s + 35.0)
	bench.rotation.y = PI / 2
	h.world.add_child(bench)
	var closest := INF
	var stopped := 0.0
	for i in 480:
		await h.step()
		closest = minf(closest, bench.global_position.x - car.global_position.x - 2.15)
		if car.speed() < 0.3:
			stopped += 1.0 / 60.0
	h.note("closest bumper gap %.2f m, stopped %.1f s" % [closest, stopped])
	_look(h, car)
	await h.shot("traffic_02_stopped")
	h.check(not bench.broken, "the car did not hit the bench")
	h.check(closest > 1.0, "stopped short of the bench (gap %.2f m)" % closest)
	h.check(stopped > 2.0, "waited behind it (%.1f s)" % stopped)
	bench.queue_free()
	var from := car.global_position
	await h.seconds(5.0)
	h.check(car.global_position.distance_to(from) > 15.0, "resumed once it was gone (%.1f m)" % car.global_position.distance_to(from))


func test_carjack_ejects_driver_who_reports_it(h: GameHarness) -> void:
	var d := _driver(1)
	var car := d.car
	var npc := d.body
	h.player.global_position = Vector3(-30, 0.05, LevelMicro.LANE)
	var stopped := false
	for i in 900:
		await h.step()
		if car.speed() < 0.3 and car.global_position.distance_to(h.player.global_position) < 10.0:
			stopped = true
			break
	h.check(stopped, "traffic stops for the player standing in the lane")
	var reporters := []
	Events.crime_reported.connect(func(r, c): if c["type"] == "car_theft": reporters.append(r))
	h.check(await h.walk_to(car.exit_position(), 4.0, 0.6), "reached the driver door")
	await h.tap("interact")
	h.check(h.player.vehicle == car, "player is driving the jacked car")
	h.check(npc.vehicle == null and not npc.dead, "the driver is on foot")
	await h.shot("traffic_03_carjack")
	for i in 12:
		if npc in reporters:
			break
		await h.seconds(1.0)
	h.check_eq(h.world.law.wanted, 1, "car theft reported")
	h.check(npc in reporters, "the ejected driver reported it")
	h.check(npc.global_position.distance_to(car.global_position) > 3.0, "the driver ran from the car")
	SaveSystem.save("test_carjack")
	await SaveSystem.load_slot("test_carjack")
	await h.step(3)
	h.check(h.player.vehicle == Game.entity("car_traffic_1"), "player still drives the jacked car after load")
	h.check((Game.entity("npc_driver_1") as Humanoid).vehicle == null, "driver still on foot after load")


func test_save_load_mid_drive_keeps_cars_on_lanes(h: GameHarness) -> void:
	await h.seconds(9.0)
	_place(_driver(1), "east_in>north_out", 8.0, "north_out>north_exit")
	await h.step(5)
	var saved := {}
	var moved_on := 0
	for d in _drivers():
		saved[d.car.persist_id] = {"pos": d.car.global_position, "edge": d.graph.edges[d.edge]["key"]}
		if not d.graph.edges[d.edge]["key"].ends_with("_in"):
			moved_on += 1
	h.check(moved_on > 0, "some car is past its starting lane when saved")
	SaveSystem.save("test_traffic")
	await SaveSystem.load_slot("test_traffic")
	await h.step(2)
	var from := {}
	for d in _drivers():
		var id: String = d.car.persist_id
		h.check(d.car.global_position.distance_to(saved[id]["pos"]) < 0.3, "%s restored in place" % id)
		h.check_eq(d.graph.edges[d.edge]["key"], saved[id]["edge"], "%s lane restored" % id)
		h.check(d.body.vehicle == d.car, "%s driver seated" % id)
		from[id] = d.car.global_position
	await h.seconds(20.0)
	for d in _drivers():
		var id: String = d.car.persist_id
		h.check(d.car.global_position.distance_to(from[id]) > 4.0, "%s drives on after load (%s edge %s obstacle %.1f claim %s, claims %s)" % [id, str(d.car.global_position), d.graph.edges[d.edge]["key"], d.obstacle, d.claim, str(_drivers().map(func(o): return o.claim))])
		h.check(_lane_error(d) < 1.2, "%s on its lane after load" % id)


func test_wrecked_car_driver_bails_and_flees(h: GameHarness) -> void:
	var d := _driver(2)
	await h.seconds(1.0)
	d.car.health = 30.0
	await h.seconds(3.0)
	h.check(d.body.vehicle == null, "driver left the wrecked car")
	h.check_eq(d.body.get_node("Brain").state, NpcBrain.State.FLEE, "and flees on foot")
	h.check(d.body.global_position.distance_to(d.car.global_position) > 4.0, "away from the car")


func test_gunfire_panics_a_passing_driver(h: GameHarness) -> void:
	var d := _driver(1)
	h.player.global_position = Vector3(-45, LevelMicro.CURB, -7.0)
	for i in 600:
		await h.step()
		if d.car.global_position.x > -60.0:
			break
	h.aim_at(h.player.global_position + Vector3(0, 6, -4))
	await h.tap("fire")
	h.check(d.panicking(), "the shot panics the driver")
	var top := 0.0
	for i in 300:
		await h.step()
		top = maxf(top, d.car.forward_speed())
	h.check(top > TrafficDriver.CRUISE + 2.0, "panicking driver speeds away (%.1f m/s)" % top)


func test_seated_driver_witnesses_a_shot_at_the_door(h: GameHarness) -> void:
	var d := _driver(1)
	h.player.global_position = Vector3(-30, 0.05, LevelMicro.LANE)
	for i in 900:
		await h.step()
		if d.car.speed() < 0.3 and d.car.global_position.distance_to(h.player.global_position) < 10.0:
			break
	h.player.global_position = d.car.exit_position() + Vector3(0, 0, -0.6)
	await h.step(2)
	h.aim_at(h.player.global_position + Vector3(0, 6, -4))
	await h.tap("fire")
	h.check(d.body.get_node("Brain").remembers("saw_discharge", "player"), "the seated driver saw who fired")
	await h.seconds(1.0)
	h.check(d.body.vehicle == null, "and bailed out of the stopped car")


func test_npc_driver_accident_does_not_make_player_wanted(h: GameHarness) -> void:
	var npc: Humanoid = Game.entity("npc_driver_1")
	var victim: Humanoid = Game.entity("npc_ped_1")
	var crime := h.world.law.commit(npc, "assault", victim.global_position, victim.faction)
	Events.crime_reported.emit(victim, crime)
	h.check_eq(h.world.law.wanted, 0, "a driver hitting a pedestrian is no wanted level for the player")


func _look(h: GameHarness, node: Node3D) -> void:
	h.world.camera.target = node
	h.world.camera.snap()



## Backlog N3: crossings are indexed per lane edge. A car stops short of a
## band closed to cars, whether it lies on its own edge or the next one, and
## drives on when it opens.
func test_car_stops_at_a_red_crossing(h: GameHarness) -> void:
	for n in h.tree.get_nodes_in_group("npc"):
		if n.persist_id != "npc_driver_1":
			n.process_mode = Node.PROCESS_MODE_DISABLED
			n.global_position = Vector3(-40, LevelMicro.CURB, -30)
			if n.vehicle:
				n.vehicle.process_mode = Node.PROCESS_MODE_DISABLED
				n.vehicle.global_position = Vector3(-60 - n.get_index() * 5.0, 0.5, 60)
	var d := _driver(1)
	for at: float in [-24.0, 24.0]:
		var c: Dictionary = LevelMicro.data()["crossings"].filter(func(x): return x["axis"] == "z" and x["at"] == at)[0]
		var lane := d.graph.edge_index("east_entry>east_in")
		_place(d, "east_entry>east_in", d.graph.length(lane) - d.graph.project(lane, Vector3(at - 24.0, 0, LevelMicro.LANE)), "east_in>east_out")
		d.car.linear_velocity = Vector3.RIGHT * TrafficDriver.CRUISE * 0.8
		d.obstacle = INF
		Game.sim_time = fposmod(Crossings.CLEARANCE + 0.2 - at * 1.37, Crossings.CYCLE) + Crossings.CYCLE * 4.0
		var band_start := at - Crossings.HALF_WIDTH
		var trespass := false
		var stopped := false
		while Crossings.closed_to_cars(c):
			await h.step()
			trespass = trespass or d.car.global_position.x + TrafficDriver.HALF_LENGTH > band_start
			stopped = stopped or d.car.speed() < 0.3
		h.check(stopped, "the car stops for the red crossing at x %.0f (front at %.1f)" % [at, d.car.global_position.x + TrafficDriver.HALF_LENGTH])
		h.check(not trespass, "its front never enters the closed band at x %.0f" % at)
		await h.seconds(4.0)
		h.check(d.car.global_position.x > at + 2.0, "it drives over once the crossing opens (x %.1f)" % d.car.global_position.x)
