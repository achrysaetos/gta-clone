class_name TrafficDriver
extends Node
## Drives a car along the lane graph while its Humanoid sits in it. Sets the
## car's throttle, steer and handbrake the way PlayerController does: follows
## lanes, keeps distance with a forward probe, takes turns from a seeded RNG,
## waits for a free junction, and leaves and re-enters at the map edge.
## Gunfire nearby makes it panic; a wrecked car, or danger while stuck, makes
## it bail out and hand the body to its NpcBrain.

const CRUISE := 11.0
const PANIC_SPEED := 17.0
const PANIC_TIME := 10.0
const LATERAL_ACCEL := 4.5
const DECEL := 3.5
const HARD_DECEL := 6.0
## Distance kept to whatever blocks the lane, front bumper to obstacle.
const GAP := 3.0
const RESUME_DELAY := 0.8
const CLAIM_RANGE := 20.0
const PROBE_EVERY := 3
const PROBE_STEP := 2.0
const PROBE_WIDTH := 2.2
const HALF_LENGTH := 2.2
const WHEELBASE := 2.7
const BAIL_HEALTH := 35.0
const BAIL_NOISE_RANGE := 10.0
const STUCK_PANIC_BAIL := 1.5
const PORTAL_CLEARANCE := 10.0
const PORTAL_PLAYER_RANGE := 40.0
## A siren this close behind makes the driver pull over to the curb and stop
## there until it has gone past. It rolls at YIELD_CREEP until it is over.
const SIREN_RANGE := 35.0
const YIELD_OFFSET := 2.0
const YIELD_HOLD := 2.5
const YIELD_CREEP := 4.0

@export var persist_id := ""

var body: Humanoid
var car: Car
var graph: LaneGraph
var crossings: Array = []
var edge := -1
var next_edge := -1
## Arc length of the car's center along edge.
var s := 0.0
## Free lane ahead of the front bumper, INF when the probe finds nothing.
var obstacle := INF
## The junction this driver holds, "" when none.
var claim := ""
var panic_until := -1.0
var threat := Vector3.ZERO

var _rng := RandomNumberGenerator.new()
var _frame := 0
var _hold := 0.0
var _stuck := 0.0
var _probe_shape := BoxShape3D.new()
var _yield_until := -1.0


func setup(p_graph: LaneGraph, p_car: Car, p_edge: int, seed_value: int) -> void:
	graph = p_graph
	car = p_car
	edge = p_edge
	_rng.seed = seed_value
	next_edge = _choose(edge)


func _ready() -> void:
	body = get_parent()
	add_to_group("traffic_driver")
	add_to_group("junction_user")
	_probe_shape.size = Vector3(PROBE_WIDTH, 1.2, PROBE_STEP)
	Events.noise.connect(_on_noise)
	if persist_id != "":
		Game.register(self)


func driving() -> bool:
	return body.vehicle == car and not body.dead


func panicking() -> bool:
	return Game.sim_time < panic_until


func _physics_process(delta: float) -> void:
	if not driving():
		claim = ""
		return
	if car.health < BAIL_HEALTH:
		_bail(car.global_position)
		return
	s = graph.project(edge, car.global_position)
	if s >= graph.length(edge) - 0.05:
		_advance()
	_frame += 1
	if _frame % PROBE_EVERY == 0:
		obstacle = _probe()
	var v := car.forward_speed()
	var want := _target_speed(v, delta)
	if _frame % PROBE_EVERY == 0 and _siren_behind():
		_yield_until = Game.sim_time + YIELD_HOLD
	if yielding():
		want = minf(want, YIELD_CREEP if _off_lane() < YIELD_OFFSET - 0.5 else 0.0)
	if panicking() and want < 0.5 and v < 1.0:
		_stuck += delta
		if _stuck > STUCK_PANIC_BAIL:
			_bail(threat)
			return
	else:
		_stuck = 0.0
	_steer(v)
	_throttle(want, v)


func yielding() -> bool:
	return Game.sim_time < _yield_until and not panicking()


## How far right of the lane center the car sits.
func _off_lane() -> float:
	var right := graph.dir_at(edge, s).cross(Vector3.UP)
	return (car.global_position - graph.point_at(edge, s)).dot(right)


func _siren_behind() -> bool:
	var fwd := -car.global_basis.z
	for c in get_tree().get_nodes_in_group("car"):
		if c == car or not c.siren or not c.visible:
			continue
		var rel: Vector3 = c.global_position - car.global_position
		if rel.length() < SIREN_RANGE and rel.dot(fwd) < 0.0 and (-c.global_basis.z).dot(fwd) > 0.5:
			return true
	return false


