extends RefCounted
## Title, pause and settings menus driven through input actions, and the
## HUD's player-facing state.

const SETTINGS := "user://test_settings.cfg"


func _act(h: GameHarness, action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await h.step(2)
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)
	await h.step(2)


func _focused(h: GameHarness) -> String:
	var f := h.tree.root.gui_get_focus_owner()
	if f == null:
		return ""
	var keys := Settings.ROWS.map(func(r): return r["key"])
	return str(f.name) if str(f.name) in keys else f.text


func _isolate_settings() -> void:
	Settings.path = SETTINGS
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	Settings.reset()


func _restore_settings() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	Settings.path = "user://settings.cfg"
	Settings.load_file()


func test_pause_menu_saves_and_resumes(h: GameHarness) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveSystem.path_for("quick")))
	var pause = h.world.hud.pause
	await _act(h, "pause")
	h.check(h.tree.paused, "pause action pauses the game")
	h.check(pause.is_open(), "pause menu open")
	h.check_eq(_focused(h), "Resume", "Resume has focus first")
	await h.shot("menu_pause")
	var pos := h.player.global_position
	h.press("move_forward")
	await h.seconds(0.5)
	h.release("move_forward")
	h.check(h.player.global_position.distance_to(pos) < 0.05, "the world stays frozen while paused")
	await _act(h, "ui_down")
	h.check_eq(_focused(h), "Save game", "ui_down moves to Save game")
	await _act(h, "ui_accept")
	h.check(FileAccess.file_exists(SaveSystem.path_for("quick")), "Save game wrote the quicksave")
	h.check(not h.tree.paused and not pause.is_open(), "saving resumes play")
	await _act(h, "pause")
	await _act(h, "ui_cancel")
	h.check(not h.tree.paused and not pause.is_open(), "ui_cancel on the root page resumes")


func test_settings_menu_changes_persist(h: GameHarness) -> void:
	_isolate_settings()
	await _act(h, "pause")
	for i in 3:
		await _act(h, "ui_down")
	h.check_eq(_focused(h), "Settings", "Settings is the fourth row")
	await _act(h, "ui_accept")
	h.check_eq(_focused(h), "master", "settings page focuses the first slider")
	await h.shot("menu_settings")
	await _act(h, "ui_left")
	await _act(h, "ui_left")
	h.check(is_equal_approx(Settings.value("master"), 0.7), "ui_left lowers master volume by two steps (%.2f)" % Settings.value("master"))
	var bus := AudioServer.get_bus_index("Master")
	h.check(absf(AudioServer.get_bus_volume_db(bus) - linear_to_db(0.7)) < 0.01, "master bus follows the setting")
	for i in 4:
		await _act(h, "ui_down")
	h.check_eq(_focused(h), "rotate_step", "rotate step row reachable")
	await _act(h, "ui_accept")
	h.check_eq(Settings.value("rotate_step"), 45.0, "accept cycles the rotate step to 45")
	var cfg := ConfigFile.new()
	h.check_eq(cfg.load(SETTINGS), OK, "settings written to user://")
	h.check(is_equal_approx(cfg.get_value("settings", "master"), 0.7), "file holds the new master volume")
	Settings.reset()
	h.check(is_equal_approx(Settings.value("master"), 0.8), "reset falls back to the default")
	Settings.load_file()
	h.check(is_equal_approx(Settings.value("master"), 0.7), "reloading the file restores saved values")
	await _act(h, "ui_cancel")
	h.check_eq(_focused(h), "Resume", "ui_cancel returns to the pause page")
	await _act(h, "ui_cancel")
	h.check(not h.tree.paused, "second ui_cancel resumes")
	_restore_settings()


func test_camera_settings_apply(h: GameHarness) -> void:
	_isolate_settings()
	var cam := h.world.camera
	Settings.set_value("rotate_step", 45.0)
	Settings.set_value("zoom_sensitivity", 2.0)
	var yaw := cam.yaw
	var zoom := cam.zoom
	await _act(h, "cam_rotate_right")
	h.check_eq(cam.yaw, yaw + 45.0, "rotate step setting turns the camera 45 degrees")
	await _act(h, "zoom_in")
	h.check_eq(cam.zoom, zoom - 4.0, "zoom sensitivity 2 doubles the wheel step")
	_restore_settings()


