extends RefCounted
## Typed intent in the real game: the words become a plan on the card, Interp
## runs it, the player walks its body steps, and the world reacts (track W's
## senses, reactions and gossip). The model is scripted; everything else is
## the game's own.


func _pc(h: GameHarness) -> PlayerController:
	return h.player.get_node("Controller")


## Walks the player to wherever the player's runs point, until none is left
## or `seconds` pass.
func _follow(h: GameHarness, it: Intent, seconds := 40.0) -> void:
	var t := 0.0
	while t < seconds:
		var me := it.world().eid_of(h.player)
		var mine: Array = it.runs.keys().filter(func(id): return it.runs[id] == me)
		if mine.is_empty():
			return
		var bi := it.body_intent(mine[0])
		if bi != null and bi.kind != IR.BodyIntent.Kind.IDLE:
			await h.walk_to(bi.pos, 8.0, 1.0)
		await h.seconds(0.25)
		t += 0.5


func _say(h: GameHarness, text: String) -> void:
	await IntentKit.key(h, KEY_ENTER)
	await IntentKit.type_keys(h, text)


func test_a_typed_rumor_spreads_by_gossip(h: GameHarness) -> void:
	await h.set_hour(10.0)
	var interp := Interp.of()
	var s := interp.store
	var it: Intent = interp.intent
	it.backend = IntentKit.scripted()
	var diner := s.eid_for("seed:place:diner")
	var owner: int = s.get_c(diner, &"owner").get("by", -1)
	var crowd := WorldKit.strangers(h, s, [owner], 4)
	if not h.check(crowd.size() == 4, "four strangers to talk to"):
		return
	var base := Vector3(-3.0, 0.15, 7.5)
	for i in crowd.size():
		WorldKit.pin(s.node_of(crowd[i]), base + Vector3(cos(i * TAU / 4.0), 0, sin(i * TAU / 4.0)) * 1.0)
	WorldKit.pin(s.node_of(owner), Vector3(30, 0.15, 7.5))
	h.player.global_position = base + Vector3(1.4, 0, 1.0)
	await h.step(2)
	var name: String = s.get_c(crowd[0], &"name")["text"]
	await _say(h, "tell %s that the diner is closing" % name)
	var pc := _pc(h)
	h.check(await IntentKit.until(h, func(): return pc.plan_card != null), "a card came up")
	if pc.plan_card == null:
		return
	h.note(" | ".join(pc.plan_card.lines()))
	h.check(pc.plan_card.outcome.ok(), "the trigger ran at once on the real interpreter")
	await _follow(h, it)
	var rumor := -1
	for info in s.edges(crowd[0], &"knows"):
		if s.get_c(info, &"claim").get("s") == diner and s.get_c(info, &"claim").get("p") == &"closing":
			rumor = info
	h.check(rumor >= 0, "%s knows the diner is closing" % name)
	h.check(rumor >= 0 and not s.get_c(rumor, &"claim").get("true", true), "and the engine says it is false")
	if rumor < 0:
		return
	h.shot("intent_world_rumor")
	h.player.global_position = Vector3(-40, 0.15, -30)
	var told := s.edges_in(rumor, &"knows").size()
	for i in 60 * 40:
		await h.step()
		if s.edges_in(rumor, &"knows").size() >= told + 3:
			break
	h.note("believers %d -> %d" % [told, s.edges_in(rumor, &"knows").size()])
	h.check(s.edges_in(rumor, &"knows").size() >= told + 3, "word spread to the whole group by gossip")


