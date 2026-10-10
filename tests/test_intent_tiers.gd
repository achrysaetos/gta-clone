extends RefCounted
## Words to macro calls, tier by tier, against the staged scene: the Splitter,
## the Linker, the scene card, the Lexicon, ROUTE and BIND, and the Deed floor.
## Model answers are scripted, so every tier is deterministic.

const LETTER := "write a love letter to Priya and slip it under her door"
const J := ModelBackend.Task.Job


func test_the_splitter_keeps_shared_objects_and_cuts_sequences(h: GameHarness) -> void:
	h.check_eq(Array(Splitter.split(LETTER)), [LETTER], "a second verb on the same object stays one clause")
	h.check_eq(Array(Splitter.split("convince Sal to hire me and then show up for my shift")),
		["convince Sal to hire me", "show up for my shift"], "\"and then\" cuts")
	h.check_eq(Array(Splitter.split("throw a party at my place and invite the neighbors")),
		["throw a party at my place", "invite the neighbors"], "\"and\" before a fresh verb cuts")
	h.check_eq(Array(Splitter.split("buy bread and milk")), ["buy bread and milk"], "\"and\" between nouns stays")


func test_the_linker_resolves_names_possessives_and_pronouns(h: GameHarness) -> void:
	var view := IntentKit.store()
	var me := view.eid("self")
	var got := Linker.link(view, me, LETTER)
	h.check_eq(got.get("priya"), view.eid("priya"), "a name resolves through its alias")
	h.check_eq(got.get("her door"), view.eid("priya_door"), "\"her door\" is the door of the last-named person's home")
	h.check_eq(Linker.link(view, me, "leave it at Marta's door").get("marta 's door"), view.eid("marta_door"), "a named possessive")
	h.check_eq(Linker.link(view, me, "go home to my apartment").get("my apartment"), view.eid("my_home"), "\"my\" is the actor's")
	h.check_eq(Linker.link(view, me, "start a rumor the diner is closing").get("diner"), view.eid("diner"), "articles are skipped")


func test_the_scene_card_names_what_the_words_reach(h: GameHarness) -> void:
	var view := IntentKit.store()
	var card := SceneCard.build(view, view.eid("self"), LETTER)
	for hd in ["$self", "@priya", "@priya_home", "@priya_door"]:
		h.check(card.handles.has(hd), "the card has %s" % hd)
	h.check_eq(card.handles["@priya_door"], view.eid("priya_door"), "a home's door takes its owner's name")
	h.check_eq(card.kinds["@priya"], &"person", "kinds come from components")
	h.check(card.handles.size() <= SceneCard.MAX, "at most MAX entities")
	h.note(" | ".join(card.lines))


func test_a_confirmed_route_teaches_the_lexicon_a_second_phrasing(h: GameHarness) -> void:
	var model := IntentKit.scripted()
	var it := IntentKit.intent(model)
	var view: IntentKit.FixtureStore = it.view
	var me := view.eid("self")
	var first: IR.Outcome = await it.interpret(me, LETTER)
	h.check_eq(first.source, &"route", "the first phrasing needs the model")
	h.check(first.needs_confirm and it.submitted.is_empty(), "a model-derived plan waits for confirmation")
	await it.confirm(first)
	h.check_eq(it.submitted.size(), 1, "confirming submits it")
	var routes := model.asked(J.ROUTE)
	var binds := model.asked(J.BIND)
	var second: IR.Outcome = await it.interpret(me, "write a love letter to Marta and slip it under her door")
	h.check_eq(second.source, &"lexicon", "the second phrasing is a lexicon hit")
	h.check(not second.needs_confirm and second.ok(), "a lexicon hit runs at once")
	h.check_eq([model.asked(J.ROUTE), model.asked(J.BIND)], [routes, binds], "no ROUTE or BIND call for the hit")
	var call: IR.MacroCall = it.submitted[-1]["call"]
	h.check_eq(call.id, &"deliver_note", "same macro")
	h.check_eq([call.args.get("recipient"), call.args.get("door"), call.args.get("home")],
		[view.eid("marta"), view.eid("marta_door"), view.eid("marta_home")], "the slots follow the new words")
	h.check_eq([call.args.get("tone"), call.args.get("feeling")], [&"romantic", &"loves"], "what the words did not say stays as learned")


