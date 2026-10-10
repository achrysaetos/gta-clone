extends RefCounted
## Look: weather and night window lighting survive save/load, plus review shots
## at noon, dusk, night and in rain (windowed runs with --shots).


func _key(h: GameHarness, code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	await h.step(2)
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)
	await h.step(2)


func test_rain_toggles_and_persists_across_save_load(h: GameHarness) -> void:
	var weather: Weather = Game.entity("weather")
	h.check(weather != null, "weather registers as a persistent entity")
	h.check(not weather.raining, "a new world starts dry")
	await _key(h, KEY_F7)
	h.check(weather.raining, "the debug key starts rain")
	await h.seconds(1.0)
	h.check(weather.wet > 0.05 and weather.wet < 1.0, "streets soak gradually (wet %.2f)" % weather.wet)
	SaveSystem.save("test_look")
	await _key(h, KEY_F7)
	h.check(not weather.raining, "the debug key stops rain")
	await SaveSystem.load_slot("test_look")
	await h.step(2)
	weather = Game.entity("weather")
	h.check(weather.raining, "rain restored from the save")
	h.check_eq(weather.wet, 1.0, "loaded rain is already soaked")
	weather.raining = false
	SaveSystem.save("test_look")
	weather.raining = true
	await SaveSystem.load_slot("test_look")
	await h.step(2)
	h.check(not Game.entity("weather").raining, "dry weather restored from the save")
	DirAccess.remove_absolute(SaveSystem.path_for("test_look"))


func test_lit_windows_are_stable_across_save_load(h: GameHarness) -> void:
	var before := _lit_windows(h)
	h.check(before["panes"] > 100, "backdrop buildings expose window grids (%d panes)" % before["panes"])
	var share: float = before["lit"].size() / float(before["panes"])
	h.check(share > 0.25 and share < 0.6, "a share of panes is lit (%.2f)" % share)
	SaveSystem.save("test_look")
	await SaveSystem.load_slot("test_look")
	await h.step(2)
	var after := _lit_windows(h)
	var moved: Array = after["lit"].filter(func(k): return not before["lit"].has(k))
	h.check(after["lit"] == before["lit"], "the same %d panes are lit after save/load (%d differ)" % [before["lit"].size(), moved.size()])
	DirAccess.remove_absolute(SaveSystem.path_for("test_look"))
	await h.world.rebuild(4242)
	h.check(_lit_windows(h)["lit"] != before["lit"], "another world seed lights other panes")


## Every lit pane as "x,z:face:bay:floor", from each building's seed and grid.
func _lit_windows(h: GameHarness) -> Dictionary:
	var lit: Array[String] = []
	var panes := 0
	for mi: MeshInstance3D in h.world.find_children("*", "MeshInstance3D", true, false):
		var s: int = mi.get_instance_shader_parameter("window_seed") if mi.get_instance_shader_parameter("window_seed") != null else 0
		if s == 0:
			continue
		var grid: Vector4 = mi.get_instance_shader_parameter("window_grid")
		var bays: Vector4 = mi.get_instance_shader_parameter("window_bays")
		for face in 4:
			for bay in int(bays.z if face < 2 else bays.w):
				for fl in range(-1, int(grid.w)):
					panes += 1
					if Materials.window_lit(s, face, bay, fl):
						lit.append("%d,%d:%d:%d:%d" % [mi.global_position.x, mi.global_position.z, face, bay, fl])
	lit.sort()
	return {"lit": lit, "panes": panes}


