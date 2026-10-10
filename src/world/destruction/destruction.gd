class_name Destruction
extends Node
## Turns blasts, rams, hammer blows, bullets and fire into broken wall
## panels. Wall owners (group "wall_set": InteriorBuilding, PanelWalls,
## Door) answer panels_near(at, radius), break_panel(key), owner_faction
## and panel_hp; everything else lives here. One per world, attached by the
## first wall owner. See docs/tracks/destruction.md.

## hp, then the share of each damage kind the material takes.
const MATERIALS := {
	"glass": {"hp": 10.0, "bullet": 1.0, "melee": 1.0, "vehicle": 1.0, "explosion": 1.0, "fire": 1.0, "color": Color("bcd6e0"), "sound": "glass"},
	"drywall": {"hp": 60.0, "bullet": 0.25, "melee": 1.0, "vehicle": 1.0, "explosion": 1.0, "fire": 0.5, "color": Color("e6e0d4"), "sound": "crash"},
	"brick": {"hp": 300.0, "bullet": 0.0, "melee": 0.35, "vehicle": 0.25, "explosion": 1.0, "fire": 0.05, "color": Color("8c4a38"), "sound": "crash"},
	"concrete": {"hp": 500.0, "bullet": 0.0, "melee": 0.0, "vehicle": 0.0, "explosion": 1.0, "fire": 0.0, "color": Color("a8a49c"), "sound": "crash"},
	"door": {"hp": 80.0, "bullet": 0.15, "melee": 1.0, "vehicle": 1.0, "explosion": 1.0, "fire": 0.5, "color": Color("3f7f86"), "sound": "crash"},
}
const BLAST_RADIUS := 7.0
const BLAST_DAMAGE := 900.0
## Damage per m/s of a car's speed into a wall, to panels this close to its bumper.
const RAM_PER_MS := 8.0
const RAM_REACH := 1.4
const SLEDGE_DAMAGE := 40.0
const SLEDGE_REACH := 1.6
## A bullet strikes the panel nearest its hit point within this distance.
const SHOT_REACH := 0.35
const FIRE_REACH := 2.0
const FIRE_RATE := 6.0
const FIRE_TICK := 0.5
const MAX_DEBRIS := 40
const DEBRIS_PER_PANEL := 5

static var _instance: Destruction


## Where a panel broke and whose it was: what Law reads from prop_broken.
class Mark extends Node3D:
	var owner_faction := ""

## Navmesh bakes in flight.
var nav_pending := 0
## Main-thread cost of the last navmesh source parse.
var last_parse_ms := 0.0
## Panels broken this world, for tests and the report.
var broken_count := 0
var debris: Array[RigidBody3D] = []
var _next_debris := 0
## [position, physics frame] of breaks whose navmesh is stale.
var _dirty: Array = []
var _baking := {}
var _fire_t := 0.0
var _mark: Mark
var focus: BreachFocus


## The world's destruction system, made on first use.
static func ensure() -> Destruction:
	if is_instance_valid(_instance) and not _instance.is_queued_for_deletion() and _instance.world == Game.world:
		return _instance
	if Game.world == null:
		return null
	_instance = Destruction.new()
	_instance.name = "Destruction"
	_instance.world = Game.world
	Game.world.add_child.call_deferred(_instance)
	return _instance


var world: Node


func _ready() -> void:
	Events.exploded.connect(_on_exploded)
	_mark = Mark.new()
	_mark.name = "BreachMark"
	add_child(_mark)
	focus = BreachFocus.new()
	focus.name = "BreachFocus"
	add_child(focus)


func _on_exploded(_vehicle: Node, at: Vector3, cause: Node) -> void:
	blast(at, cause)


## Every panel within BLAST_RADIUS of `at` takes falloff damage.
func blast(at: Vector3, cause: Node) -> void:
	for owner_ in get_tree().get_nodes_in_group("wall_set"):
		for p in owner_.panels_near(at, BLAST_RADIUS):
			var dir: Vector3 = p["at"] - at
			damage(owner_, p, BLAST_DAMAGE * (1.0 - p["dist"] / BLAST_RADIUS), "explosion", cause, dir.normalized())


