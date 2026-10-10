extends RefCounted
## Combinations nobody scripted: each comes from verb rows meeting object
## properties, driven through the same input actions a player uses.


func _prop(kind: String, near: Vector3) -> Destructible:
	var best: Destructible = null
	for id in Game.entities():
		var e = Game.entity(id)
		if e is Destructible and e.kind == kind and (best == null or e.global_position.distance_to(near) < best.global_position.distance_to(near)):
			best = e
	return best


## Stands the player `back` metres from `target` on the side of `from`, facing it.
func _face(h: GameHarness, target: Vector3, from: Vector3, back := 1.0) -> void:
	var dir := target - from
	dir.y = 0.0
	dir = dir.normalized()
	h.player.global_position = Vector3(target.x, h.player.global_position.y, target.z) - dir * back + Vector3.UP * 0.1
	h.player.rotation.y = atan2(-dir.x, -dir.z)
	h.player.velocity = Vector3.ZERO
	await h.step(3)


## Holds E to open the picker, steps to the option whose label starts with
## `prefix` using X, and lets go. Returns the picker rows seen.
func _pick(h: GameHarness, prefix: String, shot := "") -> Array:
	var pc: PlayerController = h.player.get_node("Controller")
	h.press("interact")
	await h.seconds(PlayerController.PICKER_HOLD + 0.1)
	var rows: Array = h.world.hud.picker_text()
	for i in pc.picker.size():
		if pc.picker[pc.picked]["label"].begins_with(prefix):
			break
		await h.tap("weapon_next")
	await h.step(2)
	if shot != "":
		await h.shot(shot)
	h.release("interact")
	await h.step(2)
	return rows


func _door_side(door: Door, p: Vector3) -> float:
	return signf(door.to_local(p).z)


func test_a_chair_wedged_under_the_door_keeps_the_shopkeeper_out(h: GameHarness) -> void:
	var door: Door = Game.entity("door_shop")
	var keeper: Humanoid = Game.entity("npc_shopkeeper")
	var chair := _prop("chair", door.interact_position())
	h.check(chair != null, "a chair stands in the shop")
	var outward := door.global_basis.z * _door_side(door, chair.global_position)
	await _face(h, chair.global_position, chair.global_position + outward)
	h.check(h.focus() == chair, "the chair is the focus (got %s)" % str(h.focus()))
	await h.tap("interact")
	h.check(h.player.carrying == chair, "picked the chair up")
	await _face(h, door.interact_position(), door.interact_position() + outward * 2.0, 1.1)
	h.check(h.focus() == door, "the door is the focus (got %s)" % str(h.focus()))
	h.check(Verbs.options(h.player, door).any(func(o): return o["label"] == "Wedge chair under door"), "wedging is offered with a chair in hand")
	await h.tap("interact")
	await h.seconds(0.6)
	h.check(h.player.carrying == null and door.wedged(), "the chair is wedged under the door")
	h.check(not Verbs.options(h.player, door).any(func(o): return o["verb"] == "open" and o["enabled"]), "a wedged door cannot be opened")
	await h.shot("verbs_01_wedged")
	(keeper.get_node("Brain") as NpcBrain).routine = []
	keeper.global_position = door.interact_position() - outward * 0.8 + Vector3.UP * 0.1
	var keeper_side := _door_side(door, keeper.global_position)
	var widest := 0.0
	for i in 3 * 60:
		await h.step()
		widest = maxf(widest, door._angle)
		keeper.move_dir = outward
	h.check(widest < 0.05, "the door never opened for the shopkeeper (widest %.2f rad)" % widest)
	h.check_eq(_door_side(door, keeper.global_position), keeper_side, "the shopkeeper is still shut out")
	SaveSystem.save("test_verbs_wedge")
	await SaveSystem.load_slot("test_verbs_wedge")
	h.check((Game.entity("door_shop") as Door).wedged(), "the wedge survives save and load")


