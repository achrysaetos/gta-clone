class_name InteriorBuilding
extends Node3D
## One enterable building from an InteriorPlan. Its outer walls and ground
## floor collide from the start (the navmesh bakes through them); the rest
## is built when the player comes within LOAD_RADIUS and freed past
## UNLOAD_RADIUS. Only the player's floor has contents (furniture, doors,
## lights, the elevator call point). What the player changes is kept in
## `diff` against the plan. See docs/tracks/interiors.md. Its walls are
## breakable panels, one per cell edge per floor (docs/tracks/destruction.md).

const LOAD_RADIUS := 26.0
const UNLOAD_RADIUS := 36.0
## Closer than this (or inside) the build finishes at once instead of a slice per frame.
const NEAR_RADIUS := 7.0
## Furniture, doors and lights exist only this close: passing by costs nothing.
const CONTENTS_RADIUS := 12.0
const FRAME_BUDGET_USEC := 3000
const SLAB := 0.2
## Interior partitions are drawn this tall so the room behind reads from above.
const CUT_HEIGHT := 1.25
const DOOR_W := 1.2
const DOOR_H := 2.3
const RAIL_H := 1.0
## Floor 0's walking surface sits this high, above lot paint and below the curb.
const GROUND_TOP := 0.06
const FLOOR_COLOR := {
	"hall": "b9b2a5", "corridor": "a59c8c", "lobby": "8a6a4a", "living": "a87b55", "bedroom": "9c7a5e", "kitchen": "d8d4cc",
	"bath": "c9d6d3", "open_office": "8d939a", "meeting": "7d8590", "office": "9aa0a6", "sales_floor": "d9d2c3",
	"storage": "9a948a", "dining": "c4a27a", "restroom": "c9d6d3", "guest_room": "8c6a5a",
}
const WALL_COLOR := "e6e0d4"
const CORE_COLOR := "cfc8ba"
const CAP_COLOR := "6b665e"
const STAIR_COLOR := "b0a898"
const LIFT_COLOR := "8a9198"

@export var persist_id := ""
var spec: Dictionary
var plan: Dictionary
## Footprint in this node's frame (x, z).
var ring: PackedVector2Array
## furniture key ("<floor>:<n>") or door key ("d<floor>:<n>", "entry") -> saved
## state; furniture carried out is {"gone": true}; a broken wall panel
## (wall_key) is {"broken": true}.
var diff := {}
var owner_faction := ""
## wall key -> hit points left, damaged panels only.
var panel_hp := {}
var _dirty_floors := {}
var _dirty_outer := false
## Outer walls built with the skeleton; `_outer` holds the ones built on approach.
var _skel_outer: Node3D
var loaded := false
## Floor whose contents exist, -1 for none.
var floor_now := -1
var _exterior_meshes: Array[GeometryInstance3D] = []
var _floors: Array[Node3D] = []
var _stairs: Array[Node3D] = []
var _sides: Array = []
var _inner: Array[Node3D] = []
var _contents: Node3D
var _jobs: Array[Callable] = []
var _live := {}
var _baseline := {}
var _exterior: Node3D
## Outer walls built on approach when there is no skeleton.
var _outer: Node3D
## A plan being generated on a worker thread, and where it lands.
var _plan_task := -1
var _plan_box := {}


## spec: id, footprint (world x,z ring), floors, use, seed, base_y, entrance
## (world x,z hint), and optionally levels (slab elevations above base_y,
## floors + 1 of them) or ground_h/floor_h, exterior (node hidden while the
## player is inside, null for a generated plain shell), skeleton (default
## true: outer walls and the ground floor collide from the start).
static func create(p_spec: Dictionary) -> InteriorBuilding:
	var b := InteriorBuilding.new()
	b.spec = p_spec
	b.persist_id = "bld_" + p_spec["id"]
	b.name = "Interior_" + p_spec["id"].validate_node_name()
	var world_ring: PackedVector2Array = p_spec["footprint"]
	var xf := InteriorGen.frame(world_ring)
	b.position = Vector3(xf.origin.x, p_spec.get("base_y", 0.0), xf.origin.y)
	b.rotation.y = -xf.get_rotation()
	b.ring = xf.affine_inverse() * world_ring
	var levels: PackedFloat32Array = p_spec.get("levels", PackedFloat32Array())
	if levels.is_empty():
		levels.append(GROUND_TOP)
		var y := 0.0
		for i in p_spec["floors"]:
			y += p_spec.get("ground_h", 4.0) if i == 0 else p_spec.get("floor_h", 3.2)
			levels.append(y)
	b.spec["levels"] = levels
	return b


func _ready() -> void:
	process_physics_priority = -10
	if persist_id != "":
		Game.register(self)
	add_to_group("wall_set")
	owner_faction = spec.get("owner", "civilian")
	Destruction.ensure()
	_exterior = spec.get("exterior")
	if _exterior == null:
		_exterior = _plain_shell()
	for g in _exterior.find_children("*", "GeometryInstance3D", true, false):
		_exterior_meshes.append(g)
	if _exterior is GeometryInstance3D:
		_exterior_meshes.append(_exterior)
	if spec.get("skeleton", true):
		_ensure_plan()
		_skel_outer = _outer_walls(_exterior)
		_floor_collision(0, self, true)


func _exit_tree() -> void:
	if _plan_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_plan_task)
		_plan_task = -1


func floor_count() -> int:
	return plan["floors"].size() if not plan.is_empty() else 0


func level_y(i: int) -> float:
	return plan["levels"][i]


func _ensure_plan() -> void:
	if _plan_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_plan_task)
		_plan_task = -1
		plan = _plan_box["plan"]
	if plan.is_empty():
		plan = InteriorGen.plan(ring, spec["levels"], spec["use"], spec.get("seed", hash(spec["id"])), _local_hint())


func _local_hint() -> Vector2:
	if not spec.has("entrance"):
		return Vector2.ZERO
	var e: Vector2 = spec["entrance"]
	var l := to_local(Vector3(e.x, global_position.y, e.y))
	return Vector2(l.x, l.z)


## Starts generating the plan off the main thread; _physics_process picks it up.
func _plan_async() -> void:
	var args := [ring, spec["levels"], spec["use"], spec.get("seed", hash(spec["id"])), _local_hint()]
	var box := {}
	_plan_box = box
	_plan_task = WorkerThreadPool.add_task(func(): box["plan"] = InteriorGen.plan(args[0], args[1], args[2], args[3], args[4]))


