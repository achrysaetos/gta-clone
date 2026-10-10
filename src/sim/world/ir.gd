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
		assert(false, "not implemented")
		return {}

	static func from_dict(_d: Dictionary) -> Step:
		assert(false, "not implemented")
		return null


class ArgRef:
	extends RefCounted
	enum Kind { EID, SLOT, PARAM, SELF }
	var kind: Kind
	var eid := -1
	var name: StringName

	func to_dict() -> Dictionary:
		assert(false, "not implemented")
		return {}

	static func from_dict(_d: Dictionary) -> ArgRef:
		assert(false, "not implemented")
		return null


## A straight-line program: no branches, no loops.
class Program:
	extends RefCounted
	var goal: Pred
	var steps: Array[Step] = []
	var params: Dictionary            ## macros only: name -> arg spec [ArgType, opts]

	## The only parser of program JSON from any source (model, tape, macro row).
	## `scope` maps handles ("@priya") to eids. Unknown op, unknown handle, wrong
	## type or too many steps returns a Fault, never a partial Program.
	static func parse(_raw: Variant, _scope: Dictionary) -> Variant:
		assert(false, "not implemented")
		return null

	func to_dict() -> Dictionary:
		assert(false, "not implemented")
		return {}

	static func from_dict(_d: Dictionary) -> Program:
		assert(false, "not implemented")
		return null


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
		assert(false, "not implemented")
		return {}

	static func from_dict(_d: Dictionary) -> Run:
		assert(false, "not implemented")
		return null


## Why a step cannot happen. `code` is a Faults.DEFS key; `detail` holds the
## ids and values its template names.
class Fault:
	extends RefCounted
	var code: StringName
	var step := -1
	var detail: Dictionary
	var remedy: MacroCall             ## null when Faults.DEFS[code].remedy finds nothing

	func explain(_view: Store) -> String:
		assert(false, "not implemented")
		return ""

	func to_dict() -> Dictionary:
		assert(false, "not implemented")
		return {}

	static func from_dict(_d: Dictionary) -> Fault:
		assert(false, "not implemented")
		return null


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
		assert(false, "not implemented")
		return {}

	static func from_dict(_d: Dictionary) -> Delta:
		assert(false, "not implemented")
		return null


class MacroCall:
	extends RefCounted
	var id: StringName                ## key in Macros
	var args: Dictionary              ## param name -> value

	func to_dict() -> Dictionary:
		assert(false, "not implemented")
		return {}

	static func from_dict(_d: Dictionary) -> MacroCall:
		assert(false, "not implemented")
		return null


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
		assert(false, "not implemented")
		return {}

	static func from_dict(_d: Dictionary) -> BodyIntent:
		assert(false, "not implemented")
		return null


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
		assert(false, "not implemented")
		return {}

	static func from_dict(_d: Dictionary) -> Outcome:
		assert(false, "not implemented")
		return null


class Stimulus:
	extends RefCounted
	var kind: StringName              ## &"new_thing_here", &"received", &"learned", &"saw_act", &"offered", &"asked", &"commitment_due"
	var subject: int
	var other: int
	var salience: float

	func to_dict() -> Dictionary:
		assert(false, "not implemented")
		return {}

	static func from_dict(_d: Dictionary) -> Stimulus:
		assert(false, "not implemented")
		return null