## A car hit a wall body of `owner_` moving at `velocity`. Returns whether
## anything broke.
func ram(owner_: Node, car: Node3D, velocity: Vector3) -> bool:
	var flat := Vector3(velocity.x, 0, velocity.z)
	if flat.length() < 1.0:
		return false
	var bumper := car.global_position + flat.normalized() * 2.3 + Vector3.UP * 0.8
	var any := false
	for p in owner_.panels_near(bumper, RAM_REACH):
		any = damage(owner_, p, flat.length() * RAM_PER_MS, "vehicle", car.get("driver"), flat.normalized()) or any
	return any


## A bullet hit a wall body of `owner_` at `at`.
func shot(owner_: Node, at: Vector3, amount: float, cause: Node, dir: Vector3) -> void:
	var best: Dictionary = {}
	for p in owner_.panels_near(at, SHOT_REACH):
		if best.is_empty() or p["dist"] < best["dist"]:
			best = p
	if not best.is_empty():
		damage(owner_, best, amount, "bullet", cause, dir)


## One sledgehammer blow on whatever wall or door `actor` faces.
func sledge(actor: Humanoid) -> bool:
	var hit := facing(actor)
	if hit.is_empty():
		return false
	actor.attacked.emit("melee")
	Sfx.play("impact", hit["at"], 0.0, 0.6)
	Fx.impact(hit["at"], -actor.forward(), "stone")
	return damage(hit["owner"], hit, SLEDGE_DAMAGE, "melee", actor, actor.forward())


## The breakable panel straight in front of `actor` within SLEDGE_REACH:
## {owner, key, material, at, dist}, or {}.
func facing(actor: Humanoid) -> Dictionary:
	var from := actor.global_position + Vector3.UP * 1.1
	var q := PhysicsRayQueryParameters3D.create(from, from + actor.forward() * SLEDGE_REACH, Layers.WORLD, [actor.get_rid()])
	var hit := actor.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return {}
	var owner_: Node = null
	if hit.collider is WallBody:
		owner_ = hit.collider.walls
	elif hit.collider.get_parent() is Door:
		owner_ = hit.collider.get_parent()
	if owner_ == null:
		return {}
	var best: Dictionary = {}
	for p in owner_.panels_near(hit.position, SHOT_REACH):
		if best.is_empty() or p["dist"] < best["dist"]:
			best = p
	if best.is_empty():
		return {}
	best["owner"] = owner_
	best["at"] = hit.position
	return best


## Applies `amount` of `kind` to panel `p` of `owner_`. Returns whether it broke.
func damage(owner_: Node, p: Dictionary, amount: float, kind: String, cause: Node, dir: Vector3) -> bool:
	var m: Dictionary = MATERIALS[p["material"]]
	var dealt: float = amount * m[kind]
	if dealt <= 0.0:
		return false
	var key: String = p["key"]
	var hp: float = owner_.panel_hp.get(key, m["hp"]) - dealt
	if hp > 0.0:
		owner_.panel_hp[key] = hp
		return false
	owner_.panel_hp.erase(key)
	_break(owner_, p, cause, dir)
	return true


func _break(owner_: Node, p: Dictionary, cause: Node, dir: Vector3) -> void:
	var lost: Array = owner_.break_panel(p["key"])
	broken_count += 1
	var m: Dictionary = MATERIALS[p["material"]]
	var at: Vector3 = p["at"]
	Sfx.play(m["sound"], at, 4.0 if m["sound"] == "glass" else 2.0, 0.7)
	if p["material"] == "glass":
		Fx.burst(at, dir, Color(0.85, 0.95, 1.0), 30, 4.0, 0.06, 0.9)
	else:
		Fx.dust(at, m["color"])
		throw_debris(at, dir, m["color"], DEBRIS_PER_PANEL)
	Events.noise.emit(at, 24.0, m["sound"], cause)
	_mark.global_position = at
	_mark.owner_faction = owner_.owner_faction
	Events.prop_broken.emit(_mark, cause)
	queue_nav(at)
	for q in lost:
		_break(owner_, q, cause, Vector3.DOWN)