# --- Streaming --------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	var p: Node3D = Game.player
	if p == null:
		return
	var d := _distance(p.global_position)
	if _plan_task >= 0:
		if WorkerThreadPool.is_task_completed(_plan_task) or d < NEAR_RADIUS:
			_ensure_plan()
			_load()
	elif not loaded and d < LOAD_RADIUS:
		if plan.is_empty():
			_plan_async()
		else:
			_load()
	elif loaded and d > UNLOAD_RADIUS:
		_unload()
	if not loaded:
		return
	var want := current_floor(p.global_position) if d < CONTENTS_RADIUS else -1
	if want != floor_now and _jobs.is_empty():
		_set_floor(want)
	_run_jobs(d < NEAR_RADIUS)


func _process(_delta: float) -> void:
	if not loaded or Game.player == null or Game.world == null:
		return
	var p: Vector3 = Game.player.global_position
	var inside := contains(p)
	for g in _exterior_meshes:
		g.visible = not inside
	var shown := floor_now if inside else -1
	for i in _floors.size():
		if _floors[i]:
			_floors[i].visible = i <= shown
			_inner[i].visible = i == shown
			for side in _sides[i]:
				side["node"].visible = true
		if _stairs[i]:
			_stairs[i].visible = inside and (i == shown or i == shown - 1)
	if _contents:
		_contents.visible = inside
	if shown < 0:
		return
	var to_cam: Vector3 = Game.world.camera.global_basis.z
	to_cam.y = 0
	to_cam = to_cam.normalized()
	for s in _sides[shown]:
		s["node"].visible = (global_basis * s["normal"]).dot(to_cam) < 0.2


## Horizontal distance from a point to the footprint (0 inside).
func _distance(at: Vector3) -> float:
	var l := to_local(at)
	var q := Vector2(l.x, l.z)
	if Geometry2D.is_point_in_polygon(q, ring):
		return 0.0
	var best := INF
	for i in ring.size():
		best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, ring[i], ring[(i + 1) % ring.size()])))
	return best


func contains(at: Vector3) -> bool:
	var l := to_local(at)
	return l.y > -1.0 and l.y < plan["levels"][-1] + 1.0 and Geometry2D.is_point_in_polygon(Vector2(l.x, l.z), ring)


## The floor a point stands on: outside the footprint, the ground floor.
func current_floor(at: Vector3) -> int:
	if plan.is_empty() or not contains(at):
		return 0
	var y := to_local(at).y
	var f := 0
	for i in floor_count():
		if y >= plan["levels"][i] - 0.6:
			f = i
	return f


func _load() -> void:
	loaded = true
	if not spec.get("skeleton", true):
		_jobs.append(func(): _outer = _outer_walls(_exterior))
	_floors.resize(floor_count())
	_stairs.resize(floor_count())
	_sides.resize(floor_count())
	_inner.resize(floor_count())
	for i in floor_count():
		_jobs.append(_build_floor.bind(i))


func _unload() -> void:
	_set_floor(-1)
	for n in _floors + _stairs:
		if n:
			n.queue_free()
	_floors.clear()
	_stairs.clear()
	_sides.clear()
	_inner.clear()
	_jobs.clear()
	if _outer:
		_exterior_meshes = _exterior_meshes.filter(func(g): return not _outer.is_ancestor_of(g))
		_outer.queue_free()
		_outer = null
	loaded = false
	for g in _exterior_meshes:
		g.visible = true


func _run_jobs(all: bool) -> void:
	var t0 := Time.get_ticks_usec()
	while not _jobs.is_empty() and (all or Time.get_ticks_usec() - t0 < FRAME_BUDGET_USEC):
		_jobs.pop_front().call()


## Moves the contents to floor `f` (-1: none), recording the old floor's changes.
func _set_floor(f: int) -> void:
	if f == floor_now:
		return
	if _contents:
		_record(true)
		_contents.free()
		_contents = null
	floor_now = f
	_live.clear()
	_baseline.clear()
	if f >= 0:
		_build_contents(f)


## Elevator ride: the rider arrives in front of the elevator on floor `f`.
func ride(actor: Humanoid, f: int) -> void:
	f = clampi(f, 0, floor_count() - 1)
	var c: Vector2i = plan["core"]["elevator_front"]
	var at := InteriorGen.center(plan, c)
	actor.global_position = to_global(Vector3(at.x, plan["levels"][f] + 0.05, at.y))
	actor.velocity = Vector3.ZERO
	_run_jobs(true)
	_set_floor(f)
	Sfx.play("door", actor.global_position, -6.0, 1.4)


# --- Persistence ------------------------------------------------------------------

## Folds the live floor's changes into the diff; `leaving` lets carried
## pieces go with their carrier instead of being freed with the floor.
func _record(leaving: bool) -> void:
	for key in _live:
		var n = _live[key]
		if not is_instance_valid(n):
			continue
		if n is Destructible and n.carrier != null:
			if leaving:
				diff[key] = {"gone": true}
				n.reparent(get_parent())
			continue
		var state: Dictionary = n.save_state()
		if state == _baseline[key]:
			diff.erase(key)
		else:
			diff[key] = state


func save_state() -> Dictionary:
	_record(false)
	return {"diff": diff.duplicate(true)}


func load_state(d: Dictionary) -> void:
	var keep := floor_now
	_live.clear()
	if _contents:
		_contents.free()
		_contents = null
	floor_now = -1
	diff = d["diff"].duplicate(true)
	if keep >= 0:
		_set_floor(keep)
	var des := Destruction.ensure()
	for key in diff:
		if key.begins_with("w"):
			var w := _parse_key(key)
			_dirty_floors[w[0]] = true
			_dirty_outer = true
			if des:
				des.queue_nav(_panel_at(w[0], w[1], w[2]))
	if _dirty_outer:
		_rebuild_walls()


# --- Contents ---------------------------------------------------------------------

