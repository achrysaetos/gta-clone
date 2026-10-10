extends RefCounted
## K2 in the real world: body steps hand the player a waypoint and resume on
## arrival, a run in BODY state survives save and load at the same pc without
## minting twice, remedies name the nearest seller, waits wake on the keys
## they watch, commitments settle once, and deeds reach the event bus.


## A resident's home with its door, lowest id first.
func _home(s: Store) -> int:
	var ids := s.with_c(&"place").keys()
	ids.sort()
	for e in ids:
		if s.origin_of(e).begins_with("seed:place:home_") and s.kind_of(s.get_c(e, &"owner").get("by", -1)) == &"person":
			return e
	return -1


func test_body_run_survives_save_and_load(h: GameHarness) -> void:
	var interp := Interp.of()
	var s := interp.store
	var me := s.eid_of(Game.player)
	var home := _home(s)
	var p: IR.Program = IR.Program.parse({"steps": [
		{"op": "make", "as": "note", "cat": "document", "name": "Test note"},
		{"op": "go", "to": "@%d" % home},
		{"op": "move", "e": "#note", "to": "@%d" % home, "how": "under_door"},
	], "goal": {"at": ["#note", "@%d" % home]}}, {})
	var id := interp.submit(me, p, &"player")
	await h.step(3)
	var r := interp.run(id)
	h.check_eq(r.state, IR.Run.State.BODY, "the run waits for the body at the go step")
	h.check_eq(r.pc, 1, "after minting the note")
	h.check_eq(interp.body_intent(id).kind, IR.BodyIntent.Kind.GO, "the body is asked to walk")
	h.check(interp.body_intent(id).pos.distance_to(s.pos_of(s.get_c(home, &"place")["door"])) < 0.1, "toward the home's door")
	SaveSystem.save("test_ir_body")
	await SaveSystem.load_slot("test_ir_body")
	interp = Interp.of()
	s = interp.store
	r = interp.run(id)
	if not h.check(r != null, "the run is back after load"):
		return
	h.check_eq(r.pc, 1, "it resumes at the same step")
	await h.step(2)
	h.check_eq(interp.body_intent(id).kind, IR.BodyIntent.Kind.GO, "and asks for the walk again")
	var done := await KitIR.follow(h, interp, id)
	h.check(done, "the run finishes once the player walks there (%s)" % (interp.run(id).fault.code if interp.run(id) and interp.run(id).fault else ""))
	var notes := s.with_c(&"name").keys().filter(func(e): return s.get_c(e, &"name")["text"] == "Test note")
	h.check_eq(notes.size(), 1, "exactly one note was ever made")
	h.check(not notes.is_empty() and s.within(notes[0], home), "the note is inside the home")


func test_remedy_names_the_nearest_seller(h: GameHarness) -> void:
	var s := Store.new()
	var me := s.seed_entity("seed:me", &"person", {&"qty": {"cash": 50, "units": 0}}, Vector3.ZERO)
	var near := s.seed_entity("seed:near", &"person", {&"name": {"text": "Near", "aliases": PackedStringArray()}}, Vector3(4, 0, 0))
	var far := s.seed_entity("seed:far", &"person", {&"name": {"text": "Far", "aliases": PackedStringArray()}}, Vector3(30, 0, 0))
	for seller in [far, near]:
		var pad := s.seed_entity("seed:pad%d" % seller, &"object", {&"cat": {"is": &"paper"}, &"owner": {"by": seller},
			&"at": {"in": seller, "how": &"held"}, &"qty": {"cash": 0, "units": 3}})
		s.cols[&"offer"][pad] = {"what": pad, "price": 2 if seller == near else 1, "unit": &"each"}
	var interp := KitIR.detached(s)
	var f := interp.dry_run(me, Macros.instantiate(IR.call_of(&"deliver_note", {"recipient": far, "door": far, "home": far,
		"tone": &"romantic", "feeling": &"loves", "body": "hi"})))
	if not h.check(f != null and f.code == &"missing_input", "a letter with no paper faults on its input (%s)" % (f.code if f else "ok")):
		return
	h.check(f.remedy != null and f.remedy.id == &"buy_offer", "the fault carries a buy remedy")
	h.check_eq(f.remedy.args.get("seller"), near, "the remedy names the nearest seller, not the cheapest")
	h.check_eq(f.explain(s), "Making Letter needs paper, and there's none to hand.", "the fault explains itself in world terms")
	KitIR.release()


