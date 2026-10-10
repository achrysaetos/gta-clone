extends RefCounted
## Generated interiors: plans valid for any footprint, buildings entered,
## climbed and left through input actions, changes kept as diffs.


func _levels(floors: int, ground := 4.0, floor_h := 3.2) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0])
	for i in floors:
		out.append(out[-1] + (ground if i == 0 else floor_h))
	return out


func _nyc_buildings() -> Array:
	var seen := {}
	var out := []
	for path in NycLevel.AREAS.values():
		for b in JSON.parse_string(FileAccess.get_file_as_string(path))["buildings"]:
			if not seen.has(b["id"]):
				seen[b["id"]] = true
				out.append(b)
	return out


func test_every_nyc_footprint_gets_a_valid_plan(h: GameHarness) -> void:
	var t0 := Time.get_ticks_msec()
	var counts := {"plans": 0, "rooms": 0, "furniture": 0, "too_small": 0, "no_stairs": 0, "floors": 0}
	var bad := []
	var buildings := _nyc_buildings()
	var plans := []
	plans.resize(buildings.size())
	var make := func(i: int) -> void:
		var b: Dictionary = buildings[i]
		var ring := NycLevel.ring(b["footprint"])
		var local := InteriorGen.frame(ring).affine_inverse() * ring
		var floors := maxi(int(b["floors"]), 1)
		var plan := InteriorGen.plan(local, _levels(floors), InteriorGen.use_for(int(b["landuse"]), floors, b["bldgclass"]), hash(b["id"]), local[0])
		plans[i] = [plan, InteriorGen.validate(plan) if not plan["floors"].is_empty() and not plan["entrance"].is_empty() else []]
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(make, buildings.size()))
	for i in buildings.size():
		var b: Dictionary = buildings[i]
		var floors := maxi(int(b["floors"]), 1)
		var plan: Dictionary = plans[i][0]
		if plan["floors"].is_empty() or plan["entrance"].is_empty():
			counts["too_small"] += 1
			continue
		counts["plans"] += 1
		counts["floors"] += plan["floors"].size()
		if floors > 1 and plan["floors"].size() == 1:
			counts["no_stairs"] += 1
		for f in [plan["floors"][0], plan["floors"][-1]]:
			counts["rooms"] += f["rooms"].size()
			counts["furniture"] += f["furniture"].size()
		var errs: Array = plans[i][1]
		if not errs.is_empty():
			bad.append("%s: %s" % [b["id"], errs[0]])
	h.note("%s in %d ms" % [str(counts), Time.get_ticks_msec() - t0])
	h.check(bad.is_empty(), "%d invalid plans, first: %s" % [bad.size(), str(bad.slice(0, 5))])
	h.check(counts["plans"] > 400, "most footprints get a plan (%d)" % counts["plans"])


func test_triangles_and_l_shapes_get_stairs_rooms_and_furniture(h: GameHarness) -> void:
	var shapes := {
		"triangle": PackedVector2Array([Vector2(0, 0), Vector2(30, 0), Vector2(0, 26)]),
		"l_shape": PackedVector2Array([Vector2(0, 0), Vector2(24, 0), Vector2(24, 9), Vector2(10, 9), Vector2(10, 22), Vector2(0, 22)]),
		"sliver": PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(40, 6), Vector2(0, 6)]),
	}
	for name_ in shapes:
		for use in InteriorGen.USES:
			var plan := InteriorGen.plan(shapes[name_], _levels(6), use, 7, Vector2(12, -5))
			var errs := InteriorGen.validate(plan)
			h.check(errs.is_empty(), "%s %s: %s" % [name_, use, str(errs.slice(0, 3))])
			h.check_eq(plan["floors"].size(), 6, "%s %s keeps all six floors" % [name_, use])
			if name_ != "sliver":
				h.check(plan["core"].get("elevator") != null, "%s %s: six floors get an elevator" % [name_, use])
			h.check(plan["floors"][1]["rooms"].size() >= 2, "%s %s: upper floor has rooms (%d)" % [name_, use, plan["floors"][1]["rooms"].size()])
			h.check(plan["floors"][1]["furniture"].size() >= 2, "%s %s: upper floor is furnished (%d)" % [name_, use, plan["floors"][1]["furniture"].size()])


