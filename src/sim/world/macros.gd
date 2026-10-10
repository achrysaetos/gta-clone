class_name Macros
## The macro library: seed and migrated rows from macros_seed.gd plus macros
## learned in this save (Rehearsal admits them). Learned macros are per save;
## exporting them to user:// is an opt-in setting.

const SEED := preload("res://src/sim/world/macros_seed.gd")
## The catalog size up to which ROUTE sees every macro (measured 18/20 at 34).
const ROUTE_ALL := 40
## Marks a missing optional value for removal during substitution.
const _DROP := &"<unbound>"

## id -> row learned in this save. Interp saves and restores it.
static var learned: Dictionary = {}


static func has(id: StringName) -> bool:
	return SEED.ROWS.has(id) or learned.has(id)


static func row(id: StringName) -> Dictionary:
	return SEED.ROWS.get(id, learned.get(id, {}))


static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(SEED.ROWS.keys() + learned.keys())
	return out


## The program a call names, with its params bound to the call's args.
## null when the call does not fit the macro (see build for the reason).
static func instantiate(call: IR.MacroCall) -> IR.Program:
	var p: Variant = build(call)
	return p if p is IR.Program else null


## IR.Program | IR.Fault: the macro row with every "?param" replaced by the
## call's value, parsed by the one parser. Ent values become "@<eid>" handles;
## a missing optional value drops out of lists and empties text.
static func build(call: IR.MacroCall) -> Variant:
	if not has(call.id):
		return IR.fault(&"bad_program", {"why": "unknown behavior %s" % call.id})
	var r := row(call.id)
	var args := call.args.duplicate()
	for k in r.get("defaults", {}):
		if not args.has(k):
			args[k] = r["defaults"][k]
	var raw := {"steps": _subst(r["steps"], r["params"], args), "goal": _subst(r.get("goal", {}), r["params"], args)}
	return IR.Program.parse(raw, {})


static func _subst(v: Variant, params: Dictionary, args: Dictionary) -> Variant:
	if v is Dictionary:
		var out := {}
		for k in v:
			var x: Variant = _subst(v[k], params, args)
			if not (x is StringName and x == _DROP):
				out[k] = x
		return out
	if v is Array:
		var out := []
		for x in v:
			var y: Variant = _subst(x, params, args)
			if not (y is StringName and y == _DROP):
				out.append(y)
		return out
	if not ((v is String or v is StringName) and String(v).begins_with("?")):
		return v
	var s := String(v)
	var name := s.substr(1).get_slice(".", 0)
	var rest := s.substr(1 + name.length())
	if not params.has(name):
		return v
	var spec: Array = params[name]
	if not args.has(name):
		return "" if spec[0] == &"Text" else _DROP
	var val: Variant = args[name]
	if spec[0] in [&"Ent", &"Place"] and (val is int or (val is float and val == floorf(val))):
		return "@%d%s" % [int(val), rest]
	return val


## Up to k macro ids for the text: the whole catalog while it has ROUTE_ALL
## or fewer rows, else the k whose triggers share the most words with it.
static func shortlist(text: String, _card: SceneCard, k: int) -> Array[StringName]:
	var all := ids()
	if all.size() <= ROUTE_ALL:
		return all
	var words := {}
	for w in text.to_lower().split(" ", false):
		words[w] = true
	var scored := []
	for id in all:
		var hits := 0
		for t in row(id).get("triggers", []):
			for w in String(t).to_lower().split(" ", false):
				hits += 1 if words.has(w) else 0
		scored.append([-hits, String(id)])
	scored.sort()
	var out: Array[StringName] = []
	for i in mini(k, scored.size()):
		out.append(StringName(scored[i][1]))
	return out


## Adds a rehearsed row (macros_seed.gd shape) to this save's library.
static func learn(id: StringName, r: Dictionary) -> void:
	learned[id] = r