func _build_contents(f: int) -> void:
	var fl: Dictionary = plan["floors"][f]
	var y: float = plan["levels"][f]
	_contents = Node3D.new()
	_contents.name = "Contents%d" % f
	add_child(_contents)
	for row in fl["furniture"]:
		var key := "%d:%s" % [f, row["key"]]
		if diff.get(key, {}).get("gone", false):
			continue
		var prop := Destructible.new()
		prop.kind = row["kind"]
		prop.position = Vector3(row["pos"].x, y, row["pos"].y)
		prop.rotation.y = row["rot"]
		_contents.add_child(prop)
		_track(key, prop)
	for i in fl["doors"].size():
		var d: Dictionary = fl["doors"][i]
		_track("d%d:%d" % [f, i], _door(d["ca"], d["cb"] - d["ca"], y))
	if f == 0:
		var e: Dictionary = plan["entrance"]
		_track("entry", _door(e["cell"] + e["out"], -e["out"], y))
	if not plan["core"].is_empty() and plan["core"]["elevator"] != null:
		var lift := Elevator.new()
		lift.building = self
		lift.level = f
		var at := InteriorGen.edge_mid(plan, plan["core"]["elevator_front"], plan["core"]["up"])
		lift.position = Vector3(at.x, y, at.y)
		_contents.add_child(lift)
	_lights(f, y)


func _track(key: String, n: Node) -> void:
	_live[key] = n
	_baseline[key] = n.save_state()
	if diff.has(key):
		n.load_state(diff[key])


## A door on the edge between cell `c` and c + `into`, its key side facing `into`.
func _door(c: Vector2i, into: Vector2i, y: float) -> Door:
	var door := Door.new()
	door.width = DOOR_W
	door.height = DOOR_H
	var mid := InteriorGen.edge_mid(plan, c, into)
	var yaw := atan2(float(into.x), float(into.y))
	var hinge := Vector3(mid.x, y, mid.y) - Basis(Vector3.UP, yaw) * Vector3.RIGHT * DOOR_W * 0.5
	door.transform = Transform3D(Basis(Vector3.UP, yaw), hinge)
	_contents.add_child(door)
	return door


func _lights(f: int, y: float) -> void:
	var lo := Vector2(INF, INF)
	var hi := -lo
	for v in ring:
		lo = lo.min(v)
		hi = hi.max(v)
	var n := Vector2i(clampi(ceili((hi.x - lo.x) / 14.0), 1, 2), clampi(ceili((hi.y - lo.y) / 14.0), 1, 2))
	var step := (hi - lo) / Vector2(n)
	for i in n.x:
		for k in n.y:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.93, 0.82)
			l.light_energy = 1.2
			l.omni_range = maxf(step.x, step.y) * 0.9 + 2.0
			l.shadow_enabled = false
			var at := lo + step * (Vector2(i, k) + Vector2(0.5, 0.5))
			l.position = Vector3(at.x, y + plan["floors"][f]["height"] - 0.6, at.y)
			_contents.add_child(l)


## The walking point at the middle of a room's freest cell, world space.
func room_point(f: int, room_id: int) -> Vector3:
	_ensure_plan()
	var fl: Dictionary = plan["floors"][f]
	var taken := {}
	for row in fl["furniture"]:
		for c in row["cells"]:
			taken[c] = true
	var cells: Array = fl["rooms"][room_id]["cells"]
	var best: Vector2i = cells[0]
	for c in cells:
		if not taken.has(c):
			best = c
			break
	var at := InteriorGen.center(plan, best)
	return to_global(Vector3(at.x, plan["levels"][f], at.y))


# --- Shell ------------------------------------------------------------------------

## The floor's visuals (slab, walls by facing, stairs) and, above the ground
## floor or without a skeleton, its collision.
func _build_floor(i: int) -> void:
	var node := Node3D.new()
	node.name = "Floor%d" % i
	node.visible = false
	add_child(node)
	_floors[i] = node
	var geo := _floor_geometry(i)
	_inner[i] = Building.boxes_mesh(node, "Inner", geo["inner"])
	_sides[i] = []
	for d in geo["ext"]:
		if geo["ext"][d].is_empty():
			continue
		var mi := Building.boxes_mesh(node, "Ext%s" % d, geo["ext"][d])
		_sides[i].append({"normal": Vector3(d.x, 0, d.y), "node": mi})
	if i > 0 or not spec.get("skeleton", true):
		_floor_collision(i, node, i == 0)
	var stairs := Node3D.new()
	stairs.name = "Stairs%d" % i
	stairs.visible = false
	add_child(stairs)
	_stairs[i] = stairs
	_build_stairs(i, stairs)


func _floor_collision(i: int, parent: Node3D, nav: bool) -> void:
	var body := _body(parent, "Collision%d" % i)
	for b in _floor_geometry(i)["solid"]:
		_shape(body, b[0], b[1])
	if nav:
		body.add_to_group("nav_source")


func _body(parent: Node3D, name_: String) -> StaticBody3D:
	var body := WallBody.new(self)
	body.name = name_
	parent.add_child(body)
	return body


func _shape(body: StaticBody3D, c: Vector3, s: Vector3, basis := Basis.IDENTITY) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = s
	shape.shape = box
	shape.transform = Transform3D(basis, c)
	body.add_child(shape)


static func _lin(hex: String) -> Color:
	return Color(hex).srgb_to_linear()


