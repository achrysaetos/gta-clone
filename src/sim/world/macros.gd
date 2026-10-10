class_name Macros
## The macro library: seed and migrated rows from macros_seed.gd plus macros
## learned in this save (Rehearsal admits them). Learned macros are per save;
## exporting them to user:// is an opt-in setting.

const SEED := preload("res://src/sim/world/macros_seed.gd")


## The program a call names, with its params bound to the call's args.
static func instantiate(_call: IR.MacroCall) -> IR.Program:
	assert(false, "not implemented")
	return null


## Up to k macro ids for the text: the whole catalog while it has 40 or fewer
## rows, else BM25 top k.
static func shortlist(_text: String, _card: SceneCard, _k: int) -> Array[StringName]:
	assert(false, "not implemented")
	return []


## Adds a rehearsed row (macros_seed.gd shape) to this save's library.
static func learn(_id: StringName, _row: Dictionary) -> void:
	assert(false, "not implemented")
