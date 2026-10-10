extends RefCounted
## The World Interpreter's frozen row tables are well formed, and the empty
## Interp is registered and persists. Calls no stub.

const DIRS := ["res://src/sim/world", "res://src/sim/mind", "res://src/sim/agency"]
const SPEC_OPTS := ["opt", "list", "kind", "tags", "lo", "hi", "max", "of", "cash"]
const DEF_KEYS := ["family", "args", "body", "minutes", "crime_if", "faults"]


func _vocab(name_: StringName) -> Array:
	match name_:
		&"Ontology.CLAIMS": return Ontology.CLAIMS
		&"Ontology.EDGES": return Ontology.EDGES
		&"Ontology.COMPONENTS": return Ontology.COMPONENTS.keys()
		&"Ops.HOWS": return Ops.HOWS
		&"Verbs.ROWS": return Verbs.ROWS.map(func(r): return StringName(r["id"])) + Ops.DEEDS
		&"Processes.ROWS": return Processes.ROWS.keys()
	return []


func test_scaffold_scripts_parse(h: GameHarness) -> void:
	for dir in DIRS:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				var s: GDScript = load(dir + "/" + f)
				h.check(s != null and s.can_instantiate(), "%s/%s parses" % [dir, f])


func test_op_rows_are_typed(h: GameHarness) -> void:
	h.check_eq(Ops.DEFS.size(), 21, "op count")
	h.check(Ops.ENUMS.all(func(e): return not _vocab(e).is_empty() or e == &"Processes.ROWS"), "every Enum vocabulary resolves")
	for op in Ops.DEFS:
		var d: Dictionary = Ops.DEFS[op]
		for k in DEF_KEYS:
			h.check(d.has(k), "op %s has %s" % [op, k])
		for arg in d.get("args", {}):
			var spec: Array = d["args"][arg]
			h.check(spec[0] in Ops.ARG_TYPES, "op %s arg %s type %s is an ArgType" % [op, arg, spec[0]])
			for o in spec[1]:
				h.check(o in SPEC_OPTS, "op %s arg %s option %s is known" % [op, arg, o])
			if spec[0] == &"Enum":
				h.check(spec[1].get("of") in Ops.ENUMS, "op %s arg %s names an enum vocabulary" % [op, arg])


func test_component_writers_are_classified(h: GameHarness) -> void:
	for comp in Ontology.COMPONENTS:
		var c: Dictionary = Ontology.COMPONENTS[comp]
		h.check(c["on"].all(func(k): return k in Ontology.KINDS), "%s is carried by known kinds" % comp)
		for field in c["fields"]:
			var w: String = c["fields"][field][1]
			var cls := w.get_slice(":", 0)
			h.check(StringName(cls) in Ontology.WRITERS, "%s.%s writer %s is a writer class" % [comp, field, w])
			if cls == "op":
				h.check(Ops.DEFS.has(StringName(w.get_slice(":", 1))), "%s.%s writer %s names an op" % [comp, field, w])
			else:
				h.check(w == cls, "%s.%s writer %s has no argument" % [comp, field, w])


func test_category_tree_is_acyclic(h: GameHarness) -> void:
	for cat in Ontology.CATEGORIES:
		var row: Dictionary = Ontology.CATEGORIES[cat]
		var seen := {}
		var at: StringName = cat
		while at != &"" and not seen.has(at) and Ontology.CATEGORIES.has(at):
			seen[at] = true
			at = Ontology.CATEGORIES[at]["parent"]
		h.check(at == &"", "category %s parent chain ends at a root (stopped at %s)" % [cat, at])
		h.check(row["mesh"] == &"" or row["mesh"] in Ontology.MESHES, "category %s mesh is a generic look" % cat)
		h.check(row["tags"].all(func(t): return t in Ontology.TAGS), "category %s tags are vocabulary" % cat)
		for input in row["inputs"]:
			h.check(Ontology.CATEGORIES.has(input) or input in Ops.QTY_KEYS, "category %s input %s is a category or qty key" % [cat, input])


func test_tags_cover_verb_props(h: GameHarness) -> void:
	for r in Verbs.ROWS:
		for side in ["target", "held", "actor"]:
			for key in r.get(side, {}):
				h.check(StringName(key) in Ontology.TAGS, "verb %s %s prop %s is a tag" % [r["id"], side, key])


func test_crimes_and_faults_resolve(h: GameHarness) -> void:
	for op in Ops.DEFS:
		var d: Dictionary = Ops.DEFS[op]
		for code in d["faults"]:
			h.check(Faults.DEFS.has(code), "op %s fault %s is in Faults.DEFS" % [op, code])
		for code in d["crime_if"]:
			h.check(code in d["faults"], "op %s crime_if %s is one of its faults" % [op, code])
			h.check(Law.CRIMES.has(d["crime_if"][code]), "op %s crime_if %s names Law.CRIMES key %s" % [op, code, d["crime_if"][code]])
	for code in Faults.DEFS:
		var remedy: Dictionary = Faults.DEFS[code]["remedy"]
		h.check(remedy.is_empty() or (remedy.has("offers") and remedy.has("macro")), "fault %s remedy is {} or {offers, macro}" % code)