## Chunks thrown from `at` along `dir`, reusing the oldest past MAX_DEBRIS.
func throw_debris(at: Vector3, dir: Vector3, color: Color, n: int) -> void:
	for i in n:
		var body: RigidBody3D
		if debris.size() < MAX_DEBRIS:
			body = _debris_body()
			debris.append(body)
		else:
			body = debris[_next_debris]
			_next_debris = (_next_debris + 1) % MAX_DEBRIS
		var mi: MeshInstance3D = body.get_child(1)
		(mi.mesh as BoxMesh).material = WorldBuilder.mat(color.to_html(false), 0.95)
		body.global_position = at + Vector3(randf_range(-0.5, 0.5), randf_range(-0.6, 0.6), randf_range(-0.5, 0.5))
		body.rotation = Vector3(randf() * TAU, randf() * TAU, 0)
		body.sleeping = false
		body.linear_velocity = (dir + Vector3(randf_range(-0.5, 0.5), randf_range(0.2, 0.8), randf_range(-0.5, 0.5))) * randf_range(2.0, 5.0)
		body.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))


func _debris_body() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = Layers.WORLD
	body.mass = 8.0
	var size := Vector3(randf_range(0.18, 0.4), randf_range(0.1, 0.25), randf_range(0.15, 0.35))
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	body.add_child(mi)
	add_child(body)
	return body


# --- Fire -------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_fire_t += delta
	if _fire_t >= FIRE_TICK:
		var dt := _fire_t
		_fire_t = 0.0
		for n in get_tree().get_nodes_in_group("flammable"):
			if n.burning:
				_scorch(n.global_position + Vector3.UP * 0.6, dt, n)
	_rebake()


func _scorch(at: Vector3, dt: float, source: Node) -> void:
	for owner_ in get_tree().get_nodes_in_group("wall_set"):
		for p in owner_.panels_near(at, FIRE_REACH):
			damage(owner_, p, FIRE_RATE * dt, "fire", null, (p["at"] - source.global_position).normalized())


# --- Navigation -------------------------------------------------------------------

## The navmesh around `at` is stale; the regions holding it rebake in the background.
func queue_nav(at: Vector3) -> void:
	_dirty.append([at, Engine.get_physics_frames()])


func _regions() -> Array:
	var out := []
	var nav: NavigationRegion3D = world.nav
	if nav.navigation_mesh and nav.navigation_mesh.get_polygon_count() > 0:
		out.append(nav)
	for n in nav.get_parent().get_children():
		if n is NavigationRegion3D and n != nav and n.navigation_mesh:
			out.append(n)
	return out


func _rebake() -> void:
	if _dirty.is_empty() or world == null:
		return
	var todo := []
	var keep := []
	var now := Engine.get_physics_frames()
	for e in _dirty:
		var at: Vector3 = e[0]
		# Walls rebuild at the end of the frame they broke in; parse after that.
		if e[1] >= now:
			keep.append(e)
			continue
		for r in _regions():
			if r.navigation_mesh.filter_baking_aabb.grow(1.0).has_point(Vector3(at.x, 0.0, at.z)):
				if _baking.has(r.get_instance_id()):
					keep.append(e)
				elif not r in todo:
					todo.append(r)
	_dirty = keep
	if todo.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(world.nav.navigation_mesh, source, world.nav)
	last_parse_ms = (Time.get_ticks_usec() - t0) / 1000.0
	for r: NavigationRegion3D in todo:
		var nm: NavigationMesh = r.navigation_mesh.duplicate()
		_baking[r.get_instance_id()] = true
		nav_pending += 1
		NavigationServer3D.bake_from_source_geometry_data_async(nm, source, Destruction._baked.bind(get_instance_id(), r.get_instance_id(), nm))


## Bake callbacks hold ids, not nodes: a world torn down mid-bake (a load)
## leaves the callback nothing to touch.
static func _baked(me: int, region: int, nm: NavigationMesh) -> void:
	var d := instance_from_id(me) as Destruction
	if d:
		d._landed.call_deferred(region, nm)


func _landed(region: int, nm: NavigationMesh) -> void:
	nav_pending -= 1
	var r := instance_from_id(region) as NavigationRegion3D
	_baking.erase(region)
	if r:
		r.navigation_mesh = nm
