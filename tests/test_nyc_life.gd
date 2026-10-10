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
	h.check(not row["shape"].disabled, "the tower is solid while its interior is not built")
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