func test_fuel_poured_on_a_cone_burns_and_spreads(h: GameHarness) -> void:
	var bin := _prop("trash_bin", Vector3(-2.6, 0, -20.6))
	var cone := _prop("traffic_cone", Vector3(27, 0, -30.5))
	cone.place(bin.global_position + Vector3(1.4, 0, 0), 0.0)
	h.player.inventory.assign(["gas_can", "lighter"])
	await _face(h, cone.global_position, cone.global_position + Vector3(1, 0, 0), 0.9)
	h.check(h.focus() == cone, "the cone is the focus (got %s)" % str(h.focus()))
	h.check(not Verbs.options(h.player, cone).any(func(o): return o["verb"] == "ignite"), "a dry cone will not light")
	var crimes := []
	Events.crime_committed.connect(func(c): crimes.append(c["type"]))
	await h.tap("interact_alt")
	h.check(cone.soaked and not "gas_can" in h.player.inventory, "poured the gas can over the cone")
	await h.seconds(0.9)
	await h.tap("interact_alt")
	h.check(cone.burning, "the soaked cone burns")
	h.check("arson" in crimes, "lighting it is arson")
	h.player.global_position += Vector3(6, 0, 0)
	var caught := -1.0
	for i in 20 * 60:
		await h.step()
		if bin.burning:
			caught = i / 60.0
			break
	h.check(caught >= 0.0, "the fire spread to the bin beside it")
	h.note("bin caught %.1f s after the cone" % caught)
	await h.shot("verbs_02_fire")


func test_a_bin_thrown_through_the_shop_window(h: GameHarness) -> void:
	var window := _prop("window", Vector3(-8, 0, -10))
	var bin := _prop("trash_bin", Vector3(9, 0, 6.2))
	var witness: Humanoid = Game.entity("npc_ped_1")
	await h.set_hour(12.0)
	var outside := Vector3(0, 0, 1)
	# The corner shop's WallFrontA collider spans the window opening, so
	# nothing reaches the pane where it stands; set it proud of the wall face.
	window.global_position += outside * 0.3
	var glass := window.global_position + Vector3.UP * 0.9
	bin.place(glass + outside * 4.2 - Vector3.UP * glass.y + Vector3(0.6, 0.12, 0), 0.0)
	(witness.get_node("Brain") as NpcBrain).routine = []
	witness.global_position = glass + outside * 6.0 + Vector3(-4, -glass.y + 0.15, 0)
	witness.rotation.y = atan2(-(glass.x - witness.global_position.x), -(glass.z - witness.global_position.z))
	await _face(h, bin.global_position, bin.global_position + outside, 0.9)
	await h.tap("interact")
	h.check(h.player.carrying == bin, "lifted the bin")
	h.aim_at(glass)
	await _face(h, glass, h.player.global_position, 3.4)
	var seen := []
	Events.crime_witnessed.connect(func(w, c): seen.append([w, c["type"], c["actor"]]))
	await h.tap("interact_alt")
	await h.shot("verbs_03_throw")
	await h.seconds(1.5)
	h.check(window.broken, "the window broke")
	h.check(Vector2(bin.global_position.x - glass.x, bin.global_position.z - glass.z).length() < 1.5, "the bin came down at the shopfront (%s)" % str(bin.global_position))
	h.check(bin.carrier == null and not bin.verb_props(h.player).is_empty(), "the landed bin can be picked up again")
	h.check(seen.any(func(x): return x[1] == "vandalism" and x[2] == h.player), "someone saw the vandalism: %s" % str(seen.map(func(x): return [x[0].persist_id, x[1]])))
	await h.shot("verbs_04_broken")


func test_hiding_in_a_dumpster_shakes_the_guard(h: GameHarness) -> void:
	var dumpster := _prop("dumpster", Vector3(-9.6, 0, -20.85))
	var guard: Humanoid = Game.entity("npc_guard")
	var brain: NpcBrain = guard.get_node("Brain")
	await _face(h, dumpster.global_position, dumpster.global_position + Vector3(0, 0, 3), 1.6)
	guard.global_position = h.player.global_position + Vector3(9, 0.1, 2)
	h.make_wanted(1)
	await h.step(2)
	h.check_eq(h.world.law.wanted, 1, "wanted before hiding")
	h.check(h.focus() == dumpster, "the dumpster is the focus (got %s)" % str(h.focus()))
	await h.tap("interact")
	h.check(h.player.inside and dumpster.occupant == "player", "hid in the dumpster")
	await h.shot("verbs_05_hidden")
	var spotted := 0
	var busted := []
	Events.player_busted.connect(func(): busted.append(true))
	for i in 40 * 60:
		await h.step()
		if brain.can_see_actor(h.player):
			spotted += 1
		if h.world.law.wanted == 0:
			h.note("the case went cold %.1f s after hiding" % (i / 60.0))
			break
	h.check_eq(spotted, 0, "frames the guard could see the hidden player")
	h.check_eq(h.world.law.wanted, 0, "the case went cold")
	h.check(busted.is_empty(), "never arrested")
	SaveSystem.save("test_verbs_hide")
	await SaveSystem.load_slot("test_verbs_hide")
	dumpster = _prop("dumpster", Vector3(-9.6, 0, -20.85))
	h.check(h.player.inside and dumpster.occupant == "player", "still hidden after save and load")
	await h.step(3)
	await h.tap("interact")
	h.check(not h.player.inside and dumpster.occupant == "", "climbed back out")
	h.check(h.player.global_position.distance_to(dumpster.global_position) > 1.0, "out beside the dumpster")