func test_a_seed_trigger_is_a_lexicon_hit(h: GameHarness) -> void:
	var model := IntentKit.scripted()
	var it := IntentKit.intent(model)
	var view: IntentKit.FixtureStore = it.view
	var out: IR.Outcome = await it.interpret(view.eid("self"), "tell Marta that the diner is closing")
	h.check_eq(out.source, &"lexicon", "a macro trigger needs no model")
	h.check_eq(model.asked(J.ROUTE) + model.asked(J.BIND), 0, "no ROUTE or BIND call")
	var call: IR.MacroCall = it.submitted[-1]["call"]
	h.check_eq([call.id, call.args.get("subject"), call.args.get("predicate"), call.args.get("listener")],
		[&"spread_claim", view.eid("diner"), &"closing", view.eid("marta")], "the trigger's slots bind from the words")
	h.note(" / ".join(out.card))


func test_a_handle_outside_the_card_is_refused(h: GameHarness) -> void:
	var model := IntentKit.scripted()
	model.rules.push_front({"job": J.BIND, "has": "love letter", "answer": {"recipient": "@ghost", "door": "@priya_door", "home": "@priya_home", "tone": "romantic", "feeling": "loves"}})
	var it := IntentKit.intent(model)
	var view: IntentKit.FixtureStore = it.view
	var card := SceneCard.build(view, view.eid("self"), LETTER)
	h.check(Intent.bind_args({"recipient": "@ghost"}, it.catalog[&"deliver_note"], card) == null, "bind_args refuses a handle the card never offered")
	var out: IR.Outcome = await it.interpret(view.eid("self"), LETTER)
	h.check(out.source != &"route", "the refused binding does not become a plan (got %s)" % out.source)
	await it.confirm(out)
	h.check(it.submitted.all(func(s): return s["call"].id != &"deliver_note"), "nothing addressed to @ghost runs")


func test_an_unrouted_intent_falls_to_a_deed(h: GameHarness) -> void:
	var model := IntentKit.scripted()
	var it := IntentKit.intent(model)
	var view: IntentKit.FixtureStore = it.view
	var out: IR.Outcome = await it.interpret(view.eid("self"), "juggle oranges in the park")
	h.check_eq(out.source, &"deed", "ROUTE said none, so the floor answers")
	h.check(out.needs_confirm, "a deed the model tagged still waits for Enter")
	await it.confirm(out)
	var call: IR.MacroCall = it.submitted[-1]["call"]
	h.check_eq(call.id, &"deed_perform", "the first verb picks the deed")
	h.check_eq(call.args.get("where"), view.eid("park"), "the first mention is where")
	h.check_eq(call.args.get("tags"), [&"skillful", &"funny"], "TAG says how it comes across")
	h.note(" / ".join(out.card))


func test_a_deed_reads_one_way(h: GameHarness) -> void:
	h.check_eq(Intent.tones(["kind", "cruel", "cruel"]), [&"kind"], "an opposite and a repeat are dropped")
	h.check_eq(Intent.tones(["skillful", "funny", "skillful"]), [&"skillful", &"funny"], "tags that agree stay, once each")
	h.check_eq(Intent.tones(["strange", "rude", "kind"]), [&"strange", &"rude"], "a neutral first tag leaves the sign to the next")
	h.check_eq(Intent.tones(["glorious", "sad"]), [&"sad"], "an unknown tag is dropped")
	var offered: Array = Schema.tag()["properties"]["tags"]["items"]["enum"]
	h.check(not offered.has("readable") and not offered.has("valuable") and offered.has("kind"), "TAG offers tones, not object tags: %s" % str(offered))


func test_tier_routing_is_deterministic(h: GameHarness) -> void:
	var runs := []
	for i in 2:
		var model := IntentKit.scripted()
		var it := IntentKit.intent(model)
		var view: IntentKit.FixtureStore = it.view
		var got := []
		for text in [LETTER, "start a rumor the diner is closing", "juggle oranges in the park"]:
			var out: IR.Outcome = await it.interpret(view.eid("self"), text)
			await it.confirm(out)
			got.append([out.source, Array(out.card)])
		got.append(model.requests.map(func(t): return [t.job, t.user.md5_text(), JSON.stringify(t.schema)]))
		got.append(it.submitted.map(func(s): return [s["call"].id, s["call"].args]))
		runs.append(got)
	h.check(runs[0] == runs[1], "two runs make the same requests, cards and calls")


