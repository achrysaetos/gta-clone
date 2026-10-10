class_name Agency
extends Node
## Track W's per-frame driver. Each frame 1/Senses.SLICES of minds sense, the
## rules that match what they sensed submit programs through Interp, and their
## processes run. It owns the Manifest that makes store objects visible. It
## never writes the store itself. World-scope rules arrive with W3.

## Reaction work per frame; the rest carries to the next frame.
const BUDGET_USEC := 150

var senses := Senses.new()
var manifest := Manifest.new()
var _queue: Array = []                ## [mind, IR.Delta] waiting for a rule
var _fired: Dictionary = {}           ## "rule:mind" -> game minute it last fired
var _rest: Dictionary = {}            ## "process:mind" -> game minute it may run again


static func of() -> Agency:
	return Game.world.get_meta("agency") if Game.world and Game.world.has_meta("agency") else null


## Adds the world's Agency once; brains call it as they spawn.
static func ensure(world: Node) -> void:
	if world == null or world.has_meta("agency"):
		return
	var a := Agency.new()
	a.name = "Agency"
	world.set_meta("agency", a)
	world.add_child.call_deferred(a)


func _ready() -> void:
	senses.name = "Senses"
	add_child(senses)
	manifest.name = "Manifest"
	add_child(manifest)


func _physics_process(_dt: float) -> void:
	var interp := Interp.of()
	if interp == null or Game.player == null:
		return
	var view := interp.store
	senses.view = view
	if manifest.view != view:
		manifest.view = view
		manifest.sync_all()
	var slice := Engine.get_physics_frames() % Senses.SLICES
	var player := view.eid_of(Game.player)
	for mind in view.with_c(&"mind"):
		if mind % Senses.SLICES != slice or mind == player or view.kind_of(mind) != &"person":
			continue
		for d in senses.sense(mind):
			_queue.append([mind, d])
		Processes.tick(self, interp, mind)
	var t0 := Time.get_ticks_usec()
	while not _queue.is_empty() and Time.get_ticks_usec() - t0 < BUDGET_USEC:
		var item: Array = _queue.pop_front()
		_react(interp, item[0], item[1])


func _react(interp: Interp, mind: int, d: IR.Delta) -> void:
	var view := interp.store
	var rule := Reactions.choose(mind, d, view)
	if rule.is_empty():
		return
	var key := "%s:%d" % [rule["id"], mind]
	var now := view.now_min()
	if _fired.has(key) and now - float(_fired[key]) < float(rule.get("cooldown_h", 0.0)) * 60.0:
		return
	var raw := Reactions.program(rule, Reactions.bindings(mind, d, view), view)
	if raw.is_empty():
		return
	var prog: Variant = IR.Program.parse(raw, {})
	if not (prog is IR.Program):
		push_warning("rule %s made no program: %s" % [rule["id"], prog.detail])
		return
	_fired[key] = now
	interp.submit(mind, prog, &"reaction")


## The game minute a mind's process may next run; 0 until it has run.
func rest_until(process: StringName, mind: int) -> float:
	return _rest.get("%s:%d" % [process, mind], 0.0)


func rest(process: StringName, mind: int, until: float) -> void:
	_rest["%s:%d" % [process, mind]] = until
