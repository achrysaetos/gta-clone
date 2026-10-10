extends RefCounted


func _residents(h: GameHarness) -> Array:
	return h.tree.get_nodes_in_group("npc").filter(func(n): return n.persist_id.begins_with("res_"))


func _outdoors(h: GameHarness) -> int:
	return _residents(h).filter(func(n): return not n.inside).size()


func test_residents_are_generated_from_the_seed(h: GameHarness) -> void:
	var a := Population.generate(_rng(1337), LevelMicro.data()["places"], 24)
	var b := Population.generate(_rng(1337), LevelMicro.data()["places"], 24)
	var c := Population.generate(_rng(7), LevelMicro.data()["places"], 24)
	h.check_eq(_residents(h).size(), 24, "24 residents spawned")
	h.check(str(a) == str(b), "same seed, same residents")
	h.check(str(a) != str(c), "different seed, different residents")


func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r


func test_worker_commutes_from_home_to_work(h: GameHarness) -> void:
	var worker: Humanoid = null
	var brain: NpcBrain = null
	for n in _residents(h):
		var b: NpcBrain = n.get_node("Brain")
		if b.schedule[1]["do"] == "work":
			worker = n
			brain = b
			break
	h.check(worker != null, "found a worker")
	if worker == null:
		return
	var work_place: String = brain.schedule[1]["place"]
	await h.set_hour(6.5)
	h.check(worker.inside, "at 06:30 the worker is at home, indoors")
	var seen_outside := false
	for i in int(3.0 / 24.0 * World.DAY_SECONDS * 60):
		await h.step()
		seen_outside = seen_outside or not worker.inside
		if worker.inside and h.world.hour() > 8.0:
			break
	h.note("worker %s inside=%s at %.2f h, %.1f m from %s" % [worker.display_name, worker.inside, h.world.hour(),
		worker.global_position.distance_to(brain.places[work_place]["pos"]), work_place])
	h.check(seen_outside, "the commute happened on the street")
	h.check(worker.inside and worker.global_position.distance_to(brain.places[work_place]["pos"]) < 1.5, "worker reached work and went in")


func test_streets_are_busier_by_day(h: GameHarness) -> void:
	await h.set_hour(3.6)
	var night := _outdoors(h)
	await h.set_hour(13.0)
	var day := _outdoors(h)
	h.note("residents outdoors: %d at 03:36, %d at 13:00" % [night, day])
	h.check(day >= night + 5, "noticeably more people out at midday")


func test_who_is_indoors_survives_save_load(h: GameHarness) -> void:
	await h.set_hour(13.0)
	var before := {}
	for n in _residents(h):
		before[n.persist_id] = n.inside
	SaveSystem.save("test_pop")
	await SaveSystem.load_slot("test_pop")
	await h.step(2)
	var mismatched := []
	for n in _residents(h):
		if before[n.persist_id] != n.inside:
			mismatched.append(n.persist_id)
	h.check(mismatched.is_empty(), "indoor/outdoor state restored for every resident (mismatched %s)" % str(mismatched))


func test_benches_hold_only_their_seats(h: GameHarness) -> void:
	await h.set_hour(12.7)
	await h.seconds(20.0)
	var places: Dictionary = LevelMicro.data()["places"]
	for name_ in places:
		if not name_.begins_with("bench_"):
			continue
		var seat: Vector3 = places[name_]["seat"]
		var sitting := h.tree.get_nodes_in_group("npc").filter(func(n): return n.sitting and n.global_position.distance_to(seat) < 1.5).size()
		h.check(sitting <= places[name_]["seats"], "%s seats %d of %d" % [name_, sitting, places[name_]["seats"]])


func test_walkers_cross_at_crossings(h: GameHarness) -> void:
	await h.set_hour(12.7)
	var crossings: Array = LevelMicro.data()["crossings"]
	var jaywalks := {}
	var walkers := h.tree.get_nodes_in_group("npc").filter(func(n): return n.persist_id.begins_with("res_"))
	for i in int(40.0 * 60):
		await h.step()
		if i % 6 != 0:
			continue
		for n in walkers:
			if n.inside or n.dead or n.gait != Humanoid.Gait.WALK:
				continue
			var p: Vector3 = n.global_position
			var on_main := p.z > LevelMicro.ROAD_Z.x + 1.0 and p.z < LevelMicro.ROAD_Z.y - 1.0
			var on_cross := p.x > LevelMicro.CROSS_X.x + 1.0 and p.x < LevelMicro.CROSS_X.y - 1.0
			if not on_main and not on_cross:
				continue
			var at_crossing := crossings.any(func(c): return absf((p.x if c["axis"] == "z" else p.z) - c["at"]) < 1.6)
			if not at_crossing:
				jaywalks[n.persist_id] = "%s" % str(Vector2(p.x, p.z).snapped(Vector2(0.1, 0.1)))
	h.check(jaywalks.is_empty(), "no walking resident on the road away from a crossing: %s" % str(jaywalks))


func _interior(id: String) -> AABB:
	for row in LevelMicro.data()["interiors"]:
		if row["id"] == id:
			return Building.footprint(row)
	return AABB()


## Runs the clock from just before `row` of the resident's schedule until the
## resident has been inside `box`, or the slot is over.
func _visits(h: GameHarness, n: Humanoid, row: Dictionary, box: AABB) -> bool:
	await h.set_hour(fposmod(row["at"] - 0.05, 24.0))
	for i in int(1.5 / 24.0 * World.DAY_SECONDS * 60):
		await h.step()
		if box.has_point(n.global_position + Vector3.UP * 0.5):
			return true
	h.note("%s at %s, %.2f h" % [n.display_name, str(n.global_position), h.world.hour()])
	return false


