class_name Intent
extends Node
## Turns words into runs. Cheapest tier first: Splitter and Linker, Lexicon,
## ROUTE+BIND+TAG, COMPOSE (caps only), Deed floor. Parses once, dry-runs, and
## asks for confirmation on model-derived plans. Never runs on a frame path.

const ROUTE_SYSTEM := "Pick the activity that best matches what the player wants to do. Answer none if no activity fits."
const BIND_SYSTEM := "The player wants to %s. Fill in each detail with what the PLAYER's words say, using only SCENE's handles. $self is the player."
const TAG_SYSTEM := "Describe how the player's action comes across: one or two tags, and how strongly (0 to 3)."
const PROSE_SYSTEM := "Write %s for the player, in their voice: plain modern English, at most 3 sentences. Say only what the player asked for."
## Outcomes the card offers besides the plan: the next routes, then a deed.
const ALTERNATIVES := 2
## Catalogs this small go to ROUTE whole (measured 18/20 at 34 entries).
const WHOLE_CATALOG := 40
## The deed the floor runs for a clause's first verb when nothing routes.
const DEED_VERBS := {
	"sing": &"deed_perform", "dance": &"deed_perform", "juggle": &"deed_perform", "play": &"deed_perform", "perform": &"deed_perform",
	"make": &"deed_craft", "build": &"deed_craft", "paint": &"deed_craft", "draw": &"deed_craft", "cook": &"deed_craft", "bake": &"deed_craft", "plant": &"deed_craft", "write": &"deed_craft",
	"give": &"deed_give", "hand": &"deed_give", "send": &"deed_give", "lend": &"deed_give",
	"take": &"deed_take", "grab": &"deed_take", "steal": &"deed_take", "borrow": &"deed_take", "buy": &"deed_take",
	"hit": &"deed_hurt", "punch": &"deed_hurt", "kick": &"deed_hurt", "insult": &"deed_hurt", "slap": &"deed_hurt",
	"help": &"deed_help", "fix": &"deed_help", "clean": &"deed_help", "hug": &"deed_help", "comfort": &"deed_help",
	"ask": &"deed_ask", "invite": &"deed_ask", "beg": &"deed_ask",
	"tell": &"deed_tell", "say": &"deed_tell", "shout": &"deed_tell", "warn": &"deed_tell", "apologize": &"deed_tell", "thank": &"deed_tell",
	"go": &"deed_move", "walk": &"deed_move", "run": &"deed_move", "follow": &"deed_move", "visit": &"deed_move", "climb": &"deed_move",
	"break": &"deed_destroy", "smash": &"deed_destroy", "burn": &"deed_destroy", "tear": &"deed_destroy",
	"use": &"deed_use", "open": &"deed_use", "read": &"deed_use", "wear": &"deed_use", "drink": &"deed_use", "eat": &"deed_use",
	"wait": &"deed_wait", "sit": &"deed_wait", "sleep": &"deed_wait", "watch": &"deed_wait",
}
const DEED_DEFAULT := &"deed_perform"
## What ROUTE shows for rows that have no `about` yet (request M1).
const ABOUT := {
	&"deliver_note": "write a letter or note to someone and leave it at their door",
	&"spread_claim": "tell someone a claim or rumor about a person or place",
	&"buy_offer": "buy something a seller offers",
	&"deed_perform": "perform, play or show off in front of people",
	&"deed_craft": "make, build, cook or create something",
	&"deed_give": "give something to someone",
	&"deed_take": "take or grab something",
	&"deed_hurt": "hurt, hit or insult someone",
	&"deed_help": "help, fix, clean or comfort",
	&"deed_ask": "ask someone for something",
	&"deed_tell": "say or tell someone something",
	&"deed_move": "go somewhere or follow someone",
	&"deed_destroy": "break, burn or wreck something",
	&"deed_use": "use, open, read, wear or consume something",
	&"deed_wait": "wait, rest or watch",
}
## What BIND says each param is, for rows whose params have no doc yet
## (request M8).
const DOCS := {
	&"deliver_note": {"recipient": "the person the letter is for", "door": "the door it is left at", "home": "the home behind that door",
		"tone": "how the letter comes across", "feeling": "what the letter says the player feels"},
	&"spread_claim": {"subject": "who or what the claim is about", "predicate": "what is claimed about the subject", "listener": "the person the player tells"},
}
## How each op reads on the plan card; ops not listed are bookkeeping and
## stay off the card.
const PHRASES := {
	&"make": "make a {name}", &"go": "go to {to}", &"move": "leave {e} {how} {to}", &"inform": "tell {who} that {info}",
	&"trade": "trade with {with}", &"transfer": "give {to} {n} {key}", &"say": "say \"{line}\"", &"ask": "ask {who}",
	&"act": "{verb} {target}", &"consume": "use up {e}", &"wait": "wait", &"start": "start {proc} at {subject}",
	&"commit": "promise it", &"own": "take {e}",
}
const HOW_WORDS := {&"under_door": "under the door of", &"held": "in the hands of", &"placed": "at", &"inside": "inside", &"worn": "on"}
## Claims that read "s p o" ("you love Priya"); the rest read "s is p".
const VERBAL_CLAIMS := [&"loves", &"hates", &"likes", &"owes", &"stole"]

