class_name PanelWalls
extends Node3D
## The breakable walls of a hand-built shell as panel rows, in the shell's
## frame. Each side keeps one MeshInstance3D (the Building cutaway hides it
## by reference); breaking a panel rebuilds that side's mesh without it,
## with rubble at its foot, and frees its collision shape.

@export var persist_id := ""
var owner_faction := ""
## key -> hit points left, damaged panels only.
var panel_hp := {}
## key -> true
var broken := {}
## key -> {material, center, size, side, boxes: [[center, size, color]]}
var panels := {}
## side -> {mesh: MeshInstance3D, boxes: static boxes}
var sides := {}
var _shapes := {}
var _body: WallBody


func _init() -> void:
	name = "PanelWalls"
	_body = WallBody.new(self)
	_body.name = "Collision"
	add_child(_body)


func _ready() -> void:
	add_to_group("wall_set")
	if persist_id != "":
		Game.register(self)
	Destruction.ensure()


func add_side(side: String, mesh: MeshInstance3D, static_boxes: Array) -> void:
	sides[side] = {"mesh": mesh, "boxes": static_boxes}


## A panel: its collision box and the boxes that draw it.
func add_panel(key: String, side: String, material: String, center: Vector3, size: Vector3, boxes: Array) -> void:
	panels[key] = {"material": material, "center": center, "size": size, "side": side, "boxes": boxes}
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = center
	_body.add_child(shape)
	_shapes[key] = shape


## Builds every side's mesh; call once all panels are added.
func build() -> void:
	for side in sides:
		_draw(side)


func _draw(side: String) -> void:
	var boxes: Array = sides[side]["boxes"].duplicate()
	for key in panels:
		var p: Dictionary = panels[key]
		if p["side"] != side:
			continue
		if broken.has(key):
			boxes.append_array(_rubble(key, p))
		else:
			boxes.append_array(p["boxes"])
	var tmp := Building.boxes_mesh(self, "tmp", boxes)
	sides[side]["mesh"].mesh = tmp.mesh
	tmp.free()


## A few chunks on the floor either side of a broken panel; glass and
## upper panels leave none.
func _rubble(key: String, p: Dictionary) -> Array:
	if p["material"] == "glass" or p["center"].y - p["size"].y / 2 > 0.5:
		return []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var col: Color = Destruction.MATERIALS[p["material"]]["color"].srgb_to_linear().darkened(0.15)
	var s: Vector3 = p["size"]
	var along := Vector3(1, 0, 0) if s.x > s.z else Vector3(0, 0, 1)
	var across := Vector3(0, 0, 1) if s.x > s.z else Vector3(1, 0, 0)
	var out := []
	for i in 6:
		var c: Vector3 = p["center"] * Vector3(1, 0, 1) + along * rng.randf_range(-0.45, 0.45) * maxf(s.x, s.z) \
			+ across * rng.randf_range(0.15, 0.7) * (1.0 if i % 2 == 0 else -1.0)
		var size := Vector3(rng.randf_range(0.15, 0.35), rng.randf_range(0.08, 0.2), rng.randf_range(0.15, 0.35))
		out.append([c + Vector3.UP * size.y / 2, size, col])
	return out


func panels_near(at: Vector3, radius: float) -> Array:
	var l := to_local(at)
	var out := []
	for key in panels:
		if broken.has(key):
			continue
		var p: Dictionary = panels[key]
		var half: Vector3 = p["size"] / 2
		var q := l.clamp(p["center"] - half, p["center"] + half)
		var d := q.distance_to(l)
		if d <= radius:
			out.append({"key": key, "material": p["material"], "at": to_global(p["center"]), "dist": d})
	return out


func break_panel(key: String) -> Array:
	_apply(key)
	_draw(panels[key]["side"])
	return []


func _apply(key: String) -> void:
	broken[key] = true
	if _shapes.has(key):
		_body.remove_child(_shapes[key])
		_shapes[key].queue_free()
		_shapes.erase(key)


func save_state() -> Dictionary:
	return {"broken": broken.keys()}


func load_state(d: Dictionary) -> void:
	var redraw := {}
	var des := Destruction.ensure()
	for key in d.get("broken", []):
		if panels.has(key) and not broken.has(key):
			_apply(key)
			redraw[panels[key]["side"]] = true
			if des:
				des.queue_nav(to_global(panels[key]["center"]))
	for side in redraw:
		_draw(side)
