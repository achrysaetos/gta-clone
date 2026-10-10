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
	# The map merges new nav regions on a worker thread, which takes wall time,
	# not frames: headless frames can outrun it and leave paths empty.
	var map := h.world.get_world_3d().navigation_map
	var tiles := h.world.find_children("*", "NavigationRegion3D", true, false).map(func(r): return r.get_rid())
	for i in 600:
		if NavigationServer3D.map_get_closest_point_owner(map, h.player.global_position) in tiles:
			break
		await h.step(1)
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
	var nylife := _tower(NYLIFE_BIN)
	h.check(nylife != null and nylife.has_node("Crown") and absf(_crown_top(NYLIFE_BIN) - NYLIFE_TOP) < 1.5,
		"New York Life's gold pyramid tops out at its published %.1f m" % NYLIFE_TOP)
	var park_ave := _junction(data, "23 ST", "PARK AVE S")
	h.check(_decor("subway_entrance").filter(func(p): return Vector2(p.x, p.z).distance_to(Vector2(park_ave.x, park_ave.z)) < 30.0).size() == 2,
		"two subway stairs at 23rd St and Park Ave S")
	h.check(nylife != null and NycFacade.new(data, null, 0).tiers(data["towers"].filter(func(t): return t["id"] == NYLIFE_BIN)[0]).size() >= 3, "New York Life steps back to its tower")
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
	var chosen: String = NycView.DEFAULT
	h.check(score[chosen].all(func(v): return v["visible"] >= 0.9), "the chosen mode keeps the player in view at every spot")
	var cost := func(m): return score[m].map(func(v): return v["removed_m"]).reduce(func(a, b): return a + b)
	for mode in NycView.MODES:
		if score[mode].all(func(v): return v["visible"] >= 0.9):
			h.check(cost.call(chosen) <= cost.call(mode), "%s keeps more of the towers in view than %s" % [chosen, mode])




## Real businesses around Madison Square Park; generated signs never use them.
const REAL_NEARBY := ["SHAKE SHACK", "EATALY", "ELEVEN MADISON PARK", "OLD TOWN BAR", "BOQUERIA", "CITY BAKERY"]
const METLIFE_BIN := "bin1016741"
const NYLIFE_BIN := "bin1016880"
## Published heights to the tip: Met Life Tower 700 ft, New York Life 615 ft.
const METLIFE_TOP := 213.4
const NYLIFE_TOP := 187.5


func _decor(kind: String) -> Array:
	var view: NycView = Game.world.find_child("NycView", true, false)
	return view.decor.filter(func(d): return d["kind"] == kind).map(func(d): return d["pos"])


func _view(h: GameHarness, at: Vector3, yaw: float, zoom: float, hour: float) -> void:
	h.player.global_position = at
	h.world.camera.yaw = yaw
	h.world.camera.zoom = zoom
	await h.set_hour(hour)
	h.world.camera.snap()
	await h.seconds(0.6)


func test_storefronts_and_lobbies_front_the_street(h: GameHarness) -> void:
	await _boot(h)
	var data := NycLevel.data()
	var facade := NycFacade.new(data, null, 0)
	var signs := []
	for t in h.tree.get_nodes_in_group("occluder"):
		if NycFacade.LANDMARKS.has(String(t.name)):
			continue
		for l in t.get_children():
			if l is Label3D and l.has_meta("shop"):
				signs.append(l)
	var shop_use: Array = data["towers"].filter(func(t): return t["landuse"] in [4, 5])
	var with_shops := shop_use.filter(func(t): return _tower(t["id"]).get_meta("shops", 0) > 0)
	h.note("%d shop signs; shops on %d of %d mixed-use and commercial buildings" % [signs.size(), with_shops.size(), shop_use.size()])
	h.check(with_shops.size() >= shop_use.size() * 0.85, "most mixed-use and commercial buildings have shops (%d of %d)" % [with_shops.size(), shop_use.size()])
	var off_street := signs.filter(func(l):
		var n := Vector2(sin(l.rotation.y), cos(l.rotation.y))
		return not facade.fronts_street(Vector2(l.global_position.x, l.global_position.z) - n * 0.1, n))
	h.check(off_street.is_empty(), "every shop sign faces a sidewalk (%d do not: %s)" % [off_street.size(), str(off_street.map(func(l): return "%s at %s" % [l.text, str(l.global_position)]))])
	var unknown := signs.filter(func(l): return not NycFacade.OWNERS.any(func(o): return l.get_meta("shop").begins_with(o + " ")))
	h.check(unknown.is_empty(), "every shop name is generated from the name tables")
	var trades := {}
	for l in signs:
		trades[l.get_meta("shop").get_slice(" ", l.get_meta("shop").get_slice_count(" ") - 1)] = true
	h.check(trades.size() >= 10, "shops ply %d different trades" % trades.size())
	var real := signs.filter(func(l): return l.text in REAL_NEARBY)
	h.check(real.is_empty(), "no sign names a real nearby business")
	var lobbies := {}
	var missing := []
	for t in data["towers"]:
		var kind: String = NycFacade.USES.get(t["landuse"], {"lobby": ""})["lobby"]
		var got: String = _tower(t["id"]).get_meta("lobby", "")
		lobbies[got] = lobbies.get(got, 0) + 1
		if kind != "" and data["doors"].has(t["id"]) and got != kind:
			missing.append(t["id"])
	h.note("lobbies by kind: %s" % str(lobbies))
	h.check(lobbies.get("home", 0) >= 10 and lobbies.get("office", 0) >= 10, "residential and office lobbies both stand on the streets")
	h.check(missing.size() <= data["towers"].size() / 20, "lobbies sit at the importer's doors (%d buildings without: %s)" % [missing.size(), str(missing)])