var backend: ModelBackend = ModelBackend.new()
var lexicon := Lexicon.new()
## Macro id -> row (macros_seed.gd shape). Learned rows join it in Phase 4.
var catalog: Dictionary = Macros.SEED.ROWS
## Whether ROUTE may pick a deed, or deeds stay the floor under "none".
var route_deeds := true
## The Store to read; Interp's when unset.
var view: Store
var interp: Interp
## Run ids this Intent submitted for each actor, until they end.
var runs: Dictionary = {}
## Outcome -> the plan it waits to confirm: {actor, text, calls, card, learn}.
var _plans: Dictionary = {}
## Run id -> {actor, calls} still to submit when it ends well.
var _chains: Dictionary = {}


func _ready() -> void:
	if interp == null and get_parent() is Interp:
		interp = get_parent()
	seed_lexicon()
	Events.run_ended.connect(_on_run_ended)
	var url := LlamaModel.configured_url()
	if url != "":
		var llama := LlamaModel.new(url)
		if await llama.probe():
			backend = llama


## A fresh Lexicon with every trigger except the deeds': a deed is the floor,
## so its triggers ("make {what}", "give {where} {what}") never preempt ROUTE.
## Measured: seeded with them, 13 of 14 lexicon hits on the eval set were
## deeds standing in for a specific macro.
func seed_lexicon() -> void:
	lexicon = Lexicon.new()
	var rows := {}
	for id in catalog:
		if not _is_deed(id):
			rows[id] = catalog[id]
	lexicon.seed(rows)


func world() -> Store:
	return view if view != null else interp.store


## A coroutine. The actor's words as an Outcome; a lexicon hit is submitted at
## once, a model-derived plan waits with needs_confirm.
func interpret(actor: int, text: String) -> IR.Outcome:
	var out := IR.Outcome.new()
	var card := SceneCard.build(world(), actor, text)
	var calls: Array[IR.MacroCall] = []
	var source := &"lexicon"
	for clause in Splitter.split(text):
		var r: Dictionary = await _clause(actor, clause, card)
		if r.get("call") == null:
			out.source = &"none"
			out.explanation = r.get("why", "Nothing in the world answers to that.")
			out.card = PackedStringArray([out.explanation])
			return out
		calls.append(r["call"])
		if r["source"] == &"route" or source == &"lexicon":
			source = r["source"]
		out.alternatives.append_array(r.get("alts", []))
	out.source = source
	out.card = card_lines(calls, card)
	var built: Variant = _build(calls[0])
	var fault: IR.Fault = built if built is IR.Fault else _dry_run(actor, built)
	if fault != null:
		out.fault = fault
		out.explanation = _explain(fault)
		out.card.append(out.explanation)
		if fault.remedy == null:
			return out
		calls.push_front(fault.remedy)
		out.card.insert(0, "First: " + card_lines([fault.remedy], card)[0])
	var plan := {"actor": actor, "text": text, "calls": calls, "card": card, "learn": source == &"route" and calls.size() == 1}
	if source == &"lexicon":
		out.run_id = await _start(plan)
		return out
	out.needs_confirm = true
	_plans[out] = plan
	return out


