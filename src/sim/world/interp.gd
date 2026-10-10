class_name Interp
extends Node
## Runs every program in the world and is the only writer of its Store.
## Deterministic: runs advance in id order, one step at a time, inside a
## per-frame microsecond budget. Nothing here awaits a model.

const BUDGET_USEC := 250
## Live positions reach the store's grid for 1/SLICES of bodies per frame.
const SLICES := 12
## Finished runs stay readable (body_intent, run) for this many ends.
const KEEP_DONE := 64
## Run id reserved for dry-run stamps; never handed out.
const DRY_RUN := 0xffff

var persist_id := "interp"
var store := Store.new()
var intent: Intent
var _runs: Dictionary = {}            ## run id -> IR.Run
var _next_run := 1
var _sys := 0                         ## stamps for mirrors and rule writes: -1, -2, ...
var _until: Dictionary = {}           ## run id -> Pred that ends a goal run early
var _done: Array[IR.Run] = []
var _dirty: Dictionary = {}           ## watch keys touched since waits last looked
var _changed: Array = []              ## deltas applied this frame, for Events.world_changed
var _seeded := false
var _frame := 0


## The world's interpreter, or null when no world is built.
static func of() -> Interp:
	if Game.world == null or Game.world.economy == null or Game.world.economy.interp == null:
		return null
	var i: Interp = Game.world.economy.interp
	i.ensure_seeded()
	return i


func _ready() -> void:
	Game.register(self)
	intent = Intent.new()
	intent.name = "Intent"
	add_child(intent)


func submit(actor: int, program: IR.Program, origin: StringName) -> int:
	var r := IR.Run.new()
	r.id = _next_run
	_next_run += 1
	r.actor = actor
	r.origin = origin
	r.program = program
	r.slots = {&"$self": actor, &"$origin": origin, &"$since": store.now_min()}
	_runs[r.id] = r
	return r.id


## The run with this id, live or recently finished, or null.
func run(run_id: int) -> IR.Run:
	if _runs.has(run_id):
		return _runs[run_id]
	for r in _done:
		if r.id == run_id:
			return r
	return null


## Runs the program on an Overlay. null when every step passes and the goal
## holds at the end, else the first Fault.
func dry_run(actor: int, program: IR.Program) -> IR.Fault:
	ensure_seeded()
	var ov := Overlay.new(store)
	var slots := {&"$self": actor, &"$origin": &"player", &"$since": store.now_min()}
	for i in program.steps.size():
		var step := program.steps[i]
		var f := Ops.check(step, actor, slots, ov)
		if f != null:
			f.step = i
			return f
		match step.op:
			&"go":
				ov.simulate_at(actor, _goal_pos(ov, Ops.arg(step, "to", actor, slots)))
				continue
			&"wait", &"goal", &"ask":
				continue
		var deltas := Ops.effect(step, actor, slots, ov, (DRY_RUN << 16) | i)
		ov.apply((DRY_RUN << 16) | i, deltas)
		_bind(step, slots, deltas, ov, -1, i)
	if program.goal != null and not program.goal.eval(ov, slots):
		return IR.fault(&"goal_unmet", {"goal": _describe(program.goal)}, program.steps.size())
	return null


func body_intent(run_id: int) -> IR.BodyIntent:
	var b := IR.BodyIntent.new()
	var r := run(run_id)
	if r == null or r.state != IR.Run.State.BODY:
		return b
	var step := r.program.steps[r.pc]
	var target := Ops.arg(step, "to" if step.op == &"go" else "target", r.actor, r.slots)
	b.kind = IR.BodyIntent.Kind.GO if step.op == &"go" else IR.BodyIntent.Kind.ACT
	b.target = target
	b.pos = _goal_pos(store, target)
	if step.op == &"act":
		b.verb = step.args["verb"]
		b.held = Ops.arg(step, "held", r.actor, r.slots)
	return b


## The body is in reach: advance the run's BODY step.
func report_ready(run_id: int) -> void:
	var r: IR.Run = _runs.get(run_id)
	if r != null and r.state == IR.Run.State.BODY:
		_arrive(r)


func cancel(run_id: int, why: StringName) -> void:
	var r: IR.Run = _runs.get(run_id)
	if r != null:
		_end(r, IR.fault(&"cancelled", {"why": String(why)}, r.pc))


func runs_of(actor: int) -> Array[IR.Run]:
	var out: Array[IR.Run] = []
	var ids := _runs.keys()
	ids.sort()
	for id in ids:
		if _runs[id].actor == actor:
			out.append(_runs[id])
	return out