func _world(b: InteriorBuilding, cell: Vector2i, f: int) -> Vector3:
	var at := InteriorGen.center(b.plan, cell)
	return b.to_global(Vector3(at.x, b.level_y(f), at.y))


## Cells from `from` to `to` on floor f, through doors, around furniture.
func _route(b: InteriorBuilding, f: int, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var p := b.plan
	var fl: Dictionary = p["floors"][f]
	var room_of: PackedInt32Array = fl["room_of"]
	var blocked := {}
	for row in fl["furniture"]:
		for c in InteriorGen._covered(p, row):
			blocked[c] = true
	var doors := {}
	for d in fl["doors"]:
		doors[[d["ca"], d["cb"]]] = true
		doors[[d["cb"], d["ca"]]] = true
	var prev := {from: from}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c == to:
			break
		for d in InteriorGen.DIRS:
			var n: Vector2i = c + d
			if prev.has(n) or not InteriorGen.inside(p, n) or blocked.has(n) or room_of[InteriorGen.idx(p, n)] < 0:
				continue
			if room_of[InteriorGen.idx(p, n)] != room_of[InteriorGen.idx(p, c)] and not doors.has([c, n]):
				continue
			prev[n] = c
			queue.append(n)
	var out: Array[Vector2i] = []
	var c := to
	while c != from:
		out.push_front(c)
		c = prev[c]
	out.push_front(from)
	return out


## Steers the player through points with movement input, tapping E at a
## shut door it is stuck against. False if a point is not reached in time.
func _walk(h: GameHarness, points: Array, timeout := 6.0) -> bool:
	for target in points:
		var frames := int(timeout * Engine.physics_ticks_per_second)
		var last: Vector3 = h.player.global_position
		var reached := false
		for i in frames:
			var to: Vector3 = target - h.player.global_position
			to.y = 0
			if to.length() < 0.35:
				reached = true
				break
			if i % 20 == 19:
				if h.player.global_position.distance_to(last) < 0.15 and h.focus() is Door and not h.focus().is_open:
					await h.tap("interact")
				last = h.player.global_position
			h.steer(to)
			await h.step()
		if not reached:
			h.release_all()
			h.note("stuck short of %s at %s" % [str(target), str(h.player.global_position)])
			return false
	h.release_all()
	await h.step(5)
	return true


## Points from outside the street door, through it, to a cell on floor 0.
func _walk_in_points(b: InteriorBuilding, to: Vector2i) -> Array:
	var e: Dictionary = b.plan["entrance"]
	var out := Vector2(e["out"])
	var door := InteriorGen.edge_mid(b.plan, e["cell"], e["out"])
	var pts := [b.to_global(Vector3(door.x + out.x * 2.5, 0.1, door.y + out.y * 2.5)), b.to_global(Vector3(door.x + out.x * 1.2, 0.1, door.y + out.y * 1.2))]
	for c in _route(b, 0, e["cell"], to):
		pts.append(_world(b, c, 0))
	return pts


## Front-left (up) cell, landing cells and front-right (arrival) cell of the core.
func _stair_cells(b: InteriorBuilding) -> Dictionary:
	var core: Dictionary = b.plan["core"]
	var o: Vector2i = core["origin"]
	var u: Vector2i = core["up"]
	var r: Vector2i = core["right"]
	return {"up": o - u, "foot": o, "top_a": o + u * (InteriorGen.RUN_CELLS - 1), "land_a": o + u * InteriorGen.RUN_CELLS,
		"land_b": o + r + u * InteriorGen.RUN_CELLS, "top_b": o + r, "arrive": o + r - u}


func test_walk_in_up_the_stairs_and_back_out(h: GameHarness) -> void:
	var b := Interiors.building("apt_nw")
	h.check(b != null and b.floor_count() == 4, "the north-west walk-up is generated with four floors")
	var s := _stair_cells(b)
	var start: Vector3 = _walk_in_points(b, s["up"])[0]
	h.player.global_position = start
	await h.step(10)
	h.check(b.loaded, "built on approach")
	var ok := await _walk(h, _walk_in_points(b, s["up"]))
	h.check(ok, "walked in through the street door to the stairs")
	h.check(b.contains(h.player.global_position), "inside the building")
	await h.shot("interiors_01_ground_floor")
	for f in 3:
		ok = await _walk(h, [_world(b, s["up"], f), _world(b, s["foot"], f), _world(b, s["top_a"], f), _world(b, s["land_a"], f), _world(b, s["land_b"], f),
			_world(b, s["top_b"], f), _world(b, s["arrive"], f + 1)])
		h.check(ok, "climbed from floor %d" % f)
		h.check(absf(h.player.global_position.y - b.level_y(f + 1)) < 0.3, "standing on floor %d (y %.2f, want %.2f)" % [f + 1, h.player.global_position.y, b.level_y(f + 1)])
		h.check_eq(b.floor_now, f + 1, "contents follow the player up")
		await h.step(2)
		h.check(b._inner[f + 1].visible and not b._inner[f].visible and b._floors[f].visible, "floor %d is shown inside, the one below as walls" % (f + 1))
		if f == 0:
			await h.shot("interiors_02_first_floor")
	await h.shot("interiors_03_top_floor")
	for f in range(3, 0, -1):
		ok = await _walk(h, [_world(b, s["arrive"], f), _world(b, s["top_b"], f - 1), _world(b, s["land_b"], f - 1), _world(b, s["land_a"], f - 1),
			_world(b, s["top_a"], f - 1), _world(b, s["foot"], f - 1), _world(b, s["up"], f - 1)])
		h.check(ok, "came down to floor %d" % (f - 1))
	h.check_eq(b.floor_now, 0, "back on the ground floor")
	var back := _walk_in_points(b, s["up"])
	back.reverse()
	ok = await _walk(h, back)
	h.check(ok, "walked back out of the street door")
	h.check(not b.contains(h.player.global_position), "outside again")
	await h.step(2)
	h.check(b._exterior_meshes.all(func(g): return g.visible), "the facade shows again from outside")


func _face(h: GameHarness, target: Vector3) -> void:
	var dir := target - h.player.global_position
	h.player.rotation.y = atan2(-dir.x, -dir.z)
	h.player.velocity = Vector3.ZERO
	await h.step(3)


func test_the_elevator_rides_between_floors_loading_only_the_target(h: GameHarness) -> void:
	var b := Interiors.building("office_n")
	h.check(b != null and b.floor_count() == 5, "the office is generated with five floors")
	var core: Dictionary = b.plan["core"]
	h.check(core["elevator"] != null, "five floors get an elevator")
	var front: Vector2i = core["elevator_front"]
	h.player.global_position = _walk_in_points(b, front)[0]
	await h.step(10)
	h.check(await _walk(h, _walk_in_points(b, front)), "walked in to the elevator")
	var lift_at := b.to_global(Vector3(InteriorGen.edge_mid(b.plan, front, core["up"]).x, 0, InteriorGen.edge_mid(b.plan, front, core["up"]).y))
	for f in range(1, 5):
		var before: Node = b._contents
		await _face(h, lift_at)
		h.check(h.focus() is Elevator, "the elevator is the focus on floor %d (got %s)" % [f - 1, str(h.focus())])
		await h.tap("interact")
		await h.step(3)
		h.check(absf(h.player.global_position.y - b.level_y(f)) < 0.3, "rode up to floor %d (y %.2f)" % [f, h.player.global_position.y])
		h.check_eq(b.floor_now, f, "the target floor is loaded")
		h.check(not is_instance_valid(before), "the floor left behind is unloaded")
		h.check(b._contents.get_children().filter(func(n): return n is Elevator).size() == 1, "one elevator call point on the floor")
		if f == 2:
			await h.shot("interiors_04_office_floor")
	for f in range(3, -1, -1):
		await _face(h, lift_at)
		await h.tap("interact_alt")
		await h.step(3)
		h.check_eq(b.floor_now, f, "rode down to floor %d" % f)
	h.check(absf(h.player.global_position.y - b.level_y(0)) < 0.3, "back in the lobby")
	var back := _walk_in_points(b, front)
	back.reverse()
	h.check(await _walk(h, back), "walked back out")


func test_built_on_approach_and_freed_on_leave(h: GameHarness) -> void:
	var b := Interiors.building("apt_nw")
	h.player.global_position = Vector3(-36, 0.12, 60)
	await h.step(3)
	h.player.global_position = Vector3(-36, 0.12, 17)
	await h.step(3)
	h.check(not b.loaded and b._floors.is_empty() and b._contents == null, "nothing built %.0f m away" % b._distance(h.player.global_position))
	h.check(b.find_children("Floor*", "", false, false).is_empty(), "no floor nodes while far")
	var steps := 0
	while not b.loaded and steps < 600:
		h.steer(Vector3(0, 0, -1))
		await h.step()
		steps += 1
	h.release_all()
	var d := b._distance(h.player.global_position)
	h.check(b.loaded, "built on approach")
	h.check(d < InteriorBuilding.LOAD_RADIUS + 0.5 and d > InteriorBuilding.LOAD_RADIUS - 2.0, "built at %.1f m, the load radius" % d)
	await h.step(30)
	h.check_eq(b._floors.filter(func(n): return n != null).size(), 4, "every floor built a slice at a time")
	h.player.global_position = Vector3(-30, 0.12, 40)
	await h.step(3)
	h.check(not b.loaded and b._contents == null, "freed on leave")
	await h.step(2)
	h.check(b.find_children("Floor*", "", false, false).is_empty(), "floor nodes gone after leaving")


func _live(b: InteriorBuilding, pred: Callable) -> Array:
	return b._live.keys().filter(func(k): return is_instance_valid(b._live[k]) and pred.call(b._live[k]))


func test_changes_survive_leaving_and_save_load(h: GameHarness) -> void:
	var b := Interiors.building("apt_nw")
	var s := _stair_cells(b)
	h.player.global_position = _walk_in_points(b, s["up"])[0]
	await h.step(10)
	h.check(await _walk(h, _walk_in_points(b, s["up"])), "walked in")
	var props := _live(b, func(n): return n is Destructible)
	h.check(props.size() >= 3, "the ground floor is furnished (%d)" % props.size())
	var broken_key: String = props[0]
	var moved_key: String = props[1]
	b._live[broken_key].take_damage(10000.0, h.player, b._live[broken_key].global_position, Vector3.FORWARD)
	var moved_to: Vector3 = b._live[moved_key].global_position + Vector3(0.3, 0, 0.2)
	b._live[moved_key].global_position = moved_to
	var door_key: String = _live(b, func(n): return n is Door)[0]
	b._live[door_key].locked = true
	var lift_key := ""
	for k in props:
		if Destructible.KINDS[b._live[k].kind].has("mass") and k != broken_key and k != moved_key:
			lift_key = k
	h.check(lift_key != "", "something on the ground floor can be carried")
	if lift_key != "":
		h.check(Verbs.perform(h.player, "lift", b._live[lift_key]), "picked it up")
	var carried: Node = h.player.carrying
	h.player.global_position = Vector3(-30, 0.12, 40)
	await h.step(5)
	h.check(not b.loaded, "left and unloaded")
	h.check(b.diff.get(lift_key, {}).get("gone", false), "the carried piece is recorded as taken")
	h.check(is_instance_valid(carried) and h.player.carrying == carried, "the carried piece left with its carrier")
	h.player.carry(null)
	h.player.global_position = _walk_in_points(b, s["up"])[1]
	await h.step(5)
	var check := func(bld: InteriorBuilding, tag: String) -> void:
		h.check(bld._live.has(broken_key) and bld._live[broken_key].broken, "%s: broken stays broken" % tag)
		h.check(bld._live.has(moved_key) and bld._live[moved_key].global_position.distance_to(moved_to) < 0.05, "%s: moved stays moved" % tag)
		h.check(bld._live.has(door_key) and bld._live[door_key].locked, "%s: locked door stays locked" % tag)
		h.check(not bld._live.has(lift_key), "%s: taken stays gone" % tag)
	check.call(b, "re-entered")
	SaveSystem.save("test_interiors")
	await SaveSystem.load_slot("test_interiors")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveSystem.path_for("test_interiors")))
	await h.step(5)
	var b2 := Interiors.building("apt_nw")
	h.check(b2 != b and b2.loaded, "the rebuilt world rebuilt the building near the player")
	check.call(b2, "after load")


