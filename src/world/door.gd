class_name Door
extends Node3D
## Hinged door, hinge at the origin, leaf along +X, outside toward -Z (the
## asset convention). A faction-owned door refuses entry to actors that faction
## is hostile to. It can be locked from the inside (key_side), and it is
## wedged while a blocking prop rests in the doorway (Verbs.wedge). It is
## one breakable panel (Destruction): broken, the leaf is gone for good.

const PATH := "res://assets/generated/door.glb"
## Positive yaw swings the leaf outward (toward -Z).
const OPEN_ANGLE := 1.75

@export var persist_id := ""
@export var owner_faction := ""
@export var width := 1.2
@export var height := 2.3

var is_open := false
var locked := false
var interact_radius := 1.8
var broken := false
var panel_hp := {}
var _leaf: AnimatableBody3D
var _shape: CollisionShape3D
var _angle := 0.0


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("door")
	add_to_group("wall_set")
	_leaf = AnimatableBody3D.new()
	_leaf.collision_layer = Layers.WORLD
	_leaf.sync_to_physics = false
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, height, 0.08)
	_shape.shape = box
	_shape.position = Vector3(width / 2, height / 2, 0)
	_leaf.add_child(_shape)
	if ResourceLoader.exists(PATH):
		var visual: Node3D = (load(PATH) as PackedScene).instantiate()
		for body in visual.find_children("*", "StaticBody3D", true, false):
			body.free()
		_leaf.add_child(visual)
	else:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = box.size
		m.mesh = bm
		m.position = _shape.position
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("3f7f86")
		m.material_override = mat
		_leaf.add_child(m)
	add_child(_leaf)
	if persist_id != "":
		Game.register(self)
	Destruction.ensure()
	_apply_broken()


var _auto_close := 0.0


func _physics_process(delta: float) -> void:
	_auto_close -= delta
	for h in get_tree().get_nodes_in_group("npc"):
		if not h.dead and h.global_position.distance_to(interact_position()) < 1.6:
			if not is_open and not wedged() and (not locked or h.faction == owner_faction):
				set_open(true)
				_auto_close = 2.5
			elif _auto_close > 0.0:
				_auto_close = 2.5
	if _auto_close < 0.0 and _auto_close > -delta * 1.5 and is_open:
		if _doorway_clear():
			set_open(false)
		else:
			_auto_close = 1.0
	_angle = move_toward(_angle, OPEN_ANGLE if is_open else 0.0, delta * 6.0)
	_leaf.rotation.y = _angle
	# An open leaf stands across the approach and is not in the navmesh,
	# so it only blocks while shut.
	_shape.disabled = broken or absf(_angle) > 0.2


## Hostility bars entry only. Anyone inside can always let themselves out.
func _doorway_clear() -> bool:
	for h in get_tree().get_nodes_in_group("humanoid"):
		if not h.dead and h.vehicle == null and h.global_position.distance_to(interact_position()) < 1.2:
			return false
	return true


func locked_for(actor: Humanoid) -> bool:
	var outside := to_local(actor.global_position).z < 0.0
	return outside and owner_faction != "" and not is_open and Game.world.factions.is_hostile(owner_faction, actor.persist_id)


func interact_position() -> Vector3:
	return global_transform * Vector3(width / 2, 0, 0)


func verb_props(actor: Humanoid) -> Dictionary:
	if broken:
		return {}
	var key_side := to_local(actor.global_position).z >= 0.0
	return {"door": true, "name": "door", "open": is_open, "lockable": true, "locked": locked, "key_side": key_side,
		"unlocked": not locked_for(actor) and not locked, "unwedged": not wedged()}


## True while a blocking prop rests in the doorway, uncarried and whole.
func wedged() -> bool:
	for p in get_tree().get_nodes_in_group("door_block"):
		if not p.broken and p.carrier == null and p.global_position.distance_to(interact_position()) < Verbs.WEDGE_REACH:
			return true
	return false


func set_open(v: bool) -> void:
	is_open = v


## Hostile owners shut and lock the door when nobody is standing in it.
func lock_against(actor: Humanoid) -> void:
	if is_open and actor.global_position.distance_to(interact_position()) > 2.0:
		set_open(false)


func panels_near(at: Vector3, radius: float) -> Array:
	if broken:
		return []
	var c := global_transform * Vector3(width / 2, height / 2, 0)
	var d := maxf(c.distance_to(at) - width / 2, 0.0)
	return [{"key": "door", "material": "door", "at": c, "dist": d}] if d <= radius else []


func break_panel(_key: String) -> Array:
	broken = true
	_apply_broken()
	return []


func _apply_broken() -> void:
	if _leaf:
		_leaf.visible = not broken
		_shape.disabled = broken or absf(_angle) > 0.2


func save_state() -> Dictionary:
	return {"open": is_open, "locked": locked, "broken": broken}


func load_state(d: Dictionary) -> void:
	is_open = d["open"]
	locked = d.get("locked", false)
	broken = d.get("broken", false)
	_angle = OPEN_ANGLE if is_open else 0.0
	_apply_broken()
