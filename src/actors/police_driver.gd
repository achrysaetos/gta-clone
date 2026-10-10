class_name PoliceDriver
extends Node
## Drives a patrol car for the officer it sits on, the way TrafficDriver does
## for civilians. The officer's NpcBrain (guard role) does the seeing and the
## arresting; this controller only moves the car and decides when the
## officer gets out and back in.
##
## PARKED   off the map, hidden, until Dispatch deploys the unit.
## RESPOND  siren on, along the lane graph toward Law's last known position;
##          the last stretch, and a suspect in sight, are driven at directly.
## ON_FOOT  the suspect stopped near the car: the officer is out and the
##          brain takes over. Back in once the suspect has driven off.
## RETURN   wanted level cleared: drive to the nearest exit, then park.

enum Mode { PARKED, RESPOND, ON_FOOT, RETURN }

const GARAGE := Vector3(-140.0, -30.0, -140.0)
const PURSUIT_SPEED := 24.0
const RETURN_SPEED := 14.0
const CORNER_SPEED := 6.0
## Beyond this the car follows lanes; within it, it drives straight at the target.
const DIRECT_RANGE := 28.0
const REPLAN_EVERY := 1.5
## A 2-star unit stops this far from a stopped suspect; at 3+ stars it rams.
const STOP_GAP := 7.0
const RAM_STARS := 3
const DISMOUNT_RANGE := 14.0
const SUSPECT_HELD_SPEED := 1.5
const REMOUNT_RANGE := 2.6
const WHEELBASE := 2.7
const PROBE_STEP := 2.0
## Pushing against something this long without moving makes the driver back off.
const STUCK_TIME := 1.2
## Held at a standstill this long by a vehicle on the route (often one waiting
## for us to move) also makes the driver back off.
const BLOCKED_TIME := 3.0
const REVERSE_TIME := 1.4
## A slow or stopped car ahead is passed on the left: first by edging over
## (a car pulled over to the curb), then in the oncoming lane (a stalled one).
const PASS_OFFSETS := [1.2, 2 * LevelMicro.LANE]
const PASS_SLOWER_THAN := 4.0
## Sideways meters per meter driven while moving over.
const SHIFT_SLOPE := 0.5
## Junctions within this distance along the route are claimed (TrafficDriver.CLAIM_RANGE).
const CLAIM_RANGE := 20.0
## A unit whose front bumper is this close to a junction it waits for joins
## the junction's queue; a car ahead of it in the lane keeps it farther back.
const STOP_LINE_QUEUE := 4.0
## The crew spots a suspect farther out than a guard on foot, over the roof
## of the car, and radios it in (Law.suspect_seen).
const SPOT_RANGE := 45.0
const SPOT_EVERY := 0.25
## At the last known position with nobody in sight, the car cruises from
## junction to junction until it spots the suspect or the search is called off.
const SEARCH_ARRIVE := 8.0
## Entries this close to the player are skipped so cars never pop in on screen.
const MIN_ENTRY_DISTANCE := 45.0
const ENTRY_CLEARANCE := 8.0
const EXIT_RADIUS := 8.0

@export var persist_id := ""

var body: Humanoid
var car: Car
var graph: LaneGraph
## Wanted level that brings this unit out.
var stars := 2
var mode := Mode.PARKED

var _route := PackedVector3Array()
var _cum := PackedFloat32Array()
var _route_goal := Vector3.INF
var _replan := 0.0
var _probe_shape := BoxShape3D.new()
var _garage := GARAGE
var _stuck := 0.0
var _reverse := 0.0
var _reverse_steer := 0.0
## Last frame's route probe stopped the car for a vehicle or wall.
var _blocked := false
var _spot_t := 0.0
var _seen := false
var _search_target := Vector3.INF
## Current sideways shift left of the route, for passing.
var _shift := 0.0
## The junction this unit holds, "" when none. Traffic reads it through the
## "junction_user" group: with the siren on the unit takes the junction, and
## without it waits until the junction is free, as traffic does.
var claim := ""
## The junction this unit waits for at its stop line without the siren, and
## since when; TrafficDriver.junction_free serves it before later arrivals.
var waiting := ""
var waiting_since := 0.0
var _waited := ""
## junction id -> Rect2 (x, z) its lanes cover.
var _junctions := {}
var _rng := RandomNumberGenerator.new()


