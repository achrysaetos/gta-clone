class_name Ops
## The effect language: 21 ops, the only way the world store changes. This
## module owns op semantics: `check` says whether a step may happen in a view,
## `effect` lists the deltas it would apply. See docs/design/interpreter.md
## section 5.
##
## An arg spec is [ArgType, opts]. opts keys: "opt" (may be omitted), "list"
## (an array of the type), "kind" and "tags" (Ent constraints), "lo"/"hi"
## (Int bounds), "max" (Text length), "of" (Enum vocabulary), "cash" (a list
## item may be an Int amount of cash).
##
## crime_if maps a fault code to a Law.CRIMES key: an actor who proceeds
## despite that fault commits the crime instead of being refused.

const ARG_TYPES := [&"Ent", &"Place", &"Cat", &"Tag", &"QtyKey", &"Int", &"Text", &"Pred", &"Call", &"Enum", &"Value"]

## Vocabularies an Enum arg may name.
const ENUMS := [&"Ontology.CLAIMS", &"Ontology.EDGES", &"Ontology.COMPONENTS", &"Ops.HOWS", &"Verbs.ROWS", &"Processes.ROWS"]

## How a moved thing sits in its container.
const HOWS := [&"held", &"placed", &"inside", &"under_door", &"worn", &"walked", &"driven"]

const QTY_KEYS := [&"cash", &"units"]

