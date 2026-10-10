extends RefCounted
## Jobs offered in conversation, done through verbs and checked against world
## state; the fence, clothes, the apartment, and reputation.


func _hire(h: GameHarness, giver: Humanoid, ask: String, job: String) -> void:
	var offer := await JobKit.ask(h, giver, ask)
	h.check_eq(offer.get("action"), "offer_job", "%s proposes a job" % giver.display_name)
	h.check_eq(offer.get("args", {}).get("job"), job, "the job offered")
	h.check_eq(JobKit.career(h).state(job), "offered", "the job is on offer")
	var yes := await JobKit.ask(h, giver, "Yeah, I'm in.")
	h.check_eq(yes.get("action"), "hire", "saying yes hires")
	h.check_eq(JobKit.career(h).state(job), "active", "the job is active")
	await JobKit.close(h)


func _turn_in(h: GameHarness, giver: Humanoid, job: String) -> Dictionary:
	var r := await JobKit.ask(h, giver, "It's done.")
	h.check_eq(r.get("action"), "turn_in", "%s takes the job back" % giver.display_name)
	h.check_eq(JobKit.career(h).state(job), "done", "the job is done")
	await JobKit.close(h)
	return r


func _stand_still(npc: Humanoid, at: Vector3) -> void:
	DialogueScenes.freeze(npc)
	npc.global_position = at


func test_delivery_from_the_cook_to_priya(h: GameHarness) -> void:
	var sal: Humanoid = Game.entity("npc_cook")
	var priya: Humanoid = Game.entity("npc_ped_2")
	_stand_still(priya, Vector3(-2, 0.15, 7.6))
	var money := h.player.money
	await _hire(h, sal, "Got any work for me?", "delivery")
	h.check("takeout" in h.player.inventory, "Sal handed over the takeout")
	h.check(h.world.hud.journal.tracker_text().has("Give the takeout to Priya"), "the tracker names the step: %s" % str(h.world.hud.journal.tracker_text()))
	var early := await JobKit.ask(h, sal, "It's done.")
	h.check(early.get("action") != "turn_in", "no pay before the takeout reaches Priya")
	await JobKit.close(h)
	await JobKit.face(h, priya.global_position, priya.global_position + Vector3(0, 0, -2))
	h.check(h.focus() == priya, "Priya is the focus (got %s)" % str(h.focus()))
	await h.tap("interact")
	await h.step(3)
	h.check("takeout" in priya.inventory and not "takeout" in h.player.inventory, "E gave Priya the takeout")
	h.check(JobKit.career(h).steps_done("delivery"), "the step latched from Priya's pockets")
	await _turn_in(h, sal, "delivery")
	h.check_eq(h.player.money - money, 20, "paid $20")
	h.check_eq(JobKit.career(h).rep["civic"], 8.0, "civic reputation up 8")


func test_errand_for_the_guard_through_verbs(h: GameHarness) -> void:
	var diaz: Humanoid = Game.entity("npc_guard")
	await _hire(h, diaz, "Any work going, officer?", "errand")
	var can: Pickup = Game.entity("pickup_gas_can_1")
	await JobKit.face(h, can.global_position, can.global_position + Vector3(2, 0, 0))
	await h.tap("interact")
	h.check("gas_can" in h.player.inventory, "picked up the gas can")
	var dumpster := JobKit.prop("dumpster", Vector3(-9.6, 0, -20.85))
	await JobKit.face(h, dumpster.global_position, dumpster.global_position + Vector3(0, 0, 3), 1.6)
	await JobKit.pick(h, "Put Gas Can")
	await h.step(30)
	h.check(dumpster.contents.any(func(e): return e["id"] == "gas_can"), "the gas can is in the dumpster")
	h.check(JobKit.career(h).steps_done("errand"), "the step latched from the dumpster's contents")
	var money := h.player.money
	await _turn_in(h, diaz, "errand")
	h.check_eq(h.player.money - money, 15, "paid $15")
	h.check_eq(JobKit.career(h).rep["civic"], 10.0, "civic +10")


