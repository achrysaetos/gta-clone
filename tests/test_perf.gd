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
