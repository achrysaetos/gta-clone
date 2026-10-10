class_name IR
## Runtime types of the World Interpreter. Frozen at Phase 0: fields change only
## through a request file and a decisions.tsv row. See
## docs/design/interpreter.md section 5.


## One parsed instruction. Ent args hold an ArgRef bound at parse time (handles
## in scope) or at run time (slots, params).
class Step:
	extends RefCounted
	var op: StringName                ## key in Ops.DEFS
	var args: Dictionary              ## name -> int eid | ArgRef | int | String | StringName | Pred | MacroCall
	var as_name: StringName           ## slot later steps read as "#name"; &"" when unused

	func to_dict() -> Dictionary:
		return {"op": op, "as": as_name, "args": IR.enc(args)}

	static func from_dict(d: Dictionary) -> Step:
		var s := Step.new()
		s.op = d["op"]
		s.as_name = d["as"]
		s.args = IR.dec(d["args"])
		return s


class ArgRef:
	extends RefCounted
	enum Kind { EID, SLOT, PARAM, SELF }
	var kind: Kind
	var eid := -1
	var name: StringName

	func to_dict() -> Dictionary:
		return {"kind": kind, "eid": eid, "name": name}

	static func from_dict(d: Dictionary) -> ArgRef:
		return IR.ref(d["kind"], d["eid"], d["name"])


## A straight-line program: no branches, no loops.
class Program:
	extends RefCounted
	var goal: Pred
	var steps: Array[Step] = []
	var params: Dictionary            ## macros only: name -> arg spec [ArgType, opts]

	## The only parser of program JSON from any source (model, tape, macro row).
	## `scope` maps handles ("@priya") to eids. Unknown op, unknown handle, wrong
	## type or too many steps returns a Fault, never a partial Program.
	## scope may also carry "$max", the step limit (Ops.MAX_COMPOSED for model
	## programs); it defaults to Ops.MAX_AUTHORED.
	static func parse(raw: Variant, scope: Dictionary) -> Variant:
		if raw is String:
			raw = JSON.parse_string(raw)
		if not (raw is Dictionary) or not (raw.get("steps") is Array) or raw["steps"].is_empty():
			return IR.fault(&"bad_program", {"why": "a plan needs steps"})
		var params: Dictionary = raw.get("params", {})
		var limit: int = scope.get("$max", Ops.MAX_AUTHORED)
		if raw["steps"].size() > limit:
			return IR.fault(&"bad_program", {"why": "more than %d steps" % limit})
		var p := Program.new()
		p.params = params
		var bound := {}
		for i in raw["steps"].size():
			var rs: Variant = raw["steps"][i]
			var why := ""
			if not (rs is Dictionary) or not Ops.DEFS.has(StringName(str(rs.get("op", "")))):
				return IR.fault(&"bad_program", {"why": "step %d is not an action" % (i + 1)}, i)
			var st := Step.new()
			st.op = StringName(rs["op"])
			st.as_name = StringName(str(rs.get("as", "")))
			var specs: Dictionary = Ops.DEFS[st.op]["args"]
			for k in rs:
				if k != "op" and k != "as" and not specs.has(k):
					return IR.fault(&"bad_program", {"why": "%s takes no %s" % [st.op, k]}, i)
			for k in specs:
				if not rs.has(k):
					if specs[k][1].get("opt", false):
						continue
					return IR.fault(&"bad_program", {"why": "%s needs %s" % [st.op, k]}, i)
				var v: Variant = IR._arg(rs[k], specs[k], scope, params, bound)
				if v is Fault:
					v.step = i
					return v
				st.args[k] = v
			p.steps.append(st)
			if st.as_name != &"":
				bound[st.as_name] = true
		var goal: Variant = raw.get("goal")
		if goal is Dictionary and not goal.is_empty():
			var g: Variant = Pred.parse(goal, scope)
			if g is Fault:
				return g
			p.goal = g
		return p

	func to_dict() -> Dictionary:
		return {"goal": IR.enc(goal), "steps": steps.map(func(st): return st.to_dict()), "params": params}

	static func from_dict(d: Dictionary) -> Program:
		var p := Program.new()
		p.goal = IR.dec(d["goal"])
		for st in d["steps"]:
			p.steps.append(Step.from_dict(st))
		p.params = d["params"]
		return p