## A coroutine. Runs the plan an Outcome waits on: pick -1 is the plan,
## 0.. an alternative (bound now if it has no args). The choice is the
## Lexicon's learning label.
func confirm(outcome: IR.Outcome, pick := -1) -> IR.Outcome:
	var plan: Dictionary = _plans.get(outcome, {})
	if plan.is_empty():
		return outcome
	_plans.erase(outcome)
	if pick >= 0 and pick < outcome.alternatives.size():
		var alt: IR.MacroCall = outcome.alternatives[pick]
		if alt.args.is_empty() and not _is_deed(alt.id):
			alt = await _bind(alt.id, plan["text"], plan["card"])
		if alt == null:
			outcome.explanation = "That doesn't fit here."
			return outcome
		plan["calls"] = Array([alt], TYPE_OBJECT, &"RefCounted", IR.MacroCall)
		plan["learn"] = not _is_deed(alt.id)
		outcome.card = card_lines(plan["calls"], plan["card"])
	if plan["learn"]:
		lexicon.learn(plan["text"], plan["calls"][0], plan["card"])
	outcome.needs_confirm = false
	outcome.run_id = await _start(plan)
	return outcome


func dismiss(outcome: IR.Outcome) -> void:
	_plans.erase(outcome)


## A coroutine. The listener's answer to one line: Consent decides, then the
## reply line is written.
func converse(_speaker: int, _listener: int, _line: String) -> IR.Outcome:
	assert(false, "not implemented")
	return null


## One clause: {call, source, alts} or {why}.
func _clause(actor: int, clause: String, card: SceneCard) -> Dictionary:
	var hit := lexicon.lookup(clause, card)
	if hit != null:
		_complete(hit, card)
		if _missing(hit).is_empty():
			return {"call": hit, "source": &"lexicon"}
		var bound := await _bind(hit.id, clause, card)
		if bound != null:
			bound.args.merge(hit.args, true)
			return {"call": bound, "source": &"route"}
	var ids := shortlist(clause, card)
	if not route_deeds:
		ids = Array(ids.filter(func(id): return not _is_deed(id)), TYPE_STRING_NAME, &"", null)
	var a: Dictionary = await _ask(ModelBackend.Task.Job.ROUTE, ROUTE_SYSTEM,
		"SCENE:\n%s\nOPTIONS:\n%s\nPLAYER: %s" % ["\n".join(card.lines), "\n".join(ids.map(func(id): return "%s - %s" % [id, about(id)])), clause],
		Schema.route(card, ids))
	var pick := StringName(a.get("pick", "none"))
	var alts := _alternatives(clause, card, pick)
	if catalog.has(pick) and not _is_deed(pick):
		var call := await _bind(pick, clause, card)
		if call != null:
			return {"call": call, "source": &"route", "alts": alts}
	var deed := await _deed(actor, clause, card, pick if _is_deed(pick) else &"")
	if deed == null:
		return {"why": "Nothing in the world answers to \"%s\"." % clause}
	return {"call": deed, "source": &"deed", "alts": alts.filter(func(c): return not _is_deed(c.id))}


## Up to WHOLE_CATALOG macro ids for ROUTE, best BM25 match first.
func shortlist(text: String, _card: SceneCard) -> Array[StringName]:
	var docs := {}
	for id in catalog:
		docs[id] = "%s %s %s" % [String(id).replace("_", " "), about(id), " ".join(catalog[id].get("triggers", []))]
	return Bm25.rank(text, docs, WHOLE_CATALOG)


