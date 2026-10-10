class_name Schema
## Per-request JSON schemas built from Ops.DEFS, Ontology, Macros and a
## SceneCard, so a new row constrains the model with no code change. Every
## value the model can name is an enum the engine built, except a category,
## which it names in its own words and category_of() maps.

## Tags the TAG call may pick: everything after the verb affordances, which
## describe things, not deeds.
static var DEED_TAGS: Array = Ontology.TAGS.slice(Ontology.TAGS.find(&"readable"))
## How a deed comes across. Offered the object tags too ("readable",
## "valuable"), the live 4B model filled 6 of 10 deeds with them, and a third
## slot was mostly a repeat or an opposite (measured, docs/tracks/mvp.md).
static var TONE_TAGS: Array = Ontology.TAGS.slice(Ontology.TAGS.find(&"romantic"))


static func route(_card: SceneCard, shortlist: Array[StringName]) -> Dictionary:
	var ids: Array = shortlist.map(func(s): return String(s))
	ids.append("none")
	return _object({"pick": {"type": "string", "enum": ids}})


## ROUTE and BIND in one call (risk R7): one anyOf branch per macro, its id
## first, then its bindable params.
static func route_bind(card: SceneCard, rows: Dictionary) -> Dictionary:
	var branches := []
	for id in rows:
		var b := bind(card, rows[id])
		var props := {"pick": {"const": String(id)}}
		props.merge(b["properties"])
		branches.append(_object(props))
	branches.append(_object({"pick": {"const": "none"}}))
	return {"anyOf": branches}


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
	if opts.has("offer_of"):
		return null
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
			one = {"type": "string", "minLength": 2, "maxLength": 24}
		&"QtyKey":
			one = {"type": "string", "enum": Ops.QTY_KEYS.map(func(s): return String(s))}
		&"Int":
			one = {"type": "integer", "minimum": opts.get("lo", 0), "maximum": opts.get("hi", 1000)}
		&"Enum":
			var vocab := vocabulary(opts["of"])
			if vocab.is_empty():
				return null
			one = {"type": "string", "enum": vocab.map(func(v): return shown(opts["of"], v))}
		_:
			return null
	if opts.get("list", false):
		return {"type": "array", "items": one, "minItems": 1, "maxItems": 3}
	return one


## A model answer for one bindable non-entity param as the engine's value, or
## null when it is not one.
static func parse(arg: Array, v: Variant) -> Variant:
	match arg[0]:
		&"Cat":
			return category_of(str(v))
		&"Enum":
			for x in vocabulary(arg[1]["of"]):
				if shown(arg[1]["of"], x) == v:
					return StringName(x)
			return null
		&"Tag", &"QtyKey":
			return StringName(v) if v is String and (arg[0] == &"QtyKey" or StringName(v) in Ontology.TAGS) else null
		&"Int":
			return int(v) if v is float or v is int else null
	return null


## How a vocabulary value is offered to the model. Claims read as the words
## after the subject ("is closing", "loves"): offered bare, the model starts
## "is" and the grammar can only finish it as "is_police".
static func shown(of: StringName, v: String) -> String:
	if of != &"Ontology.CLAIMS" or StringName(v) in VERBAL_CLAIMS:
		return v
	return ("is " + v.trim_prefix("is_")).replace("_", " ")


const VERBAL_CLAIMS := [&"loves", &"hates", &"likes", &"owes", &"stole", &"works_at", &"lives_at"]


## The category a thing's name falls in: the model names the thing in its
## own words ("lemonade"), which an enum of category names cannot hold.
static func category_of(text: String) -> StringName:
	for w in Linker.words_of(text.replace("-", " ")):
		var stem := w.trim_suffix("s")
		if Ontology.CATEGORIES.has(StringName(stem)):
			return StringName(stem)
		for cat in CAT_WORDS:
			if w in CAT_WORDS[cat] or stem in CAT_WORDS[cat]:
				return cat
	return &"misc"


const CAT_WORDS := {
	&"drink": ["lemonade", "coffee", "tea", "beer", "wine", "soda", "juice", "water", "whiskey", "drink", "cocktail", "milk", "smoothie", "booze", "bottle"],
	&"food": ["cookie", "sandwich", "burger", "pizza", "bread", "cake", "pie", "food", "meal", "snack", "soup", "taco", "hotdog", "fries", "candy", "chip", "donut", "grocerie", "fruit", "apple", "orange"],
	&"plant": ["flower", "plant", "houseplant", "tulip", "rose", "seed", "tree", "herb", "bouquet", "garden"],
	&"paper": ["paper", "notebook", "letter", "note", "card", "envelope"],
	&"document": ["book", "newspaper", "magazine", "poster", "flyer", "map"],
	&"art": ["painting", "mural", "drawing", "sculpture", "art", "graffiti", "picture"],
	&"clothing": ["shirt", "jacket", "hat", "scarf", "shoe", "dress", "coat", "sock", "clothe"],
	&"tool": ["hammer", "wrench", "tool", "knife", "screwdriver", "crowbar", "lockpick"],
	&"container": ["box", "bag", "basket", "crate", "jar", "cup"],
	&"furniture": ["chair", "table", "bench", "couch", "bed", "desk"],
	&"band": ["band", "group", "club", "crew", "gang"],
	&"business": ["business", "company", "shop", "store"],
	&"ingredient": ["lemon", "flour", "sugar", "egg", "ingredient"],
	&"sign": ["sign", "banner"],
}


## What a param is, for the model: its doc (request M8), else its type.
static func gloss(arg: Array) -> String:
	if arg[1].has("doc"):
		return arg[1]["doc"]
	if arg[0] == &"Ent" and arg[1].has("kind"):
		return "a %s handle" % arg[1]["kind"]
	return {&"Ent": "a handle", &"Place": "a place handle", &"Cat": "the thing, in a word or two",
		&"Tag": "how it comes across", &"Int": "a number", &"Enum": "one of the listed values"}.get(arg[0], "")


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
		"tags": {"type": "array", "items": {"type": "string", "enum": TONE_TAGS.map(func(s): return String(s))}, "minItems": 1, "maxItems": 2},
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