func _advance() -> void:
	if graph.nodes[graph.edges[edge]["to"]]["exit"]:
		_portal()
		return
	# A car that crept to the stop line waits there until the junction is
	# its own; once on the junction lane nothing would check the claim again.
	var j: String = graph.edges[next_edge]["junction"]
	if j != "" and claim != j and not panicking():
		return
	if graph.edges[edge]["junction"] != "":
		claim = ""
	edge = next_edge
	next_edge = _choose(edge)
	s = graph.project(edge, car.global_position)


func _choose(e: int) -> int:
	var outs: Array = graph.out_edges(graph.edges[e]["to"])
	if outs.is_empty():
		return -1
	if panicking():
		var best: int = outs[0]
		for o in outs:
			if graph.edges[o]["points"][-1].distance_to(threat) > graph.edges[best]["points"][-1].distance_to(threat):
				best = o
		return best
	return outs[_rng.randi() % outs.size()]


## Moves the car from an exit to a free entry nobody is watching. Holds at
## the exit when every entry is occupied or the player is near.
func _portal() -> void:
	var player: Node3D = Game.player
	if player and player.global_position.distance_to(car.global_position) < PORTAL_PLAYER_RANGE:
		return
	var order := graph.entries.duplicate()
	for i in range(order.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var t: String = order[i]
		order[i] = order[j]
		order[j] = t
	for id in order:
		var p: Vector3 = graph.nodes[id]["pos"]
		if player and player.global_position.distance_to(p) < PORTAL_PLAYER_RANGE or not _clear_at(p):
			continue
		var d: Vector3 = graph.nodes[id]["dir"]
		var speed := maxf(car.forward_speed(), 0.0)
		car.global_transform = Transform3D(Basis.looking_at(d), Vector3(p.x, car.global_position.y, p.z))
		car.linear_velocity = d * speed
		car.angular_velocity = Vector3.ZERO
		claim = ""
		edge = graph.out_edges(id)[0]
		next_edge = _choose(edge)
		s = 0.0
		return


func _clear_at(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = PORTAL_CLEARANCE
	q.shape = sphere
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP)
	q.collision_mask = Layers.VEHICLE | Layers.ACTOR
	q.exclude = [car.get_rid()]
	return car.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _target_speed(v: float, delta: float) -> float:
	var panic := panicking()
	var want := PANIC_SPEED if panic else CRUISE
	var ed := graph.edges[edge]
	if ed["radius"] > 0.0:
		want = minf(want, _turn_speed(ed["radius"]))
	var remaining := graph.length(edge) - s
	if next_edge >= 0:
		var nx := graph.edges[next_edge]
		if nx["radius"] > 0.0:
			want = minf(want, sqrt(pow(_turn_speed(nx["radius"]), 2) + 2.0 * DECEL * maxf(remaining - 1.0, 0.0)))
		var j: String = nx["junction"]
		# A patrol car with its siren on takes the junction from a car that
		# claimed it but can still stop short of it.
		if j != "" and claim == j and not panic and v * v / (2.0 * HARD_DECEL) < remaining - 1.0 and _siren_holds(j):
			claim = ""
		if j != "" and claim != j and not panic:
			if remaining < CLAIM_RANGE and obstacle >= remaining and junction_free(get_tree(), j, self):
				claim = j
			else:
				want = minf(want, sqrt(2.0 * DECEL * maxf(remaining - 1.0, 0.0)))
	if obstacle < INF:
		want = minf(want, sqrt(2.0 * HARD_DECEL * maxf(obstacle - GAP, 0.0)))
	if obstacle - GAP < 0.5 and v < 1.0:
		_hold = RESUME_DELAY
	elif _hold > 0.0:
		_hold -= delta
		want = 0.0
	return want


func _turn_speed(radius: float) -> float:
	return sqrt(LATERAL_ACCEL * radius)


func _siren_holds(j: String) -> bool:
	for d in get_tree().get_nodes_in_group("junction_user"):
		if d != self and d.claim == j and d.driving() and d.car.siren:
			return true
	return false


## Nobody but `asker` holds junction `j` (traffic and patrol cars alike),
## and no patrol car has waited at its stop line longer. Traffic takes a free
## junction first come; a siren-less unit queues, so cross traffic cannot
## starve it. Equal waits go to the lower instance id.
static func junction_free(tree: SceneTree, j: String, asker: Node) -> bool:
	var mine: float = asker.waiting_since if asker is PoliceDriver and asker.waiting == j else INF
	for d in tree.get_nodes_in_group("junction_user"):
		if d == asker or not d.driving():
			continue
		if d.claim == j:
			return false
		if d is PoliceDriver and d.waiting == j and (d.waiting_since < mine or d.waiting_since == mine and d.get_instance_id() < asker.get_instance_id()):
			return false
	return true


## Point `at` meters along the route: this edge, then the chosen next one.
## Beyond the end of the known route the lane continues straight.
func _route_point(at: float) -> Vector3:
	var e := edge
	if at > graph.length(e) and next_edge >= 0:
		at -= graph.length(e)
		e = next_edge
	var length := graph.length(e)
	if at <= length:
		return graph.point_at(e, maxf(at, 0.0))
	return graph.point_at(e, length) + graph.dir_at(e, length) * (at - length)


## How far ahead someone on foot will be in our path within YIELD_LOOKAHEAD
## seconds, judging by where they are heading. Drivers yield to people about
## to step out, not only to people already standing in the lane.
const YIELD_LOOKAHEAD := 1.2
const YIELD_MARGIN := 0.7


func _pedestrian_ahead(reach: float) -> float:
	var nearest := INF
	for h in get_tree().get_nodes_in_group("humanoid"):
		if h.dead or h.inside or h.vehicle or h.global_position.distance_to(car.global_position) > reach + HALF_LENGTH + 6.0:
			continue
		var future: Vector3 = h.global_position + Vector3(h.velocity.x, 0, h.velocity.z) * YIELD_LOOKAHEAD
		var d := 0.0
		while d < reach and d < nearest:
			var p := _route_point(s + HALF_LENGTH + d)
			for q in [h.global_position, future]:
				if Vector2(q.x - p.x, q.z - p.z).length() < PROBE_WIDTH / 2.0 + YIELD_MARGIN:
					nearest = minf(nearest, d)
			d += PROBE_STEP
	return nearest


## Sweeps boxes along the route ahead of the bumper. Returns the free distance.
func _probe() -> float:
	var v := maxf(car.forward_speed(), 0.0)
	var reach := GAP + 4.0 + v * v / (2.0 * DECEL)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _probe_shape
	q.collision_mask = Layers.VEHICLE | Layers.PROP | Layers.ACTOR
	q.exclude = [car.get_rid()]
	var space := car.get_world_3d().direct_space_state
	var d := 0.0
	while d < reach:
		var at := s + HALF_LENGTH + d + PROBE_STEP / 2.0
		var p := _route_point(at)
		var dir := _route_point(at + 0.5) - _route_point(at - 0.5)
		dir.y = 0.0
		q.transform = Transform3D(Basis.looking_at(dir.normalized()), p + Vector3.UP * 0.9)
		if not space.intersect_shape(q, 1).is_empty():
			return d
		d += PROBE_STEP
	return minf(_pedestrian_ahead(reach), _red_crossing_ahead(reach))


## Distance to the band of a crossing closed to cars. A car already on the
## band, or one too close to stop when it closes, carries on rather than
## stopping on the stripes.
func _red_crossing_ahead(reach: float) -> float:
	var v := car.speed()
	var stop := v * v / (2.0 * HARD_DECEL)
	var front := s + HALF_LENGTH
	var nearest := INF
	var base := 0.0
	for e in [edge, next_edge]:
		if e < 0 or base - front >= reach:
			break
		for band: Array in _edge_crossings(e):
			var c: Dictionary = band[0]
			if base + band[2] < front:
				continue
			var d := maxf(base + band[1] - front, 0.0)
			if d < minf(reach, nearest) and _stops_for(c, d, stop):
				nearest = d
		base += graph.length(e)
	if nearest < INF or next_edge < 0:
		return nearest
	# Past the known route the lane is taken to run straight on.
	var tail := maxf(base - front, 0.0)
	var from := _route_point(base)
	var dir := graph.dir_at(next_edge, graph.length(next_edge))
	var to := from + dir * maxf(reach - tail, 0.0)
	var span := Rect2(Vector2(from.x, from.z), Vector2.ZERO).expand(Vector2(to.x, to.z))
	for c in crossings:
		if not span.intersects(_band_rect(c), true):
			continue
		var d := tail
		while d < reach and d < nearest:
			if Crossings.in_band(c, from + dir * (d - tail)):
				if _stops_for(c, d, stop):
					nearest = d
				break
			d += PROBE_STEP / 2.0
	return nearest


## The crossing's band in (x, z), as Crossings.in_band reads it.
static func _band_rect(c: Dictionary) -> Rect2:
	var road: Vector2 = c["road"]
	var across := Vector2(c["at"] - Crossings.HALF_WIDTH, Crossings.HALF_WIDTH * 2.0)
	if c["axis"] == "z":
		return Rect2(across.x, road.x, across.y, road.y - road.x)
	return Rect2(road.x, across.x, road.y - road.x, across.y)


func _stops_for(c: Dictionary, d: float, stop: float) -> bool:
	if Crossings.in_band(c, car.global_position) or not Crossings.closed_to_cars(c):
		return false
	return not (Crossings.clearing(c) and d < stop)


## [crossing, s where the lane enters its band, s where it leaves] for every
## crossing band edge `e` passes through, built once per lane graph.
func _edge_crossings(e: int) -> Array:
	if not graph.has_meta("edge_crossings"):
		var all := []
		for i in graph.edges.size():
			var bands := []
			var pts: PackedVector3Array = graph.edges[i]["points"]
			var box := Rect2(Vector2(pts[0].x, pts[0].z), Vector2.ZERO)
			for p in pts:
				box = box.expand(Vector2(p.x, p.z))
			for c in crossings:
				if not box.grow(1.0).intersects(_band_rect(c), true):
					continue
				var first := -1.0
				var last := -1.0
				var at := 0.0
				while at <= graph.length(i):
					if Crossings.in_band(c, graph.point_at(i, at)):
						first = at if first < 0.0 else first
						last = at
					at += PROBE_STEP / 4.0
				if first >= 0.0:
					bands.append([c, first, last])
			bands.sort_custom(func(a, b): return a[1] < b[1])
			all.append(bands)
		graph.set_meta("edge_crossings", all)
	return graph.get_meta("edge_crossings")[e]


## Pure pursuit from the rear axle toward a point ahead on the route.
func _steer(v: float) -> void:
	var rear := car.global_position + car.global_basis.z * WHEELBASE / 2.0
	var look := clampf(3.0 + 0.35 * absf(v), 4.0, 9.0)
	var aim := _route_point(s + look)
	if yielding():
		var dir := _route_point(s + look + 0.5) - aim
		aim += dir.normalized().cross(Vector3.UP) * YIELD_OFFSET
	var to := aim - rear
	to.y = 0.0
	var fwd := -car.global_basis.z
	fwd.y = 0.0
	var alpha := fwd.signed_angle_to(to, Vector3.UP)
	var angle := atan(WHEELBASE * 2.0 * sin(alpha) / maxf(to.length(), 0.5))
	var limit := Car.MAX_STEER * lerpf(1.0, 0.22, clampf(absf(v) / 22.0, 0.0, 1.0))
	car.steer = clampf(angle / limit, -1.0, 1.0)


func _throttle(want: float, v: float) -> void:
	if want < 0.3 and v < 1.0:
		car.throttle = 0.0
		car.handbrake = true
		return
	car.handbrake = false
	var err := want - v
	if err > 0.0:
		car.throttle = clampf(0.1 + err * 0.3, 0.0, 1.0)
	elif err < -0.7 and v > 1.0:
		car.throttle = clampf(err * 0.35, -1.0, 0.0)
	else:
		car.throttle = 0.0


func _on_noise(at: Vector3, radius: float, kind: String, source: Node) -> void:
	if kind not in ["gunshot", "explosion"] or source == body or not driving():
		return
	var d := car.global_position.distance_to(at)
	if d > radius:
		return
	panic_until = Game.sim_time + PANIC_TIME
	threat = at
	if d < BAIL_NOISE_RANGE and car.speed() < 3.0:
		_bail.call_deferred(at)


func _bail(from: Vector3) -> void:
	if not driving():
		return
	claim = ""
	body.exit_vehicle()
	body.get_node("Brain").flee_from(from)


func save_state() -> Dictionary:
	return {
		"edge": graph.edges[edge]["key"], "next": graph.edges[next_edge]["key"] if next_edge >= 0 else "",
		"panic_until": panic_until, "threat": SaveSystem.arr(threat), "rng": str(_rng.state),
	}


func load_state(d: Dictionary) -> void:
	edge = graph.edge_index(d["edge"])
	next_edge = graph.edge_index(d["next"])
	panic_until = d["panic_until"]
	threat = SaveSystem.v3(d["threat"])
	_rng.state = String(d["rng"]).to_int()
	claim = graph.edges[edge]["junction"]
	_hold = 0.0
	_stuck = 0.0
	obstacle = INF