## One plain line about a macro: its row's `about`, else ABOUT's, else its id.
func about(id: StringName) -> String:
	var row: Dictionary = catalog.get(id, {})
	return row.get("about", ABOUT.get(id, String(id).replace("_", " ")))


## A coroutine. BIND for one macro: handles become eids, values StringNames.
## null when the answer names a handle outside the card or leaves a needed
## param unbound.
func _bind(id: StringName, clause: String, card: SceneCard) -> IR.MacroCall:
	var row: Dictionary = catalog[id]
	var schema := Schema.bind(card, row)
	var call := IR.MacroCall.new()
	call.id = id
	if not schema["properties"].is_empty():
		var details := PackedStringArray()
		for p in schema["properties"]:
			details.append("%s: %s" % [p, DOCS.get(id, {}).get(p, Schema.gloss(row["params"][p]))])
		var a: Dictionary = await _ask(ModelBackend.Task.Job.BIND, BIND_SYSTEM % about(id),
			"SCENE:\n%s\nDETAILS:\n%s\nPLAYER: %s" % ["\n".join(card.lines), "\n".join(details), clause], schema)
		var args: Variant = bind_args(a, row, card)
		if args == null:
			return null
		call.args = args
	_complete(call, card)
	return call if _missing(call).is_empty() else null


## A model answer as call args, or null when it names a handle outside the
## card: every Ent value must be a handle this request offered.
static func bind_args(answer: Dictionary, row: Dictionary, card: SceneCard) -> Variant:
	var out := {}
	for p in answer:
		if not row["params"].has(p):
			continue
		var t: StringName = row["params"][p][0]
		var v: Variant = answer[p]
		if t in [&"Ent", &"Place"]:
			if v is Array:
				var ids := []
				for h in v:
					if not card.handles.has(h):
						return null
					ids.append(card.handles[h])
				out[p] = ids
			elif v == "none":
				continue
			elif not card.handles.has(v):
				return null
			else:
				out[p] = card.handles[v]
		elif v is Array:
			out[p] = v.map(func(x): return Schema.parse(row["params"][p], x))
		else:
			var x: Variant = Schema.parse(row["params"][p], v)
			if x == null:
				return null
			out[p] = x
	return out


## Fills params the words imply but nobody said: a price is what the thing
## on offer costs; an unbound Place is the place a bound door opens into,
## else a bound person's home.
func _complete(call: IR.MacroCall, card: SceneCard) -> void:
	var row: Dictionary = catalog[call.id]
	for p in row["params"]:
		var of: String = row["params"][p][1].get("offer_of", "")
		if of != "" and not call.args.has(p) and call.args.get(of) is int and world().has_c(call.args[of], &"offer"):
			call.args[p] = int(world().get_c(call.args[of], &"offer").get("price", 0))
	for p in row["params"]:
		if call.args.has(p) or row["params"][p][0] != &"Place":
			continue
		var places := world().with_c(&"place")
		for q in call.args:
			var v: Variant = call.args[q]
			if not v is int:
				continue
			for e in places:
				if places[e].get("door", -1) == v:
					call.args[p] = e
			if not call.args.has(p) and world().kind_of(v) == &"person" and world().home_of(v) >= 0:
				call.args[p] = world().home_of(v)
			if call.args.has(p):
				break


## Required params the call still lacks. Text params are prose's.
func _missing(call: IR.MacroCall) -> Array:
	var row: Dictionary = catalog[call.id]
	return row["params"].keys().filter(func(p):
		var spec: Array = row["params"][p]
		return not call.args.has(p) and not row.get("defaults", {}).has(p) and spec[0] != &"Text" and not spec[1].get("opt", false))


