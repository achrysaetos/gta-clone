class_name WorldKit
extends RefCounted
## Track W test helpers: staging people, submitting programs as the player,
## and waiting for runs.


## A resident who is outdoors and at least `far` metres from their home:
## {mind, home}, or {} if nobody is.
static func away_resident(h: GameHarness, view: Store, far := 20.0) -> Dictionary:
	var minds := view.with_c(&"mind").keys()
	minds.sort()
	for m in minds:
		var body := view.node_of(m) as Humanoid
		if body == null or body == h.player or body.inside or body.dead or body.vehicle:
			continue
		var home := view.home_of(m)
		if home >= 0 and view.distance(m, home) > far:
			return {"mind": m, "home": home}
	return {}


## Parses and submits a program for `actor`; the run id, or -1 with a failed check.
static func submit(interp: Interp, actor: int, raw: Dictionary) -> int:
	var prog: Variant = IR.Program.parse(raw, {})
	if not (prog is IR.Program):
		push_error("bad program: %s" % str(prog.detail))
		return -1
	return interp.submit(actor, prog, &"player")


## Steps until the run ends; true when it finished without a fault.
static func until_done(h: GameHarness, interp: Interp, run_id: int, timeout := 5.0) -> bool:
	for i in int(timeout * 60):
		var r := interp.run(run_id)
		if r == null or r.state in [IR.Run.State.DONE, IR.Run.State.FAILED]:
			h.check(r != null and r.state == IR.Run.State.DONE, "run %d finished (%s)" % [run_id, r.fault.code if r and r.fault else ""])
			return r != null and r.state == IR.Run.State.DONE
		await h.step()
	h.check(false, "run %d finished within %.0f s" % [run_id, timeout])
	return false


## Holds a body still at a spot: no schedule, no velocity.
static func pin(body: Humanoid, at: Vector3) -> void:
	var brain: NpcBrain = body.get_node("Brain")
	brain.schedule = []
	brain.routine = []
	body.velocity = Vector3.ZERO
	body.move_dir = Vector3.ZERO
	body.global_position = at + Vector3(0, 0.15, 0)


## Up to n residents or pedestrians who are outdoors, alive and not in `skip`.
static func strangers(h: GameHarness, view: Store, skip: Array, n: int) -> Array:
	var out := []
	var minds := view.with_c(&"mind").keys()
	minds.sort()
	for m in minds:
		var body := view.node_of(m) as Humanoid
		if out.size() >= n:
			break
		if body == null or body == h.player or body.dead or body.inside or body.vehicle or m in skip or not body.has_node("Brain") \
				or body.get_node("Brain").role not in ["resident", "pedestrian"]:
			continue
		out.append(m)
	return out