class Run:
	extends RefCounted
	enum State { READY, BODY, WAITING, ASKING, DONE, FAILED }
	var id: int
	var actor: int
	var origin: StringName            ## &"player", &"agenda", &"reaction", &"story", &"process", &"commitment"
	var program: Program
	var pc := 0
	var slots: Dictionary             ## StringName -> eid
	var state: State = State.READY
	var wait: Pred                    ## WAITING, or the arrival predicate for BODY
	var deadline := 0.0
	var fault: Fault

	func to_dict() -> Dictionary:
		return {"id": id, "actor": actor, "origin": origin, "program": program.to_dict(), "pc": pc, "slots": slots,
			"state": state, "wait": IR.enc(wait), "deadline": deadline, "fault": fault.to_dict() if fault else {}}

	static func from_dict(d: Dictionary) -> Run:
		var r := Run.new()
		r.id = d["id"]
		r.actor = d["actor"]
		r.origin = d["origin"]
		r.program = Program.from_dict(d["program"])
		r.pc = d["pc"]
		r.slots = d["slots"]
		r.state = d["state"]
		r.wait = IR.dec(d["wait"])
		r.deadline = d["deadline"]
		r.fault = Fault.from_dict(d["fault"]) if not d["fault"].is_empty() else null
		return r


## Why a step cannot happen. `code` is a Faults.DEFS key; `detail` holds the
## ids and values its template names.
class Fault:
	extends RefCounted
	var code: StringName
	var step := -1
	var detail: Dictionary
	var remedy: MacroCall             ## null when Faults.DEFS[code].remedy finds nothing

	## The template filled with names from the view: "Priya's home is closed to you."
	func explain(view: Store) -> String:
		var words := {}
		for k in detail:
			var v: Variant = detail[k]
			words[k] = view.label(v) if v is int and k not in ["need", "have", "minutes", "step"] else str(v)
		return String(Faults.DEFS.get(code, Faults.DEFS[&"unmet"])["template"]).format(words)

	func to_dict() -> Dictionary:
		return {"code": code, "step": step, "detail": detail, "remedy": remedy.to_dict() if remedy else {}}

	static func from_dict(d: Dictionary) -> Fault:
		return IR.fault(d["code"], d["detail"], d["step"], MacroCall.from_dict(d["remedy"]) if not d["remedy"].is_empty() else null)


class Delta:
	extends RefCounted
	enum Kind { MINT, SET, MOVE, OWN, QTY, EDGE, RETIRE, SAID, KNOW, DEED }
	var kind: Kind
	var e: int
	var comp: StringName
	var before: Variant
	var after: Variant
	var cell: Vector2i                ## where it happened, for Senses
	var by: int                       ## actor
	var touch: int                    ## eid << 8 | component index, for predicate dirty tracking

	func to_dict() -> Dictionary:
		return {"kind": kind, "e": e, "comp": comp, "before": before, "after": after, "cell": cell, "by": by, "touch": touch}

	static func from_dict(d: Dictionary) -> Delta:
		var x := Delta.new()
		for k in d:
			x.set(k, d[k])
		return x


class MacroCall:
	extends RefCounted
	var id: StringName                ## key in Macros
	var args: Dictionary              ## param name -> value

	func to_dict() -> Dictionary:
		return {"id": id, "args": args}

	static func from_dict(d: Dictionary) -> MacroCall:
		return IR.call_of(d["id"], d["args"])


