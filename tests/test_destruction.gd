extends RefCounted
## Breakable walls, storefronts and doors: holes from hammers, cars,
## blasts and bullets; holes that persist, reroute the navmesh and count as
## crimes. See docs/tracks/destruction.md.


func _des() -> Destruction:
	return Destruction.ensure()


func _apt() -> InteriorBuilding:
	return Interiors.building("apt_nw")


func _cell_pos(b: InteriorBuilding, c: Vector2i, f := 0) -> Vector3:
	var at := InteriorGen.center(b.plan, c)
	return b.to_global(Vector3(at.x, b.plan["levels"][f] + 0.05, at.y))


## A drywall edge on the ground floor between two rooms, with free cells on
## both sides to stand in: [cell, step].
func _room_wall(b: InteriorBuilding) -> Array:
	var fl: Dictionary = b.plan["floors"][0]
	var taken := {}
	for row in fl["furniture"]:
		for c in row["cells"]:
			taken[c] = true
	for c in InteriorGen._mask_cells(b.plan):
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			if b._wall_kind(0, c, d) != "int":
				continue
			var ok := true
			for k in [-1, 0, 1, 2]:
				var q: Vector2i = c + d * k
				if not InteriorGen.inside(b.plan, q) or taken.has(q) or fl["room_of"][InteriorGen.idx(b.plan, q)] < 0:
					ok = false
			if ok:
				return [c, d]
	return []


func _face(h: GameHarness, dir: Vector3) -> void:
	h.player.rotation.y = atan2(-dir.x, -dir.z)


func _ray_clear(h: GameHarness, from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD)
	return h.world.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _wait_nav(h: GameHarness, timeout := 20.0) -> bool:
	var frames := int(timeout * 60)
	for i in frames:
		await h.step()
		if _des().nav_pending == 0 and _des()._dirty.is_empty():
			return true
	return false


func test_a_sledgehammer_opens_a_hole_between_two_rooms(h: GameHarness) -> void:
	var b := _apt()
	var wall := _room_wall(b)
	if not h.check(not wall.is_empty(), "the walk-up has a free drywall wall between rooms"):
		return
	var c: Vector2i = wall[0]
	var d: Vector2i = wall[1]
	var here := _cell_pos(b, c)
	var there := _cell_pos(b, c + d)
	h.player.global_position = here
	await h.step(10)
	h.player.add_item("sledgehammer")
	_face(h, there - here)
	await h.step(3)
	var key := InteriorBuilding.wall_key(0, c, d)
	h.check(not _ray_clear(h, here + Vector3.UP, there + Vector3.UP), "the wall stands before")
	var blows := 0
	while not b.diff.has(key) and blows < 6:
		_face(h, there - here)
		await h.tap("interact_alt")
		await h.seconds(0.7)
		blows += 1
	h.check(b.diff.has(key), "the wall broke")
	h.check_eq(blows, 2, "drywall takes two sledgehammer blows")
	await h.step(2)
	h.check(_ray_clear(h, here + Vector3.UP, there + Vector3.UP), "the hole lets a ray through")
	h.check(await _wait_nav(h), "the navmesh rebake landed")
	await h.seconds(1.0)
	h.check(await h.walk_to(there, 6.0), "the player walks through the hole")
	h.shot("sledgehammer_hole")


func _diner() -> PanelWalls:
	return Game.entity("walls_diner")


func _broken_of(walls: PanelWalls, material: String) -> Array:
	return walls.broken.keys().filter(func(k): return walls.panels[k]["material"] == material)


func test_a_car_rammed_into_a_shopfront_breaks_glass_and_drywall(h: GameHarness) -> void:
	var car: Car = Game.entity("car_player")
	car.global_position = Vector3(-20.35, 0.4, 6.0)
	car.rotation = Vector3.ZERO
	car.linear_velocity = Vector3.ZERO
	h.player.enter_vehicle(car)
	await h.step(5)
	h.press("move_forward")
	var top := 0.0
	var front_z := -9.3
	for i in 240:
		await h.step()
		top = maxf(top, car.linear_velocity.length())
		if car.global_position.z < front_z - 1.5:
			break
	h.release_all()
	await h.seconds(0.5)
	var walls := _diner()
	h.note("top speed %.1f m/s; car at %s; broken %s" % [top, car.global_position, str(walls.broken.keys())])
	h.check(not _broken_of(walls, "glass").is_empty(), "the storefront glass broke")
	h.check(not _broken_of(walls, "drywall").is_empty(), "the sill under it broke")
	h.check(_broken_of(walls, "brick").is_empty(), "the brick piers held")
	h.check(car.global_position.z - 2.0 < front_z - 0.8, "the car's nose ended up inside the diner (center z %.2f)" % car.global_position.z)
	h.shot("car_in_diner")


