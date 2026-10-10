extends RefCounted
## The diner heist: offered by the fence, planned in the journal, and done
## step by step through verbs after hours. Police response is whatever the
## existing witnesses and security make of it.


func _hire_heist(h: GameHarness) -> void:
	JobKit.career(h).rep["street"] = 20.0
	var vic: Humanoid = Game.entity("npc_fence")
	var offer := await JobKit.ask(h, vic, "Got any heist work?")
	h.check_eq(offer.get("args", {}).get("job"), "heist", "Vic pitches the heist")
	var yes := await JobKit.ask(h, vic, "I'm in.")
	h.check_eq(yes.get("action"), "hire", "hired")
	h.check("lockpick" in h.player.inventory, "with a lockpick")
	await JobKit.close(h)


func _outside(door: Door, back := 1.0) -> Vector3:
	return door.interact_position() - door.global_basis.z * (back + 1.0)


func _close_shop(h: GameHarness, sal: Humanoid, door: Door) -> void:
	await JobKit.face(h, door.interact_position(), _outside(door, 3.0), 1.4)
	await h.set_hour(23.0)
	await h.step(10)
	h.check(door.locked and not door.is_open, "Sal locked up at closing")
	h.check(sal.inside, "and went home")
	h.check(h.world.economy.closed_up("diner"), "the diner is closed up")


func test_the_diner_heist_step_by_step(h: GameHarness) -> void:
	var career := JobKit.career(h)
	var door: Door = Game.entity("door_diner")
	var sal: Humanoid = Game.entity("npc_cook")
	var diaz: Humanoid = Game.entity("npc_guard")
	DialogueScenes.freeze(diaz)
	diaz.global_position = Vector3(44, 0.15, -30)
	await _hire_heist(h)
	await h.tap("journal")
	var journal: Journal = h.world.hud.journal
	h.check(journal.is_open(), "J opens the journal")
	for line in ["  [>] Case the diner while it's open", "  [ ] After closing, pick the diner's lock", "  [ ] Lock or wedge the door behind you",
			"  [ ] Empty the till", "  [ ] Get 40 m clear, with nobody after you"]:
		h.check(journal.lines().has(line), "the plan lists \"%s\"" % line.strip_edges())
	await h.shot("heist_journal")
	await h.tap("journal")
	h.check(not journal.is_open(), "J closes it")

	h.player.global_position = Vector3(-19.5, 0.15, -14.0)
	await h.step(3)
	h.check_eq(career.jobs["heist"]["step"], 1, "cased the diner while Sal served")
	await _close_shop(h, sal, door)
	h.check_eq(career.jobs["heist"]["step"], 1, "closing up does not count as a picked lock")

	await JobKit.face(h, door.interact_position(), _outside(door), 0.9)
	h.check(h.focus() == door, "the door is the focus (got %s)" % str(h.focus()))
	await h.tap("interact")
	h.check(not door.is_open, "E will not open the locked door")
	await h.tap("interact_alt")
	h.check(not door.locked, "G picked the lock with the lockpick")
	await h.shot("heist_picked")
	await h.seconds(2.6)
	h.check_eq(career.jobs["heist"]["step"], 2, "the lock step latched")

	await h.tap("interact")
	h.check(door.is_open, "opened the door")
	h.check(await h.walk_to(door.interact_position() + door.global_basis.z * 1.6, 5.0, 0.4), "walked in")
	await JobKit.face(h, door.interact_position(), door.interact_position() + door.global_basis.z * 2.0, 1.2)
	await h.tap("interact")
	h.check(not door.is_open, "closed it behind")
	await h.seconds(0.5)
	await JobKit.pick(h, "Lock")
	h.check(door.locked, "locked it from inside")
	await h.step(2)
	h.check_eq(career.jobs["heist"]["step"], 3, "secured")

	var till: Pickup = Game.entity("pickup_diner_till")
	var takings := h.world.economy.balance("diner")
	var money := h.player.money
	await JobKit.face(h, till.global_position, till.global_position + Vector3(0, 0, 2), 0.9)
	h.check(not Verbs.options(h.player, till).any(func(o): return o["verb"] == "buy"), "nobody is selling after hours")
	await h.tap("interact_alt")
	h.check(till.taken, "took the till")
	h.check_eq(h.player.money - money, takings, "with the day's takings")
	await h.shot("heist_till")
	await h.step(2)
	h.check_eq(career.jobs["heist"]["step"], 4, "the till step latched")

	await JobKit.face(h, door.interact_position(), door.interact_position() + door.global_basis.z * 2.0, 1.2)
	await h.tap("interact")
	h.check(not door.locked, "unlocked from inside")
	await h.tap("interact")
	h.check(door.is_open, "and opened")
	h.check(await h.walk_to(Vector3(24, 0.15, -7), 25.0, 1.0), "walked away down Main St")
	await h.step(3)
	h.check_eq(h.world.law.wanted, 0, "nobody saw a thing")
	h.check(career.steps_done("heist"), "every step latched")
	money = h.player.money
	var r := await JobKit.ask(h, Game.entity("npc_fence"), "It's done.")
	h.check_eq(r.get("action"), "turn_in", "Vic pays out")
	h.check_eq(h.player.money - money, 50, "$50 for the tip")
	h.check_eq(career.rep["street"], 40.0, "street +20")
	await h.shot("heist_done")


func test_a_break_in_seen_by_security_brings_pursuit(h: GameHarness) -> void:
	var door: Door = Game.entity("door_diner")
	var sal: Humanoid = Game.entity("npc_cook")
	var diaz: Humanoid = Game.entity("npc_guard")
	var guard: NpcBrain = diaz.get_node("Brain")
	await _hire_heist(h)
	await _close_shop(h, sal, door)
	DialogueScenes.freeze(diaz)
	diaz.global_position = door.interact_position() - door.global_basis.z * 4.5 + door.global_basis.x * 2.0
	var to := door.interact_position() - diaz.global_position
	diaz.rotation.y = atan2(-to.x, -to.z)
	await JobKit.face(h, door.interact_position(), _outside(door), 0.9)
	await h.step(5)
	h.check_eq(guard.state, NpcBrain.State.ROUTINE, "the officer is idle before the break-in")
	await h.tap("interact_alt")
	await h.step(10)
	h.check(not door.locked, "picked the lock")
	h.check(h.world.law.wanted >= 1, "seen picking a lock: wanted %d" % h.world.law.wanted)
	h.check_eq(guard.state, NpcBrain.State.PURSUE, "the officer gives chase")
	h.check(not JobKit.career(h).steps_done("heist"), "the job is far from done")