## What a run in BODY state wants a body to do. Brains and the player read it;
## they never decide what the run is for.
class BodyIntent:
	extends RefCounted
	enum Kind { IDLE, GO, ACT }
	var kind: Kind = Kind.IDLE
	var pos: Vector3
	var target := -1
	var verb: StringName              ## ACT only: a Verbs.ROWS id
	var held := -1                    ## ACT only

	func to_dict() -> Dictionary:
		return {"kind": kind, "pos": pos, "target": target, "verb": verb, "held": held}

	static func from_dict(d: Dictionary) -> BodyIntent:
		var b := BodyIntent.new()
		for k in d:
			b.set(k, d[k])
		return b


## What Intent.interpret or converse made of the words.
class Outcome:
	extends RefCounted
	var run_id := -1
	var fault: Fault
	var explanation: String
	var reply_line: String            ## converse only
	var source: StringName            ## &"lexicon", &"route", &"compose", &"deed", &"none"
	var card: PackedStringArray       ## the plan card lines shown before or while it runs
	var alternatives: Array[MacroCall] = []
	var needs_confirm := false        ## model-derived interpretations wait for Enter

	func ok() -> bool:
		return run_id >= 0

	func to_dict() -> Dictionary:
		return {"run_id": run_id, "fault": fault.to_dict() if fault else {}, "explanation": explanation, "reply_line": reply_line,
			"source": source, "card": card, "alternatives": alternatives.map(func(c): return c.to_dict()), "needs_confirm": needs_confirm}

	static func from_dict(d: Dictionary) -> Outcome:
		var o := Outcome.new()
		o.run_id = d["run_id"]
		o.fault = Fault.from_dict(d["fault"]) if not d["fault"].is_empty() else null
		o.explanation = d["explanation"]
		o.reply_line = d["reply_line"]
		o.source = d["source"]
		o.card = d["card"]
		for c in d["alternatives"]:
			o.alternatives.append(MacroCall.from_dict(c))
		o.needs_confirm = d["needs_confirm"]
		return o


class Stimulus:
	extends RefCounted
	var kind: StringName              ## &"new_thing_here", &"received", &"learned", &"saw_act", &"offered", &"asked", &"commitment_due"
	var subject: int
	var other: int
	var salience: float

	func to_dict() -> Dictionary:
		return {"kind": kind, "subject": subject, "other": other, "salience": salience}

	static func from_dict(d: Dictionary) -> Stimulus:
		var x := Stimulus.new()
		for k in d:
			x.set(k, d[k])
		return x


static func ref(kind: ArgRef.Kind, eid := -1, name := &"") -> ArgRef:
	var r := ArgRef.new()
	r.kind = kind
	r.eid = eid
	r.name = name
	return r


static func fault(code: StringName, detail := {}, step := -1, remedy: MacroCall = null) -> Fault:
	var f := Fault.new()
	f.code = code
	f.detail = detail
	f.step = step
	f.remedy = remedy
	return f


static func call_of(id: StringName, args := {}) -> MacroCall:
	var c := MacroCall.new()
	c.id = id
	c.args = args
	return c


## Object-free form of a step arg, Pred or call, so runs save through var_to_str.
static func enc(v: Variant) -> Variant:
	if v is ArgRef:
		return {"$ref": v.to_dict()}
	if v is Pred:
		return {"$pred": v.ast}
	if v is MacroCall:
		return {"$call": v.to_dict()}
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = enc(v[k])
		return out
	if v is Array:
		return v.map(func(x): return enc(x))
	return v


static func dec(v: Variant) -> Variant:
	if v is Dictionary:
		if v.has("$ref"):
			return ArgRef.from_dict(v["$ref"])
		if v.has("$pred"):
			return Pred.of(v["$pred"])
		if v.has("$call"):
			return MacroCall.from_dict(v["$call"])
		var out := {}
		for k in v:
			out[k] = dec(v[k])
		return out
	if v is Array:
		return v.map(func(x): return dec(x))
	return v


