extends RefCounted
## Deeds with no rule of their own still draw a reaction from their tags.


func _stage(h: GameHarness) -> Dictionary:
	await h.set_hour(13.0)
	var interp := Interp.of()
	var view := interp.store
	var people := WorldKit.strangers(h, view, [], 2)
	var base := Vector3(-3.0, 0.15, 7.5)
	WorldKit.pin(view.node_of(people[0]), base + Vector3(1.0, 0, 0))
	WorldKit.pin(view.node_of(people[1]), base + Vector3(-1.0, 0, 2.0))
	h.player.global_position = base
	await h.step(2)
	return {"interp": interp, "view": view, "target": people[0], "bystander": people[1], "player": view.eid_of(h.player)}


func _deed(h: GameHarness, s: Dictionary, macro: StringName, args: Dictionary) -> void:
	var prog := Macros.instantiate(IR.call_of(macro, args))
	if not h.check(prog != null, "%s builds" % macro):
		return
	var interp: Interp = s["interp"]
	await WorldKit.until_done(h, interp, interp.submit(s["player"], prog, &"player"))
	await h.seconds(1.0)


func test_a_cruel_deed_sours_its_target_more_than_a_bystander(h: GameHarness) -> void:
	var s := await _stage(h)
	await _deed(h, s, &"deed_hurt", {"where": s["target"], "tags": [&"cruel", &"rude"], "what": "mocks them"})
	var view: Store = s["view"]
	var t := view.rel(s["target"], &"regard", s["player"])
	var b := view.rel(s["bystander"], &"regard", s["player"])
	h.note("target %.0f, bystander %.0f" % [t, b])
	h.check(t < 0.0, "the one mocked thinks less of the player")
	h.check(b < 0.0 and b > t, "a bystander too, but less")


func test_a_funny_performance_wins_the_crowd(h: GameHarness) -> void:
	var s := await _stage(h)
	await _deed(h, s, &"deed_perform", {"tags": [&"funny", &"skillful"], "what": "juggles"})
	var view: Store = s["view"]
	h.check(view.rel(s["bystander"], &"regard", s["player"]) > 0.0, "a passer-by warms to the juggler")