func _top_ring(facade: NycFacade, t: Dictionary) -> PackedVector2Array:
	return facade.tiers(t)[-1][0]


func test_facades_follow_era_use_and_height(h: GameHarness) -> void:
	await _boot(h)
	var data := NycLevel.data()
	var facade := NycFacade.new(data, null, 0)
	var walkups: Array = data["towers"].filter(func(t): return NycFacade.walkup(t))
	var escapes := walkups.filter(func(t): return _tower(t["id"]).get_meta("fire_escapes", 0) > 0)
	h.note("%d walk-ups, %d with fire escapes on their street faces" % [walkups.size(), escapes.size()])
	h.check(walkups.size() >= 5 and escapes.size() >= walkups.size() * 0.7, "pre-war walk-ups carry fire escapes")
	var tanks := _decor("water_tower")
	var stray := tanks.filter(func(p):
		return not data["towers"].any(func(t): return t["year"] < 1940 and absf(p.y - t["height"]) < 0.2 and Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), _top_ring(facade, t))))
	h.note("%d rooftop water towers" % tanks.size())
	h.check(tanks.size() >= 5 and stray.is_empty(), "water towers stand on pre-war roofs only (%d elsewhere)" % stray.size())
	var interwar: Array = data["towers"].filter(func(t): return t["year"] >= 1916 and t["year"] <= 1939 and t["height"] > NycFacade.SETBACK_MIN_HEIGHT and not NycFacade.LANDMARKS.has(t["id"]))
	h.check(not interwar.is_empty(), "the box has interwar towers to step back")
	for t in interwar:
		var tiers := facade.tiers(t)
		var top_area := absf(NycFacade._area(tiers[-1][0]))
		var base_area := absf(NycFacade._area(t["footprint"]))
		h.check(tiers.size() >= 2 and top_area < base_area * 0.9, "%s (%d, %.0f m) steps back: %d tiers, top %.0f of %.0f m2" % [t["id"], t["year"], t["height"], tiers.size(), top_area, base_area])
	var modern: Array = data["towers"].filter(func(t): return t["year"] >= 1960)
	h.check(not modern.is_empty() and modern.all(func(t): return NycFacade.style_of(t).has("mullions")), "post-1960 buildings get curtain walls")
	h.check(NycFacade.style_of({"year": 1903})["cornice"] > 0.0 and NycFacade.style_of({"year": 1985})["cornice"] == 0.0, "masonry eras carry cornices, curtain walls do not")


func _crown_top(id: String) -> float:
	var crown: Node3D = _tower(id).get_node("Crown")
	var top := -INF
	for mi: MeshInstance3D in crown.find_children("*", "MeshInstance3D", true, false):
		top = maxf(top, (mi.global_transform * mi.get_aabb()).end.y)
	return top


func test_met_life_tower_has_its_clock_and_crown(h: GameHarness) -> void:
	await _boot(h)
	var body := _tower(METLIFE_BIN)
	h.check_eq(body.get_meta("clocks", 0), 4, "clock faces on the Met Life Tower")
	var top := _crown_top(METLIFE_BIN)
	h.check(absf(top - METLIFE_TOP) < 1.5, "crown tip at %.1f m, published %.1f m" % [top, METLIFE_TOP])
	var fl := _tower(FLATIRON_BIN)
	h.check(not fl.has_node("Crown") and (fl.get_node("Facade") as MeshInstance3D).get_aabb().end.y <= FLATIRON_HEIGHT_M + 0.5, "the Flatiron ends at its cornice")


