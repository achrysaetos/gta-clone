extends RefCounted
## The imported Flatiron box (NycLevel), built from NYC open data by
## tools/import_nyc. Source facts below were read from the live datasets on
## 2026-10-10; tools/import_nyc/SOURCES.md has the URLs.

## Building Footprints (5zhs-2jue), BIN 1016278 "Flatiron Building":
## height_roof 300.29 ft.
const FLATIRON_BIN := "bin1016278"
const FLATIRON_HEIGHT_M := 300.29 * 0.3048
## Footprints in the box with feature_code 2100/5100 (building, under
## construction), counted by the importer before it drops sub-2 m sheds.
const SOURCE_KEY := "buildings_in_box"


func _boot(h: GameHarness) -> void:
	var t0 := Time.get_ticks_msec()
	h.world.level = "nyc"
	await h.world.rebuild(h.world.world_seed)
	await h.step(30)
	h.world.hud._help_t = 0.0
	h.note("nyc build %d ms" % (Time.get_ticks_msec() - t0))


func _tower(id: String) -> StaticBody3D:
	for t in Game.world.get_tree().get_nodes_in_group("occluder"):
		if t.name == id:
			return t
	return null


func _junction(data: Dictionary, a: String, b: String) -> Vector3:
	for j in data["junctions"]:
		if j["streets"] == [a, b]:
			return Vector3(j["center"][0], 0, j["center"][1])
	return Vector3.INF


func test_building_count_matches_the_source(h: GameHarness) -> void:
	await _boot(h)
	var data := NycLevel.data()
	var source: int = data["source_counts"][SOURCE_KEY]
	var built := h.tree.get_nodes_in_group("occluder").size()
	h.note("%d towers built from %d source footprints in the box" % [built, source])
	h.check(built == data["towers"].size(), "every imported footprint is built (%d of %d)" % [built, data["towers"].size()])
	h.check(built <= source and built >= source * 0.9, "built count %d is within the source count %d" % [built, source])


func test_flatiron_is_a_triangle_at_broadway_fifth_and_23rd(h: GameHarness) -> void:
	await _boot(h)
	var data := NycLevel.data()
	var row: Dictionary = data["towers"].filter(func(t): return t["id"] == FLATIRON_BIN)[0]
	var ring: PackedVector2Array = row["footprint"]
	# Three long sides whose lines meet in a triangle the footprint fills; the
	# corners are rounded and the tip is cut, so it fills a bit less than all.
	var sides := []
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		if a.distance_to(b) > 10.0:
			sides.append([a, b])
	h.check_eq(sides.size(), 3, "long sides of the footprint")
	if sides.size() != 3:
		return
	var tri := PackedVector2Array()
	for i in 3:
		var s0: Array = sides[i]
		var s1: Array = sides[(i + 1) % 3]
		tri.append(Geometry2D.line_intersects_line(s0[0], s0[1] - s0[0], s1[0], s1[1] - s1[0]))
	var area := _area(ring)
	var best := _area(tri)
	h.note("Flatiron footprint %.0f m2, triangle of its sides %.0f m2" % [area, best])
	h.check(area / best > 0.9 and area / best <= 1.0, "footprint is a triangle (fills %.2f of the triangle of its sides)" % (area / best))
	var tip := tri[0]
	for p in tri:
		if p.y < tip.y:
			tip = p
	var j23 := _junction(data, "23 ST", "5 AVE")
	var jb := _junction(data, "23 ST", "BROADWAY")
	h.check(Vector2(j23.x, j23.z).distance_to(tip) < 25.0 and Vector2(jb.x, jb.z).distance_to(tip) < 35.0,
		"its north tip %s points at 23rd St between 5th Ave %s and Broadway %s" % [str(tip), str(j23), str(jb)])
	var west := INF
	var east := -INF
	for p in tri:
		west = minf(west, p.x)
		east = maxf(east, p.x)
	h.check(west > j23.x and east < jb.x + 25.0, "it stands between 5th Ave (west) and Broadway (east)")
	var body := _tower(FLATIRON_BIN)
	var top: float = (body.get_node("Facade") as MeshInstance3D).get_aabb().end.y
	h.check(absf(top - FLATIRON_HEIGHT_M) < 2.0, "built roof %.2f m within 2 m of the source %.2f m" % [top, FLATIRON_HEIGHT_M])


