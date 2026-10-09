extends RefCounted
## Regressions for defects found by the independent review (2026-10-09).


func _guard() -> Humanoid:
	return Game.entity("npc_guard")


func _report(h: GameHarness, type: String) -> Dictionary:
	var crime := h.world.law.commit(h.player, type, h.player.global_position)
	Events.crime_reported.emit(_guard(), crime)
	return crime


func test_guard_sees_a_driver(h: GameHarness) -> void:
	var guard := _guard()
	var car: Car = Game.entity("car_player")
	guard.global_position = Vector3(-1.5, 0.15, 10.5)
	guard.rotation.y = 0.0
	h.player.enter_vehicle(car)
	await h.step(5)
	h.check(guard.get_node("Brain").can_see_actor(h.player), "guard 8 m away facing the car sees its driver")


func test_load_while_wasted_still_respawns(h: GameHarness) -> void:
	h.player.take_damage(500.0, null, h.player.global_position, Vector3.FORWARD)
	await h.step(2)
	SaveSystem.save("test_wasted")
	await SaveSystem.load_slot("test_wasted")
	await h.seconds(4.0)
	h.check(not h.player.dead, "player respawned after loading a save made while dead")
	h.check_eq(h.world.hud._banner.text, "", "outcome banner cleared")


func test_load_with_wanted_resumes_pursuit(h: GameHarness) -> void:
	_report(h, "theft")
	await h.seconds(0.5)
	SaveSystem.save("test_wanted")
	await SaveSystem.load_slot("test_wanted")
	await h.step(3)
	var st: int = _guard().get_node("Brain").state
	h.check_eq(h.world.law.wanted, 1, "wanted restored")
	h.check(st in [NpcBrain.State.RESPOND, NpcBrain.State.PURSUE, NpcBrain.State.SEARCH], "guard still on the case after load (state %d)" % st)


func test_hostile_pedestrian_flees_away_from_player(h: GameHarness) -> void:
	var ped: Humanoid = Game.entity("npc_ped_2")
	ped.global_position = Vector3(12, 0.15, 7.0)
	h.player.global_position = Vector3(16, 0.15, 7.0)
	h.world.factions.adjust("civilian", "player", -100.0)
	ped.rotation.y = -PI / 2
	var start := ped.global_position.distance_to(h.player.global_position)
	var closest := start
	for i in 90:
		await h.step()
		closest = minf(closest, ped.global_position.distance_to(h.player.global_position))
	var end := ped.global_position.distance_to(h.player.global_position)
	h.check(closest >= start - 0.3, "fleeing pedestrian never closes on the player (closest %.1f m, start %.1f m)" % [closest, start])
	h.check(end > start + 3.0, "and ends farther away (%.1f m)" % end)


func test_cleared_crimes_do_not_re_raise_wanted(h: GameHarness) -> void:
	var crime := _report(h, "theft")
	h.world.law.clear()
	Events.crime_reported.emit(_guard(), crime)
	h.check_eq(h.world.law.wanted, 0, "a late report of an already-cleared crime is ignored")


func test_witness_reports_every_crime_seen_while_reporting(h: GameHarness) -> void:
	var keeper: Humanoid = Game.entity("npc_shopkeeper")
	var reported := []
	Events.crime_reported.connect(func(r, c): if r == keeper: reported.append(c["type"]))
	h.player.global_position = keeper.global_position + Vector3(3.5, 0.0, 0.5)
	await h.step(3)
	h.world.law.commit(h.player, "theft", h.player.global_position, "shop")
	await h.seconds(0.5)
	h.world.law.commit(h.player, "vandalism", h.player.global_position, "shop")
	await h.seconds(4.0)
	h.check("theft" in reported and "vandalism" in reported, "both crimes reported, got %s" % str(reported))


