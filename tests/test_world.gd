extends RefCounted
## The neighborhood as a place: every door opens, every interior can be
## walked into and out of with the cutaway engaging inside, and each new
## interior offers something to do.


func _buildings(h: GameHarness) -> Array:
	var out := []
	var stack: Array = [h.world]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Building:
			out.append(n)
		stack.append_array(n.get_children())
	return out


func _building_behind(h: GameHarness, door: Door) -> Building:
	for b in _buildings(h):
		if b.interior.has_point(_inside_of(door) + Vector3.UP * 0.5):
			return b
	return null


func _outward(door: Door) -> Vector3:
	return -door.global_basis.z


func _inside_of(door: Door) -> Vector3:
	return door.interact_position() - _outward(door) * 2.2


func test_every_door_leads_into_an_interior_and_back_out(h: GameHarness) -> void:
	# An enterable building's doors are contents of the player's floor and are
	# freed when the player walks away; the level's own doors persist.
	var doors: Array = h.tree.get_nodes_in_group("door").filter(func(d): return d.persist_id != "")
	h.check(doors.size() >= 4, "at least four doors in the level (%d)" % doors.size())
	for door: Door in doors:
		var bld := _building_behind(h, door)
		if not h.check(bld != null, "%s opens into a building interior" % door.persist_id):
			continue
		var outside := door.interact_position() + _outward(door) * 1.6
		h.player.global_position = outside + Vector3.UP * 0.2
		await h.step(10)
		h.check(bld.roof.visible, "%s: roof drawn while the player is outside" % door.persist_id)
		h.check(await h.walk_to(_inside_of(door), 12.0), "%s: walked in through the door" % door.persist_id)
		await h.step(2)
		h.check(door.is_open, "%s: door was opened on the way in" % door.persist_id)
		h.check(not bld.roof.visible, "%s: cutaway hides the roof inside" % door.persist_id)
		var walls_hidden := bld.sides.filter(func(s): return not s["nodes"][0].visible).size()
		h.check(walls_hidden >= 1, "%s: cutaway hides the camera-facing walls (%d hidden)" % [door.persist_id, walls_hidden])
		if bld.contents:
			h.check(bld.contents.visible, "%s: furnishings drawn inside" % door.persist_id)
		await h.shot("world_inside_" + door.persist_id.trim_prefix("door_"))
		h.check(await h.walk_to(outside, 12.0), "%s: walked back out" % door.persist_id)
		await h.step(2)
		h.check(bld.roof.visible, "%s: roof back once outside" % door.persist_id)


func test_buy_from_the_diner_cook(h: GameHarness) -> void:
	var door: Door = Game.entity("door_diner")
	var soda: Pickup = Game.entity("pickup_diner_soda")
	h.player.global_position = door.interact_position() + _outward(door) * 1.6 + Vector3.UP * 0.2
	await h.step(5)
	h.check(await h.walk_to(soda.global_position + Vector3(-0.2, 0, 1.05), 15.0, 0.3), "reached the diner counter")
	await h.seconds(0.3)
	h.check(h.focus() == soda, "the soda is the focus at the counter (got %s)" % str(h.focus()))
	var labels: Array = Verbs.options(h.player, soda).map(func(o): return o["label"])
	h.check(labels.any(func(l): return l.begins_with("Buy")), "the cook sells it: %s" % str(labels))
	var money := h.player.money
	await h.tap("interact")
	h.check("soda" in h.player.inventory, "bought soda is in the inventory")
	h.check_eq(h.player.money, money - Items.def("soda")["price"], "paid for the soda")
	h.check_eq(h.world.law.wanted, 0, "buying is not a crime")


func test_each_new_interior_has_something_to_take(h: GameHarness) -> void:
	for id in ["pickup_diner_till", "pickup_laundry_watch", "pickup_home_watch", "pickup_home_medkit"]:
		var p: Pickup = Game.entity(id)
		h.check(p != null and not Verbs.options(h.player, p).is_empty(), "%s offers an interaction" % id)
	var watch: Pickup = Game.entity("pickup_laundry_watch")
	var door: Door = Game.entity("door_laundromat")
	h.player.global_position = door.interact_position() + _outward(door) * 1.6 + Vector3.UP * 0.2
	await h.step(5)
	h.check(await h.walk_to(watch.global_position + Vector3(-1.0, 0, 0.0), 15.0, 0.3), "reached the folding table")
	await h.seconds(0.3)
	h.check(h.focus() == watch, "the lost watch is the focus (got %s)" % str(h.focus()))
	await h.tap("interact_alt")
	h.check("watch" in h.player.inventory, "stole the watch from the laundromat")