## One parsed arg, or a Fault naming what is wrong with it.
static func _arg(v: Variant, spec: Array, scope: Dictionary, params: Dictionary, bound: Dictionary) -> Variant:
	var type: StringName = spec[0]
	var opts: Dictionary = spec[1]
	if opts.get("list", false):
		if not v is Array:
			return fault(&"bad_program", {"why": "expected a list"})
		var out := []
		for item in v:
			if opts.get("cash", false) and (item is int or (item is float and item == floorf(item))):
				out.append(int(item))
				continue
			var one: Variant = _arg(item, [type, {}], scope, params, bound)
			if one is Fault:
				return one
			out.append(one)
		return out
	if (v is String or v is StringName) and String(v).begins_with("?"):
		var pname := String(v).substr(1)
		if not params.has(pname):
			return fault(&"bad_program", {"why": "unknown parameter %s" % v})
		return ref(ArgRef.Kind.PARAM, -1, StringName(pname)) if type in [&"Ent", &"Place"] else v
	match type:
		&"Ent", &"Place":
			return _handle(v, scope, bound)
		&"Cat":
			return StringName(v) if (v is String or v is StringName) and Ontology.CATEGORIES.has(StringName(v)) else fault(&"bad_program", {"why": "%s is not a kind of thing" % v})
		&"Tag":
			return StringName(v) if (v is String or v is StringName) and StringName(v) in Ontology.TAGS else fault(&"bad_program", {"why": "%s is not a tag" % v})
		&"QtyKey":
			return StringName(v) if (v is String or v is StringName) and StringName(v) in Ops.QTY_KEYS else fault(&"bad_program", {"why": "%s is not countable" % v})
		&"Int":
			if (v is int or v is float) and float(v) == floorf(float(v)) and int(v) >= opts.get("lo", int(v)) and int(v) <= opts.get("hi", int(v)):
				return int(v)
			return fault(&"bad_program", {"why": "%s is not a whole number in range" % v})
		&"Text":
			return String(v) if (v is String or v is StringName) and String(v).length() <= opts.get("max", 600) else fault(&"bad_program", {"why": "text too long or missing"})
		&"Pred":
			return Pred.parse(v, scope)
		&"Call":
			if not (v is Dictionary) or not Macros.has(StringName(str(v.get("macro", v.get("id", ""))))):
				return fault(&"bad_program", {"why": "unknown behavior %s" % str(v)})
			var args := {}
			for k in v.get("args", {}):
				var x: Variant = v["args"][k]
				if (x is String or x is StringName) and String(x).begins_with("@"):
					var h: Variant = _handle(x, scope, bound)
					if h is Fault:
						return h
					x = h.eid
				args[k] = x
			return call_of(StringName(str(v.get("macro", v.get("id", "")))), args)
		&"Enum":
			if (v is String or v is StringName) and StringName(v) in Ops.vocab(opts["of"]):
				return StringName(v)
			return fault(&"bad_program", {"why": "%s is not one of %s" % [v, opts["of"]]})
		&"Value":
			if (v is String or v is StringName) and String(v).substr(0, 1) in ["@", "#", "$"]:
				return _handle(v, scope, bound)
			return v
	return fault(&"bad_program", {"why": "unknown argument type %s" % type})


static func _handle(v: Variant, scope: Dictionary, bound: Dictionary) -> Variant:
	if v is int or (v is float and v == floorf(v)):
		return ref(ArgRef.Kind.EID, int(v))
	if not (v is String or v is StringName):
		return fault(&"bad_program", {"why": "expected something in the scene, got %s" % str(v)})
	var s := String(v)
	if s == "$self":
		return ref(ArgRef.Kind.SELF)
	if s.begins_with("#"):
		if not bound.has(StringName(s.substr(1))):
			return fault(&"bad_program", {"why": "%s is used before a step makes it" % s})
		return ref(ArgRef.Kind.SLOT, -1, StringName(s.substr(1)))
	if s.begins_with("@"):
		var e: int = scope.get(s, scope.get(s.substr(1), s.substr(1).to_int() if s.substr(1).is_valid_int() else -1))
		if e >= 0:
			return ref(ArgRef.Kind.EID, e)
	return fault(&"bad_program", {"why": "%s is not in the scene" % s})
