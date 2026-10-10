class_name Reactions
## Reaction and world rules keyed by delta. Rows only; every rule submits a
## program through Interp, so the single writer holds.
##
## Rule    := {id, scope: "mind" | "world", on: Trigger, when: Pred, do: Do, w: float, cooldown_h?: float}
## Trigger := {delta: IR.Delta.Kind name, comp?, cat_is?, tag?, claim?}
## Do      := {macro, args} | [Step] (1 to 3 steps, no go or act)
## Bindings: $self (the perceiving mind, "mind" scope only), ?subject (delta.e),
##           ?other (delta.by), ?info, ?place, plus ?valence and ?source (below)
##
## "mind" rules run for each mind whose Senses perceived the delta; "world"
## rules run once per delta. Categories match up the Ontology parent chain.
##
## Per delta kind: ?info is the info a KNOW delta is about, or the info a
## readable thing carries (text.carries); ?place is the container a MOVE put
## ?subject in. ?valence is how the tags on ?subject (a MOVE, or a DEED's own
## tags) or the claim (a KNOW) read, times REGARD_STEP. ?source is who started
## the story a KNOW is about, walking back the knows edges' src. A rule whose `when` or `do` names a binding
## that the delta does not bind never fires.

## A perceived delta at or above this salience with no matching rule queues a
## REACT task when the backend allows, else the default appraisal for its tags.
const NOVEL_AT := 0.7

## Tag -> how it reads to the one it is aimed at. Unlisted tags read 0.
const VALENCE := {
	&"romantic": 1.0, &"sincere": 0.5, &"kind": 1.0, &"generous": 1.0, &"polite": 0.5, &"funny": 0.5,
	&"impressive": 0.5, &"skillful": 0.5, &"brave": 0.5,
	&"angry": -1.0, &"rude": -1.0, &"cruel": -1.0, &"threatening": -1.5, &"scary": -0.5, &"embarrassing": -0.5,
}
const REGARD_STEP := 10.0
## Claim predicate -> how hearing it about its subject reads. Agendas' belief
## term reads the same table.
const CLAIM_VALENCE := {
	&"closing": -1.0, &"closed": -1.0, &"dirty": -1.0, &"haunted": -0.5, &"robbed": -0.5, &"dangerous": -1.0,
	&"stole": -1.5, &"cheating": -1.0, &"lying": -1.0, &"guilty": -1.0, &"wanted": -1.0, &"broke": -0.5,
	&"innocent": 0.5, &"open": 0.5, &"hiring": 0.5, &"promoted": 0.5, &"engaged": 0.5,
}

const RULES := [
	# A readable thing turns up in a mind's own home: it reads it, and warms or
	# cools to the author by what the words were like.
	{"id": &"read_it", "scope": "mind", "on": {"delta": &"MOVE", "comp": &"at", "tag": &"readable"},
		"when": {"all": [{"not": {"knows": ["$self", "?info"]}},
			{"any": [{"rel": ["$self", "member", "?place", ">", 0]}, {"is": ["?place", "owner.by", "==", "$self"]}]}]},
		"do": [{"op": &"inform", "who": "$self", "info": "?info", "via": "?subject"},
			{"op": &"relate", "a": "$self", "kind": &"regard", "b": "?info.s", "delta": "?valence"}],
		"w": 1.0},
	# Being told someone loves you, by someone you already like, brings you closer.
	{"id": &"romantic_overture", "scope": "mind", "on": {"delta": &"KNOW", "claim": &"loves"},
		"when": {"all": [{"is": ["?info", "claim.o", "==", "$self"]}, {"rel": ["$self", "regard", "?info.s", ">", 0]}]},
		"do": [{"op": &"relate", "a": "$self", "kind": &"close", "b": "?info.s", "delta": 10}],
		"w": 1.0},
	# Hearing something about a person shades how you regard them.
	{"id": &"hear_claim", "scope": "mind", "on": {"delta": &"KNOW"},
		"when": {"all": [{"state": ["?info.s", "alive"]}, {"not": {"is": ["?info", "claim.s", "==", "$self"]}}]},
		"do": [{"op": &"relate", "a": "$self", "kind": &"regard", "b": "?info.s", "delta": "?valence"}],
		"w": 0.5},
	# An owner who hears their place is closing denies it and holds it against
	# whoever started the story, found by walking back who told whom.
	{"id": &"deny_and_trace", "scope": "mind", "on": {"delta": &"KNOW", "claim": &"closing"},
		"when": {"is": ["?info.s", "owner.by", "==", "$self"]},
		"do": [{"op": &"relate", "a": "$self", "kind": &"regard", "b": "?source", "delta": -30},
			{"op": &"say", "line": "Closing? Who's telling people that?"}],
		"w": 2.0},
	# The default appraisal of a deed: how its tags read, in full to the one it
	# was aimed at and by half to anyone who saw it.
	{"id": &"appraise_deed", "scope": "mind", "on": {"delta": &"DEED"},
		"when": {"state": ["?other", "alive"]},
		"do": [{"op": &"relate", "a": "$self", "kind": &"regard", "b": "?other", "delta": "?valence"}],
		"w": 0.1},
]

