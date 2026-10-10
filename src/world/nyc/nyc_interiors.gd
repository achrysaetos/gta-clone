class_name NycInteriors
extends Node
## Makes every imported tower enterable through Interiors.nyc_spec. A tower
## keeps its facade collider until its generated building loads, whose outer
## walls (with the street door) then stand in for it.
##
## Buildings sleep until the player walks up to one's door: an
## InteriorBuilding builds every floor's walls at once within its
## NEAR_RADIUS, which a sidewalk always is, so letting each tower stream in on
## approach cost 0.3 s per tall tower passed (measured) and 40 thousand
## nodes. One building loads at a time, never from a vehicle.

## Below this footprint area (m2) a building is a shed or a kiosk counter.
const MIN_AREA := 24.0
const CHECK_EVERY := 0.2
## A building wakes when the player on foot comes this close to its door.
const DOOR_WAKE := 5.0

## Rows: {"bld": InteriorBuilding, "shape": CollisionShape3D, "door": Vector2, "skeleton": bool}.
var rows := []
var _awake := []
var _check := 0.0


## Creates the generated building for a tower body NycFacade built; attach()
## puts it in the world. `skeleton` buildings plan at build time and collide
## (outer walls, ground floor) from the start, so the navmesh bakes through
## their street door.
func add(tower: Dictionary, body: StaticBody3D, door: Variant, skeleton := false) -> InteriorBuilding:
	var ring: PackedVector2Array = tower["footprint"]
	if absf(NycFacade.area(ring)) < MIN_AREA:
		return null
	var spec := Interiors.nyc_spec(tower, NycLevel.CURB)
	spec["exterior"] = body
	spec["skeleton"] = skeleton
	if door != null:
		spec["entrance"] = door
	var bld := InteriorBuilding.create(spec)
	var shape: CollisionShape3D = body.get_node("Collision")
	shape.disabled = skeleton
	rows.append({"bld": bld, "shape": shape, "door": spec["entrance"], "skeleton": skeleton})
	return bld


## Plans the skeleton buildings on worker threads, then adds every building
## under `content`. A skeleton otherwise plans on the main thread as it
## enters the tree, which made those buildings most of the level's build.
func attach(content: Node3D) -> void:
	var skeletons := rows.filter(func(r): return r["skeleton"]).map(func(r): return r["bld"])
	var plans := []
	plans.resize(skeletons.size())
	var task := WorkerThreadPool.add_group_task(func(i: int): plans[i] = _plan(skeletons[i]), skeletons.size())
	WorkerThreadPool.wait_for_group_task_completion(task)
	for i in skeletons.size():
		skeletons[i].plan = plans[i]
	for row in rows:
		content.add_child(row["bld"])


## The plan InteriorBuilding would make for itself, from its spec and the
## frame create() gave it (it is not in the tree yet).
static func _plan(bld: InteriorBuilding) -> Dictionary:
	var e: Vector2 = bld.spec["entrance"]
	var l := bld.transform.affine_inverse() * Vector3(e.x, bld.position.y, e.y)
	return InteriorGen.plan(bld.ring, bld.spec["levels"], bld.spec["use"], bld.spec.get("seed", hash(bld.spec["id"])), Vector2(l.x, l.z))


func _ready() -> void:
	process_physics_priority = -20
	for row in rows:
		_sleep(row, true)


func _physics_process(delta: float) -> void:
	var p: Node3D = Game.player
	if p == null:
		return
	_check -= delta
	if _check <= 0.0:
		_check = CHECK_EVERY
		var at := Vector2(p.global_position.x, p.global_position.z)
		var on_foot: bool = p is Humanoid and p.vehicle == null
		var next: Dictionary = {}
		var best := DOOR_WAKE
		_awake = []
		for row in rows:
			var bld: InteriorBuilding = row["bld"]
			if bld.loaded:
				_awake.append(row)
			elif on_foot and at.distance_to(row["door"]) < best:
				best = at.distance_to(row["door"])
				next = row
		if not next.is_empty() and _awake.all(func(r): return r["bld"].loaded):
			_awake.append(next)
		for row in rows:
			_sleep(row, not _awake.has(row))
	for row in _awake:
		if not row["skeleton"]:
			row["shape"].disabled = row["bld"].loaded


func _sleep(row: Dictionary, asleep: bool) -> void:
	if row.get("asleep") == asleep:
		return
	row["asleep"] = asleep
	var bld: InteriorBuilding = row["bld"]
	bld.set_physics_process(not asleep)
	bld.set_process(not asleep)


## Ground-floor room types residents live and work in, by preference.
const ROOMS := {"home": ["bedroom", "living"], "work": ["office", "open_office"]}


## A ground-floor point in a room of the kind's type (else any room off the
## lobby) of a planned building.
static func room(bld: InteriorBuilding, kind: String) -> Vector3:
	var rooms: Array = bld.plan["floors"][0]["rooms"]
	var pick := rooms.filter(func(r): return r["type"] in ROOMS[kind])
	if pick.is_empty():
		pick = rooms.filter(func(r): return r["id"] != 0)
	if pick.is_empty():
		pick = rooms
	return bld.room_point(0, pick[0]["id"])


## The generated building standing in for a tower, or null.
func building(tower_id: String) -> InteriorBuilding:
	for row in rows:
		if row["bld"].spec["id"] == tower_id:
			return row["bld"]
	return null