## Boxes for one floor. inner: slab and partitions [center, size, color];
## ext: Vector2i outward normal -> boxes; solid: [center, size] collision.
func _floor_geometry(i: int) -> Dictionary:
	var p := plan
	var fl: Dictionary = p["floors"][i]
	var room_of: PackedInt32Array = fl["room_of"]
	var top := floor_count() - 1
	var y0: float = p["levels"][i]
	var y1: float = p["levels"][i + 1]
	var h := y1 - y0
	var inner := []
	var ext := {Vector2i(1, 0): [], Vector2i(-1, 0): [], Vector2i(0, 1): [], Vector2i(0, -1): []}
	var solid := []
	var wall := _lin(WALL_COLOR)
	var core_col := _lin(CORE_COLOR)
	var cap := _lin(CAP_COLOR)
	# Slab: per room color; above the ground floor the stair core is open.
	var by_room := {}
	for c in InteriorGen._mask_cells(p):
		var r := room_of[InteriorGen.idx(p, c)]
		if r == InteriorGen.CORE and i > 0 and c != _lift_cell():
			continue
		if not by_room.has(r):
			by_room[r] = {}
		by_room[r][c] = true
	for r in by_room:
		var col := _lin(FLOOR_COLOR.get(fl["rooms"][r]["type"], "a59c8c") if r >= 0 else CORE_COLOR)
		for rect in _rects(by_room[r]):
			var lo: Vector2 = p["origin"] + Vector2(rect.position) * InteriorGen.CELL
			var size := Vector2(rect.size) * InteriorGen.CELL
			var c3 := Vector3(lo.x + size.x / 2, y0 - SLAB / 2, lo.y + size.y / 2)
			inner.append([c3, Vector3(size.x, SLAB, size.y), col])
			solid.append([c3, Vector3(size.x, SLAB, size.y)])
	var doors := {}
	for d in fl["doors"]:
		doors[[d["ca"], d["cb"]]] = true
		doors[[d["cb"], d["ca"]]] = true
	var runs := {}
	for c in InteriorGen._mask_cells(p):
		for d in InteriorGen.DIRS:
			var n: Vector2i = c + d
			var outside := not InteriorGen.inside(p, n)
			if not outside and (d.x < 0 or d.y < 0):
				continue
			var kind := _edge_kind(c, n, d, i, top, room_of, doors, outside)
			if kind == "":
				continue
			if kind in ["door", "entry", "rail", "lift"]:
				_edge_piece(kind, c, d, y0, h, inner, ext, solid, wall, cap)
				continue
			var axis := 0 if d.x != 0 else 1
			var line: int = (c.x + maxi(d.x, 0)) if axis == 0 else (c.y + maxi(d.y, 0))
			var key := [kind, axis, line, d if kind == "ext" else Vector2i.ZERO]
			if not runs.has(key):
				runs[key] = []
			runs[key].append(c.y if axis == 0 else c.x)
	for key in runs:
		var starts: Array = runs[key]
		starts.sort()
		var s: int = starts[0]
		var e: int = s + 1
		for k in range(1, starts.size() + 1):
			if k < starts.size() and starts[k] == e:
				e += 1
				continue
			var kind: String = key[0]
			var full := kind == "ext"
			var vis_h := h if full else minf(CUT_HEIGHT, h)
			var a: float = key[2] * InteriorGen.CELL
			var mid := (s + e) * 0.5 * InteriorGen.CELL
			var length_ := (e - s) * InteriorGen.CELL + InteriorGen.WALL
			var c2: Vector2 = p["origin"] + (Vector2(a, mid) if key[1] == 0 else Vector2(mid, a))
			var sz := Vector2(InteriorGen.WALL, length_) if key[1] == 0 else Vector2(length_, InteriorGen.WALL)
			var box := [Vector3(c2.x, y0 + vis_h / 2, c2.y), Vector3(sz.x, vis_h, sz.y), core_col if kind != "int" and kind != "ext" else wall]
			if full:
				ext[key[3]].append(box)
				_skin(ext[key[3]], c2, sz, key[3], y0, h, s, e, key[1])
			else:
				inner.append(box)
				inner.append([Vector3(c2.x, y0 + vis_h + 0.02, c2.y), Vector3(sz.x + 0.02, 0.04, sz.y + 0.02), cap])
			solid.append([Vector3(c2.x, y0 + h / 2, c2.y), Vector3(sz.x, h, sz.y)])
			if k < starts.size():
				s = starts[k]
				e = s + 1
	for key in diff:
		if key.begins_with("w%d:" % i):
			var w := _parse_key(key)
			inner.append_array(_rubble(key, w[1], w[2], y0))
	return {"inner": inner, "ext": ext, "solid": solid}


## The outside face of an exterior wall run in the facade color, with a
## window per cell, so floors below the player's read as the building.
func _skin(boxes: Array, c2: Vector2, sz: Vector2, out: Vector2i, y0: float, h: float, s: int, e: int, axis: int) -> void:
	var o := Vector2(out) * (InteriorGen.WALL * 0.5 + 0.02)
	var flat := Vector2(0.04, sz.y + 0.1) if axis == 0 else Vector2(sz.x + 0.1, 0.04)
	boxes.append([Vector3(c2.x + o.x, y0 + h / 2, c2.y + o.y), Vector3(flat.x, h, flat.y), _lin(spec.get("facade", "b8b0a2"))])
	if h < 2.6:
		return
	var glass := _lin("2d3a44")
	for j in range(s, e):
		var along := (j + 0.5) * InteriorGen.CELL
		var w2: Vector2 = plan["origin"] + (Vector2(c2.x - plan["origin"].x, along) if axis == 0 else Vector2(along, c2.y - plan["origin"].y)) + o * 1.6
		var span := Vector2(0.04, InteriorGen.CELL * 0.55) if axis == 0 else Vector2(InteriorGen.CELL * 0.55, 0.04)
		boxes.append([Vector3(w2.x, y0 + 1.7, w2.y), Vector3(span.x, 1.3, span.y), glass])


## What stands on the edge between cell c and n (one step d) on floor i:
## "" nothing, ext/int/core walls, a door frame, the street door, a rail or
## the elevator's doors.
func _edge_kind(c: Vector2i, n: Vector2i, d: Vector2i, i: int, top: int, room_of: PackedInt32Array, doors: Dictionary, outside: bool) -> String:
	var p := plan
	var ra := room_of[InteriorGen.idx(p, c)]
	if outside:
		var e: Dictionary = p["entrance"]
		if i == 0 and e.get("cell") == c and e.get("out") == d:
			return "entry"
		return "" if diff.has(wall_key(i, c, d)) else "ext"
	var rb := room_of[InteriorGen.idx(p, n)]
	if ra >= 0 and rb >= 0:
		if ra == rb:
			return ""
		if doors.has([c, n]):
			return "door"
		return "" if diff.has(wall_key(i, c, d)) else "int"
	var core: Dictionary = p["core"]
	if ra == InteriorGen.CORE and rb == InteriorGen.CORE:
		if c == _lift_cell() or n == _lift_cell():
			return "core"
		var ab := _ab(c)
		var nb := _ab(n)
		return "core" if ab.y == nb.y and ab.y < InteriorGen.RUN_CELLS else ""
	var k := c if ra == InteriorGen.CORE else n
	var o := n if ra == InteriorGen.CORE else c
	if k == _lift_cell():
		return "lift" if o == core["elevator_front"] else "core"
	var ab := _ab(k)
	if o != k - core["up"]:
		return "core"
	if ab.x == 0:
		return "" if i < top else "rail"
	return "" if i > 0 else "core"


## The elevator's cell, or one off the grid when there is none.
func _lift_cell() -> Vector2i:
	var core: Dictionary = plan["core"]
	return core["elevator"] if not core.is_empty() and core["elevator"] != null else Vector2i(-99, -99)


## A stair cell's (across, along) position in the core.
func _ab(c: Vector2i) -> Vector2i:
	var core: Dictionary = plan["core"]
	var rel: Vector2i = c - core["origin"]
	var r: Vector2i = core["right"]
	var u: Vector2i = core["up"]
	return Vector2i(rel.x * r.x + rel.y * r.y, rel.x * u.x + rel.y * u.y)