func test_a_slow_car_only_dents_the_shopfront(h: GameHarness) -> void:
	var car: Car = Game.entity("car_player")
	var walls := _diner()
	car.global_position = Vector3(-20.35, 0.4, -6.5)
	car.rotation = Vector3.ZERO
	car.linear_velocity = Vector3.ZERO
	h.player.enter_vehicle(car)
	await h.step(5)
	h.press("move_forward", 0.35)
	await h.seconds(2.0)
	h.release_all()
	await h.step(10)
	h.check(_broken_of(walls, "drywall").is_empty(), "a car at walking pace does not break the drywall sill (speed %.1f)" % car.linear_velocity.length())


func test_a_car_explosion_blows_a_hole_in_a_brick_wall(h: GameHarness) -> void:
	var b := _apt()
	var car: Car = Game.entity("car_player")
	var face_z: float = -13.0
	var at := Vector3(-26.5, 0.4, face_z + 1.6)
	car.global_position = at
	car.rotation = Vector3(0, PI / 2, 0)
	h.player.global_position = Vector3(-20, 0.15, 2.0)
	await h.step(10)
	var before := b.diff.keys().filter(func(k): return k.begins_with("w"))
	car.fire.explode()
	await h.step(3)
	var holes := b.diff.keys().filter(func(k): return k.begins_with("w") and not k in before)
	h.note("broken: %s" % str(holes))
	h.check(holes.any(func(k): return not InteriorGen.inside(b.plan, InteriorBuilding._parse_key(k)[1] + InteriorBuilding._parse_key(k)[2])), "a facade panel broke")
	var from := Vector3(-26.5, 1.0, face_z + 0.6)
	h.check(_ray_clear(h, from, from + Vector3(0, 0, -2.5)), "the outer wall has a hole where the car stood")
	var far := Vector3(-33.5, 1.0, face_z + 0.6)
	h.check(not _ray_clear(h, far, far + Vector3(0, 0, -2.5)), "the facade 7 m away still stands")
	h.player.global_position = Vector3(-24.0, 0.15, -6.0)
	h.world.camera.snap()
	await h.seconds(2.5)
	h.shot("blast_hole")


func test_bullets_shatter_glass_but_not_brick(h: GameHarness) -> void:
	var walls := _diner()
	h.player.global_position = Vector3(-20.35, 0.15, -4.0)
	h.player.give_weapon("pistol")
	await h.step(5)
	h.aim_at(Vector3(-20.35, 1.4, -9.3))
	for i in 3:
		h.press("fire")
		await h.step(2)
		h.release("fire")
		await h.step(12)
	h.check(not _broken_of(walls, "glass").is_empty(), "pistol rounds shattered the storefront glass")
	h.player.global_position = Vector3(-14.0, 0.15, -12.0)
	await h.step(3)
	h.aim_at(Vector3(-16.1, 1.4, -12.0))
	for i in 6:
		h.press("fire")
		await h.step(2)
		h.release("fire")
		await h.step(10)
	h.aim_at(null)
	h.check(_broken_of(walls, "brick").is_empty(), "the brick side wall shrugs off bullets")
	h.check_eq(walls.panel_hp.keys().filter(func(k): return walls.panels[k]["material"] == "brick").size(), 0, "and takes no damage from them")


## Breaks the facade panels of the walk-up's ground floor within `reach` of
## `near` (staged: a blast that only hits those). Returns the panels.
func _breach_facade(b: InteriorBuilding, near: Vector3, reach := 1.6) -> Array:
	var hit := b.panels_near(near, reach).filter(func(p): return p["key"].begins_with("w0:") and p["material"] == "brick")
	for p in hit:
		_des().damage(b, p, 10000.0, "explosion", null, Vector3.FORWARD)
	return hit


