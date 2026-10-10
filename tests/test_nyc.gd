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
	h.world.camera.zoom = IsoCamera.ZOOM_MAX
	h.world.camera.rotate_step(-1)
	await h.seconds(1.0)
	await h.shot("nyc_flatiron")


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


## Same sampling as test_perf, in the NYC box: drive down 5th Ave, then hold
## the widest zoom over the tallest towers. Timings are notes (the machine is
## shared); the draw-call and memory gates from QUALITY_GATES.md are checked.
func test_frame_budget_in_the_box(h: GameHarness) -> void:
	await _boot(h)
	var car: Car = Game.entity("car_player")
	await h.walk_to(car.exit_position(), 15.0, 0.8)
	await h.tap("interact")
	h.world.camera.zoom = 34.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	h.press("move_forward")
	var drive := await _sample(h, 240)
	h.release_all()
	h.press("move_back")
	await h.seconds(1.5)
	h.release_all()
	await h.tap("interact")
	h.check(h.player.vehicle == null, "got out to look at the towers")
	h.player.global_position = SPOTS["one_madison"]
	h.world.camera.zoom = IsoCamera.ZOOM_MAX
	h.world.camera.snap()
	var towers := await _sample(h, 180)
	for r in [["driving 5th Ave", drive], ["towers at max zoom", towers]]:
		var s: Dictionary = r[1]
		h.note("%s: %s frame ms p50=%.2f p95=%.2f max=%.2f, draw calls max=%d, primitives max=%d, static mem %.0f MB, video mem %.0f MB, objects %d" % [
			r[0], "sim-only" if not h.windowed() else "rendered", s["p50"], s["p95"], s["max"], s["draws"], s["prims"], s["mem"], s["vmem"], s["objects"]])
		if h.windowed():
			h.check(s["draws"] < 1000, "%s: draw calls %d within the 1000 gate" % [r[0], s["draws"]])
			h.check(s["vmem"] < 1024.0, "%s: video memory %.0f MB within 1 GB" % [r[0], s["vmem"]])
	await h.shot("nyc_towers_max_zoom")


## The full default area (6th Ave to Park Ave S, 20th to 28th St) from the
## same importer: what the prototype costs at full size.
func test_full_default_area_builds_and_drives(h: GameHarness) -> void:
	var t0 := Time.get_ticks_msec()
	h.world.level = "nyc_full"
	await h.world.rebuild(h.world.world_seed)
	await h.step(30)
	h.world.hud._help_t = 0.0
	var data := NycLevel.data("nyc_full")
	var built := h.tree.get_nodes_in_group("occluder").size()
	h.note("full area: %d towers from %d source footprints, %d lane nodes, %d crossings, build %d ms" % [
		built, data["source_counts"][SOURCE_KEY], data["lanes"]["nodes"].size(), data["crossings"].size(), Time.get_ticks_msec() - t0])
	h.check(built == data["towers"].size(), "every imported footprint is built (%d of %d)" % [built, data["towers"].size()])
	h.check(h.player.is_on_floor(), "player stands at %s" % str(h.player.global_position))
	var car: Car = Game.entity("car_player")
	await h.walk_to(car.exit_position(), 15.0, 0.8)
	await h.tap("interact")
	h.check(h.player.vehicle == car, "got into the parked car")
	h.world.camera.zoom = 34.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	h.press("move_forward")
	var s := await _sample(h, 240)
	h.release_all()
	h.note("full area driving: %s frame ms p50=%.2f p95=%.2f max=%.2f, draw calls max=%d, primitives max=%d, static mem %.0f MB, video mem %.0f MB, objects %d" % [
		"rendered" if h.windowed() else "sim-only", s["p50"], s["p95"], s["max"], s["draws"], s["prims"], s["mem"], s["vmem"], s["objects"]])
	if h.windowed():
		h.check(s["draws"] < 1000, "draw calls %d within the 1000 gate" % s["draws"])
	await h.shot("nyc_full_drive")


func _sample(h: GameHarness, frames: int) -> Dictionary:
	var samples: Array[float] = []
	var draws := 0.0
	var prims := 0.0
	for i in frames:
		var f0 := Time.get_ticks_usec()
		await h.step()
		samples.append((Time.get_ticks_usec() - f0) / 1000.0)
		draws = maxf(draws, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		prims = maxf(prims, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	samples.sort()
	return {"p50": samples[samples.size() / 2], "p95": samples[int(samples.size() * 0.95)], "max": samples[-1], "draws": int(draws), "prims": int(prims),
		"mem": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, "vmem": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT))}