const DEFS := {
	&"make": {"family": &"matter", "body": false, "minutes": 0.0,
		"args": {"cat": [&"Cat", {}], "name": [&"Text", {"max": 60}], "text": [&"Text", {"opt": true, "max": 600}],
			"tags": [&"Tag", {"opt": true, "list": true}], "qty": [&"Int", {"opt": true, "lo": 1, "hi": 100}],
			"at": [&"Ent", {"opt": true}], "from": [&"Ent", {"opt": true}]},
		"crime_if": {}, "faults": [&"missing_input", &"bad_tag", &"out_of_reach"]},
	&"set": {"family": &"matter", "body": false, "minutes": 0.0,
		"args": {"e": [&"Ent", {}], "comp": [&"Enum", {"of": &"Ontology.COMPONENTS"}], "field": [&"Text", {"max": 24}], "value": [&"Value", {}]},
		"crime_if": {}, "faults": [&"wrong_writer", &"not_yours", &"wrong_type"]},
	&"tag": {"family": &"matter", "body": false, "minutes": 0.0,
		"args": {"e": [&"Ent", {}], "tag": [&"Tag", {}], "on": [&"Int", {"lo": 0, "hi": 1}]},
		"crime_if": {&"not_yours": "vandalism"}, "faults": [&"not_yours", &"bad_tag"]},
	&"move": {"family": &"matter", "body": false, "minutes": 0.0,
		"args": {"e": [&"Ent", {}], "to": [&"Ent", {}], "how": [&"Enum", {"of": &"Ops.HOWS"}]},
		"crime_if": {&"no_access": "trespass"}, "faults": [&"out_of_reach", &"too_big", &"container_full", &"no_access", &"would_contain_itself"]},
	&"own": {"family": &"matter", "body": false, "minutes": 0.0,
		"args": {"e": [&"Ent", {}], "to": [&"Ent", {}]},
		"crime_if": {&"no_consent": "theft"}, "faults": [&"no_consent", &"out_of_reach"]},
	&"consume": {"family": &"matter", "body": false, "minutes": 2.0,
		"args": {"e": [&"Ent", {}], "n": [&"Int", {"lo": 1, "hi": 100}]},
		"crime_if": {&"not_yours": "theft"}, "faults": [&"not_consumable", &"not_yours", &"cannot_afford"]},
	&"transfer": {"family": &"value", "body": false, "minutes": 0.0,
		"args": {"key": [&"QtyKey", {}], "n": [&"Int", {"lo": 1, "hi": 100000}], "from": [&"Ent", {}], "to": [&"Ent", {}]},
		"crime_if": {&"no_consent": "theft"}, "faults": [&"cannot_afford", &"no_consent"]},
	&"trade": {"family": &"value", "body": false, "minutes": 1.0,
		"args": {"give": [&"Ent", {"list": true, "cash": true}], "get": [&"Ent", {"list": true, "cash": true}], "with": [&"Ent", {"kind": &"person"}]},
		"crime_if": {}, "faults": [&"no_consent", &"cannot_afford", &"out_of_reach"]},
	&"relate": {"family": &"social", "body": false, "minutes": 0.0,
		"args": {"a": [&"Ent", {}], "kind": [&"Enum", {"of": &"Ontology.EDGES"}], "b": [&"Ent", {}], "delta": [&"Int", {"lo": -100, "hi": 100}]},
		"crime_if": {}, "faults": [&"not_your_mind"]},
	&"claim": {"family": &"social", "body": false, "minutes": 0.0,
		"args": {"s": [&"Ent", {}], "p": [&"Enum", {"of": &"Ontology.CLAIMS"}], "o": [&"Ent", {"opt": true}]},
		"crime_if": {}, "faults": []},
	&"inform": {"family": &"social", "body": false, "minutes": 1.0,
		"args": {"who": [&"Ent", {"kind": &"person"}], "info": [&"Ent", {"kind": &"info"}], "via": [&"Ent", {"opt": true, "tags": [&"readable"]}]},
		"crime_if": {}, "faults": [&"out_of_reach", &"unknown_info"]},
	&"ask": {"family": &"social", "body": false, "minutes": 1.0,
		"args": {"who": [&"Ent", {"kind": &"person"}], "what": [&"Call", {}]},
		"crime_if": {}, "faults": [&"out_of_reach", &"no_consent"]},
	&"say": {"family": &"social", "body": false, "minutes": 0.0,
		"args": {"line": [&"Text", {"max": 200}]},
		"crime_if": {}, "faults": []},
	&"commit": {"family": &"time", "body": false, "minutes": 0.0,
		"args": {"parties": [&"Ent", {"list": true}], "pred": [&"Pred", {}], "window": [&"Int", {"list": true, "lo": 0, "hi": 10080}],
			"kept": [&"Call", {}], "broken": [&"Call", {}], "open": [&"Int", {"opt": true, "lo": 0, "hi": 1}], "reward": [&"Text", {"opt": true, "max": 80}]},
		"crime_if": {}, "faults": [&"no_consent", &"unbounded_watch"]},
	&"goal": {"family": &"time", "body": false, "minutes": 0.0,
		"args": {"who": [&"Ent", {"kind": &"person"}], "call": [&"Call", {}], "until": [&"Pred", {}]},
		"crime_if": {}, "faults": [&"no_consent"]},
	&"start": {"family": &"time", "body": false, "minutes": 0.0,
		"args": {"proc": [&"Enum", {"of": &"Processes.ROWS"}], "subject": [&"Ent", {}], "params": [&"Value", {"opt": true}]},
		"crime_if": {}, "faults": [&"guard_failed", &"already_running"]},
	&"stop": {"family": &"time", "body": false, "minutes": 0.0,
		"args": {"proc_ent": [&"Ent", {"kind": &"process"}]},
		"crime_if": {}, "faults": [&"not_yours"]},
	&"wait": {"family": &"time", "body": false, "minutes": 0.0,
		"args": {"until": [&"Pred", {}], "max_minutes": [&"Int", {"lo": 1, "hi": 10080}]},
		"crime_if": {}, "faults": [&"waited_out"]},
	&"go": {"family": &"body", "body": true, "minutes": 0.0,
		"args": {"to": [&"Ent", {}]},
		"crime_if": {&"no_access": "trespass"}, "faults": [&"no_route", &"no_access"]},
	&"act": {"family": &"body", "body": true, "minutes": 0.0,
		"args": {"verb": [&"Enum", {"of": &"Verbs.ROWS"}], "target": [&"Ent", {}], "held": [&"Ent", {"opt": true}],
			"tags": [&"Tag", {"opt": true, "list": true}], "text": [&"Text", {"opt": true, "max": 200}]},
		"crime_if": {}, "faults": [&"out_of_reach", &"verb_unavailable"]},
	&"require": {"family": &"control", "body": false, "minutes": 0.0,
		"args": {"pred": [&"Pred", {}], "else": [&"Text", {"opt": true, "max": 120}]},
		"crime_if": {}, "faults": [&"unmet"]},
}


## Steps in one program: model-composed and authored.
const MAX_COMPOSED := 8
const MAX_AUTHORED := 24

## Deed verbs: `act` with one of these needs no Verbs row. It records a DEED
## delta carrying the step's tags, which reaction rules key on (G5).
const DEEDS := [&"perform", &"craft", &"give", &"take", &"hurt", &"help", &"ask", &"tell", &"move", &"destroy", &"use", &"wait"]

## Ops whose effect mints an entity.
const MINTS := {&"make": true, &"claim": true, &"commit": true, &"start": true}

## Reach for hands, voice and arrival, in meters.
const REACH := 3.0
const TALK := 4.0
const ARRIVE := 2.0
## A container holds at most this many things.
const CAPACITY := 12
## Origins whose runs may write `rule` fields and commit or set goals for
## others: reaction and world rules.
const RULE_ORIGINS := [&"reaction", &"process", &"commitment", &"story"]