func _path_length(h: GameHarness, from: Vector3, to: Vector3) -> float:
	var path := NavigationServer3D.map_get_path(h.world.get_world_3d().navigation_map, from, to, true)
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i].distance_to(path[i - 1])
	return total if not path.is_empty() and path[-1].distance_to(to) < 0.6 else INF


func test_the_navmesh_reroutes_through_a_new_hole_and_a_guard_follows(h: GameHarness) -> void:
	var b := _apt()
	var near := Vector3(-26.0, 1.0, -13.0)
	var outside := Vector3(-26.0, 0.15, -10.5)
	h.player.global_position = Vector3(-20, 0.15, 2.0)
	await h.step(10)
	var hit := _breach_facade(b, near)
	if not h.check(not hit.is_empty(), "panels broke"):
		return
	var w := InteriorBuilding._parse_key(hit[0]["key"])
	var inside := _cell_pos(b, w[1])
	var before := _path_length(h, outside, inside)
	h.check(await _wait_nav(h), "the rebake landed")
	# The navigation map syncs the new region mesh on its own schedule.
	var after := before
	for i in 60:
		await h.step()
		after = _path_length(h, outside, inside)
		if after < before - 2.0:
			break
	h.note("path outside -> room: %.1f m before the rebake, %.1f m after" % [before, after])
	h.check(after < before - 2.0 and after < outside.distance_to(inside) + 1.5, "the path now goes through the hole")
	h.player.global_position = inside
	var guard: Humanoid = Game.entity("npc_guard")
	guard.global_position = outside
	await h.step(3)
	h.make_wanted(2)
	var crossed := Vector3.INF
	for i in 60 * 15:
		var was_in := b.contains(guard.global_position)
		await h.step()
		if not was_in and b.contains(guard.global_position):
			crossed = guard.global_position
			break
	h.note("guard crossed into the building at %s; hole panels at %s" % [crossed, str(hit.map(func(p): return p["at"]))])
	h.check(crossed != Vector3.INF, "the pursuing guard got into the building")
	h.check(hit.any(func(p): return Vector2(p["at"].x - crossed.x, p["at"].z - crossed.z).length() < 1.6), "through the breach, not the street door")
	h.shot("guard_through_breach")


func test_holes_persist_across_leaving_and_save_load(h: GameHarness) -> void:
	var b := _apt()
	var wall := _room_wall(b)
	var c: Vector2i = wall[0]
	var d: Vector2i = wall[1]
	var here := _cell_pos(b, c) + Vector3.UP
	var there := _cell_pos(b, c + d) + Vector3.UP
	h.player.global_position = here
	await h.step(10)
	var key := InteriorBuilding.wall_key(0, c, d)
	_des().damage(b, b.panels_near((here + there) / 2, 0.3)[0], 1000.0, "melee", h.player, Vector3.FORWARD)
	var glass: String = _diner().panels.keys().filter(func(k): return _diner().panels[k]["material"] == "glass")[0]
	_des().damage(_diner(), {"key": glass, "material": "glass", "at": _diner().to_global(_diner().panels[glass]["center"])}, 100.0, "bullet", h.player, Vector3.FORWARD)
	var pane_at: Vector3 = _diner().to_global(_diner().panels[glass]["center"])
	var through := Vector3(0, 0, 1.0)
	await h.step(3)
	h.check(b.diff.has(key) and _ray_clear(h, here, there), "the wall is open")
	h.player.global_position = Vector3(-30, 0.12, 40)
	await h.step(10)
	h.check(not b.loaded, "left and unloaded")
	h.player.global_position = here
	await h.step(10)
	h.check(b.loaded and _ray_clear(h, here, there), "re-entered: the hole is still there")
	SaveSystem.save("test_destruction")
	await SaveSystem.load_slot("test_destruction")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveSystem.path_for("test_destruction")))
	await h.step(10)
	var b2 := _apt()
	h.check(b2 != b and b2.diff.has(key), "after load: the building remembers the hole")
	h.check(_ray_clear(h, here, there), "after load: the hole lets a ray through")
	h.check(_diner().broken.has(glass) and _ray_clear(h, pane_at + through, pane_at - through), "after load: the diner pane is still gone")
	h.check(await _wait_nav(h), "after load: the navmesh rebaked with the holes")


