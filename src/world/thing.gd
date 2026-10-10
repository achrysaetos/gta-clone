class_name Thing
extends Node3D
## The visible body of a store object: one of Ontology.MESHES as a kit model or
## a plain block, plus a floating label. Manifest places and labels it; a Thing
## has no will and holds no state the store does not.

## Ontology.MESHES look -> kit model. Looks without one are a plain block.
const MODELS := {
	&"stand": "res://assets/generated/counter.glb",
	&"box": "res://assets/generated/crates.glb",
	&"bottle": "res://assets/generated/soda_can.glb",
	&"bag": "res://assets/generated/chips_bag.glb",
	&"food": "res://assets/generated/chips_bag.glb",
	&"flower": "res://assets/generated/planter.glb",
	&"coin": "res://assets/generated/cash_bundle.glb",
	&"misc": "res://assets/generated/watch_box.glb",
	&"tool": "res://assets/generated/bat.glb",
}
## Look -> [block size, color] for looks with no kit model.
const BLOCKS := {
	&"sheet": [Vector3(0.3, 0.01, 0.4), Color("f2efe6")],
	&"door_note": [Vector3(0.22, 0.01, 0.3), Color("f7e8c8")],
	&"sign": [Vector3(0.9, 0.6, 0.05), Color("e9d7a0")],
	&"flag": [Vector3(0.8, 0.5, 0.02), Color("c2463a")],
	&"instrument": [Vector3(0.3, 0.9, 0.12), Color("8a5a3a")],
	&"device": [Vector3(0.2, 0.05, 0.3), Color("2e3440")],
	&"crowd_marker": [Vector3(0.6, 0.02, 0.6), Color("e8b83a")],
}

var eid := -1
var look: StringName
var _label: Label3D


func setup(p_eid: int, p_look: StringName) -> void:
	eid = p_eid
	look = p_look
	name = "Thing_%d" % eid
	add_child(_body_for(look))
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 36
	_label.outline_size = 10
	_label.pixel_size = 0.012
	_label.position = Vector3(0, 1.6 if look in [&"stand", &"sign", &"box"] else 0.8, 0)
	add_child(_label)


func label() -> String:
	return _label.text


func set_label(text: String) -> void:
	_label.text = text


static func _body_for(p_look: StringName) -> Node3D:
	if MODELS.has(p_look):
		return (load(MODELS[p_look]) as PackedScene).instantiate()
	var spec: Array = BLOCKS.get(p_look, [Vector3(0.3, 0.3, 0.3), Color("9aa38f")])
	var box := BoxMesh.new()
	box.size = spec[0]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = spec[1]
	box.material = mat
	var m := MeshInstance3D.new()
	m.mesh = box
	m.position.y = spec[0].y / 2.0
	return m