## The closed values an Enum arg may take.
static func vocab(of: StringName) -> Array:
	match of:
		&"Ontology.CLAIMS": return Ontology.CLAIMS
		&"Ontology.EDGES": return Ontology.EDGES
		&"Ontology.COMPONENTS": return Ontology.COMPONENTS.keys()
		&"Ops.HOWS": return HOWS
		&"Verbs.ROWS": return Verbs.ROWS.map(func(r): return StringName(r["id"])) + DEEDS
		&"Processes.ROWS": return Processes.ROWS.keys()
	return []


## Tags a program may put on a thing: everything after the verb-prop block.
static func describable(tag: StringName) -> bool:
	return Ontology.TAGS.find(tag) >= Ontology.TAGS.find(&"readable")


## Whether `step` may happen now in `view`, including writer-class checks. null = ok.
static func check(step: IR.Step, actor: int, slots: Dictionary, view: Store) -> IR.Fault:
	var a := step.args
	match step.op:
		&"make":
			var cat: StringName = a["cat"]
			for t in a.get("tags", []):
				if not describable(t) and t not in Ontology.CATEGORIES[cat]["tags"]:
					return IR.fault(&"bad_tag", {"cat": String(cat), "tag": String(t)})
			var at := arg(step, "at", actor, slots)
			if a.has("at") and not reach(view, actor, at):
				return IR.fault(&"out_of_reach", {"who": actor, "what": at})
			for input in Ontology.CATEGORIES[cat]["inputs"]:
				var n: int = Ontology.CATEGORIES[cat]["inputs"][input]
				if input in QTY_KEYS:
					var payer := _payer(step, actor, slots)
					if view.qty(payer, input) < n:
						return IR.fault(&"cannot_afford", {"need": n, "have": view.qty(payer, input), "who": payer})
				elif _source(view, step, actor, slots, input, n) < 0:
					var f := IR.fault(&"missing_input", {"what": String(a["name"]), "input": String(input)})
					f.remedy = remedy(f, actor, view)
					return f
		&"set":
			var e := arg(step, "e", actor, slots)
			var comp: StringName = a["comp"]
			var field := String(a["field"])
			var spec: Array = Ontology.COMPONENTS[comp]["fields"].get(field, [])
			if comp == &"tags":
				spec = [TYPE_BOOL, "describe"] if StringName(field) in Ontology.TAGS and describable(StringName(field)) else []
			if spec.is_empty() or view.kind_of(e) not in Ontology.COMPONENTS[comp]["on"]:
				return IR.fault(&"wrong_type", {"field": field, "what": e, "value": str(a["value"])})
			var w: String = spec[1]
			if not (w == "describe" or (w == "rule" and slots.get(&"$origin", &"") in RULE_ORIGINS)):
				return IR.fault(&"wrong_writer", {"field": field, "what": e})
			if not _mine(view, actor, e):
				return IR.fault(&"not_yours", {"what": e})
			if coerce(value_of(a["value"], actor, slots), spec[0], Ontology.COMPONENTS[comp].get("max", 600)) == null:
				return IR.fault(&"wrong_type", {"field": field, "what": e, "value": str(a["value"])})
		&"tag":
			var e := arg(step, "e", actor, slots)
			if not describable(a["tag"]):
				return IR.fault(&"bad_tag", {"cat": String(view.get_c(e, &"cat").get("is", view.kind_of(e))), "tag": String(a["tag"])})
			if not _mine(view, actor, e):
				return IR.fault(&"not_yours", {"what": e})
		&"move":
			var e := arg(step, "e", actor, slots)
			var to := arg(step, "to", actor, slots)
			if e == to or view.within(to, e):
				return IR.fault(&"would_contain_itself", {"what": e})
			if not reach(view, actor, e) or not reach(view, actor, to):
				return IR.fault(&"out_of_reach", {"who": actor, "what": e})
			if a["how"] == &"under_door" and not view.tagged(e, &"flat"):
				return IR.fault(&"too_big", {"what": e, "how": "under the door of", "to": to})
			if view.kind_of(to) not in [&"place", &"person"] and view.contents(to).size() >= CAPACITY:
				return IR.fault(&"container_full", {"to": to})
			if a["how"] in [&"placed", &"inside"] and view.kind_of(to) == &"place" and not _admits(view, actor, to):
				return IR.fault(&"no_access", {"to": to, "who": actor})
		&"own":
			var e := arg(step, "e", actor, slots)
			var by: int = view.get_c(e, &"owner").get("by", -1)
			if not reach(view, actor, e):
				return IR.fault(&"out_of_reach", {"who": actor, "what": e})
			if by >= 0 and by != actor and actor != Store.WORLD:
				return IR.fault(&"no_consent", {"who": by})
		&"consume":
			var e := arg(step, "e", actor, slots)
			if not (view.tagged(e, &"edible") or view.tagged(e, &"drinkable") or view.tagged(e, &"medical")):
				return IR.fault(&"not_consumable", {"what": e})
			if not _mine(view, actor, e):
				return IR.fault(&"not_yours", {"what": e})
			if _units(view, e) < int(a["n"]):
				return IR.fault(&"cannot_afford", {"need": int(a["n"]), "have": _units(view, e), "who": actor})
		&"transfer":
			var from := arg(step, "from", actor, slots)
			if view.qty(from, a["key"]) < int(a["n"]):
				return IR.fault(&"cannot_afford", {"need": int(a["n"]), "have": view.qty(from, a["key"]), "who": from})
			if from != actor and actor != Store.WORLD:
				return IR.fault(&"no_consent", {"who": from})
		&"trade":
			var with := arg(step, "with", actor, slots)
			if view.distance(actor, with) > TALK:
				return IR.fault(&"out_of_reach", {"who": actor, "what": with})
			var pay := 0
			var price := 0
			for item in a["give"]:
				if item is int:
					pay += item
				elif view.get_c(ent(item, actor, slots), &"owner").get("by", -1) != actor:
					return IR.fault(&"no_consent", {"who": with})
			for item in a["get"]:
				if item is int:
					price += item
					continue
				var e := ent(item, actor, slots)
				if not (view.has_c(e, &"offer") and _sold_by(view, e) == with):
					return IR.fault(&"no_consent", {"who": with})
				price += int(view.get_c(e, &"offer").get("price", 0))
			if view.qty(actor, &"cash") < pay:
				return IR.fault(&"cannot_afford", {"need": pay, "have": view.qty(actor, &"cash"), "who": actor})
			if pay < price:
				return IR.fault(&"no_consent", {"who": with})
		&"relate":
			if arg(step, "a", actor, slots) != actor and actor != Store.WORLD:
				return IR.fault(&"not_your_mind", {"who": arg(step, "a", actor, slots)})
		&"inform":
			var who := arg(step, "who", actor, slots)
			var info := arg(step, "info", actor, slots)
			if actor != Store.WORLD and not view.knows(actor, info) and not (a.has("via") and who == actor):
				return IR.fault(&"unknown_info", {"who": actor})
			if a.has("via"):
				var via := arg(step, "via", actor, slots)
				var room: int = view.get_c(via, &"at").get("in", -1)
				if not (view.within(who, room) or view.distance(who, via) <= REACH or view.within(via, who)):
					return IR.fault(&"out_of_reach", {"who": who, "what": via})
			elif who != actor and view.distance(actor, who) > TALK:
				return IR.fault(&"out_of_reach", {"who": actor, "what": who})
		&"ask":
			# Consent.decide lands with track M in Phase 3; until then nobody agrees.
			return IR.fault(&"no_consent", {"who": arg(step, "who", actor, slots)})
		&"commit":
			var pred: Pred = a["pred"]
			if pred.watch_keys(slots).is_empty() and not pred.clock:
				return IR.fault(&"unbounded_watch", {})
			for p in a["parties"]:
				var party := ent(p, actor, slots)
				if party != actor and actor != Store.WORLD and slots.get(&"$origin", &"") not in RULE_ORIGINS:
					return IR.fault(&"no_consent", {"who": party})
		&"goal":
			var who := arg(step, "who", actor, slots)
			if who != actor and actor != Store.WORLD and slots.get(&"$origin", &"") not in RULE_ORIGINS:
				return IR.fault(&"no_consent", {"who": who})
		&"start":
			var subject := arg(step, "subject", actor, slots)
			for e in view.with_c(&"proc"):
				var row: Dictionary = view.get_c(e, &"proc")
				if row.get("row") == a["proc"] and row.get("subject") == subject and row.get("on", false):
					return IR.fault(&"already_running", {"proc": String(a["proc"]), "subject": subject})
		&"stop":
			if not view.has_c(arg(step, "proc_ent", actor, slots), &"proc"):
				return IR.fault(&"not_yours", {"what": arg(step, "proc_ent", actor, slots)})
		&"go":
			if not view.pos_of(arg(step, "to", actor, slots)).is_finite():
				return IR.fault(&"no_route", {"to": arg(step, "to", actor, slots)})
		&"act":
			var target := arg(step, "target", actor, slots)
			if target != actor and not view.pos_of(target).is_finite():
				return IR.fault(&"out_of_reach", {"who": actor, "what": target})
		&"require":
			var pred: Pred = a["pred"]
			if not pred.eval(view, slots):
				return IR.fault(&"unmet", {"why": a.get("else", "That isn't possible right now.")})
	return null