## Door frames, the street door, the stairwell rail and the elevator doors.
func _edge_piece(kind: String, c: Vector2i, d: Vector2i, y0: float, h: float, inner: Array, ext: Dictionary, solid: Array, wall: Color, cap: Color) -> void:
	var p := plan
	var mid := InteriorGen.edge_mid(p, c, d)
	var along := Vector2(absf(d.y), absf(d.x))
	var across := Vector2(absf(d.x), absf(d.y))
	var thick := across * InteriorGen.WALL
	var add := func(center: Vector2, span: Vector2, ylo: float, yhi: float, col: Color, vis_top: float, dst: Array) -> void:
		solid.append([Vector3(center.x, (ylo + yhi) / 2, center.y), Vector3(span.x, yhi - ylo, span.y)])
		if vis_top > ylo:
			dst.append([Vector3(center.x, (ylo + vis_top) / 2, center.y), Vector3(span.x, vis_top - ylo, span.y), col])
	match kind:
		"door", "entry":
			var dst: Array = ext[d] if kind == "entry" else inner
			var vis_top := y0 + (h if kind == "entry" else minf(CUT_HEIGHT, h))
			var jamb := (InteriorGen.CELL - DOOR_W + InteriorGen.WALL) * 0.5
			for sgn in [-1.0, 1.0]:
				add.call(mid + along * sgn * (DOOR_W + jamb) * 0.5, thick + along * jamb, y0, y0 + h, wall, vis_top, dst)
			add.call(mid, thick + along * DOOR_W, y0 + DOOR_H + 0.05, y0 + h, wall, y0 + h if kind == "entry" else 0.0, dst)
			if kind == "door":
				var sill := thick + along * DOOR_W
				inner.append([Vector3(mid.x, y0 + 0.01, mid.y), Vector3(sill.x, 0.02, sill.y), cap])
		"rail":
			add.call(mid, thick * 0.5 + along * (InteriorGen.CELL + InteriorGen.WALL), y0, y0 + RAIL_H, _lin(STAIR_COLOR), y0 + RAIL_H, inner)
		"lift":
			var leaf := minf(h, 2.4)
			add.call(mid, thick + along * (InteriorGen.CELL + InteriorGen.WALL), y0, y0 + h, _lin(CORE_COLOR), y0 + minf(CUT_HEIGHT * 2.0, h), inner)
			var panel := thick * 1.3 + along * 1.2
			inner.append([Vector3(mid.x, y0 + leaf / 2, mid.y), Vector3(panel.x, leaf, panel.y), _lin(LIFT_COLOR)])
			var seam := thick * 1.4 + along * 0.04
			inner.append([Vector3(mid.x, y0 + leaf / 2, mid.y), Vector3(seam.x, leaf, seam.y), cap])


## Flight A from the front-left up to the landing, flight B back to the
## front-right one floor up; visual steps, ramp collision.
func _build_stairs(i: int, parent: Node3D) -> void:
	var p := plan
	if p["core"].is_empty() or i >= floor_count() - 1:
		return
	var core: Dictionary = p["core"]
	var u := Vector2(core["up"])
	var r := Vector2(core["right"])
	var o: Vector2i = core["origin"]
	var y0: float = p["levels"][i]
	var y1: float = p["levels"][i + 1]
	var mid_y := (y0 + y1) * 0.5
	var run := InteriorGen.RUN_CELLS * InteriorGen.CELL
	var width := InteriorGen.CELL - InteriorGen.WALL
	var front := InteriorGen.center(p, o) - u * InteriorGen.CELL * 0.5
	var boxes := []
	var body := _body(parent, "StairCollision%d" % i)
	var col := _lin(STAIR_COLOR)
	for flight in 2:
		var x0: Vector2 = front + r * InteriorGen.CELL * flight
		var lo := y0 if flight == 0 else mid_y
		var hi := mid_y if flight == 0 else y1
		var dir := u if flight == 0 else -u
		var start: Vector2 = x0 if flight == 0 else x0 + u * run
		var steps := maxi(ceili((hi - lo) / 0.19), 2)
		for s in steps:
			var t0 := float(s) / steps
			var t1 := float(s + 1) / steps
			var c: Vector2 = start + dir * run * (t0 + t1) * 0.5
			var ytop := lo + (hi - lo) * t1
			var span := Vector2(absf(u.x) * run / steps + absf(r.x) * width, absf(u.y) * run / steps + absf(r.y) * width)
			boxes.append([Vector3(c.x, ytop - 0.12, c.y), Vector3(span.x, 0.24, span.y), col])
		var slope := atan2(hi - lo, run)
		var length := sqrt(run * run + (hi - lo) * (hi - lo)) + 0.1
		var centre: Vector2 = start + dir * run * 0.5
		var z := Vector3(dir.x * cos(slope), sin(slope), dir.y * cos(slope))
		var x := Vector3(dir.y, 0, -dir.x)
		var basis := Basis(x, z.cross(x), z)
		var n := basis.y
		_shape(body, Vector3(centre.x, (lo + hi) * 0.5, centre.y) - n * 0.1, Vector3(width, 0.2, length), basis)
	var landing := InteriorGen.center(p, o + core["up"] * InteriorGen.RUN_CELLS) + r * InteriorGen.CELL * 0.5
	var lsize := Vector2(absf(u.x) * InteriorGen.CELL + absf(r.x) * InteriorGen.CELL * 2, absf(u.y) * InteriorGen.CELL + absf(r.y) * InteriorGen.CELL * 2) - Vector2(InteriorGen.WALL, InteriorGen.WALL)
	boxes.append([Vector3(landing.x, mid_y - SLAB / 2, landing.y), Vector3(lsize.x, SLAB, lsize.y), col])
	_shape(body, Vector3(landing.x, mid_y - SLAB / 2, landing.y), Vector3(lsize.x, SLAB, lsize.y))
	Building.boxes_mesh(parent, "Steps", boxes)