static var _index: Dictionary = {}     ## Delta.Kind -> [rule]
static var _preds: Dictionary = {}     ## rule id -> parsed `when`


## The highest-w enabled rule for this delta, ties by row order, or {}.
## mind is Store.WORLD for world rules.
static func choose(mind: int, delta: IR.Delta, view: Store) -> Dictionary:
	var slots := bindings(mind, delta, view)
	var best := {}
	for rule in _rules_for(delta.kind):
		if (rule["scope"] == "world") != (mind == Store.WORLD):
			continue
		if not _triggers(rule["on"], delta, slots, view):
			continue
		if rule.has("when") and not _when(rule, slots, view):
			continue
		if best.is_empty() or rule["w"] > best["w"]:
			best = rule
	return best


## Slots a rule's Pred and steps read: StringName -> eid or number.
static func bindings(mind: int, delta: IR.Delta, view: Store) -> Dictionary:
	var s := {&"$self": mind, &"subject": delta.e}
	if delta.by >= 0:
		s[&"other"] = delta.by
	match delta.kind:
		IR.Delta.Kind.KNOW:
			var info := int(delta.after["info"])
			s[&"info"] = info
			var c := view.get_c(info, &"claim")
			s[&"valence"] = roundi(CLAIM_VALENCE.get(c.get("p", &""), 0.0) * float(delta.after.get("conf", 1.0)) * REGARD_STEP)
			var src := source(view, mind, info)
			if src >= 0:
				s[&"source"] = src
		IR.Delta.Kind.MOVE:
			if delta.after is Dictionary and delta.after.has("in"):
				s[&"place"] = int(delta.after["in"])
			var carries: int = view.get_c(delta.e, &"text").get("carries", -1)
			if carries >= 0:
				s[&"info"] = carries
			s[&"valence"] = roundi(valence(view.get_c(delta.e, &"tags").keys()) * REGARD_STEP)
		IR.Delta.Kind.DEED:
			var target: int = delta.after.get("target", -1)
			var aimed := 1.0 if target == mind else 0.5
			s[&"valence"] = roundi(valence(Array(delta.after.get("tags", []))) * REGARD_STEP * aimed)
			if target >= 0:
				s[&"subject"] = target
	return s


## Who started what `mind` knows of `info`: the end of the chain of who told
## whom, or -1.
static func source(view: Store, mind: int, info: int) -> int:
	var at := mind
	var seen := {}
	while not seen.has(at):
		seen[at] = true
		var src: int = view.edge_meta(at, &"knows", info).get("src", -1)
		if src < 0 or src == at:
			return at if at != mind else -1
		at = src
	return at


static func valence(tags: Array) -> float:
	var v := 0.0
	for t in tags:
		v += VALENCE.get(StringName(t), 0.0)
	return v


## The rule's `do` as program JSON with every binding written in as an eid or
## number, ready for IR.Program.parse; {} when it names an unbound slot.
static func program(rule: Dictionary, slots: Dictionary, view: Store) -> Dictionary:
	var steps := []
	for st in rule["do"]:
		var out := {}
		for k in st:
			var v: Variant = _value(st[k], slots, view)
			if v == null:
				return {}
			out[k] = v
		steps.append(out)
	return {"steps": steps}


static func _value(v: Variant, slots: Dictionary, view: Store) -> Variant:
	if not (v is String) or not v.begins_with("?"):
		return v
	var name := StringName(v.substr(1).get_slice(".", 0))
	if not slots.has(name):
		return null
	if not v.contains("."):
		return slots[name]
	var e := Pred.ent(v, view, slots)
	return e if e >= 0 else null


static func _rules_for(kind: IR.Delta.Kind) -> Array:
	if _index.is_empty():
		for k in IR.Delta.Kind.values():
			_index[k] = []
		for rule in RULES:
			_index[IR.Delta.Kind[rule["on"]["delta"]]].append(rule)
	return _index[kind]


static func _triggers(on: Dictionary, delta: IR.Delta, slots: Dictionary, view: Store) -> bool:
	if on.has("comp") and delta.comp != on["comp"]:
		return false
	var subject: int = slots[&"subject"]
	if on.has("cat_is") and not view.cat_is(subject, on["cat_is"]):
		return false
	if on.has("tag") and not view.tagged(subject, on["tag"]):
		return false
	if on.has("claim"):
		if not slots.has(&"info") or view.get_c(slots[&"info"], &"claim").get("p", &"") != on["claim"]:
			return false
	return true


static func _when(rule: Dictionary, slots: Dictionary, view: Store) -> bool:
	if not _names_bound(rule["when"], slots):
		return false
	if not _preds.has(rule["id"]):
		_preds[rule["id"]] = Pred.parse(rule["when"], {})
	var p: Variant = _preds[rule["id"]]
	return p is Pred and p.eval(view, slots)


static func _names_bound(v: Variant, slots: Dictionary) -> bool:
	if v is Dictionary:
		return v.values().all(func(x): return _names_bound(x, slots))
	if v is Array:
		return v.all(func(x): return _names_bound(x, slots))
	if v is String and v.begins_with("?"):
		return slots.has(StringName(v.substr(1).get_slice(".", 0)))
	return true
