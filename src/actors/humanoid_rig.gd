class_name HumanoidRig
extends Node3D
## Skinned Quaternius character driven by an AnimationTree.
## The body only says how fast it moves and which pose it holds; the tree picks
## and blends clips. Everyone shares two meshes and two materials, and differs
## only in instance uniforms, so a person costs one draw call per pass.

signal footstep(strength: float)

const DIR := "res://assets/third_party/quaternius_characters/"
const SHADER := preload("res://assets/characters/character.gdshader")

## Full-body states of the "state" transition node, and the clip each one plays.
## "move" is the speed-blended locomotion below.
const STATES := {"move": "", "seated": "Sitting_Idle", "driving": "Driving", "dead": "Death01"}
## Car.seat_transform() is higher than the driving clip's seated pelvis expects;
## this drop keeps the head under the sedan roof (characters_driving_close shot).
const STATE_DROP := {"driving": 0.38}

## Locomotion layers, slowest first: clip, and the body speed band (m/s) over
## which it fades in over the previous layer. Clip ground speeds come from AssetMeta.
const GAITS := [
	{"name": "idle", "clip": "Idle", "band": Vector2.ZERO},
	{"name": "walk", "clip": "Walk", "band": Vector2(0.15, 0.6)},
	{"name": "run", "clip": "Jog_Fwd", "band": Vector2(2.6, 3.4)},
	{"name": "sprint", "clip": "Sprint", "band": Vector2(5.6, 6.6)},
]
## Foot-locked playback rate is speed / clip speed, limited so a gait never looks frantic or frozen.
const RATE_LIMITS := Vector2(0.5, 2.2)
const XFADE := 0.25
## Bones from which the aim pose and hit reaction take over; legs keep walking.
const UPPER_BODY_ROOT := "spine_02"
## The tree advances only when the body ticks it, so people inside buildings cost
## nothing. Other people advance every NEAR_STRIDE physics ticks (30 Hz), and
## beyond FAR_DISTANCE from the player (about the screen edge at default zoom)
## every FAR_STRIDE ticks, with the summed time.
const NEAR_STRIDE := 2
const FAR_STRIDE := 4
const FAR_DISTANCE := 24.0
const SCALE_PARAMS: Array[StringName] = [&"", &"parameters/walk/scale", &"parameters/run/scale", &"parameters/sprint/scale"]
const MIX_PARAMS: Array[StringName] = [&"", &"parameters/walk_mix/blend_amount", &"parameters/run_mix/blend_amount", &"parameters/sprint_mix/blend_amount"]
## Parameters snap to this step so a steady walk writes nothing to the tree.
const PARAM_STEP := 0.02

## Seeded wardrobe. Index into these with a hash of the palette so a person
## looks the same after a reload without saving anything.
const LOOKS := {
	"male": {"hair": [0, 1, 1, 2], "beard": [false, false, true]},
	"female": {"hair": [1, 2, 3, 4], "beard": [false]},
}
const SLEEVES := [1.0, 0.3, 0.3, 1.0, 0.05]
const LEGS := [1.0, 1.0, 1.0, 0.55]

static var _materials := {}
static var _tree: AnimationNodeBlendTree

var gun: Node3D
var body := "male"
var mesh: MeshInstance3D
var tree: AnimationTree
var _phase := 0.0
var _pending := 0.0
var _tick := 0
## The state last requested of the "state" transition; the tree reaches it on its next advance.
var _state := ""
## Per GAITS row: the clip's AssetMeta entry (length, ground speed).
var _clips: Array[Dictionary] = []
var _params := {}


static func look_for(palette: Dictionary) -> Dictionary:
	var keys := palette.keys()
	keys.sort()
	var seed_text := ""
	for k in keys:
		seed_text += "%s=%s;" % [k, palette[k].to_html() if palette[k] is Color else str(palette[k])]
	var h := seed_text.hash()
	var b: String = palette.get("body", "female" if (h >> 3) % 2 == 1 else "male")
	var choices: Dictionary = LOOKS[b]
	return {
		"body": b,
		"hair": palette.get("hair_style", choices["hair"][(h >> 5) % choices["hair"].size()]),
		"beard": choices["beard"][(h >> 9) % choices["beard"].size()],
		"sleeve": SLEEVES[(h >> 13) % SLEEVES.size()],
		"legs": LEGS[(h >> 17) % LEGS.size()],
	}


