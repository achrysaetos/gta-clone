class_name Schema
## Per-request JSON schemas built from Ops.DEFS, Ontology, Macros and a
## SceneCard, so a new row constrains the model with no code change. Every
## value the model can name is an enum the engine built.

## Tags the TAG call may pick: everything after the verb affordances, which
## describe things, not deeds.
static var DEED_TAGS: Array = Ontology.TAGS.slice(Ontology.TAGS.find(&"readable"))


static func route(_card: SceneCard, shortlist: Array[StringName]) -> Dictionary:
	var ids: Array = shortlist.map(func(s): return String(s))
	ids.append("none")
	return _object({"pick": {"type": "string", "enum": ids}})


## One property per bindable param of the macro row. Ent params become enums
## of the card's handles of the right kind; Text, Value, Pred and Call params
## are left out (prose() writes text; the 4B model never writes programs). A
## param no handle can fill is left out too, and the caller sees it unbound.
static func bind(card: SceneCard, row: Dictionary) -> Dictionary:
	var props := {}
	for p in row.get("params", {}):
		var spec: Variant = param(card, row["params"][p])
		if spec != null:
			props[p] = spec
	return _object(props)


static func param(card: SceneCard, arg: Array) -> Variant:
	var t: StringName = arg[0]
	var opts: Dictionary = arg[1]
	var one: Variant = null
	match t:
		&"Ent", &"Place":
			var want: StringName = &"place" if t == &"Place" else opts.get("kind", &"")
			var hs: Array = card.handles.keys().filter(func(h):
				return (want == &"" or card.kinds[h] == want) and opts.get("tags", []).all(func(g): return g in card.tags[h]))
			if opts.get("opt", false):
				hs.append("none")
			if hs.is_empty():
				return null
			one = {"type": "string", "enum": hs}
		&"Tag":
			one = {"type": "string", "enum": DEED_TAGS.map(func(s): return String(s))}
		&"Cat":
			one = {"type": "string", "enum": Ontology.CATEGORIES.keys().map(func(s): return String(s))}
		&"QtyKey":
			one = {"type": "string", "enum": Ops.QTY_KEYS.map(func(s): return String(s))}
		&"Int":
			one = {"type": "integer", "minimum": opts.get("lo", 0), "maximum": opts.get("hi", 1000)}
		&"Enum":
			var vocab := vocabulary(opts["of"])
			if vocab.is_empty():
				return null
			one = {"type": "string", "enum": vocab}
		_:
			return null
	if opts.get("list", false):
		return {"type": "array", "items": one, "minItems": 1, "maxItems": 3}
	return one


## The values an Enum arg's `of` names (Ops.ENUMS).
static func vocabulary(of: StringName) -> Array:
	var v: Variant = {
		&"Ontology.CLAIMS": Ontology.CLAIMS, &"Ontology.EDGES": Ontology.EDGES, &"Ops.HOWS": Ops.HOWS,
		&"Ontology.COMPONENTS": Ontology.COMPONENTS.keys(), &"Verbs.ROWS": Verbs.ROWS.map(func(r): return r["id"]),
		&"Processes.ROWS": Processes.ROWS.keys(),
	}.get(of, [])
	return v.map(func(s): return String(s))


## Up to 3 tags plus intensity 0..3.
static func tag() -> Dictionary:
	return _object({
		"tags": {"type": "array", "items": {"type": "string", "enum": DEED_TAGS.map(func(s): return String(s))}, "minItems": 1, "maxItems": 3},
		"intensity": {"type": "integer", "minimum": 0, "maximum": 3},
	})


static func prose(max_len: int) -> Dictionary:
	return _object({"text": {"type": "string", "minLength": 2, "maxLength": max_len}})


## A persuasion grade 0..3.
static func persuade() -> Dictionary:
	return _object({"grade": {"type": "integer", "minimum": 0, "maximum": 3}})


static func compose(_card: SceneCard) -> Dictionary:
	assert(false, "not implemented")
	return {}


static func react(_card: SceneCard, _shortlist: Array[StringName]) -> Dictionary:
	assert(false, "not implemented")
	return {}


static func _object(props: Dictionary) -> Dictionary:
	return {"type": "object", "properties": props, "required": props.keys(), "additionalProperties": false}