## Greedy rectangles covering a set of cells (rows merged, then equal rows stacked).
static func _rects(cells: Dictionary) -> Array[Rect2i]:
	var rows := {}
	for c: Vector2i in cells:
		if not rows.has(c.y):
			rows[c.y] = []
		rows[c.y].append(c.x)
	var open := {}
	var out: Array[Rect2i] = []
	var ys := rows.keys()
	ys.sort()
	for y in ys:
		var xs: Array = rows[y]
		xs.sort()
		var spans := []
		var s: int = xs[0]
		var e: int = s + 1
		for k in range(1, xs.size() + 1):
			if k < xs.size() and xs[k] == e:
				e += 1
				continue
			spans.append(Vector2i(s, e))
			if k < xs.size():
				s = xs[k]
				e = s + 1
		var next := {}
		for sp in spans:
			if open.has(sp) and open[sp].end.y == y:
				var r: Rect2i = open[sp]
				r.size.y += 1
				next[sp] = r
			else:
				next[sp] = Rect2i(sp.x, y, sp.y - sp.x, 1)
		for sp in open:
			if not next.has(sp):
				out.append(open[sp])
		open = next
	for sp in open:
		out.append(open[sp])
	return out


## Walls along the footprint with a gap at the street door, and short returns
## closing the strip between the facade and the grid either side of it.
## Children of the exterior, so the camera's occluder pass hides the
## exterior when they stand between it and the player.
func _outer_walls(ext: Node3D) -> Node3D:
	var holder := Node3D.new()
	holder.name = "OuterWalls"
	ext.add_child(holder)
	holder.global_transform = global_transform
	var body := _body(holder, "Collision")
	body.add_to_group("nav_source")
	var e: Dictionary = plan["entrance"]
	var door := InteriorGen.edge_mid(plan, e["cell"], e["out"]) if not e.is_empty() else Vector2(INF, INF)
	var out := Vector2(e.get("out", Vector2i.ZERO))
	var height: float = plan["levels"][-1] + 0.5
	var gap_at := Vector2(INF, INF)
	var best := INF
	for k in ring.size():
		var q := Geometry2D.get_closest_point_to_segment(door, ring[k], ring[(k + 1) % ring.size()])
		if q.distance_to(door) < best:
			best = q.distance_to(door)
			gap_at = q
	var holes := _holes()
	var patches := []
	for k in ring.size():
		var a := ring[k]
		var b := ring[(k + 1) % ring.size()]
		var t := (b - a).normalized()
		var inward := Vector2(-t.y, t.x)
		if Geometry2D.is_point_in_polygon((a + b) * 0.5 + inward * 0.05, ring) == false:
			inward = -inward
		var pieces := [[a, b]]
		if Geometry2D.get_closest_point_to_segment(gap_at, a, b).distance_to(gap_at) < 0.01:
			var half := (DOOR_W + 0.2) * 0.5
			var g := (gap_at - a).dot(t)
			pieces = [[a, a + t * maxf(g - half, 0.0)], [a + t * minf(g + half, a.distance_to(b)), b]]
			var lc := gap_at + inward * 0.15
			_shape(body, Vector3(lc.x, (DOOR_H + 0.2 + height) * 0.5, lc.y), Vector3(DOOR_W + 0.3, height - DOOR_H - 0.2, 0.3), _yaw(t))
			_door_marker(holder, gap_at - inward * 0.03, t)
		var mine: Array = holes.get(k, [])
		for piece in pieces:
			var pa: Vector2 = piece[0]
			var pb: Vector2 = piece[1]
			if pa.distance_to(pb) < 0.05:
				continue
			_strip(body, a, t, inward, (pa - a).dot(t), (pb - a).dot(t), height, mine)
		for hole: Vector4 in mine:
			_hole_patch(patches, a + t * (hole.x + hole.y) * 0.5 - inward * 0.05, t, hole)
	if not patches.is_empty():
		var mi := Building.boxes_mesh(holder, "Breaches", patches)
		_exterior_meshes.append(mi)
	if e.is_empty():
		return holder
	var depth := best
	if depth > 0.1:
		var tangent := Vector2(absf(out.y), absf(out.x))
		for sgn in [-1.0, 1.0]:
			var c: Vector2 = door + tangent * sgn * (DOOR_W * 0.5 + InteriorGen.WALL) + out * depth * 0.5
			_shape(body, Vector3(c.x, 1.5, c.y), Vector3(maxf(absf(out.x) * depth, InteriorGen.WALL), 3.0, maxf(absf(out.y) * depth, InteriorGen.WALL)))
	return holder


## The street door drawn on the facade, so it reads from outside; the real
## door stands behind it, inside the facade line.
func _door_marker(holder: Node3D, at: Vector2, t: Vector2) -> void:
	for part in [[Vector3(DOOR_W + 0.3, DOOR_H + 0.15, 0.05), "d6cdbd"], [Vector3(DOOR_W, DOOR_H, 0.08), "3f7f86"]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		bm.material = WorldBuilder.mat(part[1], 0.6)
		mi.mesh = bm
		mi.transform = Transform3D(_yaw(t), Vector3(at.x, bm.size.y * 0.5, at.y))
		holder.add_child(mi)
		_exterior_meshes.append(mi)


func _yaw(t: Vector2) -> Basis:
	return Basis(Vector3.UP, -t.angle())


## A plain extruded shell for buildings without an exterior of their own:
## walls along the footprint with window bands per floor, and a roof.
func _plain_shell() -> Node3D:
	var shell := Node3D.new()
	shell.name = "Shell"
	shell.add_to_group("occluder")
	add_child(shell)
	var levels: PackedFloat32Array = spec["levels"]
	var top := levels[-1]
	var wall_col := _lin(spec.get("facade", "b8b0a2"))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in ring.size():
		var a := ring[k]
		var b := ring[(k + 1) % ring.size()]
		var t := (b - a).normalized()
		var m := (a + b) * 0.5
		var n := Vector2(t.y, -t.x)
		if Geometry2D.is_point_in_polygon(m + n * 0.1, ring):
			n = -n
		_quad(st, m, t, n, a.distance_to(b), 0.0, top + 0.6, wall_col)
		for f in range(1, levels.size() - 1):
			_quad(st, m + n * 0.02, t, n, a.distance_to(b) * 0.86, levels[f] + 0.9, levels[f] + 2.3, _lin("2d3a44"))
	var tris := Geometry2D.triangulate_polygon(ring)
	var roof_col := _lin("6e6c69")
	for k in range(0, tris.size(), 3):
		for j in [0, 2, 1]:
			var v := ring[tris[k + j]]
			st.set_color(roof_col)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(v.x, top + 0.2, v.y))
	st.set_material(load(Building.PALETTE_MAT))
	var mi := MeshInstance3D.new()
	mi.name = "ShellMesh"
	mi.mesh = st.commit()
	shell.add_child(mi)
	var roof := _body(shell, "Roof")
	for k in range(0, tris.size(), 3):
		var shape := CollisionShape3D.new()
		var poly := ConvexPolygonShape3D.new()
		var pts := PackedVector3Array()
		for j in 3:
			var v := ring[tris[k + j]]
			pts.append(Vector3(v.x, top + 0.2, v.y))
			pts.append(Vector3(v.x, top, v.y))
		poly.points = pts
		shape.shape = poly
		roof.add_child(shape)
	return shell