func _physics_process(_dt: float) -> void:
	_frame += 1
	if not _seeded:
		ensure_seeded()
		if not _seeded:
			return
	_mirror_slice()
	advance(BUDGET_USEC)


## One frame of work inside `budget` microseconds: steps ready runs in id
## order, wakes arrived bodies and due waits, settles commitments.
func advance(budget: int) -> void:
	if _runs.is_empty() and store.with_c(&"terms").is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var ids := _runs.keys()
	ids.sort()
	for id in ids:
		var r: IR.Run = _runs.get(id)
		if r == null:
			continue
		match r.state:
			IR.Run.State.BODY:
				if _arrived(r):
					_arrive(r)
			IR.Run.State.WAITING:
				_check_wait(r)
		while r.state == IR.Run.State.READY and Time.get_ticks_usec() - t0 < budget:
			_step(r)
		if Time.get_ticks_usec() - t0 >= budget:
			break
	if not _dirty.is_empty():
		for id in ids:
			var r: IR.Run = _runs.get(id)
			if r != null and r.state == IR.Run.State.WAITING:
				_check_wait(r)
	if not _dirty.is_empty() or _frame % 60 == 0:
		_settle_commitments()
	_dirty.clear()
	if not _changed.is_empty():
		var batch := _changed
		_changed = []
		Events.world_changed.emit(batch)


func _step(r: IR.Run) -> void:
	if r.pc >= r.program.steps.size():
		_finish(r)
		return
	if _until.has(r.id) and _until[r.id].eval(store, r.slots):
		_end(r, null)
		return
	var step := r.program.steps[r.pc]
	_mirror_cash(r.actor)
	if step.op == &"trade":
		_mirror_cash(Ops.arg(step, "with", r.actor, r.slots))
	var f := Ops.check(step, r.actor, r.slots, store)
	if f != null:
		var crime: String = Ops.DEFS[step.op]["crime_if"].get(f.code, "")
		var body := store.node_of(r.actor)
		if crime == "" or not (body is Humanoid):
			f.step = r.pc
			_end(r, f)
			return
		Game.world.law.commit(body, crime, body.global_position, _victim(f))
	if Ops.DEFS[step.op]["body"]:
		r.state = IR.Run.State.BODY
		if _arrived(r):
			_arrive(r)
		return
	if step.op == &"wait":
		r.state = IR.Run.State.WAITING
		r.slots[&"$since"] = store.now_min()
		r.wait = step.args["until"]
		r.deadline = store.now_min() + float(step.args["max_minutes"])
		_check_wait(r)
		return
	_commit_step(r, step)


func _commit_step(r: IR.Run, step: IR.Step) -> void:
	var stamp := (r.id << 16) | r.pc
	if step.op == &"goal":
		r.slots[&"$next_run"] = _next_run
	var deltas := Ops.effect(step, r.actor, r.slots, store, stamp)
	var fresh := store.apply(stamp, deltas)
	r.slots.erase(&"$next_run")
	_bind(step, r.slots, deltas, store, r.id, r.pc)
	if fresh:
		_after(deltas)
		if step.op == &"goal":
			_start_goal(r, step)
	r.pc += 1
	r.state = IR.Run.State.READY
	if r.pc >= r.program.steps.size():
		_finish(r)


## A step's result slot: what it minted, else the thing it acted on.
func _bind(step: IR.Step, slots: Dictionary, deltas: Array[IR.Delta], view: Store, run_id: int, pc: int) -> void:
	if step.as_name == &"":
		return
	var e := view.eid_for(Store.made(((run_id if run_id >= 0 else DRY_RUN) << 16) | pc))
	if e < 0:
		for d in deltas:
			if d.kind == IR.Delta.Kind.MINT:
				e = d.e
				break
	if e < 0:
		for k in ["e", "to", "who", "subject", "target", "a"]:
			if step.args.has(k):
				e = Ops.arg(step, k, slots.get(&"$self", -1), slots)
				break
		if e < 0 and step.op == &"trade" and not step.args["get"].is_empty() and not (step.args["get"][0] is int):
			e = Ops.ent(step.args["get"][0], slots.get(&"$self", -1), slots)
	slots[step.as_name] = e


