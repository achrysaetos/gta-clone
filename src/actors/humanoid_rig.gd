class_name HumanoidRig
extends Node3D
## Skinned Quaternius character driven by an AnimationTree.
## The body only says how fast it moves and which pose it holds; the tree picks
## and blends clips. Everyone of a sex shares one skeleton scene, three body
## meshes (builds) and one material, and differs only in instance uniforms, so
## a person costs one draw call per pass.

signal footstep(strength: float)

const DIR := "res://assets/third_party/quaternius_characters/"
const SHADER := preload("res://assets/characters/character.gdshader")

## Full-body states of the "state" transition node, and the clip each one plays.
## "move" is the speed-blended locomotion below.
const STATES := {"move": "", "seated": "Sitting_Idle", "driving": "Driving", "dead": "Death01"}
## Upper-body poses held over locomotion, so a detained person can be led away.
## armed: the weapon stays in hand. The library has no reload clip; the gun points
## down while the magazine changes (Pistol_Idle holds it as high as the aim).
const OVERLAYS := {
	"surrender": {"clip": "Surrender"},
	"cuffed": {"clip": "Cuffed"},
	"reload": {"clip": "Pistol_Aim_Down", "armed": true},
}
## Car.seat_transform() is higher than the driving clip's seated pelvis expects;
## this drop keeps the head under the sedan roof (characters_driving_close shot).
const STATE_DROP := {"driving": 0.38}

## Locomotion layers, slowest first: clip, and the body speed band (m/s) over
## which it fades in over the previous layer. Clip ground speeds and footfalls come from AssetMeta.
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
## Shoulder height the aim pitch is measured from.
const SHOULDER_HEIGHT := 1.4
## Swing clips and their playback rate, sped up to fit each weapon's interval.
## Fists alternate the two punches.
const SWINGS := {"Punch_Jab": 1.8, "Punch_Cross": 1.8, "Sword_Attack": 2.2}
const PUNCHES := ["Punch_Jab", "Punch_Cross"]
## What each weapon (Items.WEAPONS) looks like in hand. grip: where the right hand
## closes, as a fraction of the mesh's length from its rear end (-1: the mesh origin
## is the grip). carry: aim pitch blend (-1 down .. 1 up) the arms hold while not
## aiming, a two-handed hold taken from the two-handed aim clips. swing: its melee clip.
const HOLDS := {
	"pistol": {"grip": -1.0},
	"shotgun": {"grip": 0.32, "carry": -0.6},
	"smg": {"grip": 0.45, "carry": -0.6},
	"bat": {"grip": 0.1, "carry": 1.0, "swing": "Sword_Attack"},
}
## The weapon mesh relative to the hand bone: barrel (mesh -Z) along the fingers (bone +Y), top toward bone +Z.
const HAND_GRIP := {"rotation": Vector3(90, 0, 0), "position": Vector3(0.02, 0.09, 0.03)}
## A blow tips the trunk toward where it travels: peak angle (rad), rise and total time (s).
const LEAN := {"angle": 0.4, "rise": 0.07, "time": 0.45, "bone": "spine_01"}
## A shot rocks the chest back, which lifts the arms and the muzzle with it.
const RECOIL := {"angle": 0.2, "rise": 0.03, "time": 0.2, "bone": "spine_03"}
## Standing still, the feet step around once the body has turned `start` degrees
## away from them, at `rate` degrees/s with the legs walking at `speed` m/s, until
## within `stop` degrees.
const TURN := {"start": 60.0, "stop": 8.0, "rate": 300.0, "speed": 0.9}
## The tree advances only when the body ticks it, so people inside buildings cost
## nothing. Other people advance every NEAR_STRIDE physics ticks (30 Hz), and
## beyond FAR_DISTANCE from the player (about the screen edge at default zoom)
## every FAR_STRIDE ticks, with the summed time.
const NEAR_STRIDE := 2
const FAR_STRIDE := 4
const FAR_DISTANCE := 24.0
const SCALE_PARAMS: Array[StringName] = [&"", &"parameters/walk/scale", &"parameters/run/scale", &"parameters/sprint/scale"]
const MIX_PARAMS: Array[StringName] = [&"", &"parameters/walk_mix/blend_amount", &"parameters/run_mix/blend_amount", &"parameters/sprint_mix/blend_amount"]
const SEEK_PARAMS: Array[StringName] = [&"", &"parameters/walk_seek/seek_request", &"parameters/run_seek/seek_request", &"parameters/sprint_seek/seek_request"]
const POSITION_PARAMS: Array[StringName] = [&"", &"parameters/walk_clip/current_position", &"parameters/run_clip/current_position", &"parameters/sprint_clip/current_position"]
## Parameters snap to this step so a steady walk writes nothing to the tree.
const PARAM_STEP := 0.02