func _quad(st: SurfaceTool, m: Vector2, t: Vector2, n: Vector2, length_: float, y0: float, y1: float, col: Color) -> void:
	var a := m - t * length_ * 0.5
	var b := m + t * length_ * 0.5
	var verts := [Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y)]
	var normal := Vector3(n.x, 0, n.y)
	var order := [0, 1, 2, 0, 2, 3] if normal.dot((verts[1] - verts[0]).cross(verts[2] - verts[0])) < 0 else [0, 2, 1, 0, 3, 2]
	for k in order:
		st.set_color(col)
		st.set_normal(normal)
		st.add_vertex(verts[k])


# --- Breakable walls --------------------------------------------------------------

## A wall panel's id: floor, the inside cell, and the step across the edge
## (outward for facade edges, +x or +z between rooms).
static func wall_key(f: int, c: Vector2i, d: Vector2i) -> String:
	return "w%d:%d,%d:%d,%d" % [f, c.x, c.y, d.x, d.y]


static func _parse_key(key: String) -> Array:
	var parts := key.substr(1).split(":")
	var c := parts[1].split(",")
	var d := parts[2].split(",")
	return [int(parts[0]), Vector2i(int(c[0]), int(c[1])), Vector2i(int(d[0]), int(d[1]))]


## "ext" or "int" for an unbroken breakable edge, else "". Stair core walls,
## rails, door frames and the street door do not break.
func _wall_kind(f: int, c: Vector2i, d: Vector2i) -> String:
	var n := c + d
	if not InteriorGen.inside(plan, n):
		var e: Dictionary = plan["entrance"]
		if f == 0 and e.get("cell") == c and e.get("out") == d:
			return ""
		return "" if diff.has(wall_key(f, c, d)) else "ext"
	var fl: Dictionary = plan["floors"][f]
	var room_of: PackedInt32Array = fl["room_of"]
	var ra := room_of[InteriorGen.idx(plan, c)]
	var rb := room_of[InteriorGen.idx(plan, n)]
	if ra < 0 or rb < 0 or ra == rb:
		return ""
	for door in fl["doors"]:
		if (door["ca"] == c and door["cb"] == n) or (door["ca"] == n and door["cb"] == c):
			return ""
	return "" if diff.has(wall_key(f, c, d)) else "int"


func _material(kind: String) -> String:
	return spec.get("wall_material", "brick") if kind == "ext" else "drywall"


## A panel's box in this node's frame. A facade panel reaches out to the
## footprint, so whatever hits the outer wall in front of it hits it.
func _panel_box(f: int, c: Vector2i, d: Vector2i, kind: String) -> AABB:
	var mid := InteriorGen.edge_mid(plan, c, d)
	var along := Vector2(absf(d.y), absf(d.x))
	var dd := Vector2(d)
	var reach := InteriorGen.WALL * 0.5
	if kind == "ext":
		reach = _ring_gap(mid) + 0.35
	var p1 := mid - along * InteriorGen.CELL * 0.5 - dd * InteriorGen.WALL * 0.5
	var p2 := mid + along * InteriorGen.CELL * 0.5 + dd * reach
	var lo := p1.min(p2)
	var hi := p1.max(p2)
	var y0: float = 0.0 if f == 0 else plan["levels"][f]
	return AABB(Vector3(lo.x, y0, lo.y), Vector3(hi.x - lo.x, plan["levels"][f + 1] - y0, hi.y - lo.y))


func _ring_gap(at: Vector2) -> float:
	var best := INF
	for k in ring.size():
		best = minf(best, at.distance_to(Geometry2D.get_closest_point_to_segment(at, ring[k], ring[(k + 1) % ring.size()])))
	return best


## Where a panel's effects play: its middle at chest height, world space.
func _panel_at(f: int, c: Vector2i, d: Vector2i) -> Vector3:
	var mid := InteriorGen.edge_mid(plan, c, d)
	return to_global(Vector3(mid.x, plan["levels"][f] + 1.2, mid.y))


func _panel(f: int, c: Vector2i, d: Vector2i, kind: String, dist: float) -> Dictionary:
	return {"key": wall_key(f, c, d), "material": _material(kind), "at": _panel_at(f, c, d), "dist": dist}


func panels_near(at: Vector3, radius: float) -> Array:
	if plan.is_empty() or _distance(at) > radius:
		return []
	var l := to_local(at)
	var q: Vector2 = Vector2(l.x, l.z) - plan["origin"]
	var span := Vector2.ONE * (radius + 2.0)
	var lo := Vector2i(((q - span) / InteriorGen.CELL).floor())
	var hi := Vector2i(((q + span) / InteriorGen.CELL).floor())
	var out := []
	for f in floor_count():
		if l.y < plan["levels"][f] - radius or l.y > plan["levels"][f + 1] + radius:
			continue
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.y, hi.y + 1):
				var c := Vector2i(x, z)
				if not InteriorGen.inside(plan, c):
					continue
				for d in InteriorGen.DIRS:
					if InteriorGen.inside(plan, c + d) and (d.x < 0 or d.y < 0):
						continue
					var kind := _wall_kind(f, c, d)
					if kind == "":
						continue
					var box := _panel_box(f, c, d, kind)
					var dist := l.clamp(box.position, box.end).distance_to(l)
					if dist <= radius:
						out.append(_panel(f, c, d, kind, dist))
	return out


## Records the break and rebuilds the walls at the end of the frame. Returns
## the panels on the floor above that lost every support under them.
func break_panel(key: String) -> Array:
	diff[key] = {"broken": true}
	var w := _parse_key(key)
	if _dirty_floors.is_empty():
		_rebuild_walls.call_deferred()
	_dirty_floors[w[0]] = true
	_dirty_outer = _dirty_outer or not InteriorGen.inside(plan, w[1] + w[2])
	var lost := []
	var f: int = w[0] + 1
	if f >= floor_count():
		return lost
	var along := Vector2i(absi(w[2].y), absi(w[2].x))
	for s in [-1, 0, 1]:
		var c: Vector2i = w[1] + along * s
		var kind := _wall_kind(f, c, w[2]) if InteriorGen.inside(plan, c) else ""
		if kind == "":
			continue
		var held := false
		for t in [-1, 0, 1]:
			var below: Vector2i = c + along * t
			if InteriorGen.inside(plan, below) and _wall_kind(f - 1, below, w[2]) != "":
				held = true
		if not held:
			lost.append(_panel(f, c, w[2], kind, 0.0))
	return lost