## The deltas `step` would apply, each carrying `stamp`.
static func effect(step: IR.Step, actor: int, slots: Dictionary, view: Store, stamp: int) -> Array[IR.Delta]:
	var a := step.args
	var out: Array[IR.Delta] = []
	var here := _cell(view, actor)
	var origin := Store.made(stamp) if MINTS.has(step.op) else ""
	match step.op:
		&"make":
			var cat: StringName = a["cat"]
			var row: Dictionary = Ontology.CATEGORIES[cat]
			var tags := {}
			for t in row["tags"] + a.get("tags", []):
				tags[StringName(t)] = true
			var at := arg(step, "at", actor, slots)
			var comps := {
				&"name": {"text": String(a["name"]), "aliases": PackedStringArray()},
				&"cat": {"is": cat},
				&"tags": tags,
				&"at": {"in": at if a.has("at") else actor, "how": &"placed" if a.has("at") else &"held"},
				&"owner": {"by": actor},
				&"qty": {"cash": 0, "units": int(a.get("qty", 1))},
			}
			if tags.has(&"readable") or a.has("text"):
				comps[&"text"] = {"body": String(a.get("text", "")), "carries": -1}
			out.append(_d(IR.Delta.Kind.MINT, view._next_eid, &"", null, {"kind": &"object", "origin": origin, "comps": comps}, actor, here))
			for input in row["inputs"]:
				var n: int = row["inputs"][input]
				if input in QTY_KEYS:
					out.append_array(_move_qty(view, input, n, _payer(step, actor, slots), Store.WORLD, actor, here))
				else:
					out.append_array(_use_up(view, _source(view, step, actor, slots, input, n), n, actor, here))
		&"set":
			var e := arg(step, "e", actor, slots)
			var comp: StringName = a["comp"]
			var type: int = TYPE_BOOL if comp == &"tags" else Ontology.COMPONENTS[comp]["fields"][String(a["field"])][0]
			var before := view.get_c(e, comp)
			var after := before.duplicate()
			var key: Variant = StringName(a["field"]) if comp == &"tags" else String(a["field"])
			after[key] = coerce(value_of(a["value"], actor, slots), type, Ontology.COMPONENTS[comp].get("max", 600))
			out.append(_d(IR.Delta.Kind.SET, e, comp, before, after, actor, here))
		&"tag":
			var e := arg(step, "e", actor, slots)
			var before := view.get_c(e, &"tags")
			var after := before.duplicate()
			if int(a["on"]) == 1:
				after[StringName(a["tag"])] = true
			else:
				after.erase(StringName(a["tag"]))
			out.append(_d(IR.Delta.Kind.SET, e, &"tags", before, after, actor, here))
		&"move":
			var e := arg(step, "e", actor, slots)
			var to := arg(step, "to", actor, slots)
			out.append(_d(IR.Delta.Kind.MOVE, e, &"at", view.get_c(e, &"at"), {"in": to, "how": StringName(a["how"])}, actor, _cell(view, to, here)))
		&"own":
			var e := arg(step, "e", actor, slots)
			out.append(_d(IR.Delta.Kind.OWN, e, &"owner", view.get_c(e, &"owner"), {"by": arg(step, "to", actor, slots)}, actor, here))
		&"consume":
			out.append_array(_use_up(view, arg(step, "e", actor, slots), int(a["n"]), actor, here))
		&"transfer":
			out.append_array(_move_qty(view, a["key"], int(a["n"]), arg(step, "from", actor, slots), arg(step, "to", actor, slots), actor, here))
		&"trade":
			var with := arg(step, "with", actor, slots)
			var pay := 0
			var paid := 0
			for item in a["give"]:
				if item is int:
					pay += item
				else:
					out.append_array(_hand_over(view, ent(item, actor, slots), with, actor, here))
			for item in a["get"]:
				if item is int:
					paid += item
				else:
					out.append_array(_hand_over(view, ent(item, actor, slots), actor, actor, here))
			if pay > 0:
				out.append_array(_move_qty(view, &"cash", pay, actor, with, actor, here))
			if paid > 0:
				out.append_array(_move_qty(view, &"cash", paid, with, actor, actor, here))
		&"relate":
			var x := arg(step, "a", actor, slots)
			var y := arg(step, "b", actor, slots)
			var kind: StringName = a["kind"]
			var w := clampf(view.rel(x, kind, y) + float(a["delta"]), -100.0, 100.0)
			out.append(_d(IR.Delta.Kind.EDGE, x, kind, {"b": y, "w": view.rel(x, kind, y)}, {"b": y, "w": w}, actor, here))
		&"claim":
			var s := arg(step, "s", actor, slots)
			var o := arg(step, "o", actor, slots) if a.has("o") else -1
			var p: StringName = a["p"]
			var e := view._next_eid
			var words := "%s %s%s" % [view.label(s), String(p).replace("_", " "), (" " + view.label(o)) if o >= 0 else ""]
			out.append(_d(IR.Delta.Kind.MINT, e, &"", null, {"kind": &"info", "origin": origin, "comps": {
				&"name": {"text": words, "aliases": PackedStringArray()},
				&"claim": {"s": s, "p": p, "o": o, "true": truth(view, s, p, o, actor), "origin": actor}}}, actor, here))
			if actor != Store.WORLD:
				out.append(_d(IR.Delta.Kind.KNOW, actor, &"knows", null, {"info": e, "conf": 1.0, "src": actor, "since": view.now_min()}, actor, here))
		&"inform":
			var who := arg(step, "who", actor, slots)
			var info := arg(step, "info", actor, slots)
			var src := actor
			if step.args.has("via") and who == actor:
				src = int(view.get_c(info, &"claim").get("origin", actor))
			var conf := belief(view, who, src, info)
			if not view.knows(who, info) or conf > view.rel(who, &"knows", info):
				out.append(_d(IR.Delta.Kind.KNOW, who, &"knows", view.rel(who, &"knows", info), {"info": info, "conf": conf, "src": src, "since": view.now_min()}, actor, here))
		&"say":
			out.append(_d(IR.Delta.Kind.SAID, actor, &"", null, {"line": String(a["line"])}, actor, here))
		&"commit":
			var pred: Pred = a["pred"]
			var parties := PackedInt64Array()
			for p in a["parties"]:
				parties.append(ent(p, actor, slots))
			var now := view.now_min()
			var win: Array = a["window"]
			out.append(_d(IR.Delta.Kind.MINT, view._next_eid, &"", null, {"kind": &"commitment", "origin": origin, "comps": {
				&"name": {"text": String(a.get("reward", "a promise")), "aliases": PackedStringArray()},
				&"terms": {"parties": parties, "open": int(a.get("open", 0)) == 1, "pred": pred.bound(actor, slots),
					"window": Vector2(now + float(win[0]), now + float(win[-1])),
					"kept": bind_call(a["kept"], actor, slots).to_dict(), "broken": bind_call(a["broken"], actor, slots).to_dict(),
					"reward": String(a.get("reward", "")), "state": &"open", "acc": 0.0}}}, actor, here))
		&"goal":
			var who := arg(step, "who", actor, slots)
			var before := view.get_c(who, &"mind")
			var after := before.duplicate()
			after["goal_run"] = int(slots.get(&"$next_run", -1))
			out.append(_d(IR.Delta.Kind.SET, who, &"mind", before, after, actor, here))
		&"start":
			out.append(_d(IR.Delta.Kind.MINT, view._next_eid, &"", null, {"kind": &"process", "origin": origin, "comps": {
				&"name": {"text": String(a["proc"]), "aliases": PackedStringArray()},
				&"proc": {"row": StringName(a["proc"]), "subject": arg(step, "subject", actor, slots), "next_at": view.now_min(), "on": true}}}, actor, here))
		&"stop":
			var e := arg(step, "proc_ent", actor, slots)
			var after := view.get_c(e, &"proc").duplicate()
			after["on"] = false
			out.append(_d(IR.Delta.Kind.SET, e, &"proc", view.get_c(e, &"proc"), after, actor, here))
		&"act":
			if StringName(a["verb"]) in DEEDS:
				out.append(_d(IR.Delta.Kind.DEED, actor, &"", null, {"verb": StringName(a["verb"]), "target": arg(step, "target", actor, slots),
					"tags": PackedStringArray(a.get("tags", [])), "text": String(a.get("text", ""))}, actor, here))
	return out


