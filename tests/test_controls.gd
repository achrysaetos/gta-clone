extends RefCounted
## The real input paths a player uses, without test overrides.


func test_mouse_aim_points_where_the_cursor_is(h: GameHarness) -> void:
	var cam: Camera3D = h.world.camera
	var target := h.player.global_position + Vector3(4, 0, -3)
	var screen := cam.unproject_position(target + Vector3.UP * Humanoid.MUZZLE_HEIGHT)
	var pc: PlayerController = h.player.get_node("Controller")
	var math := pc.aim_from_screen(screen)
	h.check(Vector2(math.x - target.x, math.z - target.z).length() < 0.3, "screen -> aim math round-trips (%s vs %s)" % [str(math), str(target)])
	if not h.windowed():
		h.note("mouse delivery needs a window: run WINDOWED=1 tools/test.sh test_controls for the full check")
		return
	var ev := InputEventMouseMotion.new()
	ev.position = screen
	ev.global_position = screen
	Input.parse_input_event(ev)
	h.press("aim")
	await h.step(20)
	h.release("aim")
	var aim := h.player.aim_point
	var err := Vector2(aim.x - target.x, aim.z - target.z).length()
	h.note("cursor at %s -> aim %s (target %s), error %.2f m" % [str(screen), str(aim), str(target), err])
	h.check(err < 0.5, "aim lands under the cursor")
	var to := (target - h.player.global_position)
	h.check(h.player.forward().dot(Vector3(to.x, 0, to.z).normalized()) > 0.95, "the player turns to face the cursor while aiming")