func _after(deltas: Array[IR.Delta]) -> void:
	for d in deltas:
		_dirty[d.touch] = true
		_changed.append(d)
		match d.kind:
			IR.Delta.Kind.MOVE, IR.Delta.Kind.RETIRE:
				for side in [d.before, d.after]:
					if side is Dictionary and side.get("in", -1) >= 0:
						_dirty[Store.key_of(side["in"], &"contents")] = true
				_dirty[Store.key_of(d.e, &"retired")] = true
			IR.Delta.Kind.KNOW:
				_dirty[Store.key_of(d.e, &"knows")] = true
			IR.Delta.Kind.EDGE:
				_dirty[Store.key_of(d.e, d.comp)] = true
			IR.Delta.Kind.QTY:
				var body := store.node_of(d.e)
				if body is Humanoid:
					body.money = store.qty(d.e, &"cash")
			IR.Delta.Kind.DEED:
				Events.deed.emit(d.by, d.after["tags"], d.cell)


func _start_goal(r: IR.Run, step: IR.Step) -> void:
	var who := Ops.arg(step, "who", r.actor, r.slots)
	var call := Ops.bind_call(step.args["call"], r.actor, r.slots)
	var p := Macros.instantiate(call)
	if p == null:
		return
	var id := submit(who, p, &"goal")
	var until: Pred = step.args["until"]
	_until[id] = Pred.of(until.bound(r.actor, r.slots))


func _finish(r: IR.Run) -> void:
	if r.program.goal != null and not r.program.goal.eval(store, r.slots):
		_end(r, IR.fault(&"goal_unmet", {"goal": _describe(r.program.goal)}, r.pc))
	else:
		_end(r, null)


func _end(r: IR.Run, f: IR.Fault) -> void:
	r.fault = f
	r.state = IR.Run.State.FAILED if f != null else IR.Run.State.DONE
	_runs.erase(r.id)
	_until.erase(r.id)
	store.forget_run(r.id, r.pc)
	_done.append(r)
	if _done.size() > KEEP_DONE:
		_done.pop_front()
	Events.run_ended.emit(r.id, f == null, f.code if f != null else &"")


# --- bodies ----------------------------------------------------------------

## Where a body should walk to reach e: a place's door, else e itself.
func _goal_pos(view: Store, e: int) -> Vector3:
	if view.kind_of(e) == &"place":
		var door: int = view.get_c(e, &"place").get("door", -1)
		if door >= 0 and view.pos_of(door).is_finite():
			return view.pos_of(door)
	return view.pos_of(e)


func _arrived(r: IR.Run) -> bool:
	var step := r.program.steps[r.pc]
	if store.node_of(r.actor) == null:
		return true
	var target := Ops.arg(step, "to" if step.op == &"go" else "target", r.actor, r.slots)
	if target == r.actor:
		return true
	if step.op == &"go":
		var p := _goal_pos(store, target)
		var me := store.pos_of(r.actor)
		return Vector2(p.x - me.x, p.z - me.z).length() <= Ops.ARRIVE or (store.kind_of(target) == &"place" and store.within(r.actor, target))
	return Ops.reach(store, r.actor, target)


func _arrive(r: IR.Run) -> void:
	var step := r.program.steps[r.pc]
	if step.op == &"act" and not (StringName(step.args["verb"]) in Ops.DEEDS):
		var body := store.node_of(r.actor)
		var target := store.node_of(Ops.arg(step, "target", r.actor, r.slots))
		var held := store.node_of(Ops.arg(step, "held", r.actor, r.slots))
		if not (body is Humanoid) or target == null or not Verbs.perform(body, step.args["verb"], target, held):
			r.state = IR.Run.State.READY
			_end(r, IR.fault(&"verb_unavailable", {"verb": String(step.args["verb"]), "target": Ops.arg(step, "target", r.actor, r.slots)}, r.pc))
			return
	_commit_step(r, step)


# --- waits and commitments ---------------------------------------------------

func _check_wait(r: IR.Run) -> void:
	var due := r.wait.clock or _frame % 30 == 0
	for k in r.wait.watch_keys(r.slots):
		if _dirty.has(k):
			due = true
			break
	if (due or r.slots.get(&"$checked", false) == false) and r.wait.eval(store, r.slots):
		r.slots.erase(&"$checked")
		r.pc += 1
		r.state = IR.Run.State.READY
		return
	r.slots[&"$checked"] = true
	if store.now_min() >= r.deadline:
		r.slots.erase(&"$checked")
		_end(r, IR.fault(&"waited_out", {"minutes": int(r.deadline - float(r.slots.get(&"$since", 0.0)))}, r.pc))