## A coroutine. The floor: a deed for the clause, chosen by ROUTE when it
## picked one, else by the clause's first verb; TAG says how it comes across.
func _deed(_actor: int, clause: String, card: SceneCard, picked: StringName) -> IR.MacroCall:
	var id := picked
	if id == &"":
		var first := Linker.words_of(clause)
		id = DEED_VERBS.get(first[0] if not first.is_empty() else "", DEED_DEFAULT)
	if not catalog.has(id):
		return null
	var call := IR.MacroCall.new()
	call.id = id
	call.args["what"] = clause
	for m in card.mentions:
		if card.mentions[m] != card.handles.get("$self", -1):
			call.args["where"] = card.mentions[m]
			break
	var a: Dictionary = await _ask(ModelBackend.Task.Job.TAG, TAG_SYSTEM, "PLAYER: %s" % clause, Schema.tag())
	var tone := tones(a.get("tags", []))
	if not tone.is_empty():
		call.args["tags"] = tone
	return call


## TAG's answer as a deed's tags: known, once each, and none that reads
## opposite to the first (the model pairs "kind" with "cruel").
static func tones(raw: Array) -> Array:
	var out := []
	var sign := 0.0
	for t in raw:
		var tag := StringName(t)
		var v: float = Reactions.VALENCE.get(tag, 0.0)
		if tag not in Ontology.TAGS or tag in out or v * sign < 0.0:
			continue
		out.append(tag)
		if sign == 0.0:
			sign = signf(v)
	return out


func _alternatives(clause: String, card: SceneCard, picked: StringName) -> Array[IR.MacroCall]:
	var out: Array[IR.MacroCall] = []
	for id in shortlist(clause, card):
		if out.size() >= ALTERNATIVES:
			break
		if id != picked and not _is_deed(id):
			var c := IR.MacroCall.new()
			c.id = id
			out.append(c)
	var first := Linker.words_of(clause)
	var deed: StringName = DEED_VERBS.get(first[0] if not first.is_empty() else "", DEED_DEFAULT)
	if catalog.has(deed) and deed != picked:
		var d := IR.MacroCall.new()
		d.id = deed
		d.args = {"what": clause}
		out.append(d)
	return out


static func _is_deed(id: StringName) -> bool:
	return String(id).begins_with("deed_")


func _ask(job: ModelBackend.Task.Job, system: String, user: String, schema: Dictionary) -> Dictionary:
	var t := ModelBackend.Task.new()
	t.job = job
	t.system = system
	t.user = user
	t.schema = schema
	t.max_tokens = maxi(ModelBackend.MIN_TOKENS, 40 * schema.get("properties", {}).size())
	var a: Variant = await backend.complete(t)
	return a if a is Dictionary else {}


## A coroutine. PROSE writes every Text param the plan still lacks, then the
## first call is submitted; the rest follow as each run ends well.
func _start(plan: Dictionary) -> int:
	var calls: Array = plan["calls"]
	for call in calls:
		var row: Dictionary = catalog.get(call.id, {"params": {}})
		for p in row["params"]:
			var spec: Array = row["params"][p]
			if spec[0] != &"Text" or call.args.has(p):
				continue
			var t: int = spec[1].get("max", 200)
			var a: Dictionary = await _ask(ModelBackend.Task.Job.PROSE, PROSE_SYSTEM % ("the %s of: %s" % [p, about(call.id)]),
				"PLAYER: %s" % plan["text"], Schema.prose(t))
			call.args[p] = String(a.get("text", "")).left(t)
	var built: Variant = _build(calls[0])
	var id := _submit(plan["actor"], built, &"player") if built is IR.Program else -1
	if id >= 0:
		runs[id] = plan["actor"]
		if calls.size() > 1:
			_chains[id] = {"actor": plan["actor"], "calls": calls.slice(1)}
	return id