func setup(p_graph: LaneGraph, p_car: Car, p_stars: int, p_slot: int) -> void:
	graph = p_graph
	car = p_car
	stars = p_stars
	_garage = GARAGE + Vector3(p_slot * 8.0, 0.0, 0.0)
	_rng.seed = p_slot + 7919
	for e in graph.edges:
		if e["junction"] == "":
			continue
		for p: Vector3 in e["points"]:
			var r := Rect2(p.x, p.z, 0.0, 0.0)
			_junctions[e["junction"]] = _junctions[e["junction"]].expand(r.position) if _junctions.has(e["junction"]) else r
	for j in _junctions:
		_junctions[j] = _junctions[j].grow(1.5)


func _ready() -> void:
	body = get_parent()
	add_to_group("junction_user")
	_probe_shape.size = Vector3(2.0, 1.2, PROBE_STEP)
	if persist_id != "":
		Game.register(self)
	_park.call_deferred()


func driving() -> bool:
	return body.vehicle == car and not body.dead and mode != Mode.PARKED


func brain() -> NpcBrain:
	return body.get_node("Brain")


## Patrol cars work the player's case only; NPC suspects are left to
## officers on foot.
static func case_id() -> String:
	return Game.player.persist_id if Game.player else ""


static func _suspect(law: Law) -> Humanoid:
	return Game.entity(case_id()) as Humanoid if law.has_case(case_id()) else null


## Sends the unit in at the free entry nearest `target` the player cannot see.
## Returns false when every entry is blocked.
func deploy_toward(target: Vector3) -> bool:
	var entry := _entry_for(target)
	if entry == "":
		return false
	deploy(entry)
	return true


## Sends the unit in from `entry` (a lane-graph entry node id).
func deploy(entry: String) -> void:
	var n: Dictionary = graph.nodes[entry]
	_show(true)
	car.global_transform = Transform3D(Basis.looking_at(n["dir"]), n["pos"] + Vector3.UP * 0.5)
	car.linear_velocity = n["dir"] * 14.0
	car.angular_velocity = Vector3.ZERO
	_set_mode(Mode.RESPOND)


func resume() -> void:
	if mode == Mode.RETURN:
		_set_mode(Mode.RESPOND)


func stand_down() -> void:
	if mode in [Mode.RESPOND, Mode.ON_FOOT]:
		_set_mode(Mode.RETURN)


func _set_mode(m: Mode) -> void:
	mode = m
	_search_target = Vector3.INF
	_seen = false
	_route_goal = Vector3.INF
	_replan = 0.0
	_blocked = false
	car.siren = m == Mode.RESPOND


func _park() -> void:
	if mode != Mode.PARKED:
		return
	if body.vehicle != car and not body.dead:
		body.enter_vehicle(car)
	car.global_transform = Transform3D(Basis.IDENTITY, _garage)
	car.linear_velocity = Vector3.ZERO
	car.siren = false
	_show(false)


## Parked units are out of the world: hidden, frozen, not colliding and not
## processed (Dispatch wakes them through deploy()).
func _show(v: bool) -> void:
	car.process_mode = Node.PROCESS_MODE_INHERIT if v else Node.PROCESS_MODE_DISABLED
	body.process_mode = car.process_mode
	car.visible = v
	car.freeze = not v
	car.collision_layer = Layers.VEHICLE if v else 0
	car.collision_mask = (Layers.WORLD | Layers.VEHICLE | Layers.PROP) if v else 0
	body.visible = v


func _physics_process(delta: float) -> void:
	# Re-asserted by _junction_limit on every tick the unit drives a route,
	# so a unit doing anything else never holds traffic at a junction.
	_waited = waiting
	waiting = ""
	if not driving():
		claim = ""
	if mode == Mode.PARKED or body.dead or car.disabled():
		if body.vehicle == car and car.disabled():
			body.exit_vehicle()
		return
	if body.vehicle == car and _unstick(delta):
		return
	var law: Law = Game.world.law
	match mode:
		Mode.RESPOND:
			if not law.has_case(case_id()):
				_set_mode(Mode.RETURN)
				return
			if body.vehicle != car:
				_set_mode(Mode.ON_FOOT)
				return
			if _at_exit():
				var speed := car.speed()
				if deploy_toward(law.last_known(case_id())):
					car.linear_velocity = -car.global_basis.z * speed
				return
			_respond(law, delta)
		Mode.ON_FOOT:
			_on_foot(law)
		Mode.RETURN:
			_return(delta)