func test_climbing_a_dumpster_reaches_a_ledge(h: GameHarness) -> void:
	var dumpster := _prop("dumpster", Vector3(-9.6, 0, -20.85))
	var top: float = dumpster.global_position.y + dumpster.size().y
	var ledge := StaticBody3D.new()
	ledge.collision_layer = Layers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, top, 2.0)
	shape.shape = box
	ledge.add_child(shape)
	var slab := MeshInstance3D.new()
	slab.mesh = BoxMesh.new()
	slab.mesh.size = box.size
	ledge.add_child(slab)
	h.world.add_child(ledge)
	h.world.camera.zoom = 14.0
	var ledge_at := dumpster.global_position + Vector3(0, top / 2.0, -dumpster.size().z / 2.0 - 1.0)
	ledge.global_position = ledge_at
	var south := dumpster.global_position + Vector3(0, 0, 2.0)
	await _face(h, ledge_at, south + Vector3(2.4, 0, 0), 2.0)
	h.steer(Vector3(0, 0, -1))
	await h.seconds(2.0)
	h.release_all()
	h.check(h.player.global_position.y < 0.5, "the ledge cannot be walked onto (y %.2f)" % h.player.global_position.y)
	await _face(h, dumpster.global_position, south, 1.0)
	h.check(h.focus() == dumpster, "the dumpster is the focus (got %s)" % str(h.focus()))
	await h.tap("interact_alt")
	await h.seconds(0.8)
	h.check(h.player.global_position.y > top - 0.1, "stood on the dumpster (y %.2f)" % h.player.global_position.y)
	await h.shot("verbs_06_on_dumpster")
	for i in 120:
		h.steer(Vector3(0, 0, -1))
		await h.step()
		if h.player.global_position.z < ledge_at.z:
			break
	h.release_all()
	await h.seconds(0.3)
	var on := h.player.global_position
	h.check(on.y > top - 0.1 and absf(on.z - ledge_at.z) < 1.0, "walked off the dumpster onto the ledge (%s)" % str(on))
	await h.shot("verbs_08_ledge")


func test_stolen_goods_hidden_in_a_bin_stay_stolen(h: GameHarness) -> void:
	var watch: Pickup = Game.entity("pickup_watch_1")
	await _face(h, watch.global_position, watch.global_position + Vector3(0, 0, 1), 1.0)
	await h.tap("interact_alt")
	h.check_eq(h.player.stolen, ["watch"] as Array[String], "the watch is stolen goods")
	var bin := _prop("trash_bin", Vector3(-2.6, 0, -20.6))
	await _face(h, bin.global_position, bin.global_position + Vector3(1, 0, 0), 0.9)
	var rows := await _pick(h, "Put Gold Watch", "verbs_07_picker")
	h.note("picker at the bin: %s" % str(rows))
	h.check(rows.size() >= 3, "the picker lists every verb for the bin")
	h.check_eq(bin.contents, [{"id": "watch", "stolen": true}], "the bin holds the stolen watch")
	h.check(h.player.stolen.is_empty() and not "watch" in h.player.inventory, "nothing stolen left on the player")
	await h.seconds(0.4)
	await _pick(h, "Pick up")
	h.check(h.player.carrying == bin, "carrying the bin")
	h.steer(Vector3(-1, 0, 0))
	await h.seconds(1.0)
	h.release_all()
	await h.seconds(0.2)
	var moved_to := h.player.global_position
	await _pick(h, "Put down")
	h.check(h.player.carrying == null and bin.global_position.distance_to(moved_to) < 1.5, "set the bin down where the player walked")
	SaveSystem.save("test_verbs_evidence")
	await SaveSystem.load_slot("test_verbs_evidence")
	bin = _prop("trash_bin", moved_to)
	h.check(bin.global_position.distance_to(moved_to) < 1.5, "the moved bin stays moved after load")
	h.check_eq(bin.contents, [{"id": "watch", "stolen": true}], "the evidence travelled with the bin")
	await _face(h, bin.global_position, bin.global_position + Vector3(0, 0, 1), 0.9)
	await h.tap("interact")
	h.check_eq(h.player.stolen, ["watch"] as Array[String], "taken back out, it is still stolen")