func _on_run_ended(run_id: int, ok: bool, _code: StringName) -> void:
	runs.erase(run_id)
	var next: Dictionary = _chains.get(run_id, {})
	_chains.erase(run_id)
	if ok and not next.is_empty():
		var built: Variant = _build(next["calls"][0])
		var id := _submit(next["actor"], built, &"player") if built is IR.Program else -1
		if id >= 0:
			runs[id] = next["actor"]
			if next["calls"].size() > 1:
				_chains[id] = {"actor": next["actor"], "calls": next["calls"].slice(1)}


## The plan card: one line per call, in words, from the macro row's steps.
func card_lines(calls: Array, card: SceneCard) -> PackedStringArray:
	var out := PackedStringArray()
	for call in calls:
		var row: Dictionary = catalog.get(call.id, {})
		if _is_deed(call.id):
			var tone: Array = call.args.get("tags", [])
			out.append("Just do it: %s%s" % [call.args.get("what", ""), (" (%s)" % ", ".join(tone)) if not tone.is_empty() else ""])
			continue
		var slots := {}
		var steps := PackedStringArray()
		for step in row.get("steps", []):
			var said := _say_step(step, call, card, slots)
			if step.has("as"):
				slots[step["as"]] = _slot_words(step, call, card, slots)
			if said != "":
				steps.append(said)
		var line := ", then ".join(steps) + "."
		out.append(line.left(1).to_upper() + line.substr(1))
	return out


func _say_step(step: Dictionary, call: IR.MacroCall, card: SceneCard, slots: Dictionary) -> String:
	var phrase: String = PHRASES.get(step["op"], "")
	if phrase == "":
		return ""
	for k in step:
		var words := _words(step[k], call, card, slots)
		if k == "name":
			words = words.to_lower()
		if k == "how":
			words = HOW_WORDS.get(StringName(step[k]), words)
		phrase = phrase.replace("{%s}" % k, words)
	var r := RegEx.create_from_string("\\s*\\{[a-z_]+\\}")
	return r.sub(phrase, "", true)


func _slot_words(step: Dictionary, call: IR.MacroCall, card: SceneCard, slots: Dictionary) -> String:
	if step["op"] == &"claim":
		var s := _words(step["s"], call, card, slots)
		var p := String(_words(step["p"], call, card, slots))
		if StringName(p) in VERBAL_CLAIMS:
			return "%s %s %s" % [s, p.trim_suffix("s") if s == "you" else p, _words(step.get("o", ""), call, card, slots)]
		return "%s is %s" % [s, p.replace("_", " ")]
	return "the " + _words(step.get("name", "thing"), call, card, slots).to_lower()


func _words(v: Variant, call: IR.MacroCall, card: SceneCard, slots: Dictionary) -> String:
	if v is Array:
		return ", ".join(v.map(func(x): return _words(x, call, card, slots)))
	if v is String and v.begins_with("?"):
		return _words(call.args.get(StringName(v.substr(1)), v.substr(1)), call, card, slots)
	if v is String and v.begins_with("#"):
		return slots.get(StringName(v.substr(1)), "it")
	if v is String and v == "$self":
		return "you"
	if v is int:
		return card.names.get(v, "someone")
	return String(v).replace("_", " ") if v is StringName else str(v)


# The kernel boundary: track K's calls, one place each. Tests stage them in a
# subclass until a world store can stage a scene.
## The call's program, or the Fault saying why it does not fit.
func _build(call: IR.MacroCall) -> Variant:
	return Macros.build(call)


func _dry_run(actor: int, program: IR.Program) -> IR.Fault:
	return interp.dry_run(actor, program)


func _submit(actor: int, program: IR.Program, origin: StringName) -> int:
	return interp.submit(actor, program, origin)


func _explain(fault: IR.Fault) -> String:
	return fault.explain(world())


func body_intent(run_id: int) -> IR.BodyIntent:
	return interp.body_intent(run_id)


func report_ready(run_id: int) -> void:
	interp.report_ready(run_id)


func save_state() -> Dictionary:
	return {"lexicon": lexicon.save_state()}


func load_state(d: Dictionary) -> void:
	seed_lexicon()
	lexicon.load_state(d.get("lexicon", {}))
