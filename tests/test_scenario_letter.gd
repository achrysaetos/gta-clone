extends RefCounted
## S1: a letter slipped under a resident's door changes how she regards the
## writer only once she is home to read it, and in the direction its words lean.


func _deliver(h: GameHarness, tags: Array) -> Dictionary:
	await h.set_hour(13.0)
	var interp := Interp.of()
	var view := interp.store
	var r := WorldKit.away_resident(h, view)
	if not h.check(not r.is_empty(), "a resident is out, away from home"):
		return {}
	var player := view.eid_of(h.player)
	h.player.global_position = view.pos_of(r["home"]) + Vector3(0.5, 0, 0.5)
	await h.step(2)
	var run := WorldKit.submit(interp, player, {"steps": [
		{"op": &"make", "as": &"letter", "cat": &"document", "name": "Letter for %s" % view.label(r["mind"]), "tags": tags},
		{"op": &"claim", "as": &"feeling", "s": "$self", "p": &"loves", "o": r["mind"]},
		{"op": &"set", "e": "#letter", "comp": &"text", "field": "carries", "value": "#feeling"},
		{"op": &"move", "e": "#letter", "to": r["home"], "how": &"under_door"},
	]})
	await WorldKit.until_done(h, interp, run)
	r["info"] = interp.run(run).slots.get(&"feeling", -1)
	h.player.global_position = Vector3(-40, 0.15, -30)
	r["player"] = player
	return r


func _regard(r: Dictionary) -> float:
	return Interp.of().store.rel(r["mind"], &"regard", r["player"])


func test_a_love_letter_warms_her_only_once_she_is_home(h: GameHarness) -> void:
	var r := await _deliver(h, [&"romantic", &"sincere"])
	if r.is_empty():
		return
	await h.seconds(3.0)
	h.check_eq(_regard(r), 0.0, "away from home she has not read it")
	if h.windowed():
		h.player.global_position = Interp.of().store.pos_of(r["home"]) + Vector3(2.5, 0.15, 2.5)
		h.world.camera.zoom = 12.0
		h.world.camera.snap()
		await h.step(10)
		h.shot("letter_under_door")
		h.player.global_position = Vector3(-40, 0.15, -30)
	var body: Humanoid = Interp.of().store.node_of(r["mind"])
	WorldKit.pin(body, Interp.of().store.pos_of(r["home"]))
	await h.seconds(1.0)
	h.note("regard after reading %.0f, closeness %.0f" % [_regard(r), Interp.of().store.rel(r["mind"], &"close", r["player"])])
	h.check(_regard(r) > 0.0, "home, she read it and warmed to the writer (regard %.0f)" % _regard(r))
	h.check(Interp.of().store.knows(r["mind"], r["info"]), "she knows what the letter says")
	var once := _regard(r)
	WorldKit.pin(body, Vector3(-40, 0.15, 30))
	await h.seconds(0.5)
	WorldKit.pin(body, Interp.of().store.pos_of(r["home"]))
	await h.seconds(1.0)
	h.check_eq(_regard(r), once, "coming home again, she does not read it twice")


func test_an_angry_letter_cools_her(h: GameHarness) -> void:
	var r := await _deliver(h, [&"angry", &"threatening"])
	if r.is_empty():
		return
	var body: Humanoid = Interp.of().store.node_of(r["mind"])
	WorldKit.pin(body, Interp.of().store.pos_of(r["home"]))
	await h.seconds(1.0)
	h.check(_regard(r) < 0.0, "an angry letter cools her toward the writer (regard %.0f)" % _regard(r))


func test_a_letter_waits_through_a_save_for_her_to_come_home(h: GameHarness) -> void:
	var r := await _deliver(h, [&"romantic"])
	if r.is_empty():
		return
	SaveSystem.save("test_letter")
	await SaveSystem.load_slot("test_letter")
	await h.step(2)
	var view := Interp.of().store
	h.check(view.get_c(r["info"], &"claim").get("p", &"") == &"loves", "the letter's message survived the load")
	h.check_eq(_regard(r), 0.0, "she has still not read it")
	WorldKit.pin(view.node_of(r["mind"]), view.pos_of(r["home"]))
	await h.seconds(1.0)
	h.check(_regard(r) > 0.0, "home after the load, she reads it (regard %.0f)" % _regard(r))