func test_street_furniture_follows_the_streets(h: GameHarness) -> void:
	await _boot(h)
	var data := NycLevel.data()
	var facade := NycFacade.new(data, null, 0)
	var counts := {}
	for kind in ["lamp_post", "traffic_signal", "hydrant", "trash_bin", "bus_shelter", "newsstand", "bike_rack", "subway_entrance"]:
		counts[kind] = _decor(kind).size()
	h.note("furniture: %s" % str(counts))
	var lamps := _decor("lamp_post")
	h.check(lamps.size() >= 80 and lamps.all(func(p): return facade.on_sidewalk(Vector2(p.x, p.z))), "lamps line the sidewalks")
	h.check(counts["traffic_signal"] >= data["junctions"].size(), "a signal for every junction (%d for %d)" % [counts["traffic_signal"], data["junctions"].size()])
	h.check(counts["hydrant"] >= 20 and counts["bike_rack"] >= 3 and counts["newsstand"] >= 1 and counts["trash_bin"] >= 10, "hydrants, bike racks, newsstands and bins are placed")
	var broadway := _junction(data, "23 ST", "BROADWAY")
	var stairs := _decor("subway_entrance")
	h.check(stairs.size() == 2 and stairs.all(func(p): return Vector2(p.x, p.z).distance_to(Vector2(broadway.x, broadway.z)) < 30.0),
		"two subway stairs at 23rd St and Broadway (%s)" % str(stairs))
	var bus_segments := []
	for road in data["roads"]:
		if NycStreet.street(road["name"]) in NycStreet.BUS_ROUTES:
			bus_segments.append_array(road["segments"])
	var shelters := _decor("bus_shelter")
	var off_route := shelters.filter(func(p): return not bus_segments.any(func(sg):
		return Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), NycLevel.v2(sg["a"]), NycLevel.v2(sg["b"])).distance_to(Vector2(p.x, p.z)) < sg["width"] / 2.0 + 4.0))
	h.check(not shelters.is_empty() and off_route.is_empty(), "bus shelters stand on bus-route curbs only")
	h.check_eq(h.tree.get_nodes_in_group("street_light").size(), lamps.size(), "a street light under every lamp")
	await h.set_hour(22.0)
	var lit := h.tree.get_nodes_in_group("street_light").filter(func(l): return l.get_node("Light").light_energy > 0.0)
	h.check_eq(lit.size(), lamps.size(), "street lights are on at night")