## Body builds; repeats weight the hash, so most residents are regular.
const BUILDS := ["regular", "regular", "regular", "heavy", "heavy", "athletic"]
const HAIR := {"male": [0, 1, 1, 2], "female": [1, 2, 3, 4]}
## A hat leaves room only for a cropped style.
const HAIR_UNDER_HAT := {"male": 0, "female": 4}
const BEARD := {"male": [false, false, true], "female": [false]}
## Garment kinds the shader draws over shirt and trousers, and hats (index into the GLB's hats + 1).
const GARMENTS := {"plain": 0, "jacket": 1, "vest": 2, "apron": 3, "dress": 4}
const HATS := {"": 0, "cap": 1, "chef": 2}
## What residents wear: sleeve end (0 vest .. 1 long), trouser end (0.55 shorts .. 1 long; 0 under a skirt).
const WARDROBE := [
	{"sleeve": 0.3, "legs": 1.0},
	{"sleeve": 1.0, "legs": 1.0},
	{"sleeve": 1.0, "legs": 1.0, "garment": "jacket"},
	{"sleeve": 0.3, "legs": 0.55},
	{"sleeve": 0.05, "legs": 1.0},
	{"sleeve": 1.0, "legs": 1.0, "garment": "jacket", "sex": "male"},
	{"sleeve": 0.3, "legs": 0.0, "skirt": true, "sex": "female"},
	{"sleeve": 0.05, "legs": 0.0, "skirt": true, "garment": "dress", "sex": "female"},
	{"sleeve": 0.3, "legs": 0.0, "skirt": true, "garment": "dress", "sex": "female"},
]
## Shirts under an open jacket.
const UNDERSHIRTS := [Color("e9e4d8"), Color("2b2b2b"), Color("9aa38f"), Color("c2463a")]
## Work clothes, chosen by faction first, then by role. The palette keeps the person's
## own skin and hair; a uniform's colors override shirt, trousers and shoes.
const UNIFORMS := {
	"police": {"sleeve": 1.0, "legs": 1.0, "garment": "vest", "hat": "cap", "build": "athletic",
		"shirt": Color("26324a"), "pants": Color("1a2030"), "shoes": Color("111111"), "accent": Color("d4e83a"), "hat_color": Color("1a2030")},
	"cook": {"sleeve": 0.3, "legs": 1.0, "garment": "apron", "hat": "chef",
		"shirt": Color("f2efe6"), "pants": Color("2e2e33"), "accent": Color("f6f4ee"), "hat_color": Color("f8f6f0")},
	"shopkeeper": {"sleeve": 1.0, "legs": 1.0, "garment": "apron", "accent": Color("2f6a4a")},
}
const FACTION_UNIFORM := {"security": "police", "diner": "cook"}
const ROLE_UNIFORM := {"guard": "police", "shopkeeper": "shopkeeper"}

static var _materials := {}
static var _tree: AnimationNodeBlendTree