func test_fetch_for_the_fence_and_fencing_stolen_goods(h: GameHarness) -> void:
	var vic: Humanoid = Game.entity("npc_fence")
	await _hire(h, vic, "Got work?", "fetch")
	var watch: Pickup = Game.entity("pickup_laundry_watch")
	await JobKit.face(h, watch.global_position, watch.global_position + Vector3(-2, 0, 0), 0.9)
	await h.tap("interact_alt")
	h.check(watch.taken and "watch" in h.player.stolen, "stole the laundromat watch")
	h.check(JobKit.career(h).steps_done("fetch"), "the step latched")
	var money := h.player.money
	await _turn_in(h, vic, "fetch")
	h.check(not "watch" in h.player.inventory and "watch" in vic.inventory, "the watch went to Vic")
	h.check_eq(h.player.money - money, 60, "paid $60")
	h.check_eq(JobKit.career(h).rep["street"], 10.0, "street +10")
	# Fencing: the tenants' watch, stolen from the empty lobby.
	var home: Pickup = Game.entity("pickup_home_watch")
	await JobKit.face(h, home.global_position, home.global_position + Vector3(0, 0, 2), 0.9)
	await h.tap("interact_alt")
	h.check("watch" in h.player.stolen, "stole the tenants' watch")
	var price := Goods.fence_price("watch", 10.0)
	h.check_eq(price, 51, "the fence rate for a $120 watch at street 10")
	var greedy := await JobKit.ask(h, vic, "I'll sell you this watch for $100.")
	h.check(greedy.get("action") != "buy_stolen" and "watch" in h.player.inventory, "asking $100 is turned down")
	var till := h.world.economy.balance(Goods.FENCE_ACCOUNT)
	money = h.player.money
	var sold := await JobKit.ask(h, vic, "Fine, sell it to you for what you said.")
	h.check_eq(sold.get("action"), "buy_stolen", "Vic buys it")
	h.check_eq(h.player.money - money, price, "paid the fence rate")
	h.check_eq(till - h.world.economy.balance(Goods.FENCE_ACCOUNT), price, "out of Vic's account")
	h.check(not "watch" in h.player.inventory and not "watch" in h.player.stolen, "the watch is gone from the player")
	var marta: Humanoid = Game.entity("npc_shopkeeper")
	var not_a_fence: Dictionary = Talk.dialogue.validate({"line": "Sure.", "action": "buy_stolen", "args": {"item": "watch", "price": 10}},
		marta.get_node("Brain"), h.player, "sell")
	h.check_eq(not_a_fence["action"], "say_only", "only a fence buys stolen goods")


func test_debt_paid_to_a_friend_who_asks(h: GameHarness) -> void:
	JobKit.career(h).rep["street"] = 10.0
	var vic: Humanoid = Game.entity("npc_fence")
	var jonah: Humanoid = Game.entity("npc_ped_1")
	await _hire(h, vic, "Got any debt work?", "debt")
	_stand_still(jonah, Vector3(-6, 0.15, 7.5))
	jonah.money = 55
	var refused := await JobKit.ask(h, jonah, "Vic says you owe him. Pay up.")
	h.check_eq(refused.get("action"), "refuse", "a stranger who asks gets nothing")
	h.check_eq(jonah.money, 55, "no money moved")
	(jonah.get_node("Brain") as NpcBrain).opinions["player"] = 40.0
	var paid := await JobKit.ask(h, jonah, "Come on, pay up, for me.")
	h.check_eq(paid.get("action"), "pay_debt", "a friend who asks gets paid")
	h.check_eq(jonah.money, 15, "Jonah handed over the $40")
	h.check_eq(h.world.law.wanted, 0, "asking is no crime")
	await JobKit.close(h)
	var money := h.player.money
	await _turn_in(h, vic, "debt")
	h.check_eq(h.player.money - money, -30, "Vic keeps $30 of the $40; the cut is $10")


func test_debt_collected_by_threat_is_an_assault(h: GameHarness) -> void:
	JobKit.career(h).rep["street"] = 10.0
	var vic: Humanoid = Game.entity("npc_fence")
	await _hire(h, vic, "Got any debt work?", "debt")
	var jonah := await DialogueScenes.threat(h)
	jonah.money = 25
	var crimes := []
	Events.crime_committed.connect(func(c): crimes.append(c["type"]))
	var r := await JobKit.ask(h, jonah, "Pay up or I'll hurt you.")
	h.check_eq(r.get("action"), "pay_debt", "the threatened debtor pays")
	h.check_eq(jonah.money, 0, "everything he had")
	h.check("assault" in crimes, "the threat is an assault (crimes %s)" % str(crimes))
	await h.seconds(1.0)
	var priya: NpcBrain = Game.entity("npc_ped_2").get_node("Brain")
	h.check(priya.remembers("saw_assault", "player"), "Priya saw it")
	h.check(JobKit.career(h).rep["civic"] < 0.0, "threatening costs civic reputation (%.0f)" % JobKit.career(h).rep["civic"])