func build(palette: Dictionary) -> void:
	var look := look_for(palette)
	body = look["body"]
	var clips: Dictionary = AssetMeta.get_asset("character")[body]["clips"]
	for g in GAITS:
		_clips.append(clips[g["clip"]])
	var model: Node3D = (load(DIR + "character_%s.glb" % body) as PackedScene).instantiate()
	# The clips walk toward glTF +Z; bodies face -Z.
	model.rotation.y = PI
	add_child(model)
	mesh = model.find_child("Body", true, false)
	mesh.material_override = _material(body)
	for slot in ["skin", "shirt", "pants", "shoes", "hair"]:
		if palette.has(slot):
			mesh.set_instance_shader_parameter(slot + "_color", palette[slot])
	mesh.set_instance_shader_parameter("style", Vector4(look["hair"], look["sleeve"], look["legs"], 1.0 if look["beard"] else 0.0))

	var player: AnimationPlayer = model.find_child("AnimationPlayer", false, false)
	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	model.add_child(tree)
	tree.root_node = NodePath("..")
	tree.add_animation_library("", player.get_animation_library(""))
	player.free()
	tree.tree_root = _tree_root(model.find_child("Skeleton3D", true, false))
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.active = true
	# Spread the reduced-rate advances of a crowd over different ticks.
	_tick = get_instance_id() % FAR_STRIDE

	var skeleton: Skeleton3D = model.find_child("Skeleton3D", true, false)
	var hand := BoneAttachment3D.new()
	hand.bone_name = "hand_r"
	skeleton.add_child(hand)
	gun = _make_gun()
	hand.add_child(gun)
	gun.visible = false


static func _material(b: String) -> ShaderMaterial:
	if not _materials.has(b):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("detail", load(DIR + "character_%s_character_%s_detail.png" % [b, b]))
		var meta: Dictionary = AssetMeta.get_asset("character")[b]
		m.set_shader_parameter("waist", meta["waist"])
		m.set_shader_parameter("collar", meta["collar"])
		_materials[b] = m
	return _materials[b]


## One blend tree shared by every character (both bodies have the same bones);
## parameters live on each AnimationTree.
static func _tree_root(skeleton: Skeleton3D) -> AnimationNodeBlendTree:
	if _tree:
		return _tree
	var upper: Array[NodePath] = []
	var root_bone := skeleton.find_bone(UPPER_BODY_ROOT)
	for i in skeleton.get_bone_count():
		var b := i
		while b != -1 and b != root_bone:
			b = skeleton.get_bone_parent(b)
		if b == root_bone:
			upper.append(NodePath("Armature/Skeleton3D:" + skeleton.get_bone_name(i)))

	var bt := AnimationNodeBlendTree.new()
	var x := 0.0
	var prev := ""
	for g in GAITS:
		var clip := AnimationNodeAnimation.new()
		clip.animation = g["clip"]
		bt.add_node(g["name"] + "_clip", clip, Vector2(x, 0))
		var rate := AnimationNodeTimeScale.new()
		bt.add_node(g["name"], rate, Vector2(x + 200, 0))
		bt.connect_node(g["name"], 0, g["name"] + "_clip")
		if prev != "":
			var mix := AnimationNodeBlend2.new()
			bt.add_node(g["name"] + "_mix", mix, Vector2(x + 400, 0))
			bt.connect_node(g["name"] + "_mix", 0, prev)
			bt.connect_node(g["name"] + "_mix", 1, g["name"])
			prev = g["name"] + "_mix"
		else:
			prev = g["name"]
		x += 600

	var aim_clip := AnimationNodeAnimation.new()
	aim_clip.animation = "Pistol_Aim_Neutral"
	bt.add_node("aim_clip", aim_clip)
	var aim := AnimationNodeBlend2.new()
	_filter(aim, upper)
	bt.add_node("aim", aim)
	bt.connect_node("aim", 0, prev)
	bt.connect_node("aim", 1, "aim_clip")

	var state := AnimationNodeTransition.new()
	state.xfade_time = XFADE
	bt.add_node("state", state)
	var i := 0
	for s in STATES:
		state.add_input(s)
		if s == "move":
			bt.connect_node("state", i, "aim")
		else:
			var clip := AnimationNodeAnimation.new()
			clip.animation = STATES[s]
			bt.add_node(s + "_clip", clip)
			bt.connect_node("state", i, s + "_clip")
		i += 1

	var hit_clip := AnimationNodeAnimation.new()
	hit_clip.animation = "Hit_Chest"
	bt.add_node("hit_clip", hit_clip)
	var hit := AnimationNodeOneShot.new()
	hit.fadein_time = 0.05
	hit.fadeout_time = 0.15
	_filter(hit, upper)
	bt.add_node("hit", hit)
	bt.connect_node("hit", 0, "state")
	bt.connect_node("hit", 1, "hit_clip")
	bt.connect_node("output", 0, "hit")
	_tree = bt
	return bt