func test_letter_bought_written_and_slipped_under_a_door(h: GameHarness) -> void:
	var interp := Interp.of()
	var s := interp.store
	var me := s.eid_of(Game.player)
	var marta := s.eid_for("node:npc_shopkeeper")
	var home := _home(s)
	var recipient: int = s.get_c(home, &"owner")["by"]
	var call := IR.call_of(&"deliver_note", {"recipient": recipient, "door": s.get_c(home, &"place")["door"], "home": home,
		"tone": &"romantic", "feeling": &"loves", "body": "Meet me by the bench."})
	var f := interp.dry_run(me, Macros.instantiate(call))
	if not h.check(f != null and f.remedy != null, "first try: no paper, with a remedy (%s)" % (f.code if f else "ok")):
		return
	h.check_eq(f.remedy.args["seller"], marta, "Marta sells the paper")
	var cash0: int = Game.player.money
	var buy := interp.submit(me, Macros.instantiate(f.remedy), &"player")
	h.check(await KitIR.follow(h, interp, buy), "buying the notebook finishes (%s)" % _why(interp, buy))
	h.check_eq(Game.player.money, cash0 - 2, "the player paid $2 in hand")
	h.check_eq(s.qty(marta, &"cash"), Game.entity("npc_shopkeeper").money, "Marta's store cash mirrors her hand")
	h.check(interp.dry_run(me, Macros.instantiate(call)) == null, "with paper in hand the plan checks out")
	var id := interp.submit(me, Macros.instantiate(call), &"player")
	h.check(await KitIR.follow(h, interp, id), "the letter run finishes at the door (%s)" % _why(interp, id))
	var letter := s.find_one({"cat": &"paper", "at_in": home})
	if not h.check(letter >= 0, "a paper is inside the home"):
		return
	var info: int = s.get_c(letter, &"text").get("carries", -1)
	h.check_eq(s.get_c(info, &"claim").get("p"), &"loves", "the letter carries the claim")
	h.check(s.get_c(info, &"claim").get("true", false), "a first-person feeling is true")
	h.check(s.tagged(letter, &"romantic"), "the letter is romantic")
	h.check(not s.knows(recipient, info), "nobody has read it yet")
	h.shot("ir_letter_at_door")


func test_rumor_told_to_marta(h: GameHarness) -> void:
	var interp := Interp.of()
	var s := interp.store
	var me := s.eid_of(Game.player)
	var marta := s.eid_for("node:npc_shopkeeper")
	var diner := s.eid_for("seed:place:diner")
	var id := interp.submit(me, Macros.instantiate(IR.call_of(&"spread_claim", {"subject": diner, "predicate": &"closing", "listener": marta})), &"player")
	h.check(await KitIR.follow(h, interp, id), "the rumor run finishes (%s)" % _why(interp, id))
	var rumor := -1
	for info in s.edges(marta, &"knows"):
		if s.get_c(info, &"claim").get("s") == diner:
			rumor = info
	if not h.check(rumor >= 0, "Marta now knows a claim about the diner"):
		return
	h.check(not s.get_c(rumor, &"claim")["true"], "the engine knows the diner is not closing")
	h.check(s.rel(marta, &"knows", rumor) < 1.0 and s.rel(marta, &"knows", rumor) > 0.0, "Marta half believes it (conf %.2f)" % s.rel(marta, &"knows", rumor))
	h.check_eq(s.edge_meta(marta, &"knows", rumor).get("src"), me, "and remembers who told her")


