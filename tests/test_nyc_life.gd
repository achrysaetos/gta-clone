extends RefCounted
## Manhattan as the playable game: enterable towers, residents living and
## working in generated rooms, NYC jobs.

const METLIFE_BIN := "bin1016741"
## Walking and elevator helpers shared with the interiors suite.
var walk = preload("res://tests/test_interiors.gd").new()


func _boot(h: GameHarness, level := "nyc") -> void:
	var t0 := Time.get_ticks_msec()
	h.world.level = level
	await h.world.rebuild(h.world.world_seed)
	await h.step(30)
	var map := h.world.get_world_3d().navigation_map
	for i in 600:
		if NavigationServer3D.map_get_closest_point(map, h.player.global_position) != Vector3.ZERO:
			break
		await h.step()
	h.world.hud._help_t = 0.0
	h.note("%s build %d ms" % [level, Time.get_ticks_msec() - t0])


func _interiors(h: GameHarness) -> NycInteriors:
	return h.world.find_child("NycInteriors", true, false)


func test_every_tower_is_enterable_with_its_pluto_floors_and_use(h: GameHarness) -> void:
	await _boot(h)
	var rows := _interiors(h).rows
	var data := NycLevel.data()
	var usable: Array = data["towers"].filter(func(t): return absf(NycFacade.area(t["footprint"])) >= NycInteriors.MIN_AREA)
	h.note("%d of %d towers have a usable footprint" % [usable.size(), data["towers"].size()])
	h.check_eq(rows.size(), usable.size(), "a generated building per usable tower")
	var wrong := []
	for t in usable:
		var b := _interiors(h).building(t["id"])
		var floors := maxi(t["floors"], 1)
		if b == null or b.spec["floors"] != floors or b.spec["use"] != InteriorGen.use_for(t["landuse"], floors) or b.spec["exterior"].name != t["id"]:
			wrong.append(t["id"])
	h.check(wrong.is_empty(), "every building carries its tower's PLUTO floors and use: %s" % str(wrong.slice(0, 4)))


func test_ride_the_met_life_elevator_to_a_high_floor_and_back(h: GameHarness) -> void:
	await _boot(h)
	var b := _interiors(h).building(METLIFE_BIN)
	var row: Dictionary = _interiors(h).rows.filter(func(r): return r["bld"] == b)[0]
	h.check(row["skeleton"] or not row["shape"].disabled, "the tower is solid while its interior is not built")
	h.check(_interiors(h).rows.all(func(r): return not r["bld"].loaded), "no tower builds its interior until the player walks up to its door")
	var door: Vector2 = NycLevel.data()["doors"][METLIFE_BIN]
	h.player.global_position = Vector3(door.x, NycLevel.CURB + 0.1, door.y)
	var frames := 0
	while not b.loaded and frames < 120:
		await h.step()
		frames += 1
	await h.step(5)
	h.check(b.loaded, "Met Life built on approach (%d frames)" % frames)
	h.check(row["shape"].disabled, "the generated outer walls stand in for the tower's solid collider")
	var core: Dictionary = b.plan["core"]
	h.check(core.get("elevator") != null and b.floor_count() == 51, "51 floors with an elevator (%d)" % b.floor_count())
	var front: Vector2i = core["elevator_front"]
	var path: Array = walk._walk_in_points(b, front)
	h.player.global_position = path[0]
	await h.step(5)
	h.check(await walk._walk(h, path), "walked in from the street to the elevator")
	h.check(b.contains(h.player.global_position), "inside the lobby")
	await h.shot("nycsys_metlife_lobby")
	var lift: Vector2 = InteriorGen.edge_mid(b.plan, front, core["up"])
	var lift_at := b.to_global(Vector3(lift.x, 0, lift.y))
	var high := 40
	for f in range(1, high + 1):
		await walk._face(h, lift_at)
		await h.tap("interact")
		await h.step(2)
	h.check_eq(b.floor_now, high, "rode up to floor %d" % high)
	h.check(absf(h.player.global_position.y - b.to_global(Vector3(0, b.level_y(high), 0)).y) < 0.3, "standing on floor %d, %.0f m up" % [high, h.player.global_position.y])
	var rooms: Array = b.plan["floors"][high]["rooms"].map(func(r): return r["type"])
	h.check("open_office" in rooms, "an office floor: %s" % str(rooms))
	h.world.camera.zoom = 16.0
	await h.seconds(0.5)
	await h.shot("nycsys_metlife_high_office")
	for f in range(high - 1, -1, -1):
		await walk._face(h, lift_at)
		await h.tap("interact_alt")
		await h.step(2)
	h.check_eq(b.floor_now, 0, "rode back down to the lobby")
	var back: Array = walk._walk_in_points(b, front)
	back.reverse()
	h.check(await walk._walk(h, back), "walked back out to the street")
	h.check(not b.contains(h.player.global_position), "outside again")