func test_a_resident_walks_home_to_a_generated_room(h: GameHarness) -> void:
	var b := Interiors.building("apt_nw")
	var places: Dictionary = h.world.get_tree().get_nodes_in_group("npc")[0].get_node("Brain").places
	Interiors.house(places, "home_apt_nw", b)
	var home: Vector3 = places["home_apt_nw"]["pos"]
	h.check(b.contains(home), "home_apt_nw points inside the generated building")
	var room := -1
	var l := b.to_local(home)
	var cell := Vector2i(((Vector2(l.x, l.z) - b.plan["origin"]) / InteriorGen.CELL).floor())
	room = b.plan["floors"][0]["room_of"][InteriorGen.idx(b.plan, cell)]
	h.check(room > 0 and b.plan["floors"][0]["rooms"][room]["type"] in ["bedroom", "living"], "it is a generated bedroom or living room (room %d)" % room)
	var resident: Humanoid = null
	for n in h.world.get_tree().get_nodes_in_group("npc"):
		var brain = n.get_node("Brain")
		if brain.schedule.any(func(r): return r["place"] == "home_apt_nw"):
			resident = n
	h.check(resident != null, "someone lives there")
	if resident == null:
		return
	await h.set_hour(23.0)
	var brain = resident.get_node("Brain")
	resident.set_inside(false)
	brain._inside_place = ""
	var e: Dictionary = b.plan["entrance"]
	var door := InteriorGen.edge_mid(b.plan, e["cell"], e["out"]) + Vector2(e["out"]) * 3.0
	resident.global_position = b.to_global(Vector3(door.x, 0.1, door.y))
	h.player.global_position = resident.global_position + Vector3(3, 0, 3)
	var went_in := false
	for i in 900:
		await h.step()
		if resident.inside:
			went_in = true
			break
	h.check(went_in, "the resident went home (at %s, home %s)" % [str(resident.global_position), str(home)])
	h.check(resident.global_position.distance_to(home) < 1.5 and b.contains(resident.global_position), "inside the generated room, not at the front door")