## Open commitments whose watch keys changed (or whose window moved on with
## the clock) settle once: kept runs `kept`, a lapsed window runs `broken`.
func _settle_commitments() -> void:
	var now := store.now_min()
	var ids := store.with_c(&"terms").keys()
	ids.sort()
	for e in ids:
		var t: Dictionary = store.get_c(e, &"terms")
		if t.get("state", &"open") != &"open":
			continue
		var p := Pred.of(t["pred"])
		var touched := p.clock or _frame % 60 == 0
		for k in p.watch:
			if _dirty.has(k):
				touched = true
				break
		var win: Vector2 = t["window"]
		var kept := touched and now >= win.x and now <= win.y and p.eval(store, {})
		if kept or now > win.y:
			_settle(e, t, kept)


func _settle(e: int, t: Dictionary, kept: bool) -> void:
	_sys += 1
	var after := t.duplicate()
	after["state"] = &"kept" if kept else &"broken"
	var deltas: Array[IR.Delta] = [Ops._d(IR.Delta.Kind.SET, e, &"terms", t, after, Store.WORLD, Vector2i.ZERO)]
	if not store.apply(-_sys, deltas):
		return
	_after(deltas)
	var call := IR.MacroCall.from_dict(t["kept" if kept else "broken"])
	var p := Macros.instantiate(call)
	if p != null:
		submit(Store.WORLD, p, &"commitment")
	Events.commitment_settled.emit(e, kept)


func _describe(p: Pred) -> String:
	var form: StringName = p.ast.keys()[0]
	var x: Variant = p.ast[form]
	if x is Array and not x.is_empty():
		return "%s %s" % [form, ", ".join(x.map(func(v): return store.label(v) if v is int else str(v)))]
	return String(form)


# --- the store's view of the scene ------------------------------------------

## Mirrors the legacy cash ledger on a body into the store before a step reads
## it. Phase 3 (K3) moves money into qty and deletes Humanoid.money.
func _mirror_cash(e: int) -> void:
	var body := store.node_of(e)
	if not (body is Humanoid) or store.qty(e, &"cash") == body.money:
		return
	_sys += 1
	var before := store.get_c(e, &"qty")
	var after := {"cash": body.money, "units": int(before.get("units", 0))}
	store.apply(-_sys, [Ops._d(IR.Delta.Kind.QTY, e, &"qty", before, after, e, Vector2i.ZERO)] as Array[IR.Delta])


func _mirror_slice() -> void:
	for e in store._live:
		if (hash(e) + _frame) % SLICES != 0:
			continue
		var n := store.node_of(e)
		if n is Node3D and n.is_inside_tree():
			store.place_at(e, n.global_position)


func _victim(f: IR.Fault) -> String:
	var who: int = f.detail.get("who", f.detail.get("what", -1))
	var n := store.node_of(who)
	if n != null and "faction" in n:
		return n.faction
	return ""


## Builds the store's baseline from the live world: people, places, doors and
## the goods for sale that remedies point at. Same seed, same ids.
func ensure_seeded() -> void:
	if _seeded or Game.player == null or not Game.player.is_inside_tree():
		return
	_seeded = true
	StoreSeed.build(store, get_tree())


func save_state() -> Dictionary:
	if _runs.is_empty() and store.journal_seq == 0 and Macros.learned.is_empty():
		return {}
	var runs := []
	var ids := _runs.keys()
	ids.sort()
	for id in ids:
		runs.append(_runs[id].to_dict())
	var until := {}
	for id in _until:
		until[id] = _until[id].ast
	return {"v": var_to_str({"store": store.save_state(), "runs": runs, "next_run": _next_run, "sys": _sys,
		"until": until, "learned": Macros.learned, "journal_seq": store.journal_seq})}


func load_state(d: Dictionary) -> void:
	if d.is_empty():
		return
	ensure_seeded()
	var s: Dictionary = str_to_var(d["v"])
	store.load_state(s["store"])
	store.journal_seq = s["journal_seq"]
	_runs.clear()
	for rd in s["runs"]:
		var r := IR.Run.from_dict(rd)
		if r.state == IR.Run.State.BODY:
			r.state = IR.Run.State.READY
		_runs[r.id] = r
	_next_run = s["next_run"]
	_sys = s["sys"]
	_until.clear()
	for id in s["until"]:
		_until[id] = Pred.of(s["until"][id])
	Macros.learned = s["learned"]