## Sidewalk spots among towers: Met Life at 24th/Madison, One Madison at
## 23rd, E 25th St under the 135 m tower, and the storefronts on 23rd St.
const FADE_SPOTS := [Vector3(79.0, NycLevel.CURB, 50.0), Vector3(70.0, NycLevel.CURB, 142.0), Vector3(100.0, NycLevel.CURB, -27.0), Vector3(-165.0, NycLevel.CURB, 141.0)]


func test_the_fade_is_soft_and_only_on_towers_that_hide_the_player(h: GameHarness) -> void:
	await _boot(h)
	var view: NycView = h.world.find_child("NycView", true, false)
	var towers := {}
	for t in NycLevel.data()["towers"]:
		towers[t["id"]] = t
	var beside := []
	for spot: Vector3 in FADE_SPOTS:
		h.player.global_position = spot
		h.world.camera.snap()
		await h.seconds(0.6)
		var to_cam: Vector3 = h.world.camera.global_basis.z
		var p := h.player.global_position
		h.check(view.keep(p + Vector3.UP + to_cam * 12.0) == 0.0, "nothing of a faded wall is left on the sight line at %s, so no veil shows its edge" % str(spot))
		var space := h.player.get_world_3d().direct_space_state
		var hiding := {}
		for y in [0.4, 1.6]:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * y, p + Vector3.UP * y + to_cam * 150.0, Layers.WORLD))
			var tower := NycView.tower_of(hit.get("collider"))
			if tower:
				hiding[tower] = true
		h.check(hiding.keys().all(func(t): return view.gates.get(t, 0.0) == 1.0), "the towers hiding the player at %s fade fully" % str(spot))
		for t: Node3D in h.tree.get_nodes_in_group("occluder"):
			if view.gates.has(t) or Vector2(t.global_position.x, t.global_position.z).distance_to(Vector2(p.x, p.z)) > 400.0:
				continue
			if _in_cone(view, towers[String(t.name)]):
				beside.append(t.name)
	h.note("towers inside a fade cone but hiding nobody, left solid: %s" % str(beside))
	h.check(not beside.is_empty(), "the cone reaches towers that hide nobody, and they stay solid")


func _in_cone(view: NycView, t: Dictionary) -> bool:
	var ring: PackedVector2Array = t["footprint"]
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		for k in int(a.distance_to(b) / 1.5) + 1:
			var v := a.lerp(b, k * 1.5 / maxf(a.distance_to(b), 0.01))
			for y in range(0, int(t["height"]), 2):
				if view.keep(Vector3(v.x, y, v.y)) < 1.0:
					return true
	return false


