extends RefCounted
## Residents' lives: relationships, traits, needs, mood and what a death does.


func _life(h: GameHarness) -> Life:
	return h.world.economy.life


func _brain(id: String) -> NpcBrain:
	return Game.entity(id).get_node("Brain")


## Takes a resident out of its day and stands it at `pos`, outdoors and idle.
func _pin(id: String, pos: Vector3, traits: Array = []) -> NpcBrain:
	var n: Humanoid = Game.entity(id)
	var b: NpcBrain = n.get_node("Brain")
	b.schedule = []
	b.traits = traits
	n.set_inside(false)
	n.global_position = pos
	n.velocity = Vector3.ZERO
	n.move_dir = Vector3.ZERO
	n.rotation.y = 0.0
	b._enter(NpcBrain.State.ROUTINE)
	return b


## Ids of residents with no tie to any id in `others` or each other.
func _strangers(h: GameHarness, others: Array, count: int) -> Array:
	var out := []
	for n in Life.residents(h.tree):
		var id: String = n.persist_id
		if id in others or (others + out).any(func(o): return not _life(h).relation(id, o).is_empty()):
			continue
		out.append(id)
		if out.size() == count:
			break
	return out


func test_an_open_diner_never_sells_its_till(h: GameHarness) -> void:
	await h.set_hour(13.0)
	await h.seconds(1.0)
	var till: Pickup = Game.entity("pickup_diner_till")
	h.check(till.vendor() != null, "the diner's vendor is at work")
	var takings := h.world.economy.balance("diner")
	var money := h.player.money
	await JobKit.face(h, till.global_position, till.global_position + Vector3(0, 0, 2), 0.9)
	h.check(not Verbs.options(h.player, till).any(func(o): return o["verb"] == "buy"), "no buy option on a working till")
	await h.tap("interact")
	await h.step(2)
	h.check(not till.taken, "E leaves the till where it is")
	h.check_eq(h.player.money, money, "E pays the player nothing")
	h.check_eq(h.world.economy.balance("diner"), takings, "the takings stay in the till")


func test_housemates_and_coworkers_are_tied_and_ties_persist(h: GameHarness) -> void:
	var life := _life(h)
	var kinds := {}
	var mismatched := []
	for n in Life.residents(h.tree):
		var b: NpcBrain = n.get_node("Brain")
		h.check(not b.traits.is_empty(), "%s has a trait" % n.persist_id)
		for t in life.ties(n.persist_id):
			kinds[t["kind"]] = kinds.get(t["kind"], 0) + 1
			var o: NpcBrain = _brain(t["id"])
			if t["kind"] in ["family", "partner"] and o._home() != b._home():
				mismatched.append([n.persist_id, t["id"], t["kind"]])
	h.note("tie ends by kind: %s" % str(kinds))
	for k in ["family", "partner", "coworker", "friend", "rival"]:
		h.check(kinds.get(k, 0) > 0, "some residents are %s" % k)
	h.check(mismatched.is_empty(), "family and partners share a home (%s)" % str(mismatched))
	var pair: Array = life.relations.keys()[0].split("|")
	var before := life.strength(pair[0], pair[1])
	life.nudge(pair[0], pair[1], -7.0)
	SaveSystem.save("test_life_ties")
	await SaveSystem.load_slot("test_life_ties")
	h.check_eq(_life(h).strength(pair[0], pair[1]), before - 7.0, "a changed tie survives save and load")


func test_seeing_a_friend_hurt_makes_a_rival(h: GameHarness) -> void:
	await h.set_hour(4.0)
	var ids := _strangers(h, [], 4)
	var friend: String = ids[0]
	var victim: String = ids[1]
	var attacker: String = ids[2]
	var stranger: String = ids[3]
	_life(h).relate(friend, victim, "friend")
	var base := Vector3(-3.0, 0.15, 7.5)
	var wf := _pin(friend, base + Vector3(-1, 0, 5))
	var ws := _pin(stranger, base + Vector3(1, 0, 5))
	_pin(victim, base)
	var a := _pin(attacker, base + Vector3(0, 0, 0.9))
	h.player.global_position = Vector3(-40, 0.15, -30)
	await h.step(3)
	a.body.swing()
	await h.step(3)
	var of_friend: float = wf.opinions.get(attacker, 0.0)
	var of_stranger: float = ws.opinions.get(attacker, 0.0)
	h.note("regard for the attacker: friend %.0f, stranger %.0f; tie %s" % [of_friend, of_stranger, str(_life(h).relation(friend, attacker))])
	h.check(of_stranger < 0.0, "a stranger who saw it thinks less of the attacker")
	h.check(of_friend < of_stranger - 5.0, "the victim's friend holds it against them more")
	h.check_eq(_life(h).relation(friend, attacker).get("kind", ""), "rival", "the attacker is now the friend's rival")


