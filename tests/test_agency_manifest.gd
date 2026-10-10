extends RefCounted
## Things the player makes in the store become Things in the world, labelled
## from the store.


func _stage(h: GameHarness) -> Dictionary:
	await h.set_hour(13.0)
	var interp := Interp.of()
	var view := interp.store
	var place := view.eid_for("seed:place:park")
	if place < 0:
		place = view.with_c(&"place").keys()[0]
	h.player.global_position = view.pos_of(place) + Vector3(1.0, 0.15, 1.0)
	await h.step(2)
	return {"interp": interp, "view": view, "place": place, "player": view.eid_of(h.player)}


func test_a_made_stall_stands_at_its_place_with_its_price(h: GameHarness) -> void:
	var s := await _stage(h)
	var view: Store = s["view"]
	var run := WorldKit.submit(s["interp"], s["player"], {"steps": [
		{"op": &"make", "as": &"stall", "cat": &"stall", "name": "Lemonade", "at": s["place"]},
		{"op": &"set", "e": "#stall", "comp": &"offer", "field": "price", "value": 2},
	]})
	await WorldKit.until_done(h, s["interp"], run)
	await h.step(2)
	var stall_e: int = s["interp"].run(run).slots.get(&"stall", -1)
	var stall := Agency.of().manifest.thing_of(stall_e)
	if not h.check(stall != null, "the stall has a Thing"):
		return
	h.check(stall.global_position.distance_to(view.pos_of(s["place"])) < 0.01, "the stall stands at its place")
	h.check_eq(stall.label(), "Lemonade $2", "the label reads name and price")
	if h.windowed():
		h.world.camera.zoom = 12.0
		await h.step(10)
		h.shot("manifest_stall")


func test_a_letter_shows_only_while_it_is_put_down(h: GameHarness) -> void:
	var s := await _stage(h)
	var interp: Interp = s["interp"]
	var run := WorldKit.submit(interp, s["player"], {"steps": [{"op": &"make", "as": &"note", "cat": &"document", "name": "Love letter"}]})
	await WorldKit.until_done(h, interp, run)
	var note: int = interp.run(run).slots.get(&"note", -1)
	await h.step(2)
	var manifest := Agency.of().manifest
	h.check(manifest.thing_of(note) == null, "a letter in hand shows no Thing")
	await WorldKit.until_done(h, interp, WorldKit.submit(interp, s["player"], {"steps": [{"op": &"move", "e": note, "to": s["place"], "how": &"placed"}]}))
	await h.step(2)
	if not h.check(manifest.thing_of(note) != null, "put down, it gets a Thing"):
		return
	h.check_eq(manifest.thing_of(note).label(), "Love letter", "it carries its name")
	await WorldKit.until_done(h, interp, WorldKit.submit(interp, s["player"], {"steps": [{"op": &"move", "e": note, "to": "$self", "how": &"held"}]}))
	await h.step(2)
	h.check(manifest.thing_of(note) == null, "picked up again, its Thing is gone")