## Holder at the right hand; its child is the mesh of the weapon in hand.
var gun: Node3D
## The weapon id whose mesh the holder shows ("" for none).
var held := ""
var body := "male"
var build_name := "regular"
var mesh: MeshInstance3D
var tree: AnimationTree
var skeleton: Skeleton3D
var _lean: HitLean
var _kick: HitLean
var _pending := 0.0
var _tick := 0
## The state last requested of the "state" transition; the tree reaches it on its next advance.
var _state := ""
## Per GAITS row: the clip's AssetMeta entry (length, ground speed, footfalls).
var _clips: Array[Dictionary] = []
var _aim: Dictionary
var _params := {}
var _punch := 0
## Per GAITS row, where in its clip (0..1) the gait was at the last advance; -1 while
## it has no weight, so a gait fading in is tracked before it takes over.
var _foot_t: Array[float] = [-1.0, -1.0, -1.0, -1.0]
var _walking := false
## The OVERLAYS key held over locomotion ("" for none), and how far it has faded in.
var _overlay := ""
var _overlay_mix := 0.0
## Which way the feet point (world yaw), and whether they are stepping around to the body.
var _feet_yaw := NAN
var _turning := false


## Tips a bone toward a world direction for a moment: the trunk after a blow, the chest after a shot. Runs after the tree's pose, only while a lean plays.
## The lean follows the blow's world direction while the knockback turns the body.
class HitLean extends SkeletonModifier3D:
	## LEAN or RECOIL.
	var spec: Dictionary
	var bone := -1
	var dir := Vector3.RIGHT
	var t := 0.0

	func play(toward: Vector3) -> void:
		dir = toward
		t = 0.0
		active = true

	func _process_modification_with_delta(delta: float) -> void:
		t += delta
		if t >= spec["time"]:
			active = false
			return
		var e: float = t / spec["rise"] if t < spec["rise"] else 1.0 - (t - spec["rise"]) / (spec["time"] - spec["rise"])
		var sk := get_skeleton()
		var axis := Vector3.UP.cross(sk.global_basis.inverse() * dir).normalized()
		var pose := sk.get_bone_global_pose(bone)
		sk.set_bone_global_pose(bone, Transform3D(Basis(axis, spec["angle"] * e) * pose.basis, pose.origin))


## Which uniform a person wears ("" for their own clothes).
static func uniform_of(person: Node) -> String:
	var faction: String = person.get("faction") if person.get("faction") != null else ""
	if FACTION_UNIFORM.has(faction):
		return FACTION_UNIFORM[faction]
	var brain := person.get_node_or_null("Brain")
	return ROLE_UNIFORM.get(brain.role, "") if brain else ""


static func look_for(palette: Dictionary, uniform := "") -> Dictionary:
	var keys := palette.keys()
	keys.sort()
	var seed_text := ""
	for k in keys:
		seed_text += "%s=%s;" % [k, palette[k].to_html() if palette[k] is Color else str(palette[k])]
	var h := seed_text.hash()
	var b: String = palette.get("body", "female" if (h >> 3) % 2 == 1 else "male")
	var outfit: Dictionary
	if uniform != "":
		outfit = UNIFORMS[uniform]
	else:
		var fits := WARDROBE.filter(func(row): return row.get("sex", b) == b)
		outfit = fits[(h >> 13) % fits.size()]
	var hat: String = outfit.get("hat", "")
	var colors := {}
	for slot in ["skin", "shirt", "pants", "shoes", "hair"]:
		if palette.has(slot):
			colors[slot] = palette[slot]
	for slot in ["shirt", "pants", "shoes"]:
		if outfit.has(slot):
			colors[slot] = outfit[slot]
	return {
		"body": b,
		"build": outfit.get("build", BUILDS[(h >> 21) % BUILDS.size()]),
		"hair": HAIR_UNDER_HAT[b] if hat != "" else palette.get("hair_style", HAIR[b][(h >> 5) % HAIR[b].size()]),
		"beard": BEARD[b][(h >> 9) % BEARD[b].size()],
		"sleeve": outfit["sleeve"],
		"legs": outfit["legs"],
		"garment": outfit.get("garment", "plain"),
		"skirt": outfit.get("skirt", false),
		"hat": hat,
		"accent": outfit.get("accent", UNDERSHIRTS[(h >> 17) % UNDERSHIRTS.size()]),
		"hat_color": outfit.get("hat_color", Color.BLACK),
		"colors": colors,
	}