func test_a_typed_letter_buys_paper_first_then_reaches_the_door(h: GameHarness) -> void:
	var interp := Interp.of()
	var s := interp.store
	var it: Intent = interp.intent
	var me := s.eid_of(Game.player)
	await h.set_hour(13.0)
	var r := WorldKit.away_resident(h, s)
	if not h.check(not r.is_empty(), "a resident is out, away from home"):
		return
	var home: int = r["home"]
	var who: int = r["mind"]
	var name: String = s.get_c(who, &"name")["text"]
	var text := "write a love letter to %s and slip it under her door" % name
	var card := SceneCard.build(s, me, text)
	var door: int = s.get_c(home, &"place")["door"]
	h.check(card.handle_of(door) != "" and card.handle_of(home) != "", "the card offers her home and door (%s, %s)" % [card.handle_of(home), card.handle_of(door)])
	var J := ModelBackend.Task.Job
	it.backend = ScriptedModel.new([
		{"job": J.ROUTE, "has": "love letter", "answer": {"pick": "deliver_note"}},
		{"job": J.BIND, "has": "love letter", "answer": {"recipient": card.handle_of(who), "door": card.handle_of(door), "home": card.handle_of(home), "tone": "romantic", "feeling": "loves"}},
		{"job": J.PROSE, "has": "", "answer": {"text": "Meet me by the bench at seven."}},
	])
	await h.seconds(0.5)
	var cash0: int = Game.player.money
	await _say(h, text)
	var pc := _pc(h)
	h.check(await IntentKit.until(h, func(): return pc.plan_card != null, 5.0), "a card came up")
	if pc.plan_card == null:
		return
	var shown := "\n".join(pc.plan_card.lines())
	h.note(shown.replace("\n", " | "))
	h.check(shown.contains("First:") and shown.contains("Marta"), "the card says to buy paper from Marta first")
	h.shot("intent_world_letter_card")
	await IntentKit.key(h, KEY_ENTER)
	await _follow(h, it, 60.0)
	h.check_eq(Game.player.money, cash0 - 2, "the player paid $2 for the notebook")
	var letter := s.find_one({"cat": &"paper", "at_in": home})
	h.check(letter >= 0, "a letter lies inside her home")
	if letter >= 0:
		h.check(s.tagged(letter, &"romantic"), "a romantic one")
		h.check_eq(s.get_c(letter, &"text").get("body"), "Meet me by the bench at seven.", "with the words PROSE wrote")
	h.shot("intent_world_letter_done")
	h.check_eq(s.rel(who, &"regard", me), 0.0, "she has not read it while she is out")
	h.player.global_position = Vector3(-40, 0.15, -30)
	WorldKit.pin(s.node_of(who), s.pos_of(home))
	await h.seconds(1.0)
	h.check(s.rel(who, &"regard", me) > 0.0, "home, she read it and warmed to the writer (regard %.0f)" % s.rel(who, &"regard", me))


func test_a_typed_intent_nothing_matches_is_still_done_as_a_deed(h: GameHarness) -> void:
	var interp := Interp.of()
	var it: Intent = interp.intent
	var J := ModelBackend.Task.Job
	it.backend = ScriptedModel.new([
		{"job": J.ROUTE, "has": "", "answer": {"pick": "none"}},
		{"job": J.TAG, "has": "", "answer": {"tags": ["funny", "strange"], "intensity": 2}},
	])
	var deeds := []
	var on_deed := func(actor: int, tags: PackedStringArray, _cell: Vector2i): deeds.append([actor, tags])
	Events.deed.connect(on_deed)
	await h.seconds(0.5)
	await _say(h, "juggle three oranges")
	var pc := _pc(h)
	h.check(await IntentKit.until(h, func(): return pc.plan_card != null), "a card came up")
	if pc.plan_card == null:
		Events.deed.disconnect(on_deed)
		return
	h.note(" | ".join(pc.plan_card.lines()))
	h.check(pc.plan_card.outcome.source == &"deed" and pc.plan_card.outcome.needs_confirm, "nothing routed, so it offers to just do it")
	h.shot("intent_world_deed_card")
	await IntentKit.key(h, KEY_ENTER)
	await _follow(h, it, 10.0)
	Events.deed.disconnect(on_deed)
	var me := interp.store.eid_of(h.player)
	h.check(deeds.any(func(d): return d[0] == me and "funny" in d[1]), "the deed reached the world, tagged as TAG said (%s)" % str(deeds))


func test_a_typed_purchase_pays_the_asking_price(h: GameHarness) -> void:
	var interp := Interp.of()
	var s := interp.store
	var it: Intent = interp.intent
	it.backend = ScriptedModel.new([])
	await h.set_hour(11.0)
	var me := s.eid_of(Game.player)
	var marta: Humanoid = Game.entity("npc_shopkeeper")
	h.player.global_position = marta.global_position + Vector3(0, 0, 3.0)
	await h.seconds(0.5)
	var cash0: int = Game.player.money
	await _say(h, "buy a notebook from Marta")
	var pc := _pc(h)
	h.check(await IntentKit.until(h, func(): return pc.plan_card != null, 5.0), "a card came up")
	if pc.plan_card == null:
		return
	h.note(" | ".join(pc.plan_card.lines()))
	h.check(pc.plan_card.outcome.ok(), "the trigger ran at once, at the price on offer")
	await _follow(h, it, 20.0)
	h.check_eq(Game.player.money, cash0 - 2, "the player paid the $2 the notebook costs")
	h.check(s.find_one({"cat": &"paper", "at_in": me}) >= 0, "and carries a notebook")