func test_look_at_noon_dusk_night_and_rain(h: GameHarness) -> void:
	h.world.camera.zoom = 26.0
	h.player.global_position = Vector3(-4, 0.15, 7.5)
	h.world.camera.snap()
	await h.set_hour(12.5)
	await h.seconds(0.5)
	h.check(h.world.night_glow < 0.01, "windows dark at noon")
	await h.shot("look_noon")
	await h.set_hour(17.6)
	await h.seconds(0.5)
	await h.shot("look_dusk")
	await h.set_hour(21.5)
	await h.seconds(0.5)
	h.check(h.world.night_glow > 0.99, "windows glow at night")
	var sign: MeshInstance3D = h.world.find_child("CornerShop", true, false).get_node("Sign")
	h.check(sign.material_override and sign.material_override.get_shader_parameter("sign_emits"), "shop sign uses the emissive palette")
	await h.shot("look_night")
	Game.entity("weather").raining = true
	Game.entity("weather").wet = 1.0
	await h.seconds(0.5)
	await h.shot("look_night_rain")
	await h.set_hour(12.5)
	await h.seconds(0.5)
	await h.shot("look_rain")
	h.world.camera.zoom = 12.0
	h.world.camera.snap()
	await h.seconds(0.3)
	await h.shot("look_rain_close")
	Game.entity("weather").raining = false
	Game.entity("weather").wet = 0.0
	await h.seconds(0.3)
	await h.shot("look_close")
	h.player.global_position = Vector3(28, 0.15, -24)
	h.world.camera.zoom = 34.0
	h.world.camera.snap()
	await h.seconds(0.3)
	await h.shot("look_lots_noon")
	h.player.global_position = Vector3(-10, 0.15, 2.0)
	h.world.camera.zoom = 12.0
	h.world.camera.snap()
	await h.set_hour(16.5)
	await h.seconds(0.3)
	await h.shot("look_crosswalk_close")


## Mean neighbour luminance step over a screen patch around a world point,
## relative to the patch's mean luminance.
func _grain(h: GameHarness, point: Vector3, half := 40) -> float:
	await h.tree.process_frame
	await RenderingServer.frame_post_draw
	var img := h.tree.root.get_texture().get_image()
	var c := Vector2i(h.world.camera.unproject_position(point))
	var step_sum := 0.0
	var lum_sum := 0.0
	for y in range(c.y - half, c.y + half):
		for x in range(c.x - half, c.x + half):
			var l := img.get_pixel(x, y).get_luminance()
			step_sum += absf(l - img.get_pixel(x + 1, y).get_luminance()) + absf(l - img.get_pixel(x, y + 1).get_luminance())
			lum_sum += l
	return step_sum / maxf(lum_sum, 0.001)


func test_sidewalk_reads_smooth_under_low_sun(h: GameHarness) -> void:
	if not h.windowed():
		h.note("windowed only: measures rendered pixels")
		return
	h.world.camera.zoom = 12.0
	h.player.global_position = Vector3(-4, 0.15, 7.5)
	h.world.camera.snap()
	await h.set_hour(17.8)
	await h.seconds(0.5)
	var grain := await _grain(h, Vector3(-4.8, 0.15, 10.1))
	await h.shot("look_sidewalk_grain")
	h.check(grain < 0.07, "sidewalk reads smooth, not crumpled (grain %.3f; 0.084 when the normal map lost its z)" % grain)


func test_rain_overcasts_the_light(h: GameHarness) -> void:
	await h.set_hour(12.5)
	await h.step(2)
	var dry_sun := h.world.sun.light_energy
	var dry_saturation := h.world.env.adjustment_saturation
	Game.entity("weather").raining = true
	Game.entity("weather").wet = 1.0
	await h.step(3)
	h.check(h.world.sun.light_energy < dry_sun * 0.3, "rain hides the sun (%.2f, dry %.2f)" % [h.world.sun.light_energy, dry_sun])
	h.check(h.world.sun.shadow_opacity < 0.5, "rain softens shadows (opacity %.2f)" % h.world.sun.shadow_opacity)
	h.check(h.world.env.adjustment_saturation < dry_saturation, "rain greys the grade")
	h.check(h.world.env.ambient_light_energy > 0.6, "cloud light keeps the street readable (%.2f)" % h.world.env.ambient_light_energy)


## Share of flame-coloured pixels (bright, orange to yellow, not white) in a
## screen box above a world point.
func _flame_share(h: GameHarness, point: Vector3, half := 60) -> float:
	await h.tree.process_frame
	await RenderingServer.frame_post_draw
	var img := h.tree.root.get_texture().get_image()
	var c := Vector2i(h.world.camera.unproject_position(point))
	var hot := 0
	for y in range(c.y - half * 2, c.y + half / 2):
		for x in range(c.x - half, c.x + half):
			var p := img.get_pixel(x, y)
			if p.r > 0.75 and p.g > 0.2 and p.g < 0.8 and p.b < 0.35:
				hot += 1
	return hot / float(half * 2 * half * 5 / 2)