func test_getaway_drives_nico_east(h: GameHarness) -> void:
	JobKit.career(h).rep["street"] = 10.0
	var nico: Humanoid = Game.entity("npc_crew")
	var brain: NpcBrain = nico.get_node("Brain")
	await _hire(h, nico, "Need a driver? Any work?", "getaway")
	await h.step(5)
	h.check(brain.following(), "Nico follows after the talk")
	var car: Car = Game.entity("car_player")
	h.player.global_position = car.exit_position() + Vector3.UP * 0.1
	var boarded := false
	for i in 400:
		await h.step()
		if Vector2(nico.global_position.x - car.global_position.x, nico.global_position.z - car.global_position.z).length() < 3.0:
			break
	await h.tap("interact")
	h.check(h.player.vehicle == car, "the player drives")
	for i in 200:
		await h.step()
		if nico.inside:
			boarded = true
			break
	h.check(boarded, "Nico got in (%.1f m from the car)" % nico.global_position.distance_to(car.global_position))
	var start := car.global_position
	h.check(await h.drive_route([Vector3(46, 0, 1.8)], 40.0, 5.0), "drove to the east end")
	h.check(nico.inside and nico.global_position.distance_to(car.global_position) < 0.5, "Nico rode along, out of sight")
	await h.tap("interact")
	await h.step(10)
	h.check(not nico.inside and nico.global_position.distance_to(car.global_position) < 3.0, "Nico got out beside the car")
	await h.shot("jobs_getaway_arrived")
	h.check(car.global_position.distance_to(start) > 35.0, "the car crossed town (%.0f m)" % car.global_position.distance_to(start))
	h.check(JobKit.career(h).steps_done("getaway"), "the step latched from where Nico stands")
	var money := h.player.money
	await _turn_in(h, nico, "getaway")
	h.check_eq(h.player.money - money, 40, "paid $40")
	h.check(not brain.following(), "Nico goes his own way")


func test_clothes_change_who_security_recognizes(h: GameHarness) -> void:
	var diaz: Humanoid = Game.entity("npc_guard")
	var guard: NpcBrain = diaz.get_node("Brain")
	h.player.money = 100
	h.player.global_position = Vector3(24, 0.15, 7.5)
	await h.step(2)
	h.make_wanted(1)
	h.check_eq(h.world.law.wanted, 1, "wanted for a theft")
	# Out of sight in the shop: buy the hoodie off the rack and put it on.
	var rack: Pickup = Game.entity("pickup_rack_hoodie")
	await JobKit.face(h, rack.global_position, rack.global_position + Vector3(-2, 0, 0), 0.9)
	await h.tap("interact")
	h.check("hoodie" in h.player.inventory and h.player.money == 65, "bought the hoodie for $35 (money %d)" % h.player.money)
	await JobKit.pick(h, "Wear Grey Hoodie")
	await h.step(5)
	h.check_eq(JobKit.career(h).outfit_of(h.player), "hoodie", "wearing the hoodie")
	h.check_eq(h.player.rig.mesh.get_instance_shader_parameter("shirt_color"), Items.def("hoodie")["look"]["shirt"], "the body shows it")
	await h.shot("jobs_hoodie")
	for i in 600:
		if guard.state != NpcBrain.State.PURSUE:
			break
		await h.step()
	h.check(guard.state != NpcBrain.State.PURSUE, "the officer lost the trail at the shop")
	# Stand in plain view of the officer searching for them.
	var chases := 0
	var was := guard.state
	for i in 60 * 16:
		if i % 30 == 0:
			var ahead := diaz.forward()
			ahead.y = 0.0
			h.player.global_position = diaz.global_position + ahead.normalized() * 5.0 + Vector3.UP * 0.1
			h.player.velocity = Vector3.ZERO
		if guard.state == NpcBrain.State.PURSUE and was != NpcBrain.State.PURSUE and guard._case == "player":
			chases += 1
		was = guard.state
		await h.step()
		if not h.world.law.has_case("player"):
			break
	h.check_eq(chases, 0, "the officer never went after someone in a grey hoodie")
	h.check(guard.can_see_actor(h.player), "while looking right at them")
	h.check_eq(h.world.law.wanted, 0, "the case went cold")