func test_a_tape_replays_what_it_recorded(h: GameHarness) -> void:
	var tape := ModelTape.recording(IntentKit.scripted())
	var it := IntentKit.intent(tape)
	var view: IntentKit.FixtureStore = it.view
	var a: IR.Outcome = await it.interpret(view.eid("self"), "start a rumor the diner is closing")
	var replay := ModelTape.replaying(tape.entries)
	var it2 := IntentKit.intent(replay)
	var b: IR.Outcome = await it2.interpret(view.eid("self"), "start a rumor the diner is closing")
	h.check(not tape.entries.is_empty(), "the tape recorded %d answers" % tape.entries.size())
	h.check_eq(Array(b.card), Array(a.card), "the replay plans the same")
	h.check_eq(replay.misses, 0, "every replayed task was on the tape")


func test_the_live_models_tapes_plan_the_letter_and_the_rumor(h: GameHarness) -> void:
	var view := IntentKit.store()
	for name in ["s1_letter", "s3_rumor"]:
		var tape := ModelTape.load_file(IntentKit.TAPES + name + ".json")
		var it := IntentKit.intent(tape, view)
		var text: String = tape.entries[0]["key"].get_slice("PLAYER:", 1).strip_edges()
		var out: IR.Outcome = await it.interpret(view.eid("self"), text)
		await it.confirm(out)
		h.check_eq(tape.misses, 0, "%s: every task was on the tape" % name)
		h.check_eq(it.submitted.size(), 1, "%s: the plan ran once confirmed" % name)
		if it.submitted.is_empty():
			continue
		var call: IR.MacroCall = it.submitted[0]["call"]
		h.note("%s: %s" % [name, " / ".join(out.card)])
		if name == "s1_letter":
			h.check_eq([call.id, call.args.get("recipient"), call.args.get("door"), call.args.get("home"), call.args.get("tone"), call.args.get("feeling")],
				[&"deliver_note", view.eid("priya"), view.eid("priya_door"), view.eid("priya_home"), &"romantic", &"loves"], "S1 binds Priya's door and a romantic tone")
			h.check(String(call.args.get("body", "")).length() > 10, "PROSE wrote the letter")
		else:
			h.check_eq([call.id, call.args.get("subject"), call.args.get("predicate")], [&"spread_claim", view.eid("diner"), &"closing"], "S3 binds the diner closing")


func test_bind_offers_values_the_way_the_model_says_them(h: GameHarness) -> void:
	var view := IntentKit.store()
	var card := SceneCard.build(view, view.eid("self"), "start a rumor the diner is closing")
	var row: Dictionary = Macros.SEED.ROWS[&"spread_claim"]
	var offered: Array = Schema.bind(card, row)["properties"]["predicate"]["enum"]
	h.check(offered.has("is closing") and not offered.has("closing"), "a claim reads as the words after its subject")
	h.check(not offered.any(func(v): return v == "is"), "no value is a bare prefix of another")
	h.check_eq(Schema.parse(row["params"]["predicate"], "is closing"), &"closing", "and maps back to the claim")
	h.check_eq(Schema.parse(row["params"]["predicate"], "is police"), &"is_police", "an is_ claim keeps its name")
	h.check_eq(Schema.parse(row["params"]["predicate"], "closing"), null, "a value it never offered is refused")
	var cat := [&"Cat", {}]
	h.check_eq(Schema.param(card, cat).get("enum"), null, "a category is named in the model's own words")
	h.check_eq([Schema.parse(cat, "lemonade"), Schema.parse(cat, "homemade cookies"), Schema.parse(cat, "flowers")],
		[&"drink", &"food", &"plant"], "and mapped to the category")


func test_a_deed_trigger_does_not_preempt_route(h: GameHarness) -> void:
	var model := IntentKit.scripted()
	var it := IntentKit.intent(model)
	var view: IntentKit.FixtureStore = it.view
	await it.interpret(view.eid("self"), "help Ray")
	h.check_eq(model.asked(J.ROUTE), 1, "\"help {where}\" is a deed's trigger, so ROUTE still decides")