func test_empty_gun_clicks_at_fire_rate(h: GameHarness) -> void:
	h.player.ammo = 0
	h.player.reserve = 0
	var clicks := [0]
	var click := Sfx.stream("click")
	h.world.child_entered_tree.connect(func(n): if n is AudioStreamPlayer3D and n.stream == click: clicks[0] += 1)
	h.aim_at(h.player.global_position + Vector3(0, 1.3, -5))
	h.press("fire")
	await h.seconds(1.0)
	h.release("fire")
	h.check(clicks[0] <= 7, "dry-fire clicks limited to the fire rate (%d in 1 s)" % clicks[0])


func test_one_kill_is_one_grievance(h: GameHarness) -> void:
	await h.set_hour(4.0)
	var witness: Humanoid = Game.entity("npc_ped_1")
	var victim: Humanoid = Game.entity("npc_ped_2")
	witness.global_position = Vector3(0, 0.15, 7.5)
	witness.rotation.y = PI / 2
	victim.global_position = Vector3(-6, 0.15, 7.5)
	h.player.global_position = Vector3(-4, 0.15, 7.5)
	await h.step(3)
	# The witness's routine may have turned it away during those steps.
	witness.global_position = Vector3(0, 0.15, 7.5)
	witness.rotation.y = PI / 2
	var witnesses := {}
	Events.crime_witnessed.connect(func(w, _c): if w.faction == "civilian": witnesses[w] = true)
	var dir := (victim.global_position - h.player.global_position).normalized()
	Events.noise.emit(h.player.global_position, 38.0, "gunshot", h.player)
	victim.take_damage(500.0, h.player, victim.global_position + Vector3.UP, dir)
	await h.step(2)
	h.check(witnesses.size() >= 1, "the kill was witnessed")
	h.check(witness in witnesses, "the bystander saw it")
	h.check_eq(witness.get_node("Brain").opinions.get("player", 0.0), -90.0, "the bystander holds one kill as one murder (3 x 30), not a sum")
	h.check_eq(victim.get_node("Brain").opinions.get("player", 0.0), -60.0, "the victim only saw the assault before dying")


func test_npc_door_does_not_close_on_a_player_in_the_doorway(h: GameHarness) -> void:
	var door: Door = Game.entity("door_shop")
	var keeper: Humanoid = Game.entity("npc_shopkeeper")
	keeper.global_position = door.interact_position() + Vector3(0, 0, -0.8)
	await h.step(3)
	h.check(door.is_open, "NPC near the door opened it")
	h.player.global_position = door.interact_position() + Vector3(0, 0.1, 0.0)
	keeper.global_position = Vector3(-15.0, 0.05, -13.2)
	await h.seconds(4.0)
	h.check(door.is_open, "door stays open while the player stands in the doorway")


func test_shooting_an_owned_car_is_a_crime(h: GameHarness) -> void:
	var car: Car = Game.entity("car_civ_1")
	var crimes := []
	Events.crime_committed.connect(func(c): crimes.append(c["type"]))
	car.take_damage(34.0, h.player, car.global_position + Vector3.UP, Vector3.FORWARD)
	h.check("vandalism" in crimes, "damaging a civilian's car is vandalism (%s)" % str(crimes))
	crimes.clear()
	Game.entity("car_player").take_damage(34.0, h.player, car.global_position, Vector3.FORWARD)
	h.check(crimes.is_empty(), "damaging your own car is not")


## The body acts on the previous frame's intent (controllers run after it), so
## a staged NPC needs its intent cleared as well as its velocity.
func test_idle_npc_keeps_its_facing(h: GameHarness) -> void:
	await h.set_hour(4.0)
	var ped: Humanoid = Game.entity("npc_ped_2")
	(ped.get_node("Brain") as NpcBrain).routine = []
	ped.global_position = Vector3(2, 0.15, 7.5)
	ped.velocity = Vector3.ZERO
	ped.move_dir = Vector3.ZERO
	ped.rotation.y = PI / 2
	var yaws := []
	for i in 10:
		await h.step()
		yaws.append(snappedf(ped.rotation.y, 0.01))
	h.note("yaw per frame: %s, velocity %s" % [str(yaws), str(ped.velocity)])
	h.check(absf(angle_difference(ped.rotation.y, PI / 2)) < 0.05, "an idle NPC does not turn on its own")
