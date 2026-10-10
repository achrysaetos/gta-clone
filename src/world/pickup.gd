class_name Pickup
extends Node3D
## An item lying in the world. Owned items can be bought from an available
## vendor of the owning faction, or stolen, which is a crime others may see.

@export var persist_id := ""
@export var item_id := "soda"
@export var owner_faction := ""

var taken := false
var interact_radius := 1.6
var _visual: Node3D
var _ring: MeshInstance3D
var _t := 0.0


func _ready() -> void:
	add_to_group("interactable")
	var d := Items.def(item_id)
	var path := "res://assets/generated/%s.glb" % d["mesh"]
	if ResourceLoader.exists(path):
		_visual = (load(path) as PackedScene).instantiate()
	else:
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.2, 0.28, 0.2)
		m.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = d["color"]
		m.material_override = mat
		_visual = m
	_visual.scale = Vector3.ONE * 1.8
	add_child(_visual)
	_ring = _make_ring(d["color"])
	add_child(_ring)
	_t = fmod(float(hash(persist_id)) * 0.001, TAU)
	if persist_id != "":
		Game.register(self)


## A soft glowing disc under the item so small pickups read from the camera.
func _make_ring(color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.28
	cyl.bottom_radius = 0.28
	cyl.height = 0.01
	cyl.radial_segments = 24
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.lightened(0.4), 0.55)
	cyl.material = mat
	m.mesh = cyl
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position.y = -0.04
	return m


func _process(delta: float) -> void:
	_t += delta
	_visual.rotation.y = _t * 0.8
	_visual.position.y = 0.06 + sin(_t * 2.4) * 0.04
	var near: bool = Game.player != null and Game.player.global_position.distance_to(global_position) < 3.0
	_ring.scale = _ring.scale.lerp(Vector3.ONE * (1.4 if near else 1.0), delta * 6.0)


func interact_position() -> Vector3:
	return global_position


func vendor() -> Humanoid:
	for v in get_tree().get_nodes_in_group("vendor"):
		if v.faction == owner_faction and not v.dead and v.get_node("Brain").state == NpcBrain.State.ROUTINE \
				and v.global_position.distance_to(global_position) < 14.0:
			return v
	return null


func interact_options(actor: Humanoid) -> Array:
	if taken:
		return []
	var label := Items.display_name(item_id)
	if Items.def(item_id).get("till", false) and owner_faction != "":
		label += " ($%d)" % Game.world.economy.balance(owner_faction)
	if owner_faction == "":
		return [{"action": "interact", "label": "Take " + label}]
	var opts := []
	var price: int = Items.def(item_id)["price"]
	var v := vendor()
	if v and not Game.world.factions.is_hostile(owner_faction, actor.persist_id):
		opts.append({"action": "interact", "label": "Buy %s  $%d" % [label, price], "enabled": actor.money >= price, "reason": "not enough cash"})
	opts.append({"action": "interact_alt", "label": "Steal " + label, "crime": true})
	return opts


func interact(actor: Humanoid, action: String) -> void:
	for opt in interact_options(actor):
		if opt["action"] != action or not opt.get("enabled", true):
			continue
		if opt.get("crime", false):
			Game.world.law.commit(actor, "theft", global_position, owner_faction)
		elif owner_faction != "":
			actor.money -= Items.def(item_id)["price"]
			Game.world.economy.deposit(owner_faction, Items.def(item_id)["price"])
			Sfx.play("cash", global_position)
		take(actor)
		return


func take(actor: Humanoid) -> void:
	if Items.def(item_id).get("till", false) and owner_faction != "":
		actor.money += Game.world.economy.take_all(owner_faction)
	else:
		actor.add_item(item_id)
	Sfx.play("pickup", global_position)
	if actor == Game.player:
		Events.toast.emit("+ " + Items.display_name(item_id))
	_set_taken(true)


func _set_taken(v: bool) -> void:
	taken = v
	visible = not v
	set_process(not v)


func save_state() -> Dictionary:
	return {"taken": taken}


func load_state(d: Dictionary) -> void:
	_set_taken(d["taken"])