## What an Ent arg names: an eid, or -1 when the arg is absent or unbound.
static func arg(step: IR.Step, name: String, actor: int, slots: Dictionary) -> int:
	return ent(step.args.get(name), actor, slots)


static func ent(v: Variant, actor: int, slots: Dictionary) -> int:
	if v is IR.ArgRef:
		match v.kind:
			IR.ArgRef.Kind.EID: return v.eid
			IR.ArgRef.Kind.SELF: return actor
			IR.ArgRef.Kind.SLOT: return slots.get(v.name, -1)
			IR.ArgRef.Kind.PARAM: return slots.get(StringName("?" + v.name), -1)
	return -1


static func value_of(v: Variant, actor: int, slots: Dictionary) -> Variant:
	return ent(v, actor, slots) if v is IR.ArgRef else v


## v as a field of `type`, or null when it can't be one.
static func coerce(v: Variant, type: int, max_len: int) -> Variant:
	match type:
		TYPE_INT:
			return int(v) if (v is int or (v is float and v == floorf(v))) else null
		TYPE_FLOAT:
			return float(v) if (v is int or v is float) else null
		TYPE_BOOL:
			return v if v is bool else ((v != 0) if v is int else null)
		TYPE_STRING:
			return String(v) if (v is String or v is StringName) and String(v).length() <= max_len else null
		TYPE_STRING_NAME:
			return StringName(v) if v is String or v is StringName else null
		TYPE_VECTOR2:
			if v is Vector2:
				return v
			return Vector2(v[0], v[1]) if v is Array and v.size() == 2 else null
		TYPE_PACKED_STRING_ARRAY:
			return PackedStringArray(v) if v is Array or v is PackedStringArray else null
	return null


