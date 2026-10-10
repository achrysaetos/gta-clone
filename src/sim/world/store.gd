class_name Store
extends RefCounted
## The world's canonical facts: int entity ids with component rows. Interp is
## the only caller of apply() (tools/check.sh enforces it); everyone else reads.
## Embodied positions stay on their nodes and are mirrored at perception
## cadence, never saved.

## The world itself: actor for processes and storyteller programs.
const WORLD := 0
const CELL := 8.0

var _next_eid := 1
## component -> {eid: row}
var cols: Dictionary = {}
## container eid -> contained eids (reverse index of `at`)
var _contents: Dictionary = {}
## edge kind -> {src: {dst: float}}, and the reverse
var _out: Dictionary = {}
var _in: Dictionary = {}
## lowercased alias token -> eids
var _alias: Dictionary = {}
## 8 m cell -> eids with a position
var _grid: Dictionary = {}
## origin key -> eid: "node:<persist_id>", "seed:<id>", "made:<run>:<pc>"
var _origin: Dictionary = {}
## Ring of applied IR.Delta with a rising seq; Senses read it by cursor.
var journal: Array[IR.Delta] = []
var journal_seq := 0
## run_id << 16 | pc -> true, so re-applying a step after load is a no-op
var _applied: Dictionary = {}


func get_c(_e: int, _comp: StringName) -> Dictionary:
	assert(false, "not implemented")
	return {}


func has_c(_e: int, _comp: StringName) -> bool:
	assert(false, "not implemented")
	return false


## eid -> row, read-only.
func with_c(_comp: StringName) -> Dictionary:
	assert(false, "not implemented")
	return {}


func contents(_container: int) -> PackedInt64Array:
	assert(false, "not implemented")
	return PackedInt64Array()


func near(_pos: Vector3, _radius: float) -> PackedInt64Array:
	assert(false, "not implemented")
	return PackedInt64Array()


## Edge weight from a to b; for `knows` it is the belief's confidence.
func rel(_a: int, _kind: StringName, _b: int) -> float:
	assert(false, "not implemented")
	return 0.0


func resolve_alias(_text: String) -> PackedInt64Array:
	assert(false, "not implemented")
	return PackedInt64Array()


func qty(_e: int, _key: StringName) -> int:
	assert(false, "not implemented")
	return 0


func knows(_mind: int, _info: int) -> bool:
	assert(false, "not implemented")
	return false


func eid_of(_node: Node) -> int:
	assert(false, "not implemented")
	return -1


func node_of(_e: int) -> Node:
	assert(false, "not implemented")
	return null


func find_one(_query: Dictionary) -> int:
	assert(false, "not implemented")
	return -1


## Applies one step's deltas atomically. false when `stamp` was already applied.
func apply(_stamp: int, _deltas: Array[IR.Delta]) -> bool:
	assert(false, "not implemented")
	return false


## Minted entities in full, seeded entities as diffs against their seed rows.
func save_state() -> Dictionary:
	assert(false, "not implemented")
	return {}


func load_state(_d: Dictionary) -> void:
	assert(false, "not implemented")