func test_street_trees_swap_to_low_detail_away_from_the_player(h: GameHarness) -> void:
	await _boot(h)
	var view: NycView = h.world.find_child("NycView", true, false)
	h.check(view.trees.size() >= 4, "trees are batched in %d cells" % view.trees.size())
	var p := Vector2(h.player.global_position.x, h.player.global_position.z)
	var near_cells := 0
	for cell in view.trees:
		var near: bool = cell["center"].distance_to(p) < NycView.TREE_NEAR
		near_cells += 1 if near else 0
		h.check(cell["near"].all(func(n): return n.visible == near) and cell["far"].all(func(n): return n.visible != near),
			"cell at %s draws its %s trees" % [str(cell["center"]), "full" if near else "low-detail"])
	h.check(near_cells > 0 and near_cells < view.trees.size(), "some cells near, some far (%d of %d near)" % [near_cells, view.trees.size()])
	var hi_node := WorldBuilder.glb("street_tree")
	var lo_node := WorldBuilder.glb("street_tree_lo")
	var hi: int = (hi_node.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.get_faces().size() / 3
	var lo: int = (lo_node.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.get_faces().size() / 3
	hi_node.free()
	lo_node.free()
	h.note("street tree %d triangles, low-detail %d" % [hi, lo])
	h.check(lo * 5 < hi, "the low-detail tree is under a fifth of the full one")


func test_park_lawns_and_paths_come_from_the_planimetrics(h: GameHarness) -> void:
	await _boot(h)
	var data := NycLevel.data()
	var park: Dictionary = data["blocks"].reduce(func(best, b): return b if b["lots"].size() > best["lots"].size() else best)
	var lawn_area := 0.0
	for l in park["lots"]:
		lawn_area += absf(NycFacade._area(l))
	var mesh: Mesh = (h.world.find_child("Lawns", true, false) as MeshInstance3D).mesh
	var faces := mesh.get_faces()
	var drawn := 0.0
	for i in range(0, faces.size(), 3):
		drawn += (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length() / 2.0
	h.note("park lawns %.0f m2 in the data, %.0f m2 of lawn drawn" % [lawn_area, drawn])
	h.check(drawn < lawn_area * 1.05, "lawns are drawn once and leave the park paths paved")
	var lots := (h.world.find_child("Lots", true, false) as MeshInstance3D).mesh.get_faces()
	var on_lawn := 0.0
	for i in range(0, lots.size(), 3):
		var c := (lots[i] + lots[i + 1] + lots[i + 2]) / 3.0
		for j in range(0, faces.size(), 3):
			if Geometry2D.point_is_inside_triangle(Vector2(c.x, c.z), Vector2(faces[j].x, faces[j].z), Vector2(faces[j + 1].x, faces[j + 1].z), Vector2(faces[j + 2].x, faces[j + 2].z)):
				on_lawn += (lots[i + 1] - lots[i]).cross(lots[i + 2] - lots[i]).length() / 2.0
				break
	h.check(on_lawn < 1.0, "no lot paving lies on a lawn (%.0f m2 would z-fight it)" % on_lawn)
	var monuments := _decor("statue_standing").size() + _decor("statue_seated").size()
	h.check(monuments == 4 and _decor("fountain").size() == 1, "the fountain and four monuments stand in the park")
	h.check(h.world.find_child("DogRun", true, false) != null, "the dog run is fenced")
	var kiosk_signs := _tower("bin1016740").get_children().filter(func(l): return l is Label3D and l.text == "PARKSIDE GRIDDLE")
	h.check(not kiosk_signs.is_empty(), "the park's food kiosk serves under an invented name")


func test_fade_keeps_the_player_and_nearby_npcs_readable(h: GameHarness) -> void:
	await _boot(h)
	h.player.global_position = SPOTS["metlife"]
	var npc: Humanoid = h.tree.get_nodes_in_group("npc").filter(func(n): return n is Humanoid and n.vehicle == null and n.visible)[0]
	npc.global_position = SPOTS["metlife"] + Vector3(6, 0, -4)
	h.world.camera.snap()
	await h.step(3)
	var view: NycView = h.world.find_child("NycView", true, false)
	var to_cam: Vector3 = h.world.camera.global_basis.z
	for who: Vector3 in [h.player.global_position, npc.global_position]:
		var q: Vector3 = who + Vector3.UP + to_cam * 12.0
		h.check(view.keep(q) < 0.5, "a wall 12 m toward the camera from %s is faded (keeps %.2f)" % [str(who), view.keep(q)])
	var side: Vector3 = h.player.global_position + Vector3.UP + to_cam * 12.0 + to_cam.cross(Vector3.UP).normalized() * 9.0
	h.check(view.keep(side) == 1.0, "a wall 9 m off the player's sight line stays solid (keeps %.2f)" % view.keep(side))


func test_minimap_draws_the_imported_streets(h: GameHarness) -> void:
	await _boot(h)
	await h.step(2)
	var data := NycLevel.data()
	var map: Minimap = null
	for n in h.tree.root.find_children("*", "Control", true, false):
		if n is Minimap:
			map = n
	h.check(map != null, "the HUD has a minimap")
	if map == null:
		return
	h.check_eq(map._curbs.size(), data["blocks"].size(), "minimap blocks")
	h.check_eq(map._blocks.size(), data["towers"].size(), "minimap building footprints")
	h.check_eq(map._roads.size(), data["lanes"]["edges"].size(), "minimap roads")


func test_nyc_showcase_shots(h: GameHarness) -> void:
	await _boot(h)
	if not h.windowed():
		h.note("windowed only: renders the NYC showcase shots")
		return
	# Overviews pull the camera past the player's zoom range; depth fog would
	# wash them out.
	h.world.env.fog_enabled = false
	await _view(h, Vector3(-86, NycLevel.CURB, 185), 180.0, 115.0, 10.5)
	await h.shot("nyc_flatiron_from_park")
	await _view(h, Vector3(150, NycLevel.CURB, 30), 270.0, 250.0, 18.7)
	await h.shot("nyc_metlife_dusk")
	h.world.env.fog_enabled = true
	await _view(h, Vector3(10, NycLevel.CURB, 137), 200.0, 40.0, 22.5)
	await h.shot("nyc_23rd_night")
	await _view(h, Vector3(-165, NycLevel.CURB, 141), 200.0, 15.0, 13.0)
	await h.shot("nyc_storefront")
	await _view(h, Vector3(-5, NycLevel.CURB, 20), 315.0, 80.0, 11.0)
	await h.shot("nyc_park")