func build(palette: Dictionary) -> void:
	var look := look_for(palette, uniform_of(get_parent()))
	body = look["body"]
	build_name = look["build"]
	var meta: Dictionary = AssetMeta.get_asset("character")[body]
	for g in GAITS:
		var clip: Dictionary = meta["clips"][g["clip"]].duplicate()
		clip["contacts"] = meta["contacts"].get(g["clip"], [])
		_clips.append(clip)
	_aim = meta["aim"]
	var model: Node3D = (load(DIR + "character_%s.glb" % body) as PackedScene).instantiate()
	# The clips walk toward glTF +Z; bodies face -Z.
	model.rotation.y = PI
	skeleton = model.find_child("Skeleton3D", true, false)
	for b in meta["builds"]:
		var m: MeshInstance3D = skeleton.get_node("Body_" + b)
		if b == build_name:
			mesh = m
		else:
			m.free()
	add_child(model)
	mesh.material_override = _material(body)
	for slot in look["colors"]:
		mesh.set_instance_shader_parameter(slot + "_color", look["colors"][slot])
	mesh.set_instance_shader_parameter("style", Vector4(look["hair"], look["sleeve"], look["legs"], 1.0 if look["beard"] else 0.0))
	mesh.set_instance_shader_parameter("outfit", Vector4(GARMENTS[look["garment"]], HATS[look["hat"]], 1.0 if look["skirt"] else 0.0, 0.0))
	mesh.set_instance_shader_parameter("accent_color", look["accent"])
	mesh.set_instance_shader_parameter("hat_color", look["hat_color"])

	var player: AnimationPlayer = model.find_child("AnimationPlayer", false, false)
	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	model.add_child(tree)
	tree.root_node = NodePath("..")
	tree.add_animation_library("", player.get_animation_library(""))
	player.free()
	tree.tree_root = _tree_root(skeleton)
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.active = true
	# Spread the reduced-rate advances of a crowd over different ticks.
	_tick = get_instance_id() % FAR_STRIDE

	_lean = _leaner(LEAN)
	_kick = _leaner(RECOIL)

	var hand := BoneAttachment3D.new()
	hand.bone_name = "hand_r"
	skeleton.add_child(hand)
	gun = Node3D.new()
	gun.name = "Held"
	gun.rotation_degrees = HAND_GRIP["rotation"]
	gun.position = HAND_GRIP["position"]
	hand.add_child(gun)
	gun.visible = false