func test_breaching_is_a_witnessed_crime(h: GameHarness) -> void:
	var walls := _diner()
	var witness: Humanoid = Game.entity("npc_cook")
	var seen := []
	Events.crime_witnessed.connect(func(w, c): if w == witness: seen.append(c["type"]))
	h.player.global_position = Vector3(-20.3, 0.15, -8.4)
	witness.global_position = Vector3(-20.3, 0.15, -11.0)
	h.player.add_item("sledgehammer")
	await h.step(3)
	_face(h, Vector3(0, 0, -1))
	await h.step(2)
	var opts: Array = h.player.get_node("Controller").options().map(func(o): return o["verb"])
	h.check("breach" in opts, "facing the shopfront with a sledgehammer offers breach (%s)" % str(opts))
	await h.tap("interact_alt")
	await h.step(3)
	h.check(not walls.broken.is_empty(), "one blow broke the glass (%s)" % str(walls.broken.keys()))
	h.check("vandalism" in seen, "the cook inside saw it as vandalism (%s)" % str(seen))
	await h.seconds(1.0)
	h.check(h.world.law.wanted > 0 or witness.get_node("Brain").state == NpcBrain.State.REPORT, "and is reporting it or has reported it")


func test_debris_is_pooled_and_ten_breaches_stay_cheap(h: GameHarness) -> void:
	var walls := _diner()
	h.player.global_position = Vector3(-19.35, 0.15, -5.0)
	h.world.camera.zoom = 34.0
	await h.step(10)
	var keys: Array = walls.panels.keys().filter(func(k): return walls.panels[k]["material"] != "glass").slice(0, 10)
	var worst := 0.0
	var over := 0
	var draw := 0.0
	for k in keys:
		var f0 := Time.get_ticks_usec()
		_des().damage(walls, {"key": k, "material": walls.panels[k]["material"], "at": walls.to_global(walls.panels[k]["center"])}, 10000.0, "explosion", null, Vector3.BACK)
		for i in 20:
			await h.step()
			var ms := (Time.get_ticks_usec() - f0) / 1000.0
			worst = maxf(worst, ms)
			over += 1 if ms > 33.0 else 0
			draw = maxf(draw, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			f0 = Time.get_ticks_usec()
	await _wait_nav(h)
	h.note("10 breaches: debris bodies %d (cap %d), worst frame %.1f ms, frames over 33 ms %d, draw calls max %d, last navmesh parse %.1f ms" % [
		_des().debris.size(), Destruction.MAX_DEBRIS, worst, over, draw, _des().last_parse_ms])
	h.check(_des().debris.size() <= Destruction.MAX_DEBRIS, "debris is capped")
	h.check_eq(walls.broken.size(), 10, "ten panels broke")
	h.check(over <= 10, "no breach hitches more than one frame over 33 ms (%d frames over in 10 breaches)" % over)
	if h.windowed():
		h.check(draw < 1000, "draw calls %d under 1000 after 10 breaches" % draw)
	else:
		h.note("draw calls need a windowed run")
	h.shot("ten_breaches")


func test_fire_weakens_drywall_but_not_brick(h: GameHarness) -> void:
	var walls: PanelWalls = Game.entity("walls_lobby")
	var part: String = walls.panels.keys().filter(func(k): return k.begins_with("p0_"))[0]
	var at := walls.to_global(walls.panels[part]["center"])
	var bench := Destructible.new()
	bench.kind = "bench"
	h.world.add_child(bench)
	bench.global_position = Vector3(at.x, 0.1, at.z - 0.7)
	h.player.global_position = at + Vector3(0, -1.25, -3.0)
	await h.step(5)
	bench.ignite()
	await h.seconds(4.0)
	h.check(bench.burning, "the bench burns")
	var left: float = walls.panel_hp.get(part, Destruction.MATERIALS["drywall"]["hp"])
	h.note("drywall partition hp after 4 s beside a fire: %.1f of %.0f" % [left, Destruction.MATERIALS["drywall"]["hp"]])
	h.check(left < Destruction.MATERIALS["drywall"]["hp"] - 5.0, "the fire weakened the partition")
	h.check(walls.panel_hp.keys().all(func(k): return walls.panels[k]["material"] != "brick" or walls.panel_hp[k] > 290.0), "brick walls barely notice")