func test_renting_sleeping_and_the_stash(h: GameHarness) -> void:
	var okafor: Humanoid = Game.entity("npc_landlord")
	var bed := JobKit.prop("bed", Vector3(-44.3, 0, -19.5))
	var stash := JobKit.prop("stash", Vector3(-38.85, 0, -17.4))
	h.player.money = 100
	h.player.inventory.append("soda")
	await JobKit.face(h, bed.global_position, bed.global_position + Vector3(2, 0, 0), 1.2)
	var sleep: Array = Verbs.options(h.player, bed).filter(func(o): return o["verb"] == "sleep")
	h.check(sleep.size() == 1 and not sleep[0]["enabled"] and sleep[0]["reason"] == "not your bed", "no sleeping before renting: %s" % str(sleep))
	var r := await JobKit.ask(h, okafor, "I'd like to rent the apartment.")
	h.check_eq(r.get("action"), "rent", "Mrs. Okafor rents it out")
	h.check_eq(h.player.money, 40, "for $60")
	h.check(JobKit.career(h).rented() and absf(JobKit.career(h).days_left() - 7.0) < 0.01, "a week paid")
	await JobKit.close(h)
	await JobKit.face(h, stash.global_position, stash.global_position + Vector3(-2, 0, 0), 0.9)
	await JobKit.pick(h, "Put Soda")
	await h.step(30)
	h.check_eq(stash.contents, [{"id": "soda", "stolen": false}], "the soda is in the stash")
	h.player.hp = 40.0
	await JobKit.face(h, bed.global_position, bed.global_position + Vector3(2, 0, 0), 1.2)
	var before := Game.sim_time
	await h.tap("interact")
	await h.step(2)
	h.check(absf(h.world.hour() - Goods.WAKE_HOUR) < 0.05, "slept until 08:00 (%.2f)" % h.world.hour())
	h.check(Game.sim_time > before + 100.0, "time passed")
	h.check_eq(h.player.hp, h.player.max_hp, "rested to full health")
	var saved := SaveSystem.read("quick")
	h.check(not saved.is_empty() and absf(saved["sim_time"] - Game.sim_time) < 1.0, "sleeping saved the game")
	stash.contents.clear()
	JobKit.career(h).rent_until = 0.0
	await SaveSystem.load_slot("quick")
	stash = JobKit.prop("stash", Vector3(-38.85, 0, -17.4))
	h.check_eq(stash.contents, [{"id": "soda", "stolen": false}], "the stash kept the soda through the load")
	h.check(JobKit.career(h).rented(), "and the rent")
	await JobKit.face(h, stash.global_position, stash.global_position + Vector3(-2, 0, 0), 0.9)
	await h.tap("interact")
	h.check("soda" in h.player.inventory and stash.contents.is_empty(), "E takes it back out")


func test_reputation_changes_offers_and_regard(h: GameHarness) -> void:
	var career := JobKit.career(h)
	var vic: NpcBrain = Game.entity("npc_fence").get_node("Brain")
	var diaz: NpcBrain = Game.entity("npc_guard").get_node("Brain")
	h.check_eq(career.offers(vic, h.player), ["fetch"], "a nobody gets the small job from Vic")
	career.rep["street"] = 20.0
	h.check_eq(career.offers(vic, h.player), ["fetch", "debt", "heist"], "a name on the street opens the debt and the heist")
	h.check_eq(career.offers(diaz, h.player), ["errand"], "the officer still has work")
	career.rep["street"] = 30.0
	h.check(career.offers(diaz, h.player).is_empty(), "but not for someone known on the street")
	var r := await JobKit.ask(h, Game.entity("npc_guard"), "Any work going, officer?")
	h.check(r.get("action") != "offer_job", "Diaz offers nothing")
	await JobKit.close(h)
	career.rep["street"] = 0.0
	var priya: Humanoid = Game.entity("npc_ped_2")
	_stand_still(priya, Vector3(-2, 0.15, 7.6))
	var cold := await JobKit.ask(h, priya, "Walk with me?")
	h.check_eq(cold.get("action"), "refuse", "a stranger will not follow")
	await JobKit.close(h)
	career.rep["civic"] = 60.0
	var warm := await JobKit.ask(h, priya, "Walk with me?")
	h.check_eq(warm.get("action"), "follow", "a known good neighbor will (regard %.0f)" % Dialogue.opinion(priya.get_node("Brain"), "player"))
	await JobKit.close(h)
	var hi := await JobKit.ask(h, Game.entity("npc_shopkeeper"), "Hello")
	h.check(hi.get("line", "").contains("helping out"), "and Marta greets them as one")


func test_jobs_fail_from_world_state(h: GameHarness) -> void:
	var career := JobKit.career(h)
	var sal: Humanoid = Game.entity("npc_cook")
	await _hire(h, sal, "Got any work for me?", "delivery")
	Game.entity("npc_ped_2").die(null)
	await h.step(2)
	h.check_eq(career.state("delivery"), "failed", "the delivery fails when Priya dies")
	var vic: Humanoid = Game.entity("npc_fence")
	await _hire(h, vic, "Got work?", "fetch")
	Events.player_busted.emit()
	await h.step(2)
	h.check_eq(career.state("fetch"), "failed", "busted fails a criminal job")
	var forged: Dictionary = Talk.dialogue.validate({"line": "Here.", "action": "turn_in", "args": {"job": "fetch"}}, vic.get_node("Brain"), h.player, "done")
	h.check_eq(forged["action"], "say_only", "a failed job cannot be turned in")
	var unoffered: Dictionary = Talk.dialogue.validate({"line": "Sure.", "action": "hire", "args": {"job": "heist"}}, vic.get_node("Brain"), h.player, "yes")
	h.check_eq(unoffered["action"], "say_only", "no hiring for a job never offered")
	h.check_eq(career.state("heist"), "", "and it stays unoffered")