func test_residents_live_and_work_in_generated_rooms_of_the_right_use(h: GameHarness) -> void:
	await _boot(h)
	var data := NycLevel.data()
	var lived: Dictionary = data["lived_in"]
	var mgr := _interiors(h)
	var residents := h.tree.get_nodes_in_group("npc").filter(func(n): return not n.get_node("Brain").schedule.is_empty())
	h.note("%d residents, %d homes, %d workplaces generated; %d towers" % [residents.size(), lived.values().count("home"), lived.values().count("work"), data["towers"].size()])
	h.check_eq(residents.size(), NycLevel.LIFE["nyc"]["residents"], "the level's resident count")
	var wrong := []
	var kinds := {}
	for n in residents:
		for row in n.get_node("Brain").schedule:
			var place: String = row["place"]
			kinds[place.get_slice("_", 0)] = true
			if not (place.begins_with("home_") or place.begins_with("work_")):
				continue
			var kind := place.left(4)
			var bld := mgr.building(place.substr(5))
			var want: Array = NycInteriors.ROOMS[kind]
			var at: Vector3 = n.get_node("Brain").places[place]["pos"]
			var room := _room_at(bld, at)
			if bld == null or lived.get(place.substr(5)) != kind or not (room in want):
				wrong.append("%s %s in %s" % [n.display_name, place, room])
	h.note("rooms off: %s" % str(wrong.slice(0, 6)))
	h.check(wrong.is_empty(), "every home is a bedroom or living room of a residential building and every job an office room")
	for k in ["home", "work", "food", "bench", "stroll"]:
		h.check(kinds.has(k), "schedules use NYC %s places" % k)
	h.check(residents.any(func(n): return n.get_node("Brain").schedule.any(func(r): return r["place"] == "food_kiosk")), "someone eats at the park kiosk")


func _room_at(bld: InteriorBuilding, at: Vector3) -> String:
	if bld == null:
		return ""
	var l := bld.to_local(at)
	var c := Vector2i(((Vector2(l.x, l.z) - bld.plan["origin"]) / bld.plan["cell"]).floor())
	if not InteriorGen.inside(bld.plan, c):
		return "outside"
	var id: int = bld.plan["floors"][0]["room_of"][InteriorGen.idx(bld.plan, c)]
	return bld.plan["floors"][0]["rooms"][id]["type"] if id >= 0 else ""


func test_a_resident_walks_in_from_the_street_to_its_room(h: GameHarness) -> void:
	await _boot(h)
	var mgr := _interiors(h)
	var n: Humanoid = null
	for r in h.tree.get_nodes_in_group("npc"):
		var s: Array = r.get_node("Brain").schedule
		if not s.is_empty() and s[0]["place"].begins_with("home_"):
			n = r
			break
	var brain: NpcBrain = n.get_node("Brain")
	var home: String = brain.schedule[0]["place"]
	var bld := mgr.building(home.substr(5))
	var door: Vector2 = NycLevel.data()["doors"][home.substr(5)]
	await h.set_hour(23.0)
	h.player.global_position = Vector3(door.x + 4.0, NycLevel.CURB + 0.1, door.y + 4.0)
	n.set_inside(false)
	n.global_position = Vector3(door.x, NycLevel.CURB + 0.1, door.y)
	var arrived := false
	for i in 1800:
		await h.step()
		if n.inside:
			arrived = true
			break
	h.check(arrived, "%s walked home from the sidewalk (at %s)" % [n.display_name, str(n.global_position)])
	h.check(bld.contains(n.global_position) and _room_at(bld, n.global_position) in NycInteriors.ROOMS["home"], "and is in a %s of %s" % [_room_at(bld, n.global_position), home])