func test_wait_wakes_when_its_key_changes(h: GameHarness) -> void:
	var interp := Interp.of()
	var s := interp.store
	var me := s.eid_of(Game.player)
	var pad := s.eid_for("seed:stock:shop:0")
	var waiter := interp.submit(me, IR.Program.parse({"steps": [
		{"op": "wait", "until": {"has": ["$self", "@%d" % pad]}, "max_minutes": 600},
		{"op": "say", "line": "Got it."}]}, {}), &"player")
	await h.step(5)
	h.check_eq(interp.run(waiter).state, IR.Run.State.WAITING, "the run waits for the notebook")
	var buy := interp.submit(me, Macros.instantiate(IR.call_of(&"buy_offer", {"seller": s.eid_for("node:npc_shopkeeper"), "item": pad, "price": 2})), &"player")
	var seen := []
	Events.world_changed.connect(func(batch: Array):
		if batch.any(func(d): return d.e == pad and d.kind == IR.Delta.Kind.OWN):
			seen.append(interp.run(waiter).state))
	h.check(await KitIR.follow(h, interp, buy), "the purchase goes through")
	h.check(seen.size() == 1 and seen[0] != IR.Run.State.WAITING, "the wait woke in the frame the notebook changed hands (%s)" % str(seen))
	await h.step(2)
	h.check_eq(interp.run(waiter).state, IR.Run.State.DONE, "and then finished")


func test_commitments_settle_once(h: GameHarness) -> void:
	var interp := Interp.of()
	var s := interp.store
	var me := s.eid_of(Game.player)
	var diner := s.eid_for("seed:place:diner")
	var settled := []
	Events.commitment_settled.connect(func(e, kept): settled.append([e, kept]))
	var id := interp.submit(me, IR.Program.parse({"steps": [
		{"op": "commit", "as": "visit", "parties": ["$self"], "pred": {"at": ["$self", "@%d" % diner]}, "window": [0, 600],
			"kept": {"macro": "deed_help", "args": {}}, "broken": {"macro": "deed_wait", "args": {}}},
		{"op": "commit", "as": "late", "parties": ["$self"], "pred": {"at": ["$self", "@%d" % diner]}, "window": [0, 1],
			"kept": {"macro": "deed_help", "args": {}}, "broken": {"macro": "deed_wait", "args": {}}}]}, {}), &"player")
	await h.step(2)
	var visit := s.eid_for(Store.made(id << 16 | 0))
	var late := s.eid_for(Store.made(id << 16 | 1))
	h.check_eq(s.state_of(visit), &"open", "a fresh promise is open")
	await h.seconds(2.0)
	h.check_eq(s.state_of(late), &"broken", "a promise whose window lapsed is broken")
	await h.walk_to(s.pos_of(diner), 25.0, 1.5)
	await h.step(70)
	h.check_eq(s.state_of(visit), &"kept", "walking into the diner keeps the promise")
	h.check_eq(settled.filter(func(x): return x[0] == visit), [[visit, true]], "it settled exactly once")
	h.check_eq(settled.filter(func(x): return x[0] == late), [[late, false]], "the lapsed one settled once, broken")


func test_deeds_reach_the_event_bus(h: GameHarness) -> void:
	var interp := Interp.of()
	var s := interp.store
	var me := s.eid_of(Game.player)
	var heard := []
	Events.deed.connect(func(actor, tags, cell): heard.append([actor, tags]))
	var id := interp.submit(me, Macros.instantiate(IR.call_of(&"deed_perform", {"tags": [&"funny", &"skillful"], "what": "juggle three apples"})), &"player")
	await h.step(3)
	h.check_eq(interp.run(id).state, IR.Run.State.DONE, "the deed finishes in place")
	h.check_eq(heard, [[me, PackedStringArray(["funny", "skillful"])]], "Events.deed carries the actor and tags")
	var last: IR.Delta = s.journal[-1]
	h.check(last.kind == IR.Delta.Kind.DEED and last.after["text"] == "juggle three apples", "the journal records the deed for Senses")


func _why(interp: Interp, id: int) -> String:
	var r := interp.run(id)
	if r == null:
		return "gone"
	if r.fault != null:
		return "%s: %s" % [r.fault.code, r.fault.explain(interp.store)]
	return "state %d pc %d" % [r.state, r.pc]
