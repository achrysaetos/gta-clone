class_name IntentKit
extends RefCounted
## Track M's test kit: a staged world store read from a fixture, an Intent
## whose kernel calls are recorded instead of run, the deed rows request M2
## asks for, and typing into the intent box.

const SCENE := "res://tests/fixtures/model/scene.json"
const TAPES := "res://tests/fixtures/model/"

## Deed rows in the shape request M2 proposes, until track K seeds them.
const DEEDS := [&"deed_perform", &"deed_craft", &"deed_give", &"deed_take", &"deed_hurt", &"deed_help",
	&"deed_ask", &"deed_tell", &"deed_move", &"deed_destroy", &"deed_use", &"deed_wait"]


static func catalog() -> Dictionary:
	var out: Dictionary = Macros.SEED.ROWS.duplicate(true)
	for id in DEEDS:
		if out.has(id):
			continue
		out[id] = {
			"params": {"what": [&"Text", {"max": 80}], "target": [&"Ent", {"opt": true}], "tone": [&"Tag", {"opt": true, "list": true}]},
			"goal": {}, "steps": [], "triggers": [], "source": &"seed",
		}
	return out


## A Store whose reads answer from component tables built from the fixture.
## It implements only the reads Intent and its helpers make.
class FixtureStore:
	extends Store
	var keys := {}                    ## fixture key -> eid
	var nodes := {}                   ## eid -> Node

	func _init(entities: Array) -> void:
		for row in entities:
			keys[row["key"]] = _next_eid
			_next_eid += 1
		for row in entities:
			var e: int = keys[row["key"]]
			var aliases := PackedStringArray(row.get("aliases", []))
			_put(e, &"name", {"text": row["name"], "aliases": aliases})
			for a in aliases:
				_alias[a] = _alias.get(a, PackedInt64Array()) + PackedInt64Array([e])
			match row["kind"]:
				"person":
					_put(e, &"needs", {"hunger": 0.0})
					_put(e, &"mind", {"traits": PackedStringArray()})
				"place":
					_put(e, &"place", {"public": row.get("public", false), "door": keys.get(row.get("door", ""), -1)})
			if row.has("owner"):
				_put(e, &"owner", {"by": keys[row["owner"]]})
			if row.has("cash"):
				_put(e, &"qty", {"cash": row["cash"]})
			if row.has("cat"):
				_put(e, &"cat", {"is": StringName(row["cat"])})
			var t := {}
			for g in row.get("tags", []):
				t[StringName(g)] = true
			if not t.is_empty():
				_put(e, &"tags", t)

	func _put(e: int, comp: StringName, row: Dictionary) -> void:
		if not cols.has(comp):
			cols[comp] = {}
		cols[comp][e] = row

	func eid(key: String) -> int:
		return keys[key]

	func bind_node(key: String, node: Node) -> void:
		nodes[keys[key]] = node

	func get_c(e: int, comp: StringName) -> Dictionary:
		return cols.get(comp, {}).get(e, {})

	func has_c(e: int, comp: StringName) -> bool:
		return cols.get(comp, {}).has(e)

	func with_c(comp: StringName) -> Dictionary:
		return cols.get(comp, {})

	func resolve_alias(text: String) -> PackedInt64Array:
		return _alias.get(text.to_lower(), PackedInt64Array())

	func qty(e: int, key: StringName) -> int:
		return get_c(e, &"qty").get(key, 0)

	func node_of(e: int) -> Node:
		return nodes.get(e)

	func eid_of(node: Node) -> int:
		for e in nodes:
			if nodes[e] == node:
				return e
		return -1

	## Everything named stands near the actor: the scene is one block.
	func near(_pos: Vector3, _radius: float) -> PackedInt64Array:
		return PackedInt64Array(keys.values())