## Backs off with opposite lock after pushing against a wall or a car without
## moving, and straight back after waiting on a car that is waiting on us.
## Returns true while reversing.
func _unstick(delta: float) -> bool:
	if _reverse > 0.0:
		_reverse -= delta
		car.throttle = -0.8
		car.steer = _reverse_steer
		car.handbrake = false
		return true
	var pushing := car.throttle > 0.3
	if (pushing or _blocked) and car.speed() < 0.4:
		_stuck += delta
		if _stuck > (STUCK_TIME if pushing else BLOCKED_TIME):
			_stuck = 0.0
			_reverse = REVERSE_TIME
			_reverse_steer = -car.steer if pushing else 0.0
			_replan = 0.0
			return true
	else:
		_stuck = 0.0
	return false


func _respond(law: Law, delta: float) -> void:
	var suspect := _suspect(law)
	_spot_t -= delta
	if _spot_t <= 0.0:
		_spot_t = SPOT_EVERY
		# A suspect in other clothes than the report described passes, unless
		# this unit has kept them in sight.
		_seen = suspect != null and _spot(suspect) and (_seen or law.recognizes(case_id(), suspect))
		if _seen:
			law.suspect_seen(case_id(), suspect.global_position, suspect)
			_search_target = Vector3.INF
	var target := law.last_known(case_id())
	var suspect_v := Vector3.ZERO
	if _seen:
		var s_body: Node3D = suspect.vehicle if suspect.vehicle else suspect
		target = s_body.global_position
		suspect_v = suspect.vehicle.linear_velocity if suspect.vehicle else suspect.velocity
	elif _flat(target - car.global_position).length() < SEARCH_ARRIVE or _search_target != Vector3.INF:
		target = _search(target)
	var d := _flat(target - car.global_position).length()
	if _seen and d < DISMOUNT_RANGE and suspect_v.length() < SUSPECT_HELD_SPEED and car.speed() < 2.0:
		_dismount(target)
		return
	if _seen and d < DIRECT_RANGE and _line_clear(target):
		var ram := law.stars(case_id()) >= RAM_STARS
		var aim := target + (suspect_v * clampf(d / 20.0, 0.0, 1.0) if not ram else Vector3.ZERO)
		var want := suspect_v.length() + 6.0 if ram else sqrt(2.0 * 6.0 * maxf(d - STOP_GAP, 0.0)) + suspect_v.length() * 0.8
		_drive_at(aim, minf(want, PURSUIT_SPEED), suspect)
		return
	_follow_lanes(target, delta, PURSUIT_SPEED, suspect_v.length(), suspect.vehicle if _seen and suspect.vehicle else null)


func _spot(suspect: Humanoid) -> bool:
	var at: Vector3 = (suspect.vehicle.global_position if suspect.vehicle else suspect.global_position) + Vector3.UP
	var eye := car.global_position + Vector3.UP * 2.0
	if suspect.inside or eye.distance_to(at) > SPOT_RANGE:
		return false
	var q := PhysicsRayQueryParameters3D.create(eye, at, Layers.WORLD)
	return car.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Next junction to cruise to while searching.
func _search(last_known: Vector3) -> Vector3:
	if _search_target == Vector3.INF or _flat(_search_target - car.global_position).length() < SEARCH_ARRIVE:
		var spots := []
		for id in graph.nodes:
			var n: Dictionary = graph.nodes[id]
			if not n["exit"] and not graph.entries.has(id) and n["pos"].distance_to(last_known) < 60.0 and _flat(n["pos"] - car.global_position).length() > SEARCH_ARRIVE * 2.0:
				spots.append(n["pos"])
		_search_target = spots[_rng.randi() % spots.size()] if not spots.is_empty() else last_known
	return _search_target


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _dismount(target: Vector3) -> void:
	car.throttle = 0.0
	car.handbrake = true
	body.exit_vehicle()
	_set_mode(Mode.ON_FOOT)
	var b := brain()
	b.routine = [{"pos": car.exit_position(), "wait_min": 0.5, "wait_max": 1.0}]
	b.dispatch(target, case_id())