## Hands, voice or doorstep: whether actor can touch e from where it stands.
static func reach(view: Store, actor: int, e: int) -> bool:
	if actor == Store.WORLD or e == actor or e < 0:
		return true
	if view.within(e, actor) or view.distance(actor, e) <= REACH:
		return true
	if view.kind_of(e) == &"place":
		var door: int = view.get_c(e, &"place").get("door", -1)
		return view.within(actor, e) or (door >= 0 and view.distance(actor, door) <= REACH)
	var c: int = view.get_c(e, &"at").get("in", -1)
	return c >= 0 and view.kind_of(c) == &"place" and view.within(actor, c)


## How firmly `who` believes `info` when `src` tells them: trust in the
## source, times how plausible the claim is, times the source's own belief (G2).
static func belief(view: Store, who: int, src: int, info: int) -> float:
	if who == src:
		return maxf(view.rel(who, &"knows", info), 1.0)
	var trust := clampf(0.5 + view.rel(who, &"regard", src) / 200.0, 0.1, 1.0)
	var plausible := 1.0 if view.get_c(info, &"claim").get("true", false) else 0.7
	var src_conf := 1.0 if src == Store.WORLD or not view.knows(src, info) else view.rel(src, &"knows", info)
	return snappedf(trust * plausible * src_conf, 0.001)


