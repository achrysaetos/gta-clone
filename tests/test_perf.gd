extends RefCounted
## Frame-cost sampling while the world is busy (driving + NPCs active).
## Windowed runs measure rendering too; headless measures simulation only.
## Budgets live in docs/QUALITY_GATES.md.


func test_frame_budget_while_driving(h: GameHarness) -> void:
	var car: Car = Game.entity("car_player")
	await h.walk_to(car.exit_position(), 10.0, 0.8)
	await h.tap("interact")
	h.world.camera.zoom = 34.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var samples: Array[float] = []
	var draw_calls: Array[float] = []
	var t0 := Time.get_ticks_usec()
	var frames := 0
	h.press("move_forward")
	for i in 240:
		var f0 := Time.get_ticks_usec()
		await h.step()
		samples.append((Time.get_ticks_usec() - f0) / 1000.0)
		draw_calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		frames += 1
	h.release_all()
	var wall_ms := (Time.get_ticks_usec() - t0) / 1000.0
	samples.sort()
	var p50 := samples[samples.size() / 2]
	var p95 := samples[int(samples.size() * 0.95)]
	var mem := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var vmem := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var headless := DisplayServer.get_name() == "headless"
	h.note("%s frame ms p50=%.2f p95=%.2f max=%.2f (%.0f fps avg), draw calls max=%d, static mem %.0f MB, video mem %.0f MB, objects %d" % [
		"sim-only" if headless else "rendered", p50, p95, samples[-1], frames / (wall_ms / 1000.0), draw_calls.max(), mem, vmem,
		Performance.get_monitor(Performance.OBJECT_COUNT)])
	var budget := 4.0 if headless else 16.6
	h.check(p95 < budget, "p95 frame %.2f ms within %.1f ms budget" % [p95, budget])
	if not headless:
		h.check(draw_calls.max() < 1000, "draw calls %d within the 1000 gate" % draw_calls.max())
		h.check(vmem < 1024.0, "video memory %.0f MB within 1 GB" % vmem)


## Every resident and pedestrian gathered within 12 m of the player, with
## gossip to pass on: the crowd shape that made separation and gossip O(N^2).
func test_a_packed_crowd_stays_inside_the_frame_budget(h: GameHarness) -> void:
	await h.set_hour(13.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var base := Vector3(-3.0, 0.15, 7.5)
	h.player.global_position = base + Vector3(0, 0, 14)
	var crowd := 0
	for n in h.tree.get_nodes_in_group("npc"):
		var b: NpcBrain = n.get_node_or_null("Brain")
		if b == null or n.dead or n.inside or n.vehicle or b.role not in ["resident", "pedestrian"]:
			continue
		n.global_position = base + Vector3(rng.randf_range(-12, 12), 0, rng.randf_range(-6, 6))
		n.velocity = Vector3.ZERO
		b.remember("saw_assault", "npc_ped_9", base, 1.0)
		crowd += 1
	await h.step(30)
	var samples: Array[float] = []
	for i in 240:
		var f0 := Time.get_ticks_usec()
		await h.step()
		samples.append((Time.get_ticks_usec() - f0) / 1000.0)
	samples.sort()
	var p50 := samples[samples.size() / 2]
	var p95 := samples[int(samples.size() * 0.95)]
	h.note("crowd of %d: frame ms p50=%.2f p95=%.2f max=%.2f" % [crowd, p50, p95, samples[-1]])
	h.check(crowd >= 15, "at least 15 people in the crowd (got %d)" % crowd)
	if DisplayServer.get_name() == "headless":
		h.check(p95 < 4.0, "p95 frame %.2f ms within 4.0 ms" % p95)


## The interpreter's busy world: 30 live runs, 20 open commitments, 10 minds
## with a story to gossip, and every mind sensing and reacting.
func test_the_busy_world_stays_inside_the_frame_budget(h: GameHarness) -> void:
	await h.set_hour(13.0)
	var interp := Interp.of()
	var view := interp.store
	var minds := WorldKit.strangers(h, view, [], 30)
	var places := view.with_c(&"place").keys()
	var base := Vector3(-3.0, 0.15, 7.5)
	for i in minds.size():
		WorldKit.pin(view.node_of(minds[i]), base + Vector3((i % 6) * 1.6, 0, (i / 6) * 1.6))
	for i in 30:
		var m: int = minds[i % minds.size()]
		WorldKit.submit(interp, m, {"steps": [{"op": &"wait", "until": {"clock": [">=", 23.9]}, "max_minutes": 600}]})
		if i < 20:
			WorldKit.submit(interp, Store.WORLD, {"steps": [{"op": &"commit", "parties": [m], "pred": {"clock": [">=", 23.9]},
				"window": [0, 600], "kept": {"macro": &"deed_wait"}, "broken": {"macro": &"deed_wait"}}]})
		if i < 10:
			WorldKit.submit(interp, m, {"steps": [{"op": &"claim", "s": places[i % places.size()], "p": &"closing"}]})
	await h.step(60)
	var live := interp.runs_of(Store.WORLD).size()
	for m in minds:
		live += interp.runs_of(m).size()
	var open := view.with_c(&"terms").values().filter(func(t): return t.get("state") == &"open").size()
	var told := 0
	for m in minds:
		told += view.edges(m, &"knows").size()
	var samples: Array[float] = []
	for i in 240:
		var f0 := Time.get_ticks_usec()
		await h.step()
		samples.append((Time.get_ticks_usec() - f0) / 1000.0)
	samples.sort()
	var p50 := samples[samples.size() / 2]
	var p95 := samples[int(samples.size() * 0.95)]
	h.note("busy world: %d live runs, %d open commitments, %d beliefs held by %d pinned of %d minds: frame ms p50=%.2f p95=%.2f max=%.2f" % [
		live, open, told, minds.size(), view.with_c(&"mind").size(), p50, p95, samples[-1]])
	h.check(live >= 30 and open >= 20, "the fixture is as busy as the gate says (%d runs, %d commitments)" % [live, open])
	if DisplayServer.get_name() == "headless":
		h.check(p95 < 4.0, "p95 frame %.2f ms within 4.0 ms" % p95)
