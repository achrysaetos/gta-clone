extends Node
## Measures the intent tiers against the live model with the game's own code:
## Intent's ROUTE and BIND prompts and schemas, Bm25, the staged scene.
##   godot --headless --path . -s tools/eval_intents/main.gd -- run [--scripted] [--limit N] [--every N] [--no-ooc] [--floor-deeds] [--merged] [--out PATH]
## Scores (docs/design/interpreter.md, M1 gate and risks R1, R3, R6):
##   route   in-catalog utterances whose ROUTE pick is the label or an also_ok
##   card    in-catalog utterances whose card (plan plus alternatives) offers the label
##   bind    labeled slots bound right, BIND asked with the labeled macro
##   recall8 labels in Bm25's top 8 for the utterance
## --every N takes every Nth utterance; --no-ooc skips the out-of-catalog set.
## --floor-deeds keeps deeds out of ROUTE (they answer only "none").
## --merged instead asks ROUTE and BIND in one anyOf call (risk R7).
##   ooc     out-of-catalog utterances whose card (plan plus alternatives)
##           offers an acceptable deed

const DIR := "res://tools/eval_intents/"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var limit := 100000
	var every := 1
	var out_path := ""
	var scripted := args.has("--scripted")
	for i in args.size():
		if args[i] == "--limit":
			limit = int(args[i + 1])
		elif args[i] == "--out":
			out_path = args[i + 1]
		elif args[i] == "--every":
			every = int(args[i + 1])
	var set_: Dictionary = HttpBackend._json(FileAccess.get_file_as_string(DIR + "utterances.json"))
	var catalog := IntentKit.catalog()
	var planned: Dictionary = HttpBackend._json(FileAccess.get_file_as_string(DIR + "catalog.json"))["rows"]
	for id in planned:
		catalog[StringName(id)] = _row(planned[id])
	var model: ModelBackend = ScriptedModel.new() if scripted else LlamaModel.new()
	var load0 := _load()
	print("catalog %d rows, backend %s, load %s" % [catalog.size(), "scripted" if scripted else "llama", load0])
	var view := IntentKit.store()
	var me := Node3D.new()
	add_child(me)
	view.bind_node("self", me)
	var self_eid := view.eid("self")
	if args.has("--merged"):
		await _merged(model, view, catalog, set_["in_catalog"].slice(0, limit), out_path)
		get_tree().quit(0)
		return
	var records := []
	var n := {"card": 0, "route": 0, "route_n": 0, "slots": 0, "slots_n": 0, "full": 0, "recall8": 0, "ooc_ok": 0, "ooc_n": 0, "ooc_abstain": 0, "lexicon": 0}
	var route_ms := []
	var bind_ms := []
	var items: Array = set_["in_catalog"].slice(0, limit, every)
	for item in items:
		var it := _intent(model, view, catalog)
		var text: String = item["text"]
		var gold := StringName(item["route"])
		var ok_ids: Array = [gold] + item.get("also_ok", []).map(func(x): return StringName(x))
		var card := SceneCard.build(view, self_eid, text)
		var top8 := it.shortlist(text, card).slice(0, 8)
		var rec := {"text": text, "gold": gold, "recall8": ok_ids.any(func(g): return g in top8)}
		n["recall8"] += 1 if rec["recall8"] else 0
		var tape := ModelTape.recording(model)
		it.backend = tape
		var r: Dictionary = await it._clause(self_eid, text, card)
		var pick := _answer(tape, ModelBackend.Task.Job.ROUTE, "pick")
		rec["source"] = r.get("source", &"none")
		for e in tape.entries:
			(route_ms if e["job"] == "ROUTE" else bind_ms if e["job"] == "BIND" else []).append(e["ms"])
		if rec["source"] == &"lexicon":
			n["lexicon"] += 1
			pick = String(r["call"].id)
		rec["pick"] = pick
		rec["route_ok"] = StringName(pick) in ok_ids
		var offered: Array = ([r["call"].id] if r.get("call") != null else []) + r.get("alts", []).map(func(c): return c.id)
		rec["card_ok"] = offered.any(func(x): return x in ok_ids)
		n["card"] += 1 if rec["card_ok"] else 0
		n["route_n"] += 1
		n["route"] += 1 if rec["route_ok"] else 0
		var slots: Dictionary = item.get("slots", {})
		if not slots.is_empty():
			var call: IR.MacroCall = r.get("call") if rec["route_ok"] and r.get("call") != null and r["call"].id == gold else await it._bind(gold, text, card)
			var got := {}
			if call != null:
				for p in call.args:
					got[p] = _show(call.args[p], card, catalog[gold]["params"].get(p, [&""])[0])
			var right := 0
			for p in slots:
				right += 1 if got.get(p, "") == _label(slots[p]) else 0
			rec["slots"] = slots
			rec["got"] = got
			n["slots"] += right
			n["slots_n"] += slots.size()
			n["full"] += 1 if right == slots.size() else 0
		records.append(rec)
		print("%s %-14s %-14s %s" % ["ok " if rec["route_ok"] else "BAD", gold, pick, text])
	for item in ([] if args.has("--no-ooc") else set_["out_of_catalog"].slice(0, limit, every)):
		var it := _intent(model, view, catalog)
		var text: String = item["text"]
		var card := SceneCard.build(view, self_eid, text)
		var tape := ModelTape.recording(model)
		it.backend = tape
		var r: Dictionary = await it._clause(self_eid, text, card)
		var offered: Array = []
		if r.get("call") != null:
			offered.append(r["call"].id)
		offered.append_array(r.get("alts", []).map(func(c): return c.id))
		var ok_ids: Array = item["ok"].map(func(x): return StringName(x))
		var pick := _answer(tape, ModelBackend.Task.Job.ROUTE, "pick")
		var good := offered.any(func(x): return x in ok_ids)
		n["ooc_n"] += 1
		n["ooc_ok"] += 1 if good else 0
		n["ooc_abstain"] += 1 if pick == "none" or pick.begins_with("deed_") else 0
		records.append({"text": text, "ooc": true, "pick": pick, "offered": offered, "ok": good})
		print("%s ooc %-14s %s" % ["ok " if good else "BAD", pick, text])
	route_ms.sort()
	bind_ms.sort()
	var summary := {
		"backend": "scripted" if scripted else "llama", "load_before": load0, "load_after": _load(),
		"route": "%d/%d" % [n["route"], n["route_n"]], "bind_slots": "%d/%d" % [n["slots"], n["slots_n"]],
		"bind_full": n["full"], "card_offers_label": "%d/%d" % [n["card"], n["route_n"]], "recall_at_8": "%d/%d" % [n["recall8"], items.size()],
		"ooc_card_ok": "%d/%d" % [n["ooc_ok"], n["ooc_n"]], "ooc_abstained": "%d/%d" % [n["ooc_abstain"], n["ooc_n"]],
		"lexicon_hits": n["lexicon"],
		"route_ms_median": route_ms[route_ms.size() / 2] if not route_ms.is_empty() else 0,
		"bind_ms_median": bind_ms[bind_ms.size() / 2] if not bind_ms.is_empty() else 0,
	}
	print(JSON.stringify(summary, "  ", false))
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		f.store_string(JSON.stringify({"summary": summary, "records": records}, "\t", false))
	get_tree().quit(0)


