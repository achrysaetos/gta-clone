extends RefCounted
## Weapons are rows in Items.WEAPONS; each one's defining behavior is driven
## through the player's input actions.


func test_shot_costs_no_simulation_time(h: GameHarness) -> void:
	if not h.windowed() or h.shots_dir == "":
		h.note("windowed-only: run WINDOWED=1 tools/test.sh test_weapons --shots evidence/shots")
		return
	var sim := Game.sim_time
	var frames := Engine.get_physics_frames()
	var t0 := Time.get_ticks_msec()
	await h.shot("weapons_00_harness")
	h.check_eq(Game.sim_time, sim, "simulation time across a shot")
	h.check_eq(Engine.get_physics_frames(), frames, "physics frames across a shot")
	h.check(Time.get_ticks_msec() - t0 < 1000, "a shot returns within a second (%d ms)" % (Time.get_ticks_msec() - t0))