func test_title_new_game_and_quit_to_title(h: GameHarness) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveSystem.path_for("quick")))
	h.world.queue_free()
	await h.step(2)
	Game.reset()
	var front: Front = (load(Front.SCENE) as PackedScene).instantiate()
	h.tree.root.add_child(front)
	h.world = front.world
	await h.step(10)
	h.check(front.on_title(), "the game opens on the title")
	h.check(h.tree.paused, "the world waits paused behind the title")
	h.check(not front.world.hud.visible, "HUD hidden on the title")
	h.check_eq(_focused(h), "New game", "with no save, focus skips the disabled Continue")
	await h.shot("menu_title")
	await _act(h, "ui_accept")
	h.check(not front.on_title() and not h.tree.paused, "New game starts play")
	h.check(front.world.hud.visible, "HUD shown in play")
	h.player.money = 999
	await _act(h, "pause")
	for i in 4:
		await _act(h, "ui_down")
	h.check_eq(_focused(h), "Quit to title", "Quit to title is the last row")
	await _act(h, "ui_accept")
	await h.step(5)
	h.check(front.on_title() and h.tree.paused, "back on the title, paused")
	h.check(h.player.money != 999, "quitting to title starts the world fresh")
	h.tree.paused = false
	front.queue_free()
	h.world = null
	await h.step(2)


func test_hud_shows_wanted_and_pursuers(h: GameHarness) -> void:
	var hud = h.world.hud
	h.check_eq(hud.stars.level, 0, "no stars before a crime")
	h.make_wanted(2)
	await h.seconds(1.0)
	h.check_eq(hud.stars.level, h.world.law.wanted, "stars follow the wanted level")
	h.check(hud.stars.flash > 0.0, "a wanted change flashes the stars")
	var pursuers: Array = hud.minimap.live_blips().filter(func(b): return b["kind"] == "pursuer")
	h.note("%d pursuer blips at %d stars" % [pursuers.size(), h.world.law.wanted])
	h.check(pursuers.size() >= 1, "responding security shows on the radar")
	await h.shot("hud_wanted")
	h.world.law.clear()
	await h.step(2)
	h.check(hud.minimap.live_blips().all(func(b): return b["kind"] != "pursuer"), "no pursuer blips once the heat is off")


func test_hud_money_animates_and_shows_delta(h: GameHarness) -> void:
	var hud = h.world.hud
	await h.step(2)
	var start: int = h.player.money
	h.player.money = start + 500
	await h.step(3)
	h.check(hud._money.text != "$%d" % (start + 500), "money counts up rather than jumping")
	h.check_eq(hud._money_delta.text, "+$500", "a delta shows what changed")
	await h.seconds(2.0)
	h.check_eq(hud._money.text, "$%d" % (start + 500), "count settles on the real amount")


func test_hud_frame_cost(h: GameHarness) -> void:
	var hud = h.world.hud
	h.make_wanted(2)
	await h.seconds(0.5)
	var cost := func(f: Callable) -> float:
		var t0 := Time.get_ticks_usec()
		for i in 200:
			f.call()
		return (Time.get_ticks_usec() - t0) / 200.0 / 1000.0
	var hud_ms: float = cost.call(func(): hud._process(1.0 / 60.0))
	var blips_ms: float = cost.call(func(): hud.minimap.live_blips())
	var sfx_ms: float = cost.call(func(): Sfx._process(1.0 / 60.0))
	h.note("per frame: HUD %.3f ms, radar blips %.3f ms, ambience mix %.3f ms" % [hud_ms, blips_ms, sfx_ms])
	h.check(hud_ms + blips_ms + sfx_ms < 0.25, "HUD work stays under a quarter millisecond per frame")