static func _filter(node: AnimationNode, paths: Array[NodePath]) -> void:
	node.filter_enabled = true
	for p in paths:
		node.set_filter_path(p, true)


func _make_gun() -> Node3D:
	var g: Node3D = (load("res://assets/generated/pistol.glb") as PackedScene).instantiate()
	g.rotation_degrees = Vector3(0, 180, -90)
	g.position = Vector3(0.02, 0.09, 0.03)
	return g


## Gait weights for a body speed, slowest first; they sum to 1.
static func gait_weights(speed: float) -> Array[float]:
	var w: Array[float] = []
	var remaining := 1.0
	for i in range(GAITS.size() - 1, -1, -1):
		var band: Vector2 = GAITS[i]["band"]
		var f := 1.0 if i == 0 else clampf(inverse_lerp(band.x, band.y, speed), 0.0, 1.0)
		w.push_front(remaining * f)
		remaining *= 1.0 - f
	return w


## speed: horizontal speed m/s. pose: a key of STATES other than "dead".
func animate(delta: float, speed: float, aiming: bool, armed: bool, pose := "move") -> void:
	if _state != "dead":
		_request(pose)
	position.y = -STATE_DROP.get(pose, 0.0)
	var w := gait_weights(speed if pose == "move" else 0.0)
	var below := w[0]
	for i in range(1, GAITS.size()):
		var rate := clampf(speed / _clips[i]["speed"], RATE_LIMITS.x, RATE_LIMITS.y) if speed > 0.05 else 1.0
		_set_param(SCALE_PARAMS[i], snappedf(rate, PARAM_STEP))
		# Blend2 chains: layer i covers everything below it by w[i] / (w[0] + .. + w[i]).
		below += w[i]
		_set_param(MIX_PARAMS[i], snappedf(w[i] / below if below > 0.0 else 0.0, PARAM_STEP))
	_set_param(&"parameters/aim/blend_amount", 1.0 if aiming and armed and pose == "move" else 0.0)
	gun.visible = armed
	_step_feet(delta, speed, w, pose)
	_pending += delta
	_tick += 1
	var focus: Node3D = Game.player
	var stride := 1
	if focus != null and focus != get_parent():
		stride = FAR_STRIDE if global_position.distance_squared_to(focus.global_position) > FAR_DISTANCE * FAR_DISTANCE else NEAR_STRIDE
	if _tick % stride == 0:
		tree.advance(_pending)
		_pending = 0.0


## Tree parameters are written only on change; most ticks change none.
func _set_param(path: StringName, value: float) -> void:
	if _params.get(path, -1.0) != value:
		_params[path] = value
		tree.set(path, value)



func _step_feet(delta: float, speed: float, w: Array[float], pose: String) -> void:
	if pose != "move" or speed < 0.5:
		# The push-off when setting out is the first footfall.
		_phase = 0.49
		return
	var top := 1
	for i in range(1, GAITS.size()):
		if w[i] > w[top]:
			top = i
	var clip: Dictionary = _clips[top]
	var rate := clampf(speed / clip["speed"], RATE_LIMITS.x, RATE_LIMITS.y)
	var prev_half := int(_phase * 2.0)
	_phase = fmod(_phase + delta * rate / clip["length"], 1.0)
	if int(_phase * 2.0) != prev_half:
		footstep.emit(clampf(speed / 7.0, 0.2, 1.0))


func _request(s: String) -> void:
	if _state != s:
		_state = s
		tree.set(&"parameters/state/transition_request", s)


## The full-body state the tree is in: a key of STATES.
func state_name() -> String:
	return tree.get("parameters/state/current_state")


## What the person is visibly doing: a STATES key, or the dominant gait while moving.
func state() -> String:
	var s := state_name()
	if s != "move":
		return s
	var best := 0
	var acc := 1.0
	var w: Array[float] = []
	for i in range(GAITS.size() - 1, 0, -1):
		var a: float = tree.get("parameters/%s_mix/blend_amount" % GAITS[i]["name"])
		w.push_front(acc * a)
		acc *= 1.0 - a
	w.push_front(acc)
	for i in w.size():
		if w[i] > w[best]:
			best = i
	return GAITS[best]["name"]


func flinch() -> void:
	tree.set("parameters/hit/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func die() -> void:
	_request("dead")


func revive() -> void:
	_request("move")
