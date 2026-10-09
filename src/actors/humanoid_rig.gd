class_name HumanoidRig
extends Node3D

signal footstep(strength: float)
## Jointed character built from part meshes and animated procedurally.
## Each joint is a pivot Node3D; limbs hang along -Y and swing around X.
## Gait phase advances with distance travelled, so feet never skate.

const PARTS_PATH := "res://assets/generated/character_parts.glb"

## Joint positions relative to the parent joint.
const LAYOUT := {
	"hips": ["", Vector3(0, 0.95, 0)],
	"torso": ["hips", Vector3(0, 0.08, 0)],
	"head": ["torso", Vector3(0, 0.54, 0)],
	"upper_arm_l": ["torso", Vector3(-0.23, 0.47, 0)],
	"upper_arm_r": ["torso", Vector3(0.23, 0.47, 0)],
	"lower_arm_l": ["upper_arm_l", Vector3(0, -0.30, 0)],
	"lower_arm_r": ["upper_arm_r", Vector3(0, -0.30, 0)],
	"upper_leg_l": ["hips", Vector3(-0.11, -0.02, 0)],
	"upper_leg_r": ["hips", Vector3(0.11, -0.02, 0)],
	"lower_leg_l": ["upper_leg_l", Vector3(0, -0.44, 0)],
	"lower_leg_r": ["upper_leg_r", Vector3(0, -0.44, 0)],
}

## Fallback primitive per joint: [size, center offset, palette slot].
const PRIMS := {
	"hips": [Vector3(0.34, 0.18, 0.22), Vector3(0, 0, 0), "pants"],
	"torso": [Vector3(0.42, 0.5, 0.25), Vector3(0, 0.27, 0), "shirt"],
	"head": [Vector3(0.24, 0.27, 0.25), Vector3(0, 0.14, 0), "skin"],
	"upper_arm_l": [Vector3(0.12, 0.3, 0.12), Vector3(0, -0.14, 0), "shirt"],
	"upper_arm_r": [Vector3(0.12, 0.3, 0.12), Vector3(0, -0.14, 0), "shirt"],
	"lower_arm_l": [Vector3(0.1, 0.3, 0.1), Vector3(0, -0.15, 0), "skin"],
	"lower_arm_r": [Vector3(0.1, 0.3, 0.1), Vector3(0, -0.15, 0), "skin"],
	"upper_leg_l": [Vector3(0.15, 0.44, 0.16), Vector3(0, -0.22, 0), "pants"],
	"upper_leg_r": [Vector3(0.15, 0.44, 0.16), Vector3(0, -0.22, 0), "pants"],
	"lower_leg_l": [Vector3(0.13, 0.46, 0.14), Vector3(0, -0.24, 0), "pants"],
	"lower_leg_r": [Vector3(0.13, 0.46, 0.14), Vector3(0, -0.24, 0), "pants"],
}

const PART_NAMES := {
	"hips": "Hips", "torso": "Torso", "head": "Head",
	"upper_arm_l": "UpperArm_L", "upper_arm_r": "UpperArm_R",
	"lower_arm_l": "LowerArm_L", "lower_arm_r": "LowerArm_R",
	"upper_leg_l": "UpperLeg_L", "upper_leg_r": "UpperLeg_R",
	"lower_leg_l": "LowerLeg_L", "lower_leg_r": "LowerLeg_R",
}

const MATERIAL_SLOTS := {"Skin": "skin", "Shirt": "shirt", "Pants": "pants", "Shoes": "shoes", "Hair": "hair"}

var joints := {}
var gun: Node3D
var _phase := 0.0
var _lean := Vector2.ZERO
var _flinch := 0.0
var _death := 0.0
var _rest_y := {}


## Joint layout measured by the asset pipeline, keyed like LAYOUT.
static func _layout() -> Dictionary:
	var joints: Dictionary = AssetMeta.get_asset("character_parts").get("joints", {})
	if joints.is_empty():
		return LAYOUT
	var by_part := {}
	for key in PART_NAMES:
		by_part[PART_NAMES[key]] = key
	var out := {}
	for key in LAYOUT:
		var j: Dictionary = joints[PART_NAMES[key]]
		out[key] = [by_part.get(j["parent"], ""), AssetMeta.vec(j["offset"])]
	return out


func build(palette: Dictionary) -> void:
	var layout := _layout()
	var parts: Node = null
	if ResourceLoader.exists(PARTS_PATH):
		parts = (load(PARTS_PATH) as PackedScene).instantiate()
	for key in layout:
		var j := Node3D.new()
		j.name = key
		joints[key] = j
		var parent_key: String = layout[key][0]
		(self if parent_key == "" else joints[parent_key]).add_child(j)
		j.position = layout[key][1]
		_rest_y[key] = j.position.y
		var part: Node3D = parts.find_child(PART_NAMES[key], true, false) if parts else null
		if part:
			var dup := part.duplicate() as Node3D
			dup.transform = Transform3D.IDENTITY
			j.add_child(dup)
			_recolor(dup, palette)
		else:
			j.add_child(_prim(PRIMS[key], palette))
	if parts:
		parts.free()
	gun = _make_gun()
	joints["lower_arm_r"].add_child(gun)
	gun.position = Vector3(0, -0.3, -0.04)
	gun.visible = false