func test_fire_reads_as_fire(h: GameHarness) -> void:
	if not h.windowed():
		h.note("windowed only: measures rendered pixels")
		return
	await h.set_hour(18.9)
	var at := Vector3(-5.6, 0.12, -8.2)
	var burning: Array[Destructible] = []
	for id in Game.entities():
		var e = Game.entity(id)
		if e is Destructible and e.fuel > 0.0 and e.global_position.distance_to(at) < 4.0:
			e.ignite()
			burning.append(e)
	h.check(not burning.is_empty(), "something flammable to burn near %s" % at)
	h.player.global_position = Vector3(-2, 0.15, -5.0)
	h.world.camera.zoom = 22.0
	h.world.camera.snap()
	await h.seconds(3.0)
	var share := await _flame_share(h, at + Vector3.UP)
	await h.shot("look_fire")
	h.check(share > 0.12, "flames read orange at default zoom (%.3f of the box; the white puffs gave 0.078)" % share)
	for e in burning:
		e.fuel = 0.05
	await h.seconds(1.5)
	h.check(burning.all(func(e): return e.broken and not e.burning), "the fire burns out")
	await h.shot("look_fire_burnt")


func test_shopfronts_light_the_sidewalk_at_night(h: GameHarness) -> void:
	var spills := h.world.get_tree().get_nodes_in_group("shop_light")
	h.check(spills.size() >= 3, "every enterable shop throws light (%d)" % spills.size())
	await h.set_hour(12.5)
	await h.step(2)
	h.check(spills.all(func(l): return l.light_energy == 0.0), "shop light is off by day")
	await h.set_hour(21.5)
	await h.step(2)
	h.check(spills.all(func(l): return l.light_energy > 1.0), "shop light is on at night")
	for l: OmniLight3D in spills:
		var shop: Node3D = l.get_parent()
		var out := (l.global_position - shop.global_position)
		var front := shop.global_basis * Vector3.FORWARD
		var inside: bool = shop.get_node("Cutaway").interior.has_point(l.global_position)
		h.check(out.dot(front) > 0.0 and not inside, "%s light stands on the sidewalk in front" % shop.name)
	if h.windowed():
		var diner: Node3D = h.world.find_child("Diner", true, false)
		h.player.global_position = diner.global_position + diner.global_basis * Vector3(3, 0.15, -9)
		h.world.camera.zoom = 22.0
		h.world.camera.snap()
		await h.seconds(0.5)
		await h.shot("look_shopfront_night")


func _crown_change(h: GameHarness, center: Vector2i, half := 50) -> float:
	await h.tree.process_frame
	await RenderingServer.frame_post_draw
	var a := h.tree.root.get_texture().get_image()
	await h.seconds(0.4)
	await RenderingServer.frame_post_draw
	var b := h.tree.root.get_texture().get_image()
	if not h.check(Rect2i(Vector2i.ZERO, a.get_size()).grow(-half).has_point(center), "crown %s on screen %s" % [center, a.get_size()]):
		return 0.0
	var diff := 0.0
	for y in range(center.y - half, center.y + half):
		for x in range(center.x - half, center.x + half):
			diff += absf(a.get_pixel(x, y).get_luminance() - b.get_pixel(x, y).get_luminance())
	return diff / float(4 * half * half)


func test_tree_crowns_sway_in_the_wind(h: GameHarness) -> void:
	if not h.windowed():
		h.note("windowed only: measures rendered pixels")
		return
	var crowns: MultiMeshInstance3D
	for mmi: MultiMeshInstance3D in h.world.find_children("Decor_street_tree_*", "MultiMeshInstance3D", true, false):
		crowns = mmi
	h.check(crowns != null, "street trees are batched")
	var base := crowns.multimesh.get_instance_transform(0).origin
	h.player.global_position = base + Vector3(0.9, 0.15, 0.9)
	h.world.camera.zoom = 12.0
	h.world.camera.snap()
	await h.set_hour(12.0)
	await h.seconds(0.5)
	var center := Vector2i(h.world.camera.unproject_position(base + Vector3.UP * 3.8))
	var windy := await _crown_change(h, center)
	var palette := Materials.palette()
	palette.set_shader_parameter("wind_sway", 0.0)
	var calm := await _crown_change(h, center)
	palette.set_shader_parameter("wind_sway", 0.03)
	h.note("crown change %.4f windy, %.4f calm" % [windy, calm])
	h.check(windy > calm * 3.0 and windy > 0.002, "crowns move in the wind (change %.4f, %.4f with no wind)" % [windy, calm])