func test_seed_macros_typecheck(h: GameHarness) -> void:
	for id in Macros.SEED.ROWS:
		var row: Dictionary = Macros.SEED.ROWS[id]
		var params: Dictionary = row["params"]
		for p in params:
			h.check(params[p][0] in Ops.ARG_TYPES, "macro %s param %s type is an ArgType" % [id, p])
		var steps: Array = row["steps"]
		h.check(steps.size() <= Ops.MAX_AUTHORED, "macro %s fits the authored step limit" % id)
		var slots := {}
		for i in steps.size():
			var step: Dictionary = steps[i]
			var where := "macro %s step %d" % [id, i]
			if not h.check(Ops.DEFS.has(step.get("op")), "%s op %s exists" % [where, step.get("op")]):
				continue
			var args: Dictionary = Ops.DEFS[step["op"]]["args"]
			for a in args:
				h.check(step.has(a) or args[a][1].get("opt", false), "%s has required arg %s" % [where, a])
			for a in step:
				if a == "op" or a == "as":
					continue
				if h.check(args.has(a), "%s arg %s is declared by %s" % [where, a, step["op"]]):
					var why := _arg_error(step[a], args[a], params, slots)
					h.check(why == "", "%s arg %s: %s" % [where, a, why])
			if step.has("as"):
				slots[StringName(step["as"])] = true
		var why := _pred_error(row["goal"], params, slots)
		h.check(why == "", "macro %s goal: %s" % [id, why])


func test_interp_registered_and_persists_empty(h: GameHarness) -> void:
	var interp := Interp.of()
	if not h.check(interp != null, "Interp.of() finds the interpreter under Economy"):
		return
	h.check_eq(interp.persist_id, "interp", "persist_id")
	h.check(Game.entity("interp") == interp, "registered with Game")
	h.check_eq(SaveSystem.snapshot()["entities"].get("interp"), {}, "snapshot carries the empty interpreter")
	SaveSystem.save("test_interp")
	await SaveSystem.load_slot("test_interp")
	await h.seconds(0.5)
	h.check(Interp.of() != null and Game.entity("interp") == Interp.of(), "rebuilt interpreter is registered")
	h.check_eq(SaveSystem.snapshot()["entities"].get("interp"), {}, "load keeps it empty")


func test_interpreter_signals_exist(h: GameHarness) -> void:
	var want := {"world_changed": ["deltas"], "run_ended": ["run_id", "ok", "code"],
		"commitment_settled": ["eid", "kept"], "deed": ["actor", "tags", "cell"]}
	var have := {}
	for s in Events.get_signal_list():
		have[s["name"]] = s["args"].map(func(a): return a["name"])
	for name_ in want:
		h.check_eq(have.get(name_), want[name_], "Events.%s arguments" % name_)


func _is_ref(v: Variant) -> bool:
	return v is String or v is StringName


func _ref_error(v: String, params: Dictionary, slots: Dictionary) -> String:
	if v.begins_with("?") and not params.has(v.substr(1)):
		return "param %s is undeclared" % v
	if v.begins_with("#") and not slots.has(StringName(v.substr(1))):
		return "slot %s is not bound by an earlier step" % v
	return ""


func _arg_error(v: Variant, spec: Array, params: Dictionary, slots: Dictionary) -> String:
	var opts: Dictionary = spec[1]
	if opts.get("list", false):
		if _is_ref(v) and String(v).begins_with("?"):
			return _ref_error(String(v), params, slots)
		if not v is Array:
			return "expected a list"
		for item in v:
			if opts.get("cash", false) and item is int:
				continue
			var why := _arg_error(item, [spec[0], {}], params, slots)
			if why != "":
				return why
		return ""
	if _is_ref(v) and String(v).substr(0, 1) in ["?", "#", "$", "@"]:
		return _ref_error(String(v), params, slots)
	match spec[0]:
		&"Cat": return "" if Ontology.CATEGORIES.has(v) else "%s is not a category" % v
		&"Tag": return "" if v in Ontology.TAGS else "%s is not a tag" % v
		&"QtyKey": return "" if v in Ops.QTY_KEYS else "%s is not a qty key" % v
		&"Int": return "" if v is int and v >= opts.get("lo", v) and v <= opts.get("hi", v) else "%s is not an Int in range" % v
		&"Text": return "" if v is String and v.length() <= opts.get("max", 600) else "not Text within max"
		&"Pred": return _pred_error(v, params, slots)
		&"Call": return "" if v is Dictionary and v.has("macro") and v.has("args") else "not a Call"
		&"Enum": return "" if StringName(v) in _vocab(opts["of"]) else "%s is not in %s" % [v, opts["of"]]
		&"Value": return ""
	return "%s needs a handle" % spec[0]


func _pred_error(p: Variant, params: Dictionary, slots: Dictionary) -> String:
	if not (p is Dictionary and p.size() == 1):
		return "a Pred is a one-key dictionary"
	var form: StringName = p.keys()[0]
	if not Pred.FORMS.has(form):
		return "%s is not a Pred form" % form
	var body: Variant = p[form]
	if form == &"not":
		return _pred_error(body, params, slots)
	if Pred.FORMS[form] == -1:
		for sub in body:
			var why := _pred_error(sub, params, slots)
			if why != "":
				return why
		return ""
	if Pred.FORMS[form] == 1:
		return ""
	if not (body is Array and body.size() == Pred.FORMS[form]):
		return "%s takes %d args" % [form, Pred.FORMS[form]]
	for a in body:
		if _is_ref(a) and String(a).substr(0, 1) in ["?", "#"]:
			var why := _ref_error(String(a), params, slots)
			if why != "":
				return why
	return ""