func test_residents_far_away_or_indoors_sleep(h: GameHarness) -> void:
	await _boot(h)
	await h.set_hour(12.5)
	await h.seconds(1.5)
	var crowd: NycCrowd = h.world.find_child("NycCrowd", true, false)
	var residents := h.tree.get_nodes_in_group("npc").filter(func(n): return not n.get_node("Brain").schedule.is_empty())
	var far := residents.filter(func(n): return n.global_position.distance_to(h.player.global_position) > NycCrowd.FAR)
	h.note("at 12:30: %d residents, %d asleep, %d far, %d indoors" % [residents.size(), crowd.asleep.size(), far.size(), residents.filter(func(n): return n.inside).size()])
	h.check(far.all(func(n): return crowd.asleep.has(n) and not n.can_process()), "every resident beyond %d m sleeps" % NycCrowd.FAR)
	var park := residents.filter(func(n): return n.get_node("Brain").schedule[Population.current(n.get_node("Brain").schedule, h.world.hour())]["place"].begins_with("bench_park"))
	h.check(not park.is_empty(), "someone is due on a park bench at lunch")
	var sitter: Humanoid = park[0]
	h.player.global_position = sitter.get_node("Brain").places[sitter.get_node("Brain").schedule[Population.current(sitter.get_node("Brain").schedule, h.world.hour())]["place"]]["pos"] + Vector3(6, 0.1, 0)
	await h.seconds(1.5)
	h.check(not crowd.asleep.has(sitter) and sitter.can_process(), "%s wakes when the player comes near" % sitter.display_name)
	h.check(sitter.global_position.distance_to(h.player.global_position) < 30.0, "and is at the park for lunch (%.0f m away)" % sitter.global_position.distance_to(h.player.global_position))


func _hire(h: GameHarness, giver: Humanoid, ask: String, job: String) -> void:
	var offer := await JobKit.ask(h, giver, ask)
	h.check_eq(offer.get("args", {}).get("job"), job, "%s offers %s" % [giver.display_name, job])
	var yes := await JobKit.ask(h, giver, "Yeah, I'm in.")
	h.check_eq(yes.get("action"), "hire", "saying yes hires")
	h.check_eq(JobKit.career(h).state(job), "active", "%s is active" % job)
	await JobKit.close(h)


func _turn_in(h: GameHarness, giver: Humanoid, job: String) -> void:
	var r := await JobKit.ask(h, giver, "It's done.")
	h.check_eq(r.get("action"), "turn_in", "%s takes %s back" % [giver.display_name, job])
	h.check_eq(JobKit.career(h).state(job), "done", "%s is done" % job)
	await JobKit.close(h)


func test_nyc_delivery_across_the_park(h: GameHarness) -> void:
	await _boot(h)
	var rosa: Humanoid = Game.entity("npc_nyc_cook")
	var theo: Humanoid = Game.entity("npc_nyc_customer")
	DialogueScenes.freeze(theo)
	await _hire(h, rosa, "Got any work for me?", "nyc_delivery")
	h.check("takeout" in h.player.inventory, "Rosa handed over the takeout")
	var from := h.player.global_position
	var walked := await h.walk_to(theo.global_position + Vector3(1.2, 0, 0), 60.0, 1.0)
	h.check(walked, "walked across the park to Theo (%.0f m)" % from.distance_to(h.player.global_position))
	await JobKit.face(h, theo.global_position, h.player.global_position)
	await h.tap("interact")
	await h.step(3)
	h.check("takeout" in theo.inventory, "E gave Theo the takeout")
	h.check(JobKit.career(h).steps_done("nyc_delivery"), "the step latched")
	var money := h.player.money
	await _turn_in(h, rosa, "nyc_delivery")
	h.check_eq(h.player.money - money, 20, "paid $20")


func test_nyc_fetch_from_the_newsstand(h: GameHarness) -> void:
	await _boot(h)
	var lou: Humanoid = Game.entity("npc_nyc_fence")
	await _hire(h, lou, "Got work?", "nyc_fetch")
	var watch: Pickup = Game.entity("pickup_nyc_watch")
	h.check(watch != null, "a watch sits on a newsstand")
	var view: NycView = h.world.find_child("NycView", true, false)
	var stand: Vector3 = view.decor.filter(func(d): return d["kind"] == "newsstand")[0]["pos"]
	var out := watch.global_position - stand
	out.y = 0.0
	await JobKit.face(h, watch.global_position, watch.global_position + out.normalized() * 2.0, 0.9)
	h.check(h.focus() == watch, "the watch is the focus (got %s)" % str(h.focus()))
	await h.tap("interact_alt")
	h.check(watch.taken and "watch" in h.player.stolen, "stole the watch")
	h.check(JobKit.career(h).steps_done("nyc_fetch"), "the step latched")
	var money := h.player.money
	await _turn_in(h, lou, "nyc_fetch")
	h.check_eq(h.player.money - money, 60, "paid $60")