## The engine, never the model, says whether a claim holds.
static func truth(view: Store, s: int, p: StringName, o: int, sayer: int) -> bool:
	match p:
		&"closing", &"closed":
			return view.get_c(s, &"place").get("status", &"open") == p
		&"open":
			return view.get_c(s, &"place").get("status", &"open") == &"open"
		&"loves", &"likes", &"hates":
			if s == sayer:
				return true
			var w := view.rel(s, &"regard", o)
			return w >= 60.0 if p == &"loves" else (w >= 20.0 if p == &"likes" else w <= -40.0)
		&"rich":
			return view.qty(s, &"cash") >= 500
		&"broke":
			return view.qty(s, &"cash") <= 5
		&"dead", &"alive":
			return view.state_of(s) == p
		&"owes":
			for c in view.with_c(&"terms"):
				var t: Dictionary = view.get_c(c, &"terms")
				if t.get("state") == &"open" and s in t.get("parties", []) and (o < 0 or o in t.get("parties", [])):
					return true
			return false
		&"works_at":
			return view.rel(o, &"employs", s) > 0.0
		&"member_of":
			return view.rel(s, &"member", o) > 0.0
		&"lives_at":
			return view.home_of(s) == o
		&"friend_of":
			return view.rel(s, &"close", o) > 0.0
		&"rival_of":
			return view.rel(s, &"rival", o) > 0.0
	return false


## The one-level repair Faults.DEFS names for f, or null: the nearest seller
## of a thing in the missing category, and the macro that buys it.
static func remedy(f: IR.Fault, actor: int, view: Store) -> IR.MacroCall:
	var r: Dictionary = Faults.DEFS[f.code]["remedy"]
	if r.is_empty():
		return null
	var want := StringName(f.detail.get(r["offers"], ""))
	var best := -1
	var best_d := INF
	for e in view.with_c(&"offer"):
		var item: int = view.get_c(e, &"offer").get("what", e)
		var seller := _sold_by(view, item)
		if not view.cat_is(item, want) or seller < 0 or seller == actor or view.state_of(item) == &"retired":
			continue
		var d := view.distance(actor, seller)
		if d < best_d or (d == best_d and item < best):
			best = item
			best_d = d
	if best < 0:
		return null
	return IR.call_of(r["macro"], {"seller": _sold_by(view, best), "item": best, "price": int(view.get_c(best, &"offer").get("price", 0))})