func _on_foot(law: Law) -> void:
	var suspect := _suspect(law)
	var wanted := law.has_case(case_id())
	var got_away: bool = not wanted or suspect == null or suspect.vehicle != null and suspect.vehicle.speed() > 4.0 and suspect.global_position.distance_to(car.global_position) > 18.0
	if body.vehicle == car:
		_set_mode(Mode.RESPOND if wanted else Mode.RETURN)
		return
	if not got_away:
		return
	var b := brain()
	if b.state in [NpcBrain.State.PURSUE, NpcBrain.State.RESPOND, NpcBrain.State.SEARCH] and wanted and suspect.global_position.distance_to(body.global_position) < 18.0:
		return
	b.routine = [{"pos": car.exit_position(), "wait_min": 0.5, "wait_max": 1.0}]
	if b.state != NpcBrain.State.ROUTINE:
		b.stand_down(case_id())
	if body.global_position.distance_to(car.exit_position()) < REMOUNT_RANGE:
		b.routine = []
		body.move_dir = Vector3.ZERO
		body.enter_vehicle(car)
		_set_mode(Mode.RESPOND if wanted else Mode.RETURN)


func _entry_for(target: Vector3) -> String:
	var player: Node3D = Game.player
	var best := ""
	for id in graph.entries:
		var p: Vector3 = graph.nodes[id]["pos"]
		if player and player.global_position.distance_to(p) < MIN_ENTRY_DISTANCE or not _clear_at(p):
			continue
		if best == "" or p.distance_to(target) < graph.nodes[best]["pos"].distance_to(target):
			best = id
	return best


## Free of vehicles. Other units are checked by position too: two units
## deployed in the same frame do not see each other through the physics query.
func _clear_at(p: Vector3) -> bool:
	for u in get_tree().get_nodes_in_group("junction_user"):
		if u != self and u is PoliceDriver and u.mode != Mode.PARKED and _flat(u.car.global_position - p).length() < ENTRY_CLEARANCE:
			return false
	var q := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = ENTRY_CLEARANCE
	q.shape = sphere
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP)
	q.collision_mask = Layers.VEHICLE
	q.exclude = [car.get_rid()]
	return car.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## At an exit the lanes end: a responding car comes back in at the entry
## nearest the search (as traffic does), a returning one parks.
func _at_exit() -> bool:
	var fwd := -car.global_basis.z
	for id in graph.nodes:
		var n: Dictionary = graph.nodes[id]
		if n["exit"] and _flat(n["pos"] - car.global_position).length() < EXIT_RADIUS and fwd.dot(n["dir"]) > 0.5:
			return true
	return false


func _return(delta: float) -> void:
	if body.vehicle != car:
		_on_foot(Game.world.law)
		return
	var p: Vector3 = graph.nodes[_reachable_exit()]["pos"]
	if _at_exit():
		_set_mode(Mode.PARKED)
		_park()
		return
	_follow_lanes(p, delta, RETURN_SPEED)


## The exit nearest by road from the lane the car is on. Re-picked on every
## call: a car that overshoots a turn simply leaves by the next exit.
func _reachable_exit() -> String:
	var start := _nearest_edge(car.global_position, -car.global_basis.z)
	var reach := _dijkstra(graph.edges[start]["to"])
	var best := ""
	for id in reach["dist"]:
		if graph.nodes[id]["exit"] and (best == "" or reach["dist"][id] < reach["dist"][best]):
			best = id
	return best


# --- Driving -------------------------------------------------------------------