func _mugging(h: GameHarness, witness_traits: Array) -> Dictionary:
	await h.set_hour(4.0)
	var ids := _strangers(h, [], 3)
	var base := Vector3(-3.0, 0.15, 7.5)
	_pin(ids[1], base, [])
	Game.entity(ids[1]).money = 30
	var w := _pin(ids[2], base + Vector3(-6, 0, 0), witness_traits)
	var m := _pin(ids[0], base + Vector3(0, 0, 3), [])
	h.player.global_position = Vector3(-40, 0.15, -30)
	await h.step(3)
	var start := w.body.global_position.distance_to(m.body.global_position)
	m.mug(Game.entity(ids[1]))
	var states := {}
	var closest := start
	var farthest := start
	for i in 60 * 12:
		await h.step()
		states[w.state] = true
		if m.body.hp < m.body.max_hp:
			break
		var d := w.body.global_position.distance_to(m.body.global_position)
		closest = minf(closest, d)
		farthest = maxf(farthest, d)
	return {"witness": w, "mugger": m, "victim": Game.entity(ids[1]), "states": states, "start": start, "closest": closest, "farthest": farthest}


func test_a_brave_resident_confronts_a_mugger(h: GameHarness) -> void:
	var r := await _mugging(h, ["brave"])
	var mugger: Humanoid = r["mugger"].body
	h.note("brave: %.1f m at start, closest %.1f m, mugger hp %.0f" % [r["start"], r["closest"], mugger.hp])
	h.check(r["victim"].money == 0, "the mugger took the victim's cash")
	h.check(r["states"].has(NpcBrain.State.CONFRONT), "the brave witness stepped in")
	h.check(r["closest"] < 1.6, "and closed to arm's length")
	h.check(mugger.hp < mugger.max_hp, "and landed a blow")


func test_a_timid_resident_flees_a_mugger(h: GameHarness) -> void:
	var r := await _mugging(h, ["timid"])
	h.note("timid: %.1f m at start, closest %.1f m, farthest %.1f m" % [r["start"], r["closest"], r["farthest"]])
	h.check(r["states"].has(NpcBrain.State.FLEE), "the timid witness ran")
	h.check(not r["states"].has(NpcBrain.State.CONFRONT), "and never stepped in")
	h.check(r["closest"] > r["start"] - 1.0, "never got closer to the mugger")
	h.check(r["farthest"] > r["start"] + 4.0, "and put distance between them")


func _told_by(teller: NpcBrain, ids: Array) -> int:
	return ids.filter(func(id): return _brain(id).memory.any(func(m): return m.get("from", "") == teller.body.persist_id)).size()


func _gossip_run(h: GameHarness, traits: Array) -> Dictionary:
	await h.set_hour(4.0)
	var ids := _strangers(h, [], 5)
	var base := Vector3(-3.0, 0.15, 7.5)
	var teller := _pin(ids[0], base, traits)
	var listeners: Array = ids.slice(1)
	for i in listeners.size():
		var listener := _pin(listeners[i], base + Vector3(cos(i * TAU / 4.0), 0, sin(i * TAU / 4.0)) * 1.4)
		Agency.of().rest(&"gossip", Interp.of().store.eid_of(listener.body), INF)
	h.player.global_position = Vector3(-40, 0.15, -30)
	teller.remember("saw_assault", "player", base, 2.0)
	await h.seconds(6.0)
	var heard: Array = listeners.map(func(id): return _brain(id).memory.filter(func(m): return m.get("from", "") == teller.body.persist_id))
	var strength := 0.0
	for hm in heard:
		if not hm.is_empty():
			strength = hm[0]["strength"]
	return {"told": _told_by(teller, listeners), "strength": strength}