## The person who sells an offered thing: its owner, or the owner's keeper
## when a place or group owns it.
static func _sold_by(view: Store, item: int) -> int:
	var by: int = view.get_c(item, &"owner").get("by", -1)
	if by >= 0 and view.kind_of(by) != &"person":
		var keeper: int = view.get_c(by, &"owner").get("by", -1)
		return keeper if keeper >= 0 and view.kind_of(keeper) == &"person" else -1
	return by


## A call with "#slot" and "$self" args replaced by the eids they name now.
static func bind_call(c: IR.MacroCall, actor: int, slots: Dictionary) -> IR.MacroCall:
	var args := {}
	for k in c.args:
		var v: Variant = c.args[k]
		if (v is String or v is StringName) and (String(v).begins_with("#") or String(v) == "$self"):
			v = actor if String(v) == "$self" else slots.get(StringName(String(v).substr(1)), -1)
		args[k] = value_of(v, actor, slots)
	return IR.call_of(c.id, args)


static func _cell(view: Store, e: int, fallback := Vector2i.ZERO) -> Vector2i:
	var p := view.pos_of(e)
	return Store.cell_of(p) if p.is_finite() else fallback


static func _payer(step: IR.Step, actor: int, slots: Dictionary) -> int:
	return arg(step, "from", actor, slots) if step.args.has("from") else actor


## A held (or `from`) thing of category `input` with at least n units, or -1.
static func _source(view: Store, step: IR.Step, actor: int, slots: Dictionary, input: StringName, n: int) -> int:
	if step.args.has("from"):
		var f := arg(step, "from", actor, slots)
		return f if view.cat_is(f, input) and _units(view, f) >= n and view.state_of(f) != &"retired" else -1
	for e in view.contents(actor):
		if view.cat_is(e, input) and _units(view, e) >= n and view.state_of(e) != &"retired" and not _written(view, e):
			return e
	return -1


## A thing with writing on it (a letter) is not blank stock to make from.
static func _written(view: Store, e: int) -> bool:
	return view.get_c(e, &"text").get("body", "") != "" or view.get_c(e, &"text").get("carries", -1) >= 0


static func _units(view: Store, e: int) -> int:
	return int(view.get_c(e, &"qty").get("units", 1)) if view.has_c(e, &"qty") else 1


static func _mine(view: Store, actor: int, e: int) -> bool:
	if actor == Store.WORLD or e == actor:
		return true
	var by: int = view.get_c(e, &"owner").get("by", -1)
	return by == actor or by == -1


static func _admits(view: Store, actor: int, place: int) -> bool:
	return view.get_c(place, &"place").get("public", false) or view.get_c(place, &"owner").get("by", -1) == actor or view.within(actor, place)


static func _use_up(view: Store, e: int, n: int, actor: int, cell: Vector2i) -> Array[IR.Delta]:
	var before := view.get_c(e, &"qty")
	var after := {"cash": int(before.get("cash", 0)), "units": _units(view, e) - n}
	var out: Array[IR.Delta] = [_d(IR.Delta.Kind.QTY, e, &"qty", before, after, actor, cell)]
	if after["units"] <= 0:
		out.append(_d(IR.Delta.Kind.RETIRE, e, &"at", view.get_c(e, &"at"), null, actor, cell))
	return out


static func _move_qty(view: Store, key: StringName, n: int, from: int, to: int, actor: int, cell: Vector2i) -> Array[IR.Delta]:
	var out: Array[IR.Delta] = []
	if from == to:
		return out
	for side in [[from, -n], [to, n]]:
		var before := view.get_c(side[0], &"qty")
		var after := {"cash": int(before.get("cash", 0)), "units": int(before.get("units", 0))}
		after[String(key)] += side[1]
		out.append(_d(IR.Delta.Kind.QTY, side[0], &"qty", before, after, actor, cell))
	return out


static func _hand_over(view: Store, e: int, to: int, actor: int, cell: Vector2i) -> Array[IR.Delta]:
	var out: Array[IR.Delta] = [
		_d(IR.Delta.Kind.OWN, e, &"owner", view.get_c(e, &"owner"), {"by": to}, actor, cell),
		_d(IR.Delta.Kind.MOVE, e, &"at", view.get_c(e, &"at"), {"in": to, "how": &"held"}, actor, cell),
	]
	if view.has_c(e, &"offer"):
		out.append(_d(IR.Delta.Kind.SET, e, &"offer", view.get_c(e, &"offer"), null, actor, cell))
	return out


static func _d(kind: IR.Delta.Kind, e: int, comp: StringName, before: Variant, after: Variant, by: int, cell: Vector2i) -> IR.Delta:
	var d := IR.Delta.new()
	d.kind = kind
	d.e = e
	d.comp = comp
	d.before = before
	d.after = after
	d.by = by
	d.cell = cell
	d.touch = Store.key_of(e, comp if comp != &"" else &"name")
	return d