func test_residents_eat_at_the_diner_and_live_in_the_lobby(h: GameHarness) -> void:
	var places := {}
	for n in _residents(h):
		for row in n.get_node("Brain").schedule:
			places[row["place"]] = places.get(row["place"], 0) + 1
	h.note("schedule rows per place: %s" % str(places))
	for p in ["home_lobby", "diner", "bench_diner_1", "bench_laundromat"]:
		h.check(places.has(p), "some resident's schedule uses %s" % p)
	var diner := _interior("diner")
	var diners := {}
	await h.set_hour(11.9)
	for i in int(1.2 / 24.0 * World.DAY_SECONDS * 60):
		await h.step()
		if i % 10 == 0:
			for n in _residents(h):
				if not n.inside and diner.has_point(n.global_position + Vector3.UP * 0.5):
					diners[n.display_name] = true
	h.note("in the diner over lunch: %s" % str(diners.keys()))
	h.check(diners.size() >= 2, "residents walk into the diner at lunch (%d)" % diners.size())
	for n in _residents(h):
		var sched: Array = n.get_node("Brain").schedule
		var home_rows := sched.filter(func(r): return r["place"] == "home_lobby" and r["at"] > 0.0)
		if home_rows.is_empty():
			continue
		h.check(await _visits(h, n, home_rows[0], _interior("lobby")), "%s walked home into the lobby" % n.display_name)
		for i in 5 * 60:
			if n.inside:
				break
			await h.step()
		h.check(n.inside and _interior("lobby").has_point(n.global_position + Vector3.UP * 0.5), "%s is indoors at home in the lobby" % n.display_name)
		break


func test_no_resident_stays_stuck_outdoors(h: GameHarness) -> void:
	for hour in [12.5, 20.5]:
		await h.set_hour(hour)
		await h.seconds(20.0)
		var stuck := {}
		for n in _residents(h):
			stuck[n] = n.global_position
		for period in 3:
			await h.seconds(10.0)
			for n in stuck.keys():
				if n.inside or n.sitting or n.global_position.distance_to(stuck[n]) > 0.3:
					stuck.erase(n)
				else:
					stuck[n] = n.global_position
		var where: Array = stuck.keys().map(func(n): return "%s@%s" % [n.display_name, str(Vector2(n.global_position.x, n.global_position.z).snapped(Vector2(0.1, 0.1)))])
		h.check(stuck.is_empty(), "%.1f h: no resident stood still outdoors for 30 s: %s" % [hour, str(where)])


## Backlog 4.2c: residents walk at 1.3-1.5 m/s, near the walk clip's cadence.
func test_residents_walk_at_a_natural_pace(h: GameHarness) -> void:
	await h.set_hour(15.0)
	await h.seconds(2.0)
	var speeds := []
	for i in 180:
		await h.step()
		for n in _residents(h):
			if n.inside or n.sitting or n.gait != Humanoid.Gait.WALK or n.move_dir.length() < 0.1:
				continue
			var v := Vector2(n.velocity.x, n.velocity.z).length()
			if v > 0.5:
				speeds.append(v)
	speeds.sort()
	var median: float = speeds[speeds.size() / 2] if not speeds.is_empty() else 0.0
	h.note("walking speed median %.2f m/s over %d samples" % [median, speeds.size()])
	h.check(median >= 1.3 and median <= 1.5, "median walking speed %.2f m/s is within 1.3-1.5" % median)


## Backlog 4.4i: a walker waits at the curb while a car stands on the
## crossing, rather than stepping out and walking round it on the road.
func test_walker_waits_for_a_car_on_the_crossing(h: GameHarness) -> void:
	var c: Dictionary = LevelMicro.data()["crossings"][1]
	while not Crossings.walk(c):
		await h.step()
	var car: Car = Game.entity("car_civ_1")
	car.global_transform = Transform3D(Basis.looking_at(Vector3.LEFT), Vector3(c["at"], 0.5, -LevelMicro.LANE))
	car.linear_velocity = Vector3.ZERO
	var ped: Humanoid = Game.entity("npc_ped_1")
	ped.global_position = Vector3(c["at"], LevelMicro.CURB, -7.0)
	ped.velocity = Vector3.ZERO
	ped.get_node("Brain").routine = [{"pos": Vector3(c["at"], LevelMicro.CURB, 8.0), "wait_min": 5.0, "wait_max": 5.0}]
	ped.get_node("Brain")._routine_i = 0
	var stepped_out := false
	for i in 3 * 60:
		await h.step()
		stepped_out = stepped_out or ped.global_position.z > LevelMicro.ROAD_Z.x + 0.3
	h.check(not stepped_out, "the walker stays on the curb while the car is on the crossing (at %s)" % str(ped.global_position))
	car.global_position = Vector3(-60, 0.5, 60)
	var crossed_at := Vector3.INF
	for i in 30 * 60:
		await h.step()
		if ped.global_position.z > 0.0:
			crossed_at = ped.global_position
			break
	h.note("ped at %s state %d move %s vel %s" % [str(ped.global_position), ped.get_node("Brain").state, str(ped.move_dir), str(ped.velocity)])
	h.check(crossed_at != Vector3.INF and absf(crossed_at.x - c["at"]) < Crossings.HALF_WIDTH, "and crosses on the band once the car has gone (at %s)" % str(crossed_at))