func test_a_gossip_spreads_word_faster(h: GameHarness) -> void:
	var plain := await _gossip_run(h, [])
	await h.teardown()
	await h.boot()
	var gossip := await _gossip_run(h, ["gossip"])
	h.note("in 6 s a plain teller told %d, a gossip %d; story strength %.2f vs %.2f" % [plain["told"], gossip["told"], plain["strength"], gossip["strength"]])
	h.check(gossip["told"] > plain["told"], "the gossip told more people")
	h.check(gossip["strength"] > plain["strength"], "and the story lost less in the telling")


func test_a_lawful_resident_reports_even_a_friend(h: GameHarness) -> void:
	await h.set_hour(4.0)
	var ids := _strangers(h, [], 3)
	var thief: String = ids[0]
	_life(h).relate(thief, ids[1], "family")
	_life(h).relate(thief, ids[2], "family")
	var base := Vector3(-3.0, 0.15, 7.5)
	var t := _pin(thief, base)
	_pin(ids[1], base + Vector3(-5, 0, 1), ["lawful"])
	_pin(ids[2], base + Vector3(-5, 0, -1), [])
	h.player.global_position = Vector3(-40, 0.15, -30)
	var reporters := []
	Events.crime_reported.connect(func(r, c): if c["actor_id"] == thief: reporters.append(r.persist_id))
	await h.step(3)
	h.world.law.commit(t.body, "assault", t.body.global_position, "civilian")
	await h.seconds(8.0)
	h.note("reporters of %s: %s" % [thief, str(reporters)])
	h.check(ids[1] in reporters, "the lawful relative reported it")
	h.check(not ids[2] in reporters, "the loyal one kept quiet")


func _family_of(h: GameHarness, id: String) -> Array:
	return _life(h).ties(id).filter(func(t): return t["kind"] in ["family", "partner"]).map(func(t): return t["id"])


func test_a_death_ripples_through_family(h: GameHarness) -> void:
	var life := _life(h)
	var victim := ""
	for n in Life.residents(h.tree):
		if _family_of(h, n.persist_id).size() >= 2:
			victim = n.persist_id
			break
	h.check(victim != "", "found a resident with family")
	if victim == "":
		return
	var family := _family_of(h, victim)
	var mourner: NpcBrain = _brain(family[0])
	var avenger: NpcBrain = _brain(family[1])
	avenger.traits = ["hothead"]
	var stranger: NpcBrain = _brain(_strangers(h, [victim], 1)[0])
	await h.set_hour(4.0)
	var v: Humanoid = Game.entity(victim)
	v.set_inside(false)
	v.take_damage(500.0, h.player, v.global_position, Vector3.FORWARD)
	await h.step(2)
	h.check(v.dead, "the resident is dead")
	h.check(not h.player.dead, "the killer still stands")
	h.note("mood %.0f (%s); regard for the killer: family %.0f, stranger %.0f" % [mourner.mood(), str(mourner.mood_reasons()), mourner.opinions.get("player", 0.0), stranger.opinions.get("player", 0.0)])
	h.check(mourner.mood() <= -50.0, "family grieves")
	h.check(mourner.mourning(), "and mourns for a day")
	h.check(mourner.opinions.get("player", 0.0) <= -100.0, "family hates the killer as much as anyone can")
	h.check(stranger.opinions.get("player", 0.0) > -50.0, "a stranger who did not see it barely cares")
	h.check_eq(avenger.vendetta, "player", "the hothead swears revenge")
	var deaths: Array = Dialogue.new().context(mourner, h.player)["life"]["deaths"]
	h.check(deaths.any(func(d): return d["who"] == v.display_name and d["killer"] == "you" and d["was_my"] != ""), "dialogue knows who died, who did it and what they were to me (%s)" % str(deaths))
	h.check(mourner.remembers("death", victim), "the death is in memory, so it spreads as a rumor")

	var work_row := -1
	for i in mourner.schedule.size():
		if mourner.schedule[i]["do"] in ["work", "stroll"]:
			work_row = i
			break
	await h.set_hour(mourner.schedule[work_row]["at"] + 0.3)
	await h.seconds(2.0)
	h.check(mourner.body.inside and mourner._inside_place == mourner._home(), "the mourner stays home through a %s hour" % mourner.schedule[work_row]["do"])

	h.world.law.clear()
	h.player.hp = h.player.max_hp
	var a: Humanoid = avenger.body
	avenger.schedule = []
	a.set_inside(false)
	a.global_position = Vector3(-10.0, 0.15, 7.5)
	avenger._enter(NpcBrain.State.ROUTINE)
	h.player.global_position = a.global_position + Vector3(-5, 0, 0)
	a.rotation.y = PI / 2.0
	var start := h.player.global_position.distance_to(a.global_position)
	var confronted := false
	var hp := h.player.hp
	for i in 240:
		await h.step()
		confronted = confronted or avenger.state == NpcBrain.State.CONFRONT
	h.note("avenger state %d vendetta %s sees %s" % [avenger.state, avenger.vendetta, avenger.can_see_actor(h.player)])
	h.check(confronted, "the avenger went for the killer on sight")
	h.check(h.player.hp < hp, "and hit them (%.0f m away at first)" % start)


