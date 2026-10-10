extends RefCounted
## Typed intent against the real kernel: the words become a plan on the card,
## Interp runs it, and the player walks its body steps. The model is scripted;
## the store, the ops and the runs are the game's own.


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


func test_a_typed_rumor_reaches_marta(h: GameHarness) -> void:
	var interp := Interp.of()
	var s := interp.store
	var it: Intent = interp.intent
	it.backend = IntentKit.scripted()
	var marta := s.eid_for("node:npc_shopkeeper")
	var diner := s.eid_for("seed:place:diner")
	await h.seconds(0.5)
	await _say(h, "tell Marta that the diner is closing")
	var pc := _pc(h)
	h.check(await IntentKit.until(h, func(): return pc.plan_card != null), "a card came up")
	if pc.plan_card == null:
		return
	h.note(" | ".join(pc.plan_card.lines()))
	h.check(pc.plan_card.outcome.ok(), "the trigger ran at once on the real interpreter")
	await _follow(h, it)
	var rumor := -1
	for info in s.edges(marta, &"knows"):
		if s.get_c(info, &"claim").get("s") == diner and s.get_c(info, &"claim").get("p") == &"closing":
			rumor = info
	h.check(rumor >= 0, "Marta knows the diner is closing")
	h.check(rumor >= 0 and not s.get_c(rumor, &"claim").get("true", true), "and the engine says it is false")
	h.shot("intent_world_rumor")


func test_a_typed_letter_buys_paper_first_then_reaches_the_door(h: GameHarness) -> void:
	var interp := Interp.of()
	var s := interp.store
	var it: Intent = interp.intent
	var me := s.eid_of(Game.player)
	var home := -1
	for e in s.with_c(&"place"):
		var by: int = s.get_c(e, &"owner").get("by", -1)
		if by >= 0 and s.kind_of(by) == &"person" and not s.get_c(e, &"place").get("public", true) and s.home_of(by) == e:
			home = e
			break
	if not h.check(home >= 0, "a resident owns a home"):
		return
	var who: int = s.get_c(home, &"owner")["by"]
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