func _prim(spec: Array, palette: Dictionary) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = spec[0]
	m.mesh = box
	m.position = spec[1]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = palette[spec[2]]
	mat.roughness = 0.8
	m.material_override = mat
	return m


func _recolor(node: Node, palette: Dictionary) -> void:
	for mi in node.find_children("*", "MeshInstance3D", true, false) + ([node] if node is MeshInstance3D else []):
		var mesh: Mesh = mi.mesh
		for s in mesh.get_surface_count():
			var src := mesh.surface_get_material(s)
			var slot: String = MATERIAL_SLOTS.get(src.resource_name if src else "", "")
			if slot != "" and palette.has(slot):
				var mat := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				mat.albedo_color = palette[slot]
				mi.set_surface_override_material(s, mat)


func _make_gun() -> Node3D:
	var path := "res://assets/generated/pistol.glb"
	if ResourceLoader.exists(path):
		var g: Node3D = (load(path) as PackedScene).instantiate()
		g.rotation_degrees = Vector3(-90, 0, 0)
		return g
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.05, 0.22, 0.12)
	m.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.12, 0.13)
	mat.metallic = 0.6
	m.material_override = mat
	return m


## speed: horizontal speed m/s. accel: local-space acceleration (x right, y forward).
func animate(delta: float, speed: float, accel: Vector2, aiming: bool, armed: bool, seated: bool) -> void:
	if _death > 0.0:
		_animate_death(delta)
		return
	var stride := 1.1 + speed * 0.16
	var prev_half := int(_phase / PI)
	_phase = fmod(_phase + speed * delta / stride * TAU, TAU)
	if speed > 0.5 and not seated and int(_phase / PI) != prev_half:
		footstep.emit(clampf(speed / 7.0, 0.2, 1.0))
	var amt := clampf(speed / 5.0, 0.0, 1.4)
	var s := sin(_phase)
	var c := cos(_phase)
	_lean = _lean.lerp(accel * 0.012, clampf(delta * 8.0, 0, 1))
	_flinch = move_toward(_flinch, 0.0, delta * 4.0)

	var hip_swing := 0.55 * amt
	_rot("upper_leg_l", s * hip_swing)
	_rot("upper_leg_r", -s * hip_swing)
	_rot("lower_leg_l", -maxf(0.0, -c) * 1.1 * amt - 0.05)
	_rot("lower_leg_r", -maxf(0.0, c) * 1.1 * amt - 0.05)
	joints["hips"].position.y = _rest_y["hips"] - absf(c) * 0.05 * amt + 0.02 * amt
	joints["torso"].rotation.x = -0.12 * amt - _lean.y - _flinch * 0.5
	joints["torso"].rotation.z = _lean.x * 0.5
	joints["torso"].rotation.y = s * 0.12 * amt
	joints["head"].rotation.x = 0.1 * amt + _flinch * 0.3

	position.y = lerpf(position.y, -0.47 if seated else 0.0, clampf(delta * 10.0, 0, 1))
	if seated:
		_rot("upper_leg_l", 1.5)
		_rot("upper_leg_r", 1.5)
		_rot("lower_leg_l", -1.4)
		_rot("lower_leg_r", -1.4)
	if aiming and armed:
		_rot("upper_arm_r", 1.5)
		_rot("lower_arm_r", 0.0)
		joints["upper_arm_r"].rotation.y = 0.0
		_rot("upper_arm_l", 1.3)
		_rot("lower_arm_l", 0.35)
		joints["upper_arm_l"].rotation.y = -0.45
		joints["torso"].rotation.y = 0.0
	else:
		var arm := 0.5 * amt
		_rot("upper_arm_l", -s * arm)
		_rot("upper_arm_r", s * arm)
		_rot("lower_arm_l", 0.25 + 0.6 * amt)
		_rot("lower_arm_r", 0.25 + 0.6 * amt)
		joints["upper_arm_l"].rotation.y = 0.0
	gun.visible = armed


func _rot(key: String, x: float) -> void:
	joints[key].rotation.x = x


func flinch() -> void:
	_flinch = 1.0


func die() -> void:
	_death = 0.001


func revive() -> void:
	_death = 0.0
	rotation = Vector3.ZERO
	position = Vector3.ZERO


func _animate_death(delta: float) -> void:
	_death = minf(_death + delta * 2.2, 1.0)
	var t := ease(_death, 0.4)
	rotation.x = -PI / 2 * t
	position.y = 0.15 * t
	position.z = 0.9 * t
	for k in ["upper_arm_l", "upper_arm_r"]:
		joints[k].rotation.x = lerpf(joints[k].rotation.x, 2.6, delta * 3.0)