func test_tired_residents_go_home_to_sleep(h: GameHarness) -> void:
	await h.set_hour(14.2)
	var who: NpcBrain = null
	for n in Life.residents(h.tree):
		var b: NpcBrain = n.get_node("Brain")
		if not n.inside and b.schedule[Population.current(b.schedule, 14.2)]["do"] == "stroll" and b.mourning_until < 0.0:
			who = b
			break
	h.check(who != null, "found someone out for a stroll")
	if who == null:
		return
	var home: Dictionary = who.places[who._home()]
	who.body.global_position = home["pos"] + Vector3(4, 0.1, 0)
	who.sleep = 95.0
	var reached := false
	for i in 60 * 40:
		await h.step()
		if who.body.inside:
			reached = true
			break
	h.check(reached and who._inside_place == who._home(), "the tired resident went home in the middle of the afternoon")
	var debt := who.sleep
	await h.seconds(20.0)
	h.note("sleep debt %.1f -> %.1f after 20 s at home; inside %s" % [debt, who.sleep, who.body.inside])
	h.check(who.sleep < debt, "sleeping pays the debt down")
	h.check(who.body.inside, "and stays in while tired")


func test_lonely_friends_sit_together_in_the_park(h: GameHarness) -> void:
	await h.set_hour(14.2)
	var life := _life(h)
	var outdoors := Life.residents(h.tree).filter(func(n): return not n.inside and n.get_node("Brain").schedule[Population.current(n.get_node("Brain").schedule, 14.2)]["do"] == "stroll")
	h.check(outdoors.size() >= 2, "two people out for a stroll")
	if outdoors.size() < 2:
		return
	var a: NpcBrain = outdoors[0].get_node("Brain")
	var b: NpcBrain = outdoors[1].get_node("Brain")
	life.relate(a.body.persist_id, b.body.persist_id, "friend", 99.0)
	var before := life.strength(a.body.persist_id, b.body.persist_id)
	a.body.global_position = Vector3(-8.0, 0.1, -22.0)
	b.body.global_position = Vector3(-21.0, 0.1, -22.0)
	a.lonely = 95.0
	b.lonely = 50.0
	var together := false
	for i in 60 * 45:
		await h.step()
		if a.body.sitting and b.body.sitting and a.body.global_position.distance_to(b.body.global_position) < 1.6:
			together = true
			break
	h.note("%s and %s together=%s, meet %s / %s, sitting %s %s, at %s %s, entry %s %s, states %d %d" % [a.body.display_name, b.body.display_name, together, str(a._meet), str(b._meet),
		a.body.sitting, b.body.sitting, a.body.global_position, b.body.global_position, a._entry(), b._entry(), a.state, b.state])
	h.check(together, "the lonely resident and a friend sat on the same bench")
	var lonely := a.lonely
	await h.seconds(10.0)
	h.world.camera.target = a.body
	h.world.camera.snap()
	await h.step(2)
	await h.shot("life_park_bench")
	h.world.camera.target = h.player
	h.check(a.lonely < lonely, "company eases loneliness (%.1f -> %.1f)" % [lonely, a.lonely])
	h.check(life.strength(a.body.persist_id, b.body.persist_id) > before, "and the friendship grew")