func test_hud_scales_across_resolutions(h: GameHarness) -> void:
	if not h.windowed():
		h.note("resolution shots need a window: WINDOWED=1 tools/test.sh test_hud_scales --shots DIR")
		return
	var win := h.tree.root
	var original := win.size
	h.make_wanted(1)
	h.player.money = 1250
	for res in [Vector2i(1280, 720), Vector2i(2560, 1440)]:
		win.size = res
		await h.seconds(1.0)
		var hud = h.world.hud
		var map_rect: Rect2 = hud.minimap.get_global_rect()
		var visible_rect := Rect2(Vector2.ZERO, win.get_visible_rect().size)
		h.note("window %s, canvas %s, radar %s" % [str(win.size), str(visible_rect.size), str(map_rect)])
		h.check(visible_rect.encloses(map_rect), "radar fully on screen at %s" % str(res))
		h.check(visible_rect.encloses(hud._slot.get_global_rect()), "weapon slot on screen at %s" % str(res))
		await h.shot("hud_%dx%d" % [res.x, res.y])
	win.size = original
	await h.step(2)


func test_prompt_shows_key_chips(h: GameHarness) -> void:
	var hud = h.world.hud
	await h.step(2)
	h.check_eq(hud.prompt_text(), "", "no prompt with nothing in reach")
	var car: Car = Game.entity("car_player")
	h.check(await h.walk_to(car.exit_position(), 8.0, 0.8), "reached the car")
	await h.step(3)
	var text: String = hud.prompt_text()
	h.note("prompt at the car: %s" % text)
	h.check(text.begins_with("[E] ") or text.begins_with("[G] "), "the car offers a keyed action")
	await h.shot("hud_prompt")


func test_responding_patrol_car_is_a_pursuer_blip(h: GameHarness) -> void:
	var unit: PoliceDriver = Game.entity("npc_officer_1").get_node("Police")
	h.player.global_position = Vector3(112.0, 0.15, -6.5)
	var near_car := func() -> bool:
		return h.world.hud.minimap.live_blips().any(func(b): return b["kind"] == "pursuer" and b["pos"].distance_to(unit.car.global_position) < 3.0)
	h.make_wanted(2)
	await h.step(2)
	h.check_eq(unit.mode, PoliceDriver.Mode.RESPOND, "2 stars sends the patrol car")
	h.check(near_car.call(), "the responding patrol car shows as a pursuer")
	for i in 10 * 60:
		await h.step()
		if unit.car.global_position.distance_to(h.player.global_position) < 20.0:
			break
	h.check(near_car.call(), "still a pursuer as it closes in")
	h.check(h.world.hud.minimap.live_blips().all(func(b): return b["kind"] != "pursuer" or b["pos"].distance_to(h.player.global_position) < Minimap.METERS * 2.0), "units parked off the map are not pursuers")
	h.note("patrol car %.0f m from the player" % unit.car.global_position.distance_to(h.player.global_position))
	h.world.camera.target = unit.car
	h.world.camera.zoom = 22.0
	h.world.camera.snap()
	h.tree.paused = true
	await h.shot("hud_police_pursuit")
	h.tree.paused = false
	h.world.camera.target = h.player


func test_help_card_lists_every_action(h: GameHarness) -> void:
	var hud = h.world.hud
	var rows: Array = hud.help_rows()
	var covered := {}
	for r in rows:
		for a in r["actions"]:
			covered[a] = true
	for a in Game.ACTIONS:
		h.check(covered.has(a), "help card covers %s" % a)
	var shown := {}
	for l in hud._help.find_children("*", "Label", true, false):
		shown[l.text] = true
	for r in rows:
		h.check(shown.has(r["keys"]) and shown.has(r["label"]), "card shows %s  %s" % [r["keys"], r["label"]])
	var by_label := {}
	for r in rows:
		by_label[r["label"]] = r["keys"]
	h.check_eq(by_label.get("Punch / melee"), "F", "melee is listed on F")
	h.check_eq(by_label.get("Weapon slots"), "1-5", "weapon slots read 1-5")
	h.check_eq(by_label.get("Next weapon"), "X", "next weapon is listed on X")
	h.check_eq(by_label.get("Move"), "WASD", "movement reads WASD")
	h.check_eq(by_label.get("Say what you do"), "Enter", "typing an intent is listed on Enter")
	hud.show_tip()
	await h.step(2)
	var card: Rect2 = hud._help.get_global_rect()
	var centre := Vector2(ProjectSettings.get_setting("display/window/size/viewport_width"), ProjectSettings.get_setting("display/window/size/viewport_height")) / 2.0
	h.note("help card %s, screen centre %s" % [card, centre])
	h.check(card.end.y < centre.y - 40.0, "the card ends above the player at the screen centre (card %s, centre %s)" % [card, centre])


