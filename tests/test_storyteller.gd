extends RefCounted
## The storyteller: a week with the player idle produces varied events that
## run through the world's own systems, paced by tension.

const WAIT_FRAMES := 60 * 75


func test_a_quiet_week_tells_stories(h: GameHarness) -> void:
	var st: Storyteller = h.world.economy.life.storyteller
	st.awake = true
	h.player.global_position = Vector3(52, 0.15, -40)
	var results := []
	var shot := {}
	for i in 24 * 7:
		var fired := st.log.size()
		await h.set_hour(fposmod(h.world.hour() + 1.0, 24.0))
		if st.log.size() == fired:
			await h.step(4)
			continue
		var e: Dictionary = st.log[-1]
		var ok := false
		var trail := []
		var dd: Dictionary = e["data"]
		var walker: Humanoid = Game.entity(dd.get("finder", dd["who"])) if dd.get("who", "") != "" else null
		for f in WAIT_FRAMES:
			if st.done(e):
				ok = true
				break
			if walker and f % 300 == 0:
				trail.append("%.0f,%.0f" % [walker.global_position.x, walker.global_position.z])
			await h.step()
		if not ok:
			h.note("trail of %s: %s" % [e["id"], str(trail)])
		results.append([e["id"], e["beat"], ok])
		if not ok:
			var d: Dictionary = e["data"]
			var who: NpcBrain = Game.entity(d.get("finder", d["who"])).get_node("Brain")
			var target: Vector3 = d["wallet"].global_position if d.has("wallet") else who.places[d["place"]]["pos"]
			h.note("stuck %s: %s at %s -> %s state %d move %s vel %s agent %s" % [e["id"], who.body.persist_id, who.body.global_position, target, who.state, who.body.move_dir, who.body.velocity, who._agent.get_next_path_position()])
		if h.windowed() and not shot.has(e["id"]) and e["id"] in ["mugging", "house_fire", "old_age", "protest", "street_performer"]:
			shot[e["id"]] = true
			var subject: Node3D = e["data"]["prop"] if e["data"].has("prop") else Game.entity(e["data"]["who"])
			h.world.camera.target = subject
			h.world.camera.snap()
			await h.step(2)
			await h.shot("story_%s" % e["id"])
			h.world.camera.target = h.player
			h.world.camera.snap()
	var ids := {}
	for r in results:
		ids[r[0]] = ids.get(r[0], 0) + 1
	h.note("events over the week: %s" % str(ids))
	h.note("log: %s" % str(results))
	h.check(ids.size() >= 5, "at least 5 distinct events fired (%d)" % ids.size())
	var failed := results.filter(func(r): return not r[2])
	h.check(failed.is_empty(), "every event changed the world it touched (not: %s)" % str(failed))
	var last := {}
	for r in results:
		if last.has(r[0]):
			h.check(r[1] - last[r[0]] >= Storyteller.EVENTS[r[0]]["cooldown"], "%s did not repeat within its cooldown" % r[0])
		last[r[0]] = r[1]
	var quiet := st.history.filter(func(b): return b["violence"] == 0 and b["start"] < 100.0)
	var violent := st.history.filter(func(b): return b["violence"] > 0 and b["start"] > 0.0)
	h.note("%d quiet beats, %d beats after violence; tension samples %s" % [quiet.size(), violent.size(), str(st.history.slice(0, 24).map(func(b): return roundi(b["tension"])))])
	h.check(quiet.all(func(b): return b["drifted"] > b["start"]), "tension rises through every quiet hour")
	h.check(not violent.is_empty() and violent.all(func(b): return b["drifted"] < b["start"]), "and falls after violence")
	await h.tap("journal")
	var journal: Journal = h.world.hud.journal
	var news: String = st.headlines(1)[0]
	h.check(journal.lines().has("  " + news), "the journal carries the latest news: %s" % news)
	await h.shot("story_journal")
	await h.tap("journal")
	var spent := st.history.filter(func(b): return b["fired"] != "")
	h.check(spent.all(func(b): return b["tension"] < b["drifted"] or b["drifted"] == 0.0), "an event spends tension")


func test_the_storyteller_sleeps_under_the_test_runner(h: GameHarness) -> void:
	var st: Storyteller = h.world.economy.life.storyteller
	h.check(not st.awake, "other suites keep a scripted neighborhood")
	await h.set_hour(fposmod(h.world.hour() + 6.0, 24.0))
	await h.step(3)
	h.check(st.log.is_empty(), "nothing fired while asleep")