func test_giving_food_to_a_hungry_resident(h: GameHarness) -> void:
	var ped: Humanoid = Game.entity("npc_ped_1")
	var brain: NpcBrain = ped.get_node("Brain")
	brain.routine = []
	ped.hunger = 85.0
	ped.global_position = Vector3(-20, 0.15, 7.5)
	h.player.inventory.assign(["chips"])
	await _face(h, ped.global_position, ped.global_position + Vector3(1, 0, 0), 1.0)
	h.check(h.focus() == ped, "the resident is the focus (got %s)" % str(h.focus()))
	var regard: float = brain.opinions.get("player", 0.0)
	await h.tap("interact")
	h.check(h.player.inventory.is_empty(), "handed the chips over")
	h.check_eq(ped.hunger, 85.0 - Items.def("chips")["nutrition"], "the resident ate them")
	h.check(brain.opinions.get("player", 0.0) > regard, "the resident thinks better of the player")
	h.check(not brain.hostile_to("player"), "and is not hostile")


func test_sitting_on_a_bench_and_getting_up(h: GameHarness) -> void:
	var bench := _prop("bench", Vector3(0, 0, 7.6))
	await _face(h, bench.global_position, bench.global_position - bench.global_basis.z * 2.0, 1.0)
	h.check(h.focus() == bench, "the bench is the focus (got %s)" % str(h.focus()))
	await h.tap("interact")
	h.check(h.player.sitting, "sat down")
	await h.seconds(0.5)
	var seat := h.player.global_position
	h.check(seat.distance_to(bench.global_position) < 0.3, "seated on the bench")
	h.steer(-bench.global_basis.z)
	await h.seconds(1.0)
	h.release_all()
	h.check(not h.player.sitting, "moving stands up")
	h.check(h.player.global_position.distance_to(seat) > 2.0, "and walks away (%.1f m)" % h.player.global_position.distance_to(seat))


func test_pushing_a_dumpster_slides_it_until_a_wall(h: GameHarness) -> void:
	var dumpster := _prop("dumpster", Vector3(-9.6, 0, -20.85))
	var start := dumpster.global_position
	await _face(h, start, start + Vector3(0, 0, -2.0), 1.4)
	await _pick(h, "Push")
	var moved := dumpster.global_position - start
	h.check(moved.z > 0.5 and absf(moved.x) < 0.2, "pushed away from the player (%s)" % str(moved))
	for i in 8:
		await _face(h, dumpster.global_position, dumpster.global_position + Vector3(0, 0, -2.0), 1.4)
		await _pick(h, "Push")
	h.note("dumpster stopped at z %.2f" % dumpster.global_position.z)
	h.check(dumpster.global_position.z - start.z < 8.0 * Verbs.PUSH_STEP, "something stopped it short of nine full pushes (moved %.1f m)" % (dumpster.global_position.z - start.z))


func test_a_door_locked_from_inside_stays_locked(h: GameHarness) -> void:
	var door: Door = Game.entity("door_shop")
	var inward := door.global_basis.z
	await _face(h, door.interact_position(), door.interact_position() + inward * 2.0, 1.0)
	h.check(h.focus() == door, "the door is the focus (got %s)" % str(h.focus()))
	await _pick(h, "Lock")
	h.check(door.locked, "locked the door from inside")
	await _face(h, door.interact_position(), door.interact_position() - inward * 2.0, 1.0)
	var open: Array = Verbs.options(h.player, door).filter(func(o): return o["verb"] == "open")
	h.check(open.size() == 1 and not open[0]["enabled"] and open[0]["reason"] == "locked", "from outside it will not open: %s" % str(open))
	await h.tap("interact")
	h.check(not door.is_open, "E outside leaves it shut")
	SaveSystem.save("test_verbs_lock")
	await SaveSystem.load_slot("test_verbs_lock")
	door = Game.entity("door_shop")
	h.check(door.locked, "still locked after load")
	await _face(h, door.interact_position(), door.interact_position() + inward * 2.0, 1.0)
	await h.tap("interact")
	h.check(not door.locked, "E inside unlocks it")
