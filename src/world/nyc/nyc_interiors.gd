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


## Creates the generated building for a tower body NycFacade built.
## `skeleton` buildings plan at build time and collide (outer walls, ground
## floor) from the start, so the navmesh bakes through their street door.
func add(content: Node3D, tower: Dictionary, body: StaticBody3D, door: Variant, skeleton := false) -> InteriorBuilding:
	var ring: PackedVector2Array = tower["footprint"]
	if absf(NycFacade.area(ring)) < MIN_AREA:
		return null
	var spec := Interiors.nyc_spec(tower, NycLevel.CURB)
	spec["exterior"] = body
	spec["skeleton"] = skeleton
	if door != null:
		spec["entrance"] = door
	var bld := InteriorBuilding.create(spec)
	content.add_child(bld)
	var shape: CollisionShape3D = body.get_node("Collision")
	shape.disabled = skeleton
	rows.append({"bld": bld, "shape": shape, "door": spec["entrance"], "skeleton": skeleton})
	return bld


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


## The generated building standing in for a tower, or null.
func building(tower_id: String) -> InteriorBuilding:
	for row in rows:
		if row["bld"].spec["id"] == tower_id:
			return row["bld"]
	return null