func _intent(model: ModelBackend, view: Store, catalog: Dictionary) -> IntentKit.StagedIntent:
	var it := IntentKit.intent(model, view)
	it.catalog = catalog
	it.route_deeds = not OS.get_cmdline_user_args().has("--floor-deeds")
	it.lexicon = Lexicon.new()
	it.lexicon.seed(catalog)
	return it


## A catalog.json row with its type names as StringNames, as rows are in code.
func _row(r: Dictionary) -> Dictionary:
	var params := {}
	for p in r["params"]:
		var opts := {}
		for k in r["params"][p][1]:
			var v: Variant = r["params"][p][1][k]
			opts[k] = StringName(v) if v is String else v
		params[p] = [StringName(r["params"][p][0]), opts]
	return {"about": r["about"], "params": params, "goal": {}, "steps": [], "triggers": [], "source": &"planned"}


func _answer(tape: ModelTape, job: ModelBackend.Task.Job, key: String) -> String:
	for e in tape.entries:
		if e["job"] == ModelBackend.Task.Job.keys()[job]:
			return str(e["answer"].get(key, ""))
	return ""


## A labeled value as _show writes it: numbers without a fraction.
func _label(v: Variant) -> String:
	return str(int(v)) if v is float else str(v)


func _show(v: Variant, card: SceneCard, type: StringName) -> String:
	if type in [&"Ent", &"Place"] and v is int:
		return card.handle_of(v)
	return str(v)


func _load() -> String:
	var out := []
	OS.execute("sysctl", ["-n", "vm.loadavg"], out)
	return out[0].strip_edges() if not out.is_empty() else "?"


func _merged(model: ModelBackend, view: IntentKit.FixtureStore, catalog: Dictionary, items: Array, out_path: String) -> void:
	var self_eid := view.eid("self")
	var it := _intent(model, view, catalog)
	var n := {"card": 0, "route": 0, "slots": 0, "slots_n": 0}
	var ms := []
	var records := []
	for item in items:
		var text: String = item["text"]
		var card := SceneCard.build(view, self_eid, text)
		var ids := it.shortlist(text, card)
		var rows := {}
		for id in ids:
			rows[id] = catalog[id]
		var t0 := Time.get_ticks_msec()
		var a: Dictionary = await it._ask(ModelBackend.Task.Job.ROUTE, Intent.ROUTE_SYSTEM + " Then fill in its details from SCENE, using only its handles.",
			"SCENE:\n%s\nOPTIONS:\n%s\nPLAYER: %s" % ["\n".join(card.lines), "\n".join(ids.map(func(id): return "%s - %s" % [id, it.about(id)])), text],
			Schema.route_bind(card, rows))
		ms.append(Time.get_ticks_msec() - t0)
		var ok_ids: Array = [item["route"]] + item.get("also_ok", [])
		var good: bool = a.get("pick", "") in ok_ids
		n["route"] += 1 if good else 0
		var slots: Dictionary = item.get("slots", {})
		if a.get("pick", "") == item["route"]:
			for p in slots:
				n["slots"] += 1 if str(a.get(p, "")) == str(slots[p]) else 0
		n["slots_n"] += slots.size()
		records.append({"text": text, "answer": a, "gold": item["route"]})
		print("%s %-14s %s" % ["ok " if good else "BAD", a.get("pick", ""), text])
	ms.sort()
	var summary := {"merged_route": "%d/%d" % [n["route"], items.size()], "merged_slots_given_route": "%d/%d" % [n["slots"], n["slots_n"]],
		"ms_median": ms[ms.size() / 2] if not ms.is_empty() else 0, "load_after": _load()}
	print(JSON.stringify(summary, "  ", false))
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		f.store_string(JSON.stringify({"summary": summary, "records": records}, "\t", false))
