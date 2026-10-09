extends RefCounted
## NPC crime (backlog 3.2): a hungry resident with no money shoplifts, the
## shopkeeper reports them, and the guard pursues and arrests that resident.
## The law keeps one case per suspect, so the player's wanted level stays 0.


func _broke_hungry_stroller(h: GameHarness) -> Humanoid:
	await h.set_hour(15.0)
	for n in h.tree.get_nodes_in_group("npc"):
		if not n.persist_id.begins_with("res_") or n.inside:
			continue
		var brain: NpcBrain = n.get_node("Brain")
		if brain.schedule[Population.current(brain.schedule, 15.0)]["do"] == "stroll":
			n.hunger = 90.0
			n.money = 0
			return n
	return null


func test_broke_resident_shoplifts_and_is_arrested(h: GameHarness) -> void:
	var thief := await _broke_hungry_stroller(h)
	h.check(thief != null, "found a strolling resident")
	if thief == null:
		return
	var id := thief.persist_id
	var reports := []
	Events.crime_reported.connect(func(r, c): if c["actor_id"] == id: reports.append([r.persist_id, c["type"]]))
	var law: Law = h.world.law
	for i in 60 * 60:
		await h.step()
		if law.has_case(id):
			break
	h.note("%s hunger %.0f, reports %s" % [thief.display_name, thief.hunger, str(reports)])
	h.check(["npc_shopkeeper", "theft"] in reports, "the shopkeeper reported the resident's theft")
	h.check(thief.hunger < NpcBrain.HUNGRY, "the thief ate what they stole (hunger %.0f)" % thief.hunger)
	h.check(law.has_case(id), "the law opened a case on the resident")
	h.check_eq(law.wanted, 0, "the player is not wanted for it")
	var guard_brain: NpcBrain = Game.entity("npc_guard").get_node("Brain")
	h.check(guard_brain._case == id, "the guard is on the resident's case")
	await h.seconds(1.0)
	await h.shot("npc_crime_01_reported")

	SaveSystem.save("test_npc_crime")
	await SaveSystem.load_slot("test_npc_crime")
	await h.step(3)
	law = h.world.law
	thief = Game.entity(id)
	guard_brain = Game.entity("npc_guard").get_node("Brain")
	h.check(law.has_case(id), "the resident's case survives save and load")
	h.check(guard_brain._case == id and guard_brain.engaged(), "the guard resumes the chase after load (state %d)" % guard_brain.state)

	var arrested := []
	law.arrested.connect(func(s, o): arrested.append([s.persist_id, o.persist_id]))
	var max_wanted := 0
	for i in 40 * 60:
		await h.step()
		max_wanted = maxi(max_wanted, law.wanted)
		if not arrested.is_empty():
			break
	h.note("arrests %s, guard %.1f m from the thief" % [str(arrested), Game.entity("npc_guard").global_position.distance_to(thief.global_position)])
	h.check_eq(arrested, [[id, "npc_guard"]], "the guard arrested the resident")
	h.check_eq(max_wanted, 0, "the player stayed unwanted throughout")
	h.check(not law.has_case(id), "the arrest closed the case")
	h.check_eq(thief.get_node("Brain").state, NpcBrain.State.DETAINED, "the resident is held")
	await h.step(10)
	await h.shot("npc_crime_02_arrested")
	await h.seconds(NpcBrain.DETAIN_TIME + 1.0)
	h.check_eq(thief.get_node("Brain").state, NpcBrain.State.ROUTINE, "and let go afterwards")


func test_resident_with_money_does_not_steal(h: GameHarness) -> void:
	var buyer := await _broke_hungry_stroller(h)
	if buyer == null:
		return
	buyer.money = 20
	var thefts := []
	Events.crime_committed.connect(func(c): if c["actor"] == buyer: thefts.append(c["type"]))
	for i in 40 * 60:
		await h.step()
		if buyer.hunger < NpcBrain.HUNGRY:
			break
	h.check(buyer.hunger < NpcBrain.HUNGRY, "the resident ate")
	h.check(thefts.is_empty(), "and paid instead of stealing (%s)" % str(thefts))
