extends RefCounted
## Store objects become Things in the world, labelled from the store.


func _fixture(h: GameHarness) -> Array:
	var view := WorldKit.FixtureStore.new()
	var spot := Marker3D.new()
	h.world.add_child(spot)
	spot.global_position = h.player.global_position + Vector3(3.0, 0, -2.0)
	view.nodes[1] = spot
	view.nodes[9] = h.player
	view.put(2, &"cat", {"is": &"stall"})
	view.put(2, &"name", {"text": "Lemonade"})
	view.put(2, &"offer", {"what": 3, "price": 2, "unit": &"cup"})
	view.put(2, &"at", {"in": 1, "how": &""})
	view.put(3, &"cat", {"is": &"paper"})
	view.put(3, &"name", {"text": "Love letter"})
	view.put(3, &"at", {"in": 9, "how": &""})
	var m := Manifest.new()
	m.view = view
	h.world.add_child(m)
	m.sync_all()
	return [m, view, spot]


func test_a_store_stall_stands_where_it_is_with_its_price(h: GameHarness) -> void:
	var f := await _fixture(h)
	var m: Manifest = f[0]
	var spot: Marker3D = f[2]
	var stall := m.thing_of(2)
	if not h.check(stall != null, "the stall has a Thing"):
		return
	h.check(stall.global_position.distance_to(spot.global_position) < 0.01, "the stall stands at its place")
	h.check_eq(stall.label(), "Lemonade $2", "the label reads name and price")
	h.check(m.thing_of(3) == null, "a carried letter shows no Thing")
	if h.windowed():
		h.world.camera.zoom = 12.0
		await h.step(10)
		h.shot("manifest_stall")


func test_a_thing_follows_its_object_through_the_journal(h: GameHarness) -> void:
	var f := await _fixture(h)
	var m: Manifest = f[0]
	var view: WorldKit.FixtureStore = f[1]
	view.put(3, &"at", {"in": 1, "how": &"under_door"})
	Events.world_changed.emit([WorldKit.delta(IR.Delta.Kind.MOVE, 3, &"at", {"in": 9}, {"in": 1})])
	var letter := m.thing_of(3)
	if not h.check(letter != null, "the letter put down gets a Thing"):
		return
	h.check_eq(letter.label(), "Love letter", "it carries its name")
	h.check(letter.global_position.distance_to(m.thing_of(2).global_position) > 1.0, "it does not overlap the stall")
	view.put(3, &"at", {"in": 9, "how": &""})
	Events.world_changed.emit([WorldKit.delta(IR.Delta.Kind.MOVE, 3, &"at", {"in": 1}, {"in": 9})])
	h.check(m.thing_of(3) == null, "picked up again, its Thing is gone")