func test_nyc_getaway_down_fifth_avenue(h: GameHarness) -> void:
	await _boot(h)
	JobKit.career(h).rep["street"] = 10.0
	var dee: Humanoid = Game.entity("npc_nyc_crew")
	await _hire(h, dee, "Need a driver? Any work?", "nyc_getaway")
	await h.step(5)
	h.check(dee.get_node("Brain").following(), "Dee follows after the talk")
	var car: Car = Game.entity("car_player")
	h.check(await h.walk_to(car.exit_position(), 15.0, 0.8), "walked to the car")
	for i in 400:
		await h.step()
		if Vector2(dee.global_position.x - car.global_position.x, dee.global_position.z - car.global_position.z).length() < 3.0:
			break
	await h.tap("interact")
	h.check(h.player.vehicle == car, "the player drives")
	var boarded := false
	for i in 200:
		await h.step()
		if dee.inside:
			boarded = true
			break
	h.check(boarded, "Dee got in")
	h.check(await h.drive_route([Vector3(-82.0, 0, 235.0)], 30.0, 6.0, 14.0), "drove down 5th Ave (car at %s)" % str(car.global_position))
	await h.tap("interact")
	await h.step(10)
	h.check(JobKit.career(h).steps_done("nyc_getaway"), "the step latched from where Dee stands (%s)" % str(dee.global_position))
	await h.shot("nycsys_getaway_fifth")
	var money := h.player.money
	await _turn_in(h, dee, "nyc_getaway")
	h.check_eq(h.player.money - money, 40, "paid $40")


func test_nyc_levels_load_their_saved_navmesh(h: GameHarness) -> void:
	for level in NycLevel.AREAS:
		var t0 := Time.get_ticks_msec()
		h.world.level = level
		await h.world.rebuild(h.world.world_seed)
		var ms := Time.get_ticks_msec() - t0
		var cache: NycNavCache = NycBuilder.baked[level]
		h.note("%s built in %d ms with %d saved navmesh tiles" % [level, ms, cache.tiles.size()])
		h.check(cache.resource_path != "", "%s loads its saved navmesh instead of baking (stale: run tools/import_nyc/bake_nav.sh)" % level)


func test_nycsys_shots(h: GameHarness) -> void:
	await _boot(h)
	if not h.windowed():
		h.note("windowed only: the park at lunch and 5th Ave traffic")
		return
	h.player.global_position = Vector3(-2, NycLevel.CURB, 14)
	h.world.camera.zoom = 30.0
	await h.set_hour(12.95)
	h.world.camera.snap()
	await h.seconds(4.0)
	var crowd: NycCrowd = h.world.find_child("NycCrowd", true, false)
	var out := h.tree.get_nodes_in_group("npc").filter(func(n): return n.visible and not crowd.asleep.has(n) and n.global_position.distance_to(h.player.global_position) < 50.0)
	h.note("residents out within 50 m of the park benches at 12:57: %d" % out.size())
	h.world.hud._help_t = 0.0
	await h.step(2)
	await h.shot("nycsys_park_lunch")
	h.player.global_position = Vector3(-72.0, NycLevel.CURB, 75.0)
	h.world.camera.yaw = 135.0
	h.world.camera.zoom = 70.0
	await h.set_hour(15.0)
	h.world.camera.snap()
	await h.seconds(6.0)
	h.world.hud._help_t = 0.0
	await h.step(2)
	await h.shot("nycsys_fifth_ave_traffic")