func test_help_tip_fades_on_first_input_and_h_toggles_it(h: GameHarness) -> void:
	var hud = h.world.hud
	hud.show_tip()
	await h.step(2)
	h.check(hud.help_visible(), "the tip shows when play starts")
	await h.seconds(1.0)
	h.check(hud.help_visible(), "the tip waits for the player")
	h.press("move_forward")
	await h.seconds(1.0)
	h.release("move_forward")
	h.check(not hud.help_visible(), "the first move hides the tip")
	await h.shot("help_hidden")
	await h.tap("help")
	await h.step(2)
	h.check(hud.help_visible(), "H brings the card back")
	await h.shot("help_card")
	await h.hold("move_forward", 1.0)
	h.check(hud.help_visible(), "a card opened with H stays while playing")
	await h.tap("help")
	await h.step(2)
	h.check(not hud.help_visible(), "H hides it again")
	hud.show_tip()
	await h.seconds(hud.TIP_SECONDS + 0.5)
	h.check(not hud.help_visible(), "an ignored tip times out")


func test_notification_feed(h: GameHarness) -> void:
	var hud = h.world.hud
	await h.step(2)
	h.make_wanted(1)
	await h.step(2)
	h.check(hud.notices().has("Wanted level 1"), "a wanted change posts a notice")
	SaveSystem.save("test_menus_notice")
	await h.step(2)
	h.check(hud.notices().has("Game saved"), "saving posts a notice")
	DirAccess.remove_absolute(SaveSystem.path_for("test_menus_notice"))
	var stock: Array = h.tree.get_nodes_in_group("interactable").filter(func(n): return n is Pickup and not n.taken)
	var npc: Humanoid = Game.entity("npc_guard")
	h.check(stock.size() >= 2 and npc != null, "staging: two pickups and an NPC")
	var before: Array = hud.notices()
	stock[0].take(npc)
	await h.step(2)
	var added: Array = hud.notices().filter(func(t): return t not in before)
	h.check(added.is_empty(), "an NPC taking an item posts nothing for the player (%s)" % str(added))
	stock[1].take(h.player)
	await h.step(2)
	h.check(hud.notices().has("+ " + Items.display_name(stock[1].item_id)), "the player's own pickup posts a notice")
	h.check(hud.notices().size() <= hud.NOTICE_MAX, "the feed keeps at most %d rows" % hud.NOTICE_MAX)
	Events.player_busted.emit()
	await h.step(2)
	h.check(hud.notices().any(func(t): return t.begins_with("Busted")), "busted posts a notice")
	await h.seconds(0.3)
	await h.shot("notices")


func test_weapon_slot_names_the_weapon_in_hand(h: GameHarness) -> void:
	var hud = h.world.hud
	await h.step(2)
	h.check_eq(hud._slot_name.text, "PISTOL", "the starting pistol is named")
	await h.tap("weapon_1")
	await h.step(2)
	h.check_eq(hud._ammo.text, "Fists", "bare hands read Fists")
	h.player.give_weapon("bat")
	h.player.give_weapon("shotgun")
	await h.tap("weapon_4")
	await h.step(2)
	h.check_eq(hud._slot_name.text, "SHOTGUN", "the slot names the shotgun")
	await h.tap("weapon_2")
	await h.step(2)
	h.check_eq(hud._slot_name.text, "MELEE", "a bat is a melee weapon")
	h.check_eq(hud._ammo.text, "Bat", "and the slot names it")