func _leaner(spec: Dictionary) -> HitLean:
	var l := HitLean.new()
	l.spec = spec
	l.bone = skeleton.find_bone(spec["bone"])
	l.active = false
	skeleton.add_child(l)
	return l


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
static func _tree_root(sk: Skeleton3D) -> AnimationNodeBlendTree:
	if _tree:
		return _tree
	var upper: Array[NodePath] = []
	var root_bone := sk.find_bone(UPPER_BODY_ROOT)
	for i in sk.get_bone_count():
		var b := i
		while b != -1 and b != root_bone:
			b = sk.get_bone_parent(b)
		if b == root_bone:
			upper.append(NodePath("Armature/Skeleton3D:" + sk.get_bone_name(i)))

	var bt := AnimationNodeBlendTree.new()
	var x := 0.0
	var prev := ""
	for g in GAITS:
		_clip(bt, g["name"] + "_clip", g["clip"])
		bt.add_node(g["name"] + "_seek", AnimationNodeTimeSeek.new(), Vector2(x + 100, 0))
		bt.connect_node(g["name"] + "_seek", 0, g["name"] + "_clip")
		var rate := AnimationNodeTimeScale.new()
		bt.add_node(g["name"], rate, Vector2(x + 200, 0))
		bt.connect_node(g["name"], 0, g["name"] + "_seek")
		if prev != "":
			var mix := AnimationNodeBlend2.new()
			bt.add_node(g["name"] + "_mix", mix, Vector2(x + 400, 0))
			bt.connect_node(g["name"] + "_mix", 0, prev)
			bt.connect_node(g["name"] + "_mix", 1, g["name"])
			prev = g["name"] + "_mix"
		else:
			prev = g["name"]
		x += 600

	# Blend3 inputs: -1 aims down, 0 level, +1 up.
	var pitch := AnimationNodeBlend3.new()
	bt.add_node("aim_pitch", pitch)
	for i in 3:
		var clip: String = ["Pistol_Aim_Down", "Pistol_Aim_Neutral", "Pistol_Aim_Up"][i]
		_clip(bt, clip, clip)
		bt.connect_node("aim_pitch", i, clip)
	var aim := AnimationNodeBlend2.new()
	_filter(aim, upper)
	bt.add_node("aim", aim)
	bt.connect_node("aim", 0, prev)
	bt.connect_node("aim", 1, "aim_pitch")

	var poses := AnimationNodeTransition.new()
	poses.xfade_time = XFADE
	bt.add_node("overlay_pose", poses)
	var o := 0
	for pose in OVERLAYS:
		poses.add_input(pose)
		_clip(bt, pose + "_clip", OVERLAYS[pose]["clip"])
		bt.connect_node("overlay_pose", o, pose + "_clip")
		o += 1
	var overlay := AnimationNodeBlend2.new()
	_filter(overlay, upper)
	bt.add_node("overlay", overlay)
	bt.connect_node("overlay", 0, "aim")
	bt.connect_node("overlay", 1, "overlay_pose")

	var state := AnimationNodeTransition.new()
	state.xfade_time = XFADE
	bt.add_node("state", state)
	var i := 0
	for s in STATES:
		state.add_input(s)
		if s == "move":
			bt.connect_node("state", i, "overlay")
		else:
			_clip(bt, s + "_clip", STATES[s])
			bt.connect_node("state", i, s + "_clip")
		i += 1

	var hand := AnimationNodeTransition.new()
	bt.add_node("punch_hand", hand)
	var p := 0
	for swing in SWINGS:
		hand.add_input(swing)
		_clip(bt, swing, swing)
		bt.connect_node("punch_hand", p, swing)
		p += 1
	bt.add_node("punch_rate", AnimationNodeTimeScale.new())
	bt.connect_node("punch_rate", 0, "punch_hand")
	_one_shot(bt, "punch", "state", "punch_rate", upper)

	_clip(bt, "hit_clip", "Hit_Chest")
	_one_shot(bt, "hit", "punch", "hit_clip", upper)
	bt.connect_node("output", 0, "hit")
	_tree = bt
	return bt


static func _clip(bt: AnimationNodeBlendTree, node: String, clip: String) -> void:
	var a := AnimationNodeAnimation.new()
	a.animation = clip
	bt.add_node(node, a)


static func _one_shot(bt: AnimationNodeBlendTree, node: String, base: String, shot: String, upper: Array[NodePath]) -> void:
	var o := AnimationNodeOneShot.new()
	o.fadein_time = 0.05
	o.fadeout_time = 0.15
	_filter(o, upper)
	bt.add_node(node, o)
	bt.connect_node(node, 0, base)
	bt.connect_node(node, 1, shot)


static func _filter(node: AnimationNode, paths: Array[NodePath]) -> void:
	node.filter_enabled = true
	for p in paths:
		node.set_filter_path(p, true)


## Puts the mesh of weapon `id` (a HOLDS key, or "" for none) in the hand.
func _hold(id: String) -> void:
	if id == held:
		return
	held = id
	for c in gun.get_children():
		c.free()
	if id == "":
		return
	var m: Node3D = (load("res://assets/generated/%s.glb" % Items.def(id)["mesh"]) as PackedScene).instantiate()
	var grip: float = HOLDS[id]["grip"]
	if grip >= 0.0:
		var box: AABB = (m.find_children("*", "MeshInstance3D")[0] as MeshInstance3D).get_aabb()
		m.position = -Vector3(box.get_center().x, box.get_center().y, box.end.z - grip * box.size.z)
	gun.add_child(m)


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


## The pose a person's situation calls for: a key of STATES or OVERLAYS.
static func pose_for(person: Humanoid) -> String:
	if person.restrained:
		return "cuffed"
	var brain := person.get_node_or_null("Brain")
	if brain and brain.state == NpcBrain.State.SURRENDER:
		return "surrender"
	if person._reloading > 0.0:
		return "reload"
	return "move"