## Frame times while the player walks up to, into, up, down and out of a
## six-floor building placed through the NYC-facing API with its own shell.
func test_entering_and_leaving_six_floors_does_not_hitch(h: GameHarness) -> void:
	var ring := PackedVector2Array([Vector2(41.5, -43.5), Vector2(53.5, -43.5), Vector2(53.5, -36), Vector2(48, -36), Vector2(48, -28.5), Vector2(41.5, -28.5)])
	var b := InteriorBuilding.create({"id": "perf_tower", "footprint": ring, "floors": 6, "use": "tower", "seed": 11,
		"entrance": Vector2(40, -40), "floor_h": 3.2, "skeleton": true})
	h.world.get_node("Content").add_child(b)
	await h.step(2)
	h.check_eq(b.floor_count(), 6, "six floors")
	h.check(b.plan["core"]["elevator"] != null, "with an elevator")
	h.player.global_position = Vector3(38.5, 0.15, -72)
	await h.step(5)
	h.check(not b.loaded, "not built from %.0f m" % b._distance(h.player.global_position))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var samples: Array[float] = []
	var events := {}
	var t := [Time.get_ticks_usec(), [b.loaded, b.floor_now, b._jobs.size()]]
	var sample := func() -> void:
		var now := Time.get_ticks_usec()
		samples.append((now - t[0]) / 1000.0)
		t[0] = now
		var state := [b.loaded, b.floor_now, b._jobs.size()]
		if state != t[1]:
			events[samples.size()] = true
		t[1] = state
	var tick := func(_x = null) -> void: sample.call()
	h.tree.physics_frame.connect(tick)
	var front: Vector2i = b.plan["core"]["elevator_front"]
	var pts := _walk_in_points(b, front)
	var ok := await _walk(h, [Vector3(38.5, 0.15, pts[0].z)] + pts, 12.0)
	h.check(ok, "walked in to the elevator")
	await h.shot("interiors_05_tower_lobby")
	var lift_at := b.to_global(Vector3(InteriorGen.edge_mid(b.plan, front, b.plan["core"]["up"]).x, 0, InteriorGen.edge_mid(b.plan, front, b.plan["core"]["up"]).y))
	for f in 5:
		await _face(h, lift_at)
		await h.tap("interact")
	h.check_eq(b.floor_now, 5, "rode to the top")
	await h.shot("interiors_06_tower_top")
	for f in 5:
		await _face(h, lift_at)
		await h.tap("interact_alt")
	h.check_eq(b.floor_now, 0, "rode back down")
	var back := pts.duplicate()
	back.reverse()
	ok = await _walk(h, back + [Vector3(38.5, 0.15, pts[0].z), Vector3(38.5, 0.15, -82)], 16.0)
	h.check(ok, "walked back out and away")
	await h.step(5)
	h.tree.physics_frame.disconnect(tick)
	h.check(not b.loaded, "freed after leaving")
	var over := samples.filter(func(ms): return ms > 33.0)
	# A build, unload or floor swap costs the frame it happens in and the one that renders it.
	var hitches := []
	for i in samples.size():
		if samples[i] > 33.0 and (events.has(i) or events.has(i - 1)):
			hitches.append(snappedf(samples[i], 0.1))
	var at_events := []
	for i in events:
		at_events.append(snappedf(maxf(samples[i - 1], samples[mini(i, samples.size() - 1)]), 0.1))
	var sorted := samples.duplicate()
	sorted.sort()
	h.note("%s frames=%d p50=%.2f p95=%.2f max=%.2f; over 33 ms: %d in all, %d at the %d build/unload/floor-change frames; event frame ms %s" % [
		"rendered" if h.windowed() else "sim-only", samples.size(), sorted[sorted.size() / 2], sorted[int(sorted.size() * 0.95)], sorted[-1],
		over.size(), hitches.size(), events.size(), str(at_events)])
	h.check(hitches.size() <= 1, "at most one frame over 33 ms where the building builds, unloads or swaps floors (%s)" % str(hitches))