func test_one_way_avenues_follow_the_centerline(h: GameHarness) -> void:
	var lanes: Dictionary = NycLevel.data()["lanes"]
	var by := {"5ave_": [], "madisonave_": [], "broadway_2_": []}
	for id in lanes["nodes"]:
		for prefix in by:
			if id.begins_with(prefix):
				by[prefix].append(lanes["nodes"][id]["dir"])
	for prefix in by:
		h.check(by[prefix].size() >= 4, "%s has lanes (%d nodes)" % [prefix, by[prefix].size()])
	h.check(by["5ave_"].all(func(d): return d.z > 0.95), "5th Avenue runs grid south only")
	h.check(by["madisonave_"].all(func(d): return d.z < -0.95), "Madison Avenue runs grid north only")
	h.check(by["broadway_2_"].all(func(d): return d.z > 0.3), "Broadway south of 24th St runs south only")
	var twoway: Array = lanes["nodes"].keys().filter(func(id): return id.begins_with("23st_b"))
	h.check(not twoway.is_empty(), "23rd Street is two-way")


func test_walk_and_drive_the_imported_streets(h: GameHarness) -> void:
	await _boot(h)
	h.check(h.player.is_on_floor(), "player stands on the sidewalk at %s" % str(h.player.global_position))
	var down_fifth := Vector3(-73.0, NycLevel.CURB, 190.0)
	var walked := await h.walk_to(down_fifth, 25.0, 1.0)
	h.check(walked, "walked down the 5th Ave sidewalk past the Flatiron")
	var car: Car = Game.entity("car_player")
	walked = await h.walk_to(car.exit_position(), 15.0, 0.8)
	await h.tap("interact")
	h.check(h.player.vehicle == car, "got into the parked car")
	var drove := await h.drive_route([Vector3(-82.0, 0, 235.0)], 20.0, 6.0, 14.0)
	h.check(drove, "drove south on 5th Ave (car at %s)" % str(car.global_position))
	h.world.camera.zoom = 26.0
	await h.seconds(0.3)
	await h.shot("nyc_drive")


func test_traffic_drives_the_imported_lanes(h: GameHarness) -> void:
	await _boot(h)
	var drivers := h.tree.get_nodes_in_group("traffic_driver")
	h.check(drivers.size() >= 8, "traffic spawned (%d)" % drivers.size())
	var start := {}
	for d in drivers:
		start[d] = d.car.global_position
	var travelled := {}
	var off_road := []
	var towers: Array = NycLevel.data()["towers"]
	for i in 25:
		await h.seconds(1.0)
		for d in drivers:
			travelled[d] = travelled.get(d, 0.0) + d.car.global_position.distance_to(start[d])
			start[d] = d.car.global_position
			var p := Vector2(d.car.global_position.x, d.car.global_position.z)
			for t in towers:
				if Geometry2D.is_point_in_polygon(p, t["footprint"]):
					off_road.append("%s in %s" % [d.car.persist_id, t["id"]])
	var moving := drivers.filter(func(d): return travelled[d] > 60.0)
	h.note("traffic travelled in 25 s: %s" % str(drivers.map(func(d): return int(travelled[d]))))
	h.check(moving.size() >= drivers.size() * 0.75, "most cars cover 60 m in 25 s (%d of %d)" % [moving.size(), drivers.size()])
	h.check(off_road.is_empty(), "no car ever inside a building: %s" % str(off_road.slice(0, 4)))
	var upright := drivers.filter(func(d): return d.car.global_basis.y.y > 0.8)
	h.check(upright.size() == drivers.size(), "every car stays upright")


static func _area(ring: PackedVector2Array) -> float:
	var a := 0.0
	for i in ring.size():
		a += ring[i].cross(ring[(i + 1) % ring.size()])
	return absf(a) / 2.0
