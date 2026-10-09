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