## Rebuilds what broken panels changed: the ground floor's always-on
## collision, the outer walls, and the visuals and collision of built floors.
func _rebuild_walls() -> void:
	if _dirty_outer:
		for old in [_skel_outer, _outer]:
			if old == null:
				continue
			_exterior_meshes = _exterior_meshes.filter(func(g): return is_instance_valid(g) and not old.is_ancestor_of(g))
			var fresh := _outer_walls(_exterior)
			if old == _skel_outer:
				_skel_outer = fresh
			else:
				_outer = fresh
			old.free()
	for f in _dirty_floors:
		if f == 0 and spec.get("skeleton", true):
			var old := get_node_or_null("Collision0")
			if old:
				remove_child(old)
				old.free()
			_floor_collision(0, self, true)
		if loaded and f < _floors.size() and _floors[f]:
			_floors[f].free()
			_stairs[f].free()
			_build_floor(f)
	_dirty_floors.clear()
	_dirty_outer = false


## Broken facade panels as holes per footprint edge: k -> [Vector4(from, to,
## bottom, top)] along the edge from ring[k].
func _holes() -> Dictionary:
	var out := {}
	for key in diff:
		if not key.begins_with("w"):
			continue
		var w := _parse_key(key)
		if InteriorGen.inside(plan, w[1] + w[2]):
			continue
		var mid := InteriorGen.edge_mid(plan, w[1], w[2])
		var best := 0
		var best_d := INF
		for k in ring.size():
			var q := Geometry2D.get_closest_point_to_segment(mid, ring[k], ring[(k + 1) % ring.size()])
			if q.distance_to(mid) < best_d:
				best_d = q.distance_to(mid)
				best = k
		var a := ring[best]
		var t := (ring[(best + 1) % ring.size()] - a).normalized()
		var g := (mid - a).dot(t)
		var f: int = w[0]
		if not out.has(best):
			out[best] = []
		out[best].append(Vector4(g - InteriorGen.CELL * 0.5, g + InteriorGen.CELL * 0.5, 0.0 if f == 0 else plan["levels"][f], plan["levels"][f + 1]))
	return out


## Outer wall boxes along edge k between `from` and `to` (meters from `a`
## along `t`), full height except where holes cut through.
func _strip(body: StaticBody3D, a: Vector2, t: Vector2, inward: Vector2, from: float, to: float, height: float, holes: Array) -> void:
	var cuts := [from, to]
	for h: Vector4 in holes:
		for v in [h.x, h.y]:
			if v > from and v < to:
				cuts.append(v)
	cuts.sort()
	for i in cuts.size() - 1:
		var u0: float = cuts[i]
		var u1: float = cuts[i + 1]
		if u1 - u0 < 0.02:
			continue
		var open := []
		for h: Vector4 in holes:
			if h.x <= u0 + 0.001 and h.y >= u1 - 0.001:
				open.append(Vector2(h.z, h.w))
		open.sort_custom(func(p, q): return p.x < q.x)
		var y := 0.0
		var spans := []
		for o: Vector2 in open:
			if o.x > y:
				spans.append(Vector2(y, o.x))
			y = maxf(y, o.y)
		if y < height:
			spans.append(Vector2(y, height))
		var grow0 := 0.15 if is_equal_approx(u0, from) else 0.0
		var grow1 := 0.15 if is_equal_approx(u1, to) else 0.0
		var mid := a + t * ((u0 - grow0 + u1 + grow1) * 0.5) + inward * 0.15
		for sp: Vector2 in spans:
			if sp.y - sp.x > 0.05:
				_shape(body, Vector3(mid.x, (sp.x + sp.y) * 0.5, mid.y), Vector3(u1 - u0 + grow0 + grow1, sp.y - sp.x, 0.3), _yaw(t))


## A dark opening on the outside face with ragged facade-colored edges, so a
## breach reads on the exterior the player sees from the street. Boxes are
## axis-aligned in this frame, which fits rectangular footprints.
func _hole_patch(boxes: Array, at: Vector2, t: Vector2, hole: Vector4) -> void:
	var w := hole.y - hole.x - 0.1
	var h := minf(hole.w, hole.z + 3.2) - hole.z - 0.1
	var along := Vector2(absf(t.x), absf(t.y))
	var across := Vector2(absf(t.y), absf(t.x))
	var span := along * w + across * 0.08
	boxes.append([Vector3(at.x, hole.z + h * 0.5 + 0.05, at.y), Vector3(span.x, h, span.y), _lin("1c1a18")])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3(at.x, hole.z, at.y))
	var rim := _lin(spec.get("facade", "b8b0a2"))
	for i in 7:
		var u := rng.randf_range(-0.5, 0.5) * w
		var y := hole.z + h + 0.05
		if i % 3 != 0:
			u = (w * 0.5 - 0.08) * (1.0 if i % 3 == 1 else -1.0)
			y = hole.z + rng.randf_range(0.3, h)
		var c := at + t * u - across * 0.03
		var s := rng.randf_range(0.18, 0.4)
		var sz := along * s + across * 0.12
		boxes.append([Vector3(c.x, y, c.y), Vector3(sz.x, s, sz.y), rim])


## Chunks on the floor either side of a broken panel.
func _rubble(key: String, c: Vector2i, d: Vector2i, y0: float) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var outside := not InteriorGen.inside(plan, c + d)
	var col := _lin(spec.get("facade", "b8b0a2") if outside else WALL_COLOR).darkened(0.15)
	var mid := InteriorGen.edge_mid(plan, c, d)
	var along := Vector2(absf(d.y), absf(d.x))
	var out := []
	for i in 6:
		var p := mid + along * rng.randf_range(-0.6, 0.6) + Vector2(d) * rng.randf_range(0.15, 0.6) * (1.0 if i % 2 == 0 else -1.0)
		var size := Vector3(rng.randf_range(0.15, 0.35), rng.randf_range(0.08, 0.2), rng.randf_range(0.15, 0.35))
		out.append([Vector3(p.x, y0 + size.y * 0.5, p.y), size, col])
	return out
