class_name Interp
extends Node
## Runs every program in the world and is the only writer of its Store.
## Deterministic: runs advance in id order, one step at a time, inside a
## per-frame microsecond budget. Nothing here awaits a model.

const BUDGET_USEC := 250

var persist_id := "interp"
var store := Store.new()
var intent: Intent
var _runs: Dictionary = {}            ## run id -> IR.Run


## The world's interpreter, or null when no world is built.
static func of() -> Interp:
	if Game.world == null or Game.world.economy == null:
		return null
	return Game.world.economy.interp


func _ready() -> void:
	Game.register(self)
	intent = Intent.new()
	intent.name = "Intent"
	add_child(intent)


func submit(_actor: int, _program: IR.Program, _origin: StringName) -> int:
	assert(false, "not implemented")
	return -1


## Runs the program on an Overlay. null when every step passes and the goal
## holds at the end, else the first Fault.
func dry_run(_actor: int, _program: IR.Program) -> IR.Fault:
	assert(false, "not implemented")
	return null


func body_intent(_run_id: int) -> IR.BodyIntent:
	assert(false, "not implemented")
	return null


## The body is in reach: advance the run's BODY step.
func report_ready(_run_id: int) -> void:
	assert(false, "not implemented")


func cancel(_run_id: int, _why: StringName) -> void:
	assert(false, "not implemented")


func runs_of(_actor: int) -> Array[IR.Run]:
	assert(false, "not implemented")
	return []


func _physics_process(_dt: float) -> void:
	if _runs.is_empty():
		return
	assert(false, "not implemented")


func save_state() -> Dictionary:
	return {}


func load_state(_d: Dictionary) -> void:
	pass