func test_walk_the_alley_to_the_park_and_out_the_back(h: GameHarness) -> void:
	h.player.global_position = Vector3(-3.8, 0.3, -7.0)
	await h.step(5)
	h.check(await h.walk_to(Vector3(-3.8, 0, -16.0), 10.0), "into the alley beside the shop")
	h.world.camera.zoom = 18.0
	await h.seconds(0.5)
	await h.shot("world_alley")
	h.check(await h.walk_to(Vector3(-14.5, 0, -24.2), 15.0), "through the service yard to the park")
	await h.seconds(0.5)
	await h.shot("world_park")
	h.check(await h.walk_to(Vector3(-14.5, 0, -36.0), 15.0), "past the fountain to the north lawn")
	h.check(await h.walk_to(Vector3(18.0, 0, -31.5), 25.0), "along the back lane to the parking lot")
	h.check(await h.walk_to(Vector3(24.0, 0.12, -20.0), 15.0), "out onto the cross street")


func test_every_lot_is_drawn_with_its_textured_surface(h: GameHarness) -> void:
	var lots: Array = LevelMicro.data()["lots"]
	h.check(lots.any(func(l): return l["kind"] == "grass"), "the level has lawns")
	for lot in lots:
		var s: Dictionary = Materials.SURFACES[lot["kind"]]
		var tex: String = Materials.TEX + s["tex"] + "/" + s["tex"] + "_1K-JPG_Color.jpg"
		var r: Rect2 = lot["rect"]
		h.check(_drawn_with(h, r, tex), "%s lot at %s is drawn with %s" % [lot["kind"], r.position, s["tex"]])
	h.check_eq(Materials.SURFACES["grass"]["tex"], "Grass004", "lawns use the grass texture")


## True when some mesh with a ground material sampling `tex` has a vertex on
## every corner of `r`, so the rectangle itself is drawn with that texture.
func _drawn_with(h: GameHarness, r: Rect2, tex: String) -> bool:
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for mi: MeshInstance3D in h.world.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var m := mi.mesh.surface_get_material(0) as ShaderMaterial
		if m == null or m.shader != Materials.GROUND_SHADER or m.get_shader_parameter("albedo_tex").resource_path != tex:
			continue
		var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var found := 0
		for c in corners:
			for v in verts:
				var w: Vector3 = mi.global_transform * v
				if Vector2(w.x, w.z).distance_to(c) < 0.01:
					found += 1
					break
		if found == corners.size():
			return true
	return false


func test_new_storefronts_light_at_night(h: GameHarness) -> void:
	var glass := Color(Materials.WINDOW_COLOR).srgb_to_linear()
	for row in LevelMicro.data()["interiors"]:
		var front: MeshInstance3D = h.world.find_child(row["id"].to_pascal_case(), true, false).get_node("WallFront")
		var colors: PackedColorArray = front.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		h.check(Array(colors).any(func(c): return Vector3(c.r - glass.r, c.g - glass.g, c.b - glass.b).length() < 0.006), "%s glazing is window glass the palette shader lights" % row["id"])
		var s = front.get_instance_shader_parameter("window_seed")
		if not h.check(s != null and s != 0, "%s storefront has a window seed" % row["id"]):
			continue
		var bays: Vector4 = front.get_instance_shader_parameter("window_bays")
		var lit := range(int(bays.z)).filter(func(b): return Materials.window_lit(s, 1, b, -1))
		h.check(not lit.is_empty(), "%s storefront has lit panes (%d of %d)" % [row["id"], lit.size(), int(bays.z)])
	h.player.global_position = Vector3(-20, 0.15, -2.0)
	h.world.camera.zoom = 13.0
	h.world.camera.snap()
	await h.set_hour(21.5)
	await h.seconds(0.5)
	h.check(h.world.night_glow > 0.99, "windows glow at night")
	h.tree.paused = true
	await h.shot("world_storefronts_night")
	h.tree.paused = false
	h.player.global_position = Vector3(-41.9, 0.15, -6.5)
	h.world.camera.snap()
	await h.seconds(0.3)
	h.tree.paused = true
	await h.shot("world_lobby_night")
	h.tree.paused = false
	await h.set_hour(12.5)
	await h.seconds(0.5)
	h.tree.paused = true
	await h.shot("world_storefronts_day")
	h.tree.paused = false