## speed: horizontal speed m/s. pose: a key of STATES other than "dead", or of OVERLAYS.
## aim_point: what an aimed gun points at; it pitches the arms.
func animate(delta: float, speed: float, aiming: bool, armed: bool, pose := "move", aim_point := Vector3.ZERO) -> void:
	var overlay := pose if OVERLAYS.has(pose) else ""
	if overlay != "":
		pose = "move"
	if overlay != "" and overlay != _overlay:
		tree.set(&"parameters/overlay_pose/transition_request", overlay)
	if overlay != "" or _overlay_mix <= 0.0:
		_overlay = overlay
	_overlay_mix = move_toward(_overlay_mix, 1.0 if overlay != "" else 0.0, delta / XFADE)
	_set_param(&"parameters/overlay/blend_amount", snappedf(_overlay_mix, PARAM_STEP))
	if _state != "dead":
		_request(pose)
	position.y = -STATE_DROP.get(pose, 0.0)
	_turn_feet(delta, speed, pose)
	if _turning:
		speed = TURN["speed"]
	var w := gait_weights(speed if pose == "move" else 0.0)
	var below := w[0]
	for i in range(1, GAITS.size()):
		var rate := clampf(speed / _clips[i]["speed"], RATE_LIMITS.x, RATE_LIMITS.y) if speed > 0.05 else 1.0
		_set_param(SCALE_PARAMS[i], snappedf(rate, PARAM_STEP))
		# Blend2 chains: layer i covers everything below it by w[i] / (w[0] + .. + w[i]).
		below += w[i]
		_set_param(MIX_PARAMS[i], snappedf(w[i] / below if below > 0.0 else 0.0, PARAM_STEP))
	var weapon: String = get_parent().weapon
	var hands_free: bool = overlay == "" or OVERLAYS[overlay].get("armed", false)
	var in_hand := weapon if HOLDS.has(weapon) and pose == "move" and hands_free and _state != "dead" else ""
	_hold(in_hand)
	gun.visible = in_hand != ""
	var aimed := aiming and armed and pose == "move" and overlay == ""
	var carry: float = HOLDS[in_hand].get("carry", NAN) if in_hand != "" else NAN
	_set_param(&"parameters/aim/blend_amount", 1.0 if aimed or not is_nan(carry) else 0.0)
	if aimed:
		_set_param(&"parameters/aim_pitch/blend_amount", snappedf(aim_blend(aim_point), PARAM_STEP))
	elif not is_nan(carry):
		_set_param(&"parameters/aim_pitch/blend_amount", carry)
	_sync_gaits(w)
	_pending += delta
	_tick += 1
	var focus: Node3D = Game.player
	var stride := 1
	if focus != null and focus != get_parent():
		stride = FAR_STRIDE if global_position.distance_squared_to(focus.global_position) > FAR_DISTANCE * FAR_DISTANCE else NEAR_STRIDE
	if _tick % stride == 0:
		tree.advance(_pending)
		_pending = 0.0
		_step_feet(speed, w, pose)


## At rest the feet stay put while the body turns, and step around once it has turned far enough.
func _turn_feet(delta: float, speed: float, pose: String) -> void:
	var yaw: float = get_parent().global_rotation.y
	if pose != "move" or speed > GAITS[1]["band"].x or is_nan(_feet_yaw):
		_feet_yaw = yaw
		_turning = false
		return
	var off := absf(rad_to_deg(angle_difference(_feet_yaw, yaw)))
	if off > TURN["start"]:
		_turning = true
	if _turning:
		_feet_yaw = rotate_toward(_feet_yaw, yaw, deg_to_rad(TURN["rate"]) * delta)
		_turning = off > TURN["stop"]


