class_name GameHarness
extends RefCounted
## Drives a live World through the same input actions a player uses, steps
## physics frames, and records assertion failures and evidence.

var tree: SceneTree
var world: World
var failures: Array[String] = []
var notes: Array[String] = []
var shots_dir := ""
var _held := {}
var _trace: Array[String] = []
var _saves: Array[int] = []
var _expected_errors: Array[String] = []


func _init(p_tree: SceneTree) -> void:
	tree = p_tree


func boot(seed_value := 1337) -> void:
	world = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	world.world_seed = seed_value
	tree.root.add_child(world)
	await step(10)


func teardown() -> void:
	release_all()
	for task in _saves:
		WorkerThreadPool.wait_for_task_completion(task)
	# Lambdas tests (and the world) connected to autoload signals outlive the
	# world they capture; drop them so the next test starts clean.
	for sig in Events.get_signal_list():
		for c in Events.get_signal_connection_list(sig["name"]):
			if c["callable"].is_custom():
				Events.disconnect(sig["name"], c["callable"])
	if world:
		world.queue_free()
		await tree.process_frame
	Game.reset()


var player: Humanoid:
	get:
		return Game.player


func step(frames := 1) -> void:
	for i in frames:
		await tree.physics_frame


func seconds(s: float) -> void:
	await step(int(s * Engine.physics_ticks_per_second))


func press(action: String, strength := 1.0) -> void:
	Input.action_press(action, strength)
	_held[action] = true


func release(action: String) -> void:
	Input.action_release(action)
	_held.erase(action)


func release_all() -> void:
	for a in _held.keys():
		Input.action_release(a)
	_held.clear()


func tap(action: String) -> void:
	press(action)
	await step(2)
	release(action)
	await step(1)


func hold(action: String, s: float) -> void:
	press(action)
	await seconds(s)
	release(action)


## Presses movement actions so the player heads toward a world direction,
## converted into the camera's screen axes like a real stick would be.
func steer(dir: Vector3) -> void:
	var axes: Array[Vector3] = world.camera.ground_axes()
	dir.y = 0
	dir = dir.normalized()
	var fwd := dir.dot(axes[0])
	var right := dir.dot(axes[1])
	_axis("move_forward", "move_back", fwd)
	_axis("move_right", "move_left", right)


func _axis(pos: String, neg: String, v: float) -> void:
	if v > 0.05:
		press(pos, v)
		release(neg)
	elif v < -0.05:
		press(neg, -v)
		release(pos)
	else:
		release(pos)
		release(neg)


## Walks the player along a navmesh path to a point, steering with movement
## input. Returns true if reached within timeout.
func walk_to(target: Vector3, timeout := 10.0, radius := 0.5) -> bool:
	var map := world.get_world_3d().navigation_map
	var path := NavigationServer3D.map_get_path(map, player.global_position, target, true)
	var idx := 1
	var frames := int(timeout * Engine.physics_ticks_per_second)
	var last_pos := player.global_position
	for i in frames:
		if i % 30 == 29:
			if player.global_position.distance_to(last_pos) < 0.3 and focus() is Door and not focus().is_open:
				await tap("interact")
			last_pos = player.global_position
		var to := target - player.global_position
		to.y = 0
		if to.length() < radius:
			for a in ["move_forward", "move_back", "move_left", "move_right"]:
				release(a)
			return true
		var waypoint := target
		while idx < path.size() - 1 and Vector2(path[idx].x - player.global_position.x, path[idx].z - player.global_position.z).length() < 0.6:
			idx += 1
		if idx < path.size() - 1:
			waypoint = path[idx]
		steer(waypoint - player.global_position)
		await step()
	release_all()
	var doors := tree.get_nodes_in_group("door").map(func(d): return "open=%s angle=%.2f" % [d.is_open, d._angle])
	note("walk_to %s stopped at %s; path=%s idx=%d vel=%s floor=%s focus=%s doors=%s restrained=%s dead=%s hp=%.0f wanted=%d inputs=%s" % [str(target), str(player.global_position), str(path), idx, str(player.velocity), player.is_on_floor(), str(focus()), str(doors), player.restrained, player.dead, player.hp, world.law.wanted, str(_held)])
	return false


## Overrides mouse aim; pass null to hand aim back to the mouse.
func aim_at(point: Variant) -> void:
	player.get_node("Controller").aim_override = point


## Jumps the clock forward to hour `h`; scheduled NPCs follow on their next tick.
func set_hour(h: float) -> void:
	world.set_hour(h)
	await step(2)


## Stages a reported crime so the law reaches at least `stars` and security responds.
func make_wanted(stars: int) -> void:
	var type: String = {1: "theft", 2: "discharge", 3: "murder"}[stars]
	var crime := world.law.commit(player, type, player.global_position)
	Events.crime_reported.emit(Game.entity("npc_guard"), crime)


func focus() -> Node:
	return player.get_node("Controller").focus


func windowed() -> bool:
	return DisplayServer.get_name() != "headless"


func check(cond: bool, msg: String) -> bool:
	if not cond:
		failures.append(msg)
	return cond


func check_eq(actual: Variant, expected: Variant, msg: String) -> bool:
	return check(actual == expected, "%s: expected %s, got %s" % [msg, str(expected), str(actual)])


## Declares that this test provokes an error containing `fragment`. The runner
## fails a test on any other error, and on an expected one that never came.
func expect_error(fragment: String) -> void:
	_expected_errors.append(fragment)


