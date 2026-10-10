class_name Schema
## Per-request JSON schemas built from Ops.DEFS, Ontology, Macros and a
## SceneCard, so a new row constrains the model with no code change.


static func route(_card: SceneCard, _shortlist: Array[StringName]) -> Dictionary:
	assert(false, "not implemented")
	return {}


## Ent params become enums of the card's handles of the right kind; Text
## params are left to prose().
static func bind(_card: SceneCard, _macro: StringName) -> Dictionary:
	assert(false, "not implemented")
	return {}


## Up to 3 tags from Ontology.TAGS plus intensity 0..3.
static func tag() -> Dictionary:
	assert(false, "not implemented")
	return {}


static func prose(_max_len: int) -> Dictionary:
	assert(false, "not implemented")
	return {}


## A persuasion grade 0..3.
static func persuade() -> Dictionary:
	assert(false, "not implemented")
	return {}


static func compose(_card: SceneCard) -> Dictionary:
	assert(false, "not implemented")
	return {}


static func react(_card: SceneCard, _shortlist: Array[StringName]) -> Dictionary:
	assert(false, "not implemented")
	return {}