static func _area(ring: PackedVector2Array) -> float:
	var a := 0.0
	for i in ring.size():
		a += ring[i].cross(ring[(i + 1) % ring.size()])
	return absf(a) / 2.0


## Spots among towers where the default camera (yaw 45, so the camera sits
## grid south-east of the player) looks through a tower at the player.
const SPOTS := {
	"metlife": Vector3(79.0, NycLevel.CURB, 50.0),
	"one_madison": Vector3(70.0, NycLevel.CURB, 142.0),
	"e25th": Vector3(100.0, NycLevel.CURB, -27.0),
}
const RING := [Vector2.ZERO, Vector2(2.5, 0), Vector2(-2.5, 0), Vector2(0, 2.5), Vector2(0, -2.5),
	Vector2(1.8, 1.8), Vector2(-1.8, 1.8), Vector2(1.8, -1.8), Vector2(-1.8, -1.8)]


## Share of sample rays (a ring around the player, feet and head height) that
## reach the camera past everything drawn, and how much tower drops out of
## view: whole hidden towers count their height, sliced ones the cut part.
func _visibility(h: GameHarness, view: NycView) -> Dictionary:
	var space := h.world.get_world_3d().direct_space_state
	var to_cam := h.world.camera.global_basis.z
	var p := h.player.global_position
	var clear := 0
	var total := 0
	for o in RING:
		for y in [0.5, 1.6]:
			total += 1
			var from: Vector3 = p + Vector3(o.x, y, o.y)
			var exclude: Array[RID] = []
			var blocked := false
			for i in 12:
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + to_cam * 150.0, Layers.WORLD, exclude))
				if hit.is_empty():
					break
				var root: Node3D = h.world._occluder_root(hit.collider)
				if (root and not root.visible) or view.sliced(hit.position):
					exclude.append(hit.rid)
					continue
				blocked = true
				break
			clear += 0 if blocked else 1
	var removed := 0.0
	var towers := 0
	for t in h.tree.get_nodes_in_group("occluder"):
		var top: float = t.get_meta("height")
		if not t.visible:
			removed += top
			towers += 1
		elif view.mode == "slice" and top > NycView.SLICE_HEIGHT:
			var aabb: AABB = t.get_node("Facade").get_aabb()
			var c := aabb.get_center()
			var near := Vector3(clampf(p.x, aabb.position.x, aabb.end.x), 0, clampf(p.z, aabb.position.z, aabb.end.z))
			if view.sliced(Vector3(near.x, top, near.z)) or view.sliced(Vector3(c.x, top, c.z)):
				removed += top - NycView.SLICE_HEIGHT
				towers += 1
	return {"visible": float(clear) / total, "removed_m": removed, "towers": towers, "pitch": h.world.camera._pitch_smooth}


func test_camera_keeps_the_player_in_view_among_towers(h: GameHarness) -> void:
	await _boot(h)
	var view: NycView = h.world.get_node("Content/NycView")
	h.world.camera.zoom = 30.0
	var score := {}
	for spot in SPOTS:
		for mode in NycView.MODES:
			view.mode = mode
			h.player.global_position = SPOTS[spot]
			h.player.velocity = Vector3.ZERO
			h.world.camera.snap()
			await h.seconds(1.5)
			var v := _visibility(h, view)
			h.note("%s %s: visible %.2f, pitch %.0f, towers out of view %d (%.0f m)" % [spot, mode, v["visible"], v["pitch"], v["towers"], v["removed_m"]])
			score[mode] = score.get(mode, []) + [v]
			await h.shot("nyc_cam_%s_%s" % [spot, mode])
	for mode in NycView.MODES:
		var vis: Array = score[mode].map(func(v): return v["visible"])
		var removed: Array = score[mode].map(func(v): return v["removed_m"])
		h.note("%s: mean visible %.2f, min %.2f, tower-meters out of view %.0f" % [mode, vis.reduce(func(a, b): return a + b) / vis.size(), vis.min(), removed.reduce(func(a, b): return a + b)])
	var chosen: String = NycView.new().mode
	h.check(score[chosen].all(func(v): return v["visible"] >= 0.9), "the chosen mode keeps the player in view at every spot")
	var cost := func(m): return score[m].map(func(v): return v["removed_m"]).reduce(func(a, b): return a + b)
	for mode in NycView.MODES:
		if score[mode].all(func(v): return v["visible"] >= 0.9):
			h.check(cost.call(chosen) <= cost.call(mode), "%s keeps more of the towers in view than %s" % [chosen, mode])
