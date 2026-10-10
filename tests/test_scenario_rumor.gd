extends RefCounted
## S3: a rumor that the diner is closing spreads by gossip, puts believers off
## eating there, and the owner traces it back to whoever started it.


func _believers(view: Store, info: int) -> int:
	return view.edges_in(info, &"knows").size()


func test_a_rumor_spreads_puts_people_off_and_is_traced_back(h: GameHarness) -> void:
	await h.set_hour(10.0)
	var interp := Interp.of()
	var view := interp.store
	var diner := view.eid_for("seed:place:diner")
	var owner: int = view.get_c(diner, &"owner").get("by", -1)
	if not h.check(diner >= 0 and owner >= 0, "the diner and its owner are in the store"):
		return
	var crowd := WorldKit.strangers(h, view, [owner], 4)
	var base := Vector3(-3.0, 0.15, 7.5)
	for i in crowd.size():
		WorldKit.pin(view.node_of(crowd[i]), base + Vector3(cos(i * TAU / 4.0), 0, sin(i * TAU / 4.0)) * 1.0)
	WorldKit.pin(view.node_of(owner), Vector3(30, 0.15, 7.5))
	var listener: int = crowd[1]
	var eat := Agendas.option(&"hunger", &"eat_out")
	var keen := Agendas.score(listener, eat, {"venue": diner}, view)
	h.player.global_position = base + Vector3(1.4, 0, 1.0)
	await h.step(2)
	var player := view.eid_of(h.player)
	var run := WorldKit.submit(interp, player, {"steps": [
		{"op": &"claim", "as": &"rumor", "s": diner, "p": &"closing"},
		{"op": &"inform", "who": crowd[0], "info": "#rumor"},
	]})
	await WorldKit.until_done(h, interp, run)
	var rumor: int = interp.run(run).slots[&"rumor"]
	h.player.global_position = Vector3(-40, 0.15, -30)
	var told := _believers(view, rumor)
	for i in 60 * 40:
		await h.step()
		if view.knows(listener, rumor) and _believers(view, rumor) >= told + 3:
			break
	h.note("believers %d -> %d" % [told, _believers(view, rumor)])
	h.check(_believers(view, rumor) >= told + 3, "word spread to the whole group by gossip")
	var put_off := Agendas.score(listener, eat, {"venue": diner}, view)
	h.check(put_off < keen, "a believer is less keen to eat at the diner (%.2f -> %.2f)" % [keen, put_off])
	h.check_eq(view.rel(owner, &"regard", player), 0.0, "the owner has not heard yet")
	WorldKit.pin(view.node_of(owner), view.pos_of(listener) + Vector3(0.8, 0, 0))
	for i in 60 * 40:
		await h.step()
		if view.rel(owner, &"regard", player) < 0.0:
			break
	h.check(view.knows(owner, rumor), "the owner heard the rumor")
	h.check(view.rel(owner, &"regard", player) < 0.0, "and traced it back to the player, whom they never met (regard %.0f)" % view.rel(owner, &"regard", player))