## The NYC path: the Flatiron's wedge footprint through Interiors.nyc_spec,
## planned on a worker thread, with a lift up all its floors.
func test_the_flatiron_wedge_is_enterable_through_the_nyc_api(h: GameHarness) -> void:
	var tower: Dictionary = NycLevel.data("nyc")["towers"].filter(func(t): return t["name"] == "Flatiron Building")[0]
	var spec := Interiors.nyc_spec(tower, 60.0)
	var b := InteriorBuilding.create(spec)
	h.world.get_node("Content").add_child(b)
	await h.step(2)
	h.check(b.plan.is_empty() and not b.loaded, "no plan and nothing built while far")
	var mid := Vector2.ZERO
	for v in spec["footprint"]:
		mid += v
	mid /= spec["footprint"].size()
	h.player.global_position = Vector3(mid.x + 30.0, 80.0, mid.y)
	h.player.velocity = Vector3.ZERO
	var frames := 0
	while not b.loaded and frames < 120:
		h.player.global_position = Vector3(mid.x + 30.0, 80.0, mid.y)
		await h.step()
		frames += 1
	h.check(b.loaded, "planned off the main thread and built on approach (%d frames)" % frames)
	h.check(InteriorGen.validate(b.plan).is_empty(), "the wedge's plan is valid: %s" % str(InteriorGen.validate(b.plan).slice(0, 3)))
	var top := b.floor_count() - 1
	h.check(top >= 15 and b.plan["core"]["elevator"] != null, "a tower of %d floors with an elevator" % (top + 1))
	var front: Vector2i = b.plan["core"]["elevator_front"]
	h.player.global_position = _world(b, front, 0) + Vector3.UP * 0.1
	await h.step(5)
	h.check_eq(b.floor_now, 0, "standing in the lobby")
	var lift_at := b.to_global(Vector3(InteriorGen.edge_mid(b.plan, front, b.plan["core"]["up"]).x, 60.0, InteriorGen.edge_mid(b.plan, front, b.plan["core"]["up"]).y))
	for f in top:
		await _face(h, lift_at)
		await h.tap("interact")
	h.check_eq(b.floor_now, top, "rode to the top floor")
	h.check(absf(h.player.global_position.y - b.to_global(Vector3(0, b.level_y(top), 0)).y) < 0.3, "standing on the top floor")
	await h.shot("interiors_07_flatiron_top")
	var e: Dictionary = b.plan["entrance"]
	h.check(b.plan["floors"][0]["room_of"][InteriorGen.idx(b.plan, e["cell"])] == 0, "the street door opens into the lobby")