func _line_clear(target: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(car.global_position + Vector3.UP, target + Vector3.UP, Layers.WORLD, [car.get_rid()])
	return car.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Follows the lane route to `target`. A target moving at `chase_speed` is
## closed on rather than braked for, and `quarry` is not an obstacle.
func _follow_lanes(target: Vector3, delta: float, top: float, chase_speed := 0.0, quarry: Node = null) -> void:
	_replan -= delta
	if _replan <= 0.0 or _route_goal.distance_to(target) > 6.0:
		_replan = REPLAN_EVERY
		_route_goal = target
		_plan(target)
	if _route.size() < 2:
		_drive_at(target, top * 0.5)
		return
	var s := _project(car.global_position)
	var v := maxf(car.forward_speed(), 0.0)
	var look := clampf(3.0 + 0.35 * v, 4.0, 9.0)
	var ahead := _point(s + look)
	var want := top
	# Slow for the bend the route makes over the next stopping distance.
	var reach := 6.0 + v * v / 12.0
	var d0 := _point(s + 2.0) - _point(s)
	var d1 := _point(s + reach) - _point(s + reach - 2.0)
	var bend := absf(Vector2(d0.x, d0.z).angle_to(Vector2(d1.x, d1.z)))
	if bend > 0.3:
		want = lerpf(top, CORNER_SPEED, clampf(bend / 1.4, 0.0, 1.0))
	var remaining := _cum[-1] - s
	want = minf(want, sqrt(2.0 * 6.0 * maxf(remaining - STOP_GAP, 0.0)) + 4.0 + chase_speed)
	var shift := _pass_shift(v, quarry)
	_shift = move_toward(_shift, shift, v * delta * SHIFT_SLOPE)
	var probe := _probe_limit(v, quarry, shift)
	_blocked = probe < 0.3 and want > 1.0
	_steer_to(ahead + _left(s + look) * move_toward(_shift, shift, look * SHIFT_SLOPE), v)
	_throttle(minf(want, minf(probe, _junction_limit(s))), v)


## How far left of the route to drive: zero unless a slow car blocks the
## lane, then the smallest shift that clears it.
func _pass_shift(v: float, quarry: Node) -> float:
	if is_inf(_probe_limit(v, quarry, 0.0)):
		return 0.0
	var blocker := _probe_hit
	if not (blocker is Car and blocker.speed() < PASS_SLOWER_THAN):
		return 0.0
	for offset: float in [_shift] + PASS_OFFSETS:
		if offset > 0.0 and is_inf(_probe_limit(v, quarry, offset)):
			return offset
	return _shift


## Claims the junction the route enters next. With the siren on it is taken;
## without, the car stops short of it until it is free. Returns the speed
## that still stops short of a junction it may not enter.
func _junction_limit(s: float) -> float:
	var here := _junction_at(car.global_position)
	var ahead := ""
	var dist := 0.0
	while dist < CLAIM_RANGE:
		ahead = _junction_at(_point(s + 2.4 + dist))
		if ahead != "":
			break
		dist += PROBE_STEP
	if claim != "" and claim != here and claim != ahead:
		claim = ""
	if here != "" and claim != here:
		claim = here
	if ahead == "" or claim == ahead:
		return INF
	# Only the head of the lane queues: a car between the unit and the line
	# would otherwise wait for the unit behind it.
	if dist < STOP_LINE_QUEUE:
		waiting_since = waiting_since if _waited == ahead else Game.sim_time
		waiting = ahead
	if car.siren or TrafficDriver.junction_free(get_tree(), ahead, self):
		claim = ahead
		waiting = ""
		return INF
	return sqrt(2.0 * TrafficDriver.DECEL * maxf(dist - 1.0, 0.0))


func _junction_at(p: Vector3) -> String:
	for j in _junctions:
		if _junctions[j].has_point(Vector2(p.x, p.z)):
			return j
	return ""


func _left(at: float) -> Vector3:
	var dir := _point(at + 1.0) - _point(at)
	dir.y = 0.0
	return Vector3.UP.cross(dir.normalized()) if dir.length() > 0.01 else Vector3.ZERO


## Straight at a point off the lanes. Brakes for anyone in the way other
## than `quarry`.
func _drive_at(target: Vector3, want: float, quarry: Node = null) -> void:
	_blocked = false
	var v := car.forward_speed()
	want = minf(want, _people_limit(v, quarry))
	_steer_to(target, v)
	var to := target - car.global_position
	to.y = 0.0
	var fwd := -car.global_basis.z
	fwd.y = 0.0
	if fwd.dot(to.normalized()) < -0.3 and to.length() < 10.0:
		want = minf(want, 6.0)
	_throttle(want, v)


## Pure pursuit from the rear axle toward a point.
func _steer_to(p: Vector3, v: float) -> void:
	var rear := car.global_position + car.global_basis.z * WHEELBASE / 2.0
	var to := p - rear
	to.y = 0.0
	var fwd := -car.global_basis.z
	fwd.y = 0.0
	var alpha := fwd.signed_angle_to(to, Vector3.UP)
	var angle := atan(WHEELBASE * 2.0 * sin(alpha) / maxf(to.length(), 0.5))
	var limit := Car.MAX_STEER * lerpf(1.0, 0.22, clampf(absf(v) / 22.0, 0.0, 1.0))
	car.steer = clampf(angle / limit, -1.0, 1.0)


func _throttle(want: float, v: float) -> void:
	if want < 0.3 and absf(v) < 1.0:
		car.throttle = 0.0
		car.handbrake = true
		return
	car.handbrake = false
	var err := want - v
	if err > 0.0:
		car.throttle = clampf(0.2 + err * 0.3, 0.0, 1.0)
	elif err < -0.7 and v > 1.0:
		car.throttle = clampf(err * 0.35, -1.0, 0.0)
	else:
		car.throttle = 0.0


func _people_limit(v: float, quarry: Node) -> float:
	var fwd := -car.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var reach := 5.0 + v * v / 12.0
	for h: Humanoid in get_tree().get_nodes_in_group("humanoid"):
		if h == quarry or h == body or h.dead or h.inside or h.vehicle:
			continue
		var rel := _flat(h.global_position - car.global_position)
		var ahead := rel.dot(fwd)
		if ahead > 0.0 and ahead < reach and absf(rel.cross(fwd).y) < 1.6:
			return sqrt(2.0 * 6.0 * maxf(ahead - 3.5, 0.0))
	return INF


## What the last _probe_limit call ran into.
var _probe_hit: Object = null


## Speed that still stops short of another vehicle or a wall on the route,
## with the route moving over to `shift` meters left of it.
func _probe_limit(v: float, quarry: Node, shift := 0.0) -> float:
	var reach := 4.0 + v * v / 12.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _probe_shape
	q.collision_mask = Layers.VEHICLE | Layers.WORLD
	q.exclude = [car.get_rid()] + ([quarry.get_rid()] if quarry else [])
	var space := car.get_world_3d().direct_space_state
	var s := _project(car.global_position) + 2.4
	var d := 0.0
	_probe_hit = null
	while d < reach:
		var p := _point(s + d + PROBE_STEP / 2.0) + _left(s + d) * move_toward(_shift, shift, (d + 2.4) * SHIFT_SLOPE)
		var dir := _point(s + d + 1.0) - _point(s + d)
		dir.y = 0.0
		if dir.length() < 0.01:
			break
		q.transform = Transform3D(Basis.looking_at(dir.normalized()), p + Vector3.UP * 0.9)
		var hits := space.intersect_shape(q, 1)
		if not hits.is_empty():
			_probe_hit = hits[0]["collider"]
			return sqrt(2.0 * 6.0 * maxf(d - 2.0, 0.0))
		d += PROBE_STEP
	return INF


# --- Route ---------------------------------------------------------------------

## Lane route from the car to the reachable lane point nearest `target`, then
## on to the target itself. Lanes are directed, so "nearest" means nearest
## among the lanes the car can get to from where it is.
func _plan(target: Vector3) -> void:
	_route = PackedVector3Array()
	var start := _nearest_edge(car.global_position, -car.global_basis.z)
	if start < 0:
		return
	var s0 := graph.project(start, car.global_position)
	var reach := _dijkstra(graph.edges[start]["to"])
	var goal := -1
	var best := INF
	for e in graph.edges.size():
		if not (e == start or reach["dist"].has(graph.edges[e]["from"])):
			continue
		var p := graph.point_at(e, graph.project(e, target))
		var d := _flat(p - target).length()
		if d < best:
			best = d
			goal = e
	var sg := graph.project(goal, target)
	var pts := PackedVector3Array([car.global_position])
	if goal == start and sg >= s0:
		_append_edge(pts, start, s0, sg)
	else:
		_append_edge(pts, start, s0, graph.length(start))
		for e in _path_to(reach, graph.edges[start]["to"], graph.edges[goal]["from"]):
			_append_edge(pts, e, 0.0, graph.length(e))
		_append_edge(pts, goal, 0.0, sg)
	pts.append(_flat(target))
	_set_route(pts)


func _append_edge(pts: PackedVector3Array, e: int, from_s: float, to_s: float) -> void:
	var ed := graph.edges[e]
	pts.append(graph.point_at(e, from_s))
	for i in ed["points"].size():
		if ed["cum"][i] > from_s and ed["cum"][i] < to_s:
			pts.append(ed["points"][i])
	pts.append(graph.point_at(e, to_s))


## Shortest distances (and the edge used to arrive) from node `a` to every node it reaches.
func _dijkstra(a: String) -> Dictionary:
	var dist := {a: 0.0}
	var via := {}
	var open := [a]
	while not open.is_empty():
		open.sort_custom(func(x, y): return dist[x] < dist[y])
		var n: String = open.pop_front()
		for e in graph.out_edges(n):
			var m: String = graph.edges[e]["to"]
			var nd: float = dist[n] + graph.length(e)
			if nd < dist.get(m, INF):
				dist[m] = nd
				via[m] = e
				if m not in open:
					open.append(m)
	return {"dist": dist, "via": via}


func _path_to(reach: Dictionary, a: String, b: String) -> Array:
	var out := []
	var n := b
	while n != a and reach["via"].has(n):
		out.push_front(reach["via"][n])
		n = graph.edges[reach["via"][n]]["from"]
	return out


## The lane nearest `pos`. With a heading, lanes running against it are skipped.
func _nearest_edge(pos: Vector3, heading: Vector3) -> int:
	var best := -1
	var best_d := INF
	for e in graph.edges.size():
		var s := graph.project(e, pos)
		if heading != Vector3.ZERO and graph.dir_at(e, s).dot(heading) < 0.0:
			continue
		var p := graph.point_at(e, s)
		var d := Vector2(p.x - pos.x, p.z - pos.z).length()
		if d < best_d:
			best_d = d
			best = e
	return best


func _set_route(pts: PackedVector3Array) -> void:
	_route = PackedVector3Array()
	_cum = PackedFloat32Array()
	for p in pts:
		if _route.is_empty() or p.distance_to(_route[-1]) > 0.05:
			_route.append(Vector3(p.x, 0.0, p.z))
			_cum.append(0.0 if _cum.is_empty() else _cum[-1] + _route[-1].distance_to(_route[-2]))


func _project(pos: Vector3) -> float:
	var best := INF
	var best_s := 0.0
	var p := Vector2(pos.x, pos.z)
	for i in _route.size() - 1:
		var a := Vector2(_route[i].x, _route[i].z)
		var b := Vector2(_route[i + 1].x, _route[i + 1].z)
		var ab := b - a
		var u := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := p.distance_squared_to(a + ab * u)
		if d < best:
			best = d
			best_s = _cum[i] + u * ab.length()
	return best_s


func _point(s: float) -> Vector3:
	if _route.size() < 2:
		return _route[0] if not _route.is_empty() else car.global_position
	if s >= _cum[-1]:
		var dir := (_route[-1] - _route[-2]).normalized()
		return _route[-1] + dir * (s - _cum[-1])
	var i := clampi(_cum.bsearch(s, true) - 1, 0, _cum.size() - 2)
	return _route[i].lerp(_route[i + 1], clampf((s - _cum[i]) / maxf(_cum[i + 1] - _cum[i], 0.001), 0.0, 1.0))


func save_state() -> Dictionary:
	return {"mode": mode}


func load_state(d: Dictionary) -> void:
	mode = int(d["mode"]) as Mode
	_set_mode(mode)
	_show(mode != Mode.PARKED)
	if mode == Mode.PARKED:
		_park()
	elif mode == Mode.ON_FOOT:
		brain().routine = [{"pos": car.exit_position(), "wait_min": 0.5, "wait_max": 1.0}]