## An Intent whose kernel calls are recorded: what it would instantiate and
## submit, with dry-run faults staged per macro id.
class StagedIntent:
	extends Intent
	var submitted: Array = []         ## {actor, call, origin}
	var faults := {}                  ## macro id -> IR.Fault
	var bodies := {}                  ## run id -> the IR.BodyIntent staged for it
	var readied: Array = []           ## run ids reported ready, in order
	var _calls := {}                  ## program -> call
	var _next := 100

	func _instantiate(call: IR.MacroCall) -> IR.Program:
		var p := IR.Program.new()
		_calls[p] = call
		return p

	func _dry_run(_actor: int, program: IR.Program) -> IR.Fault:
		return faults.get(_calls[program].id)

	func _submit(actor: int, program: IR.Program, origin: StringName) -> int:
		submitted.append({"actor": actor, "call": _calls[program], "origin": origin})
		_next += 1
		return _next

	func _explain(fault: IR.Fault) -> String:
		return String(fault.code)

	func body_intent(run_id: int) -> IR.BodyIntent:
		return bodies.get(run_id)

	func report_ready(run_id: int) -> void:
		readied.append(run_id)


static func store() -> FixtureStore:
	var d: Variant = HttpBackend._json(FileAccess.get_file_as_string(SCENE))
	return FixtureStore.new(d["entities"])


## A detached StagedIntent over the fixture scene with this backend.
static func intent(backend: ModelBackend, view: Store = null) -> StagedIntent:
	var it := StagedIntent.new()
	it.catalog = catalog()
	it.view = view if view != null else store()
	it.backend = backend
	it.lexicon.seed(it.catalog)
	return it


## Replaces the world's Intent with a StagedIntent over the fixture scene,
## the player and Priya bound to their bodies. Returns it.
static func stage(backend: ModelBackend) -> StagedIntent:
	var interp := Interp.of()
	var view := store()
	view.bind_node("self", Game.player)
	view.bind_node("priya", Game.entity("npc_ped_2"))
	var it := intent(backend, view)
	it.interp = interp
	interp.intent.free()
	it.name = "Intent"
	interp.add_child(it)
	interp.intent = it
	return it


## The scripted model answers for the letter and rumor scenarios (S1, S3).
static func scripted() -> ScriptedModel:
	var J := ModelBackend.Task.Job
	return ScriptedModel.new([
		{"job": J.ROUTE, "has": "love letter", "answer": {"pick": "deliver_note"}},
		{"job": J.BIND, "has": "love letter to Priya", "answer": {"recipient": "@priya", "door": "@priya_door", "home": "@priya_home", "tone": "romantic", "feeling": "loves"}},
		{"job": J.ROUTE, "has": "rumor", "answer": {"pick": "spread_claim"}},
		{"job": J.BIND, "has": "rumor", "answer": {"subject": "@diner", "predicate": "is closing", "listener": "@marta"}},
		{"job": J.ROUTE, "has": "juggle", "answer": {"pick": "none"}},
		{"job": J.TAG, "has": "juggle", "answer": {"tags": ["skillful", "funny"], "intensity": 2}},
		{"job": J.PROSE, "has": "", "answer": {"text": "Priya, I think about you every time I pass your door."}},
	])


## Types into the focused line edit as key events, then presses Enter.
static func type_line(h: GameHarness, text: String) -> void:
	for ch in text:
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.unicode = ch.unicode_at(0)
		Input.parse_input_event(ev)
	await h.step(1)
	await key(h, KEY_ENTER)


## Types as a keyboard does: each key press carries its keycode as well as
## its character, so it reaches the game's key bindings too.
static func type_keys(h: GameHarness, text: String, enter := true) -> void:
	for ch in text:
		var code: int = KEY_SPACE if ch == " " else OS.find_keycode_from_string(ch.to_upper())
		for pressed in [true, false]:
			var ev := InputEventKey.new()
			ev.keycode = code
			ev.physical_keycode = code
			ev.unicode = ch.unicode_at(0) if pressed else 0
			ev.pressed = pressed
			Input.parse_input_event(ev)
		await h.step(1)
	if enter:
		await key(h, KEY_ENTER)


static func key(h: GameHarness, code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await h.step(1)


## Waits up to `seconds` for `done` to return true.
static func until(h: GameHarness, done: Callable, seconds := 3.0) -> bool:
	for i in int(seconds * 60):
		if done.call():
			return true
		await h.step()
	return done.call()