func unexpected(errors: Array[String]) -> Array[String]:
	var out: Array[String] = []
	var seen := {}
	for e in errors:
		var hit := _expected_errors.filter(func(f): return e.contains(f))
		if hit.is_empty():
			out.append(e)
		for f in hit:
			seen[f] = true
	for f in _expected_errors:
		if not seen.has(f):
			out.append("expected an error containing \"%s\", none was logged" % f)
	return out


func note(msg: String) -> void:
	notes.append(msg)


## Renders the current state synchronously and encodes it off the main thread.
## It never waits for the main loop's own frame: that frame arrives only after
## the window presents, which macOS throttles while the window is covered, and
## physics keeps ticking while a test waits for it.
func shot(name_: String) -> void:
	if shots_dir == "" or not windowed():
		return
	RenderingServer.force_draw(false)
	var img := tree.root.get_texture().get_image()
	var path := "%s/%s.png" % [shots_dir, name_]
	# A lambda keeps the image alive; a bound method Callable would not.
	_saves.append(WorkerThreadPool.add_task(func(): img.save_png(path)))
	note("screenshot " + path)


## Drives the player's vehicle toward a point with a simple steering
## controller pressing the real movement actions. Returns true on arrival.
func drive_to(target: Vector3, timeout := 20.0, radius := 4.0, max_speed := 22.0) -> bool:
	return await drive_route([target], timeout, radius, max_speed)


## Distance to the nearest person predicted in the car's path: what a careful
## (but fleeing) driver brakes for. Empty red crossings are run.
func _hazard_ahead(car: Car) -> float:
	var fwd := -car.global_basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var reach := 6.0 + car.forward_speed() * car.forward_speed() / 14.0
	var nearest := INF
	for n in tree.get_nodes_in_group("humanoid"):
		if n == player or n.dead or n.inside or n.vehicle:
			continue
		# A fleeing driver does not brake for the officer chasing them.
		if n.has_node("Brain") and n.get_node("Brain").engaged():
			continue
		for p in [n.global_position, n.global_position + Vector3(n.velocity.x, 0, n.velocity.z) * 1.2]:
			var rel: Vector3 = p - car.global_position
			var ahead := rel.dot(fwd)
			if ahead > 0.0 and ahead < reach and absf(rel.cross(fwd).y) < 1.9:
				nearest = minf(nearest, ahead - 2.2)
	# Nor does it ram a car turning across its path.
	for d in tree.get_nodes_in_group("traffic_driver"):
		var other: Car = d.car
		if other == car:
			continue
		for p in [other.global_position, other.global_position + other.linear_velocity * 1.2]:
			var rel: Vector3 = p - car.global_position
			var ahead := rel.dot(fwd)
			if ahead > 0.0 and ahead < reach + 2.2 and absf(rel.cross(fwd).y) < 2.8:
				nearest = minf(nearest, ahead - 4.4)
	return nearest


## Follows waypoints without stopping between them; stops at the last one.
func drive_route(points: Array, timeout := 30.0, radius := 4.0, max_speed := 22.0) -> bool:
	var idx := 0
	var car: Car = player.vehicle
	_trace.clear()
	var frames := int(timeout * Engine.physics_ticks_per_second)
	for i in frames:
		var target: Vector3 = points[idx]
		var to := target - car.global_position
		to.y = 0
		if to.length() < radius and idx < points.size() - 1:
			idx += 1
			continue
		if to.length() < radius:
			release_all()
			press("move_back")
			for j in 60:
				await step()
				if car.forward_speed() < 1.0:
					break
			release_all()
			return true
		var fwd := -car.global_basis.z
		fwd.y = 0
		var ang := fwd.signed_angle_to(to.normalized(), Vector3.UP)
		_axis("move_left", "move_right", clampf(ang * 2.0, -1.0, 1.0))
		var want := max_speed * clampf(1.0 - absf(ang) / 1.6, 0.25, 1.0)
		var hazard := _hazard_ahead(car)
		if hazard < INF:
			want = minf(want, sqrt(2.0 * 7.0 * maxf(hazard - 4.0, 0.0)))
		var corner := 1.0 if idx == points.size() - 1 else 0.0
		want = minf(want, sqrt(2.0 * 7.0 * maxf(to.length() - radius, 0.0)) + 3.0 + (1.0 - corner) * 5.0)
		_axis("move_forward", "move_back", 1.0 if car.forward_speed() < want else (0.0 if car.forward_speed() < want + 4.0 else -0.6))
		if i % 60 == 0:
			_trace.append("%.0f,%.0f@%.0f" % [car.global_position.x, car.global_position.z, car.forward_speed()])
		await step()
	release_all()
	var near := []
	for n in tree.get_nodes_in_group("humanoid"):
		if n != player and not n.inside and not n.vehicle and n.global_position.distance_to(car.global_position) < 12.0:
			near.append("%s@%s v%.1f" % [n.persist_id, str(Vector2(n.global_position.x, n.global_position.z).snapped(Vector2(0.1, 0.1))), n.velocity.length()])
	note("drive_route to %s failed; hazard %.1f; restrained %s; near %s; trace %s" % [str(points[-1]), _hazard_ahead(car), player.restrained, str(near), " ".join(_trace.slice(0, 14))])
	_trace.clear()
	return false