## Aim pitch blend (-1 down .. 1 up) for a target, from the arm angles measured in each aim clip.
func aim_blend(aim_point: Vector3) -> float:
	var from := global_position + Vector3.UP * SHOULDER_HEIGHT
	var d := aim_point - from
	var pitch := rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length()))
	var level: float = _aim["neutral"]
	if pitch >= level:
		return clampf((pitch - level) / (_aim["up"] - level), 0.0, 1.0)
	return -clampf((level - pitch) / (level - _aim["down"]), 0.0, 1.0)


## Tree parameters are written only on change; most ticks change none.
func _set_param(path: StringName, value: float) -> void:
	if _params.get(path, -1.0) != value:
		_params[path] = value
		tree.set(path, value)


## A gait fading in starts in step with the gait it blends with: its left
## footfall lines up with theirs, so blended legs move together.
func _sync_gaits(w: Array[float]) -> void:
	var from := -1
	for i in range(1, GAITS.size()):
		if _foot_t[i] >= 0.0 and (from == -1 or w[i] > w[from]):
			from = i
	if from == -1:
		return
	for i in range(1, GAITS.size()):
		if w[i] > 0.0 and _foot_t[i] < 0.0:
			var t := fposmod(_foot_t[from] - _left_footfall(from) + _left_footfall(i), 1.0)
			tree.set(SEEK_PARAMS[i], t * _clips[i]["length"])


func _left_footfall(gait: int) -> float:
	for c in _clips[gait]["contacts"]:
		if c["foot"] == "l":
			return c["t"]
	return 0.0


## Emits footstep when the dominant gait's clip passes a footfall measured in Blender.
func _step_feet(speed: float, w: Array[float], pose: String) -> void:
	var moving := pose == "move" and speed >= 0.5
	var top := 1
	for i in range(1, GAITS.size()):
		if w[i] > w[top]:
			top = i
	var strength := clampf(speed / 7.0, 0.2, 1.0)
	if moving and not _walking:
		# The push-off when setting out is the first footfall.
		footstep.emit(strength)
	_walking = moving
	for i in range(1, GAITS.size()):
		var was := _foot_t[i]
		_foot_t[i] = tree.get(POSITION_PARAMS[i]) / _clips[i]["length"] if moving and w[i] > 0.0 else -1.0
		if i != top or was < 0.0 or _foot_t[i] < 0.0:
			continue
		var t := _foot_t[i]
		for c in _clips[i]["contacts"]:
			var at: float = c["t"]
			if (at > was and at <= t) if t >= was else (at > was or at <= t):
				footstep.emit(strength)


func _request(s: String) -> void:
	if _state != s:
		_state = s
		tree.set(&"parameters/state/transition_request", s)


## The full-body state the tree is in: a key of STATES.
func state_name() -> String:
	return tree.get("parameters/state/current_state")


## What the person is visibly doing: a STATES or OVERLAYS key, or the dominant gait while moving.
func state() -> String:
	var s := state_name()
	if s != "move":
		return s
	if _overlay != "":
		return _overlay
	if _turning:
		return "turn"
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


## Humanoid.hurt: the trunk tips the way the blow travels; the chest recoil
## clip only reads for a blow from the front.
func on_hurt(_amount: float, dir: Vector3, _kind: String) -> void:
	var d := Vector3(dir.x, 0.0, dir.z)
	if _state == "dead" or d.length_squared() < 0.0001:
		return
	_lean.play(d.normalized())
	if dir.dot(-get_parent().global_basis.z) > 0.3:
		tree.set("parameters/hit/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)


## Humanoid.attacked: a shot kicks the chest back; a melee weapon plays its
## swing; bare fists alternate.
func on_attacked(kind: String) -> void:
	if kind == "gun":
		_kick.play(get_parent().global_basis.z)
	if kind != "melee":
		return
	var swing: String = HOLDS.get(get_parent().weapon, {}).get("swing", "")
	if swing == "":
		swing = PUNCHES[_punch]
		_punch = (_punch + 1) % PUNCHES.size()
	tree.set(&"parameters/punch_hand/transition_request", swing)
	tree.set(&"parameters/punch_rate/scale", SWINGS[swing])
	tree.set(&"parameters/punch/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func die() -> void:
	_request("dead")


func revive() -> void:
	_request("move")
