class_name Destructible
extends StaticBody3D
## A prop that breaks from gunfire or ramming and stays broken. Each kind is a
## row in KINDS; effects are named so a kind can opt into consequences like
## a dead street light or a burst hydrant without its own script.

const KINDS := {
	"lamp_post": {"hp": 80.0, "break_speed": 6.0, "slowdown": 0.8, "size": Vector3(0.3, 4.5, 0.3), "effects": ["light"], "debris": Color(0.25, 0.27, 0.3)},
	"hydrant": {"hp": 60.0, "break_speed": 4.0, "slowdown": 0.9, "size": Vector3(0.4, 0.8, 0.4), "effects": ["water"], "debris": Color(0.75, 0.2, 0.15)},
	"trash_bin": {"hp": 25.0, "break_speed": 3.0, "slowdown": 0.95, "size": Vector3(0.6, 1.0, 0.6), "effects": ["litter"], "debris": Color(0.3, 0.4, 0.33), "fuel": 30.0},
	"traffic_cone": {"hp": 10.0, "break_speed": 1.5, "slowdown": 0.99, "size": Vector3(0.4, 0.7, 0.4), "effects": [], "debris": Color(0.95, 0.45, 0.1)},
	"newspaper_box": {"hp": 30.0, "break_speed": 3.0, "slowdown": 0.95, "size": Vector3(0.5, 1.1, 0.5), "effects": ["litter"], "debris": Color(0.2, 0.35, 0.6), "fuel": 20.0},
	"bench": {"hp": 50.0, "break_speed": 5.0, "slowdown": 0.9, "size": Vector3(1.8, 0.9, 0.6), "effects": [], "debris": Color(0.45, 0.32, 0.2), "fuel": 45.0},
	"window": {"hp": 1.0, "break_speed": 2.0, "slowdown": 0.9, "size": Vector3(3.5, 1.8, 0.08), "effects": ["glass"], "debris": Color(0.75, 0.88, 0.95)},
}

@export var persist_id := ""
@export var kind := "trash_bin"
@export var owner_faction := ""

var broken := false
var hp := 1.0
var break_speed := 3.0
var slowdown := 0.9
var _intact: Node3D
var _broken_visual: Node3D
var _shape: CollisionShape3D
var _fx: Array[Node] = []

## Fire: burning props heat flammable neighbors; enough heat ignites them;
## a prop that runs out of fuel is left broken (burnt out).
const SPREAD_RADIUS := 3.2
const IGNITE_HEAT := 4.0
const BURN_DAMAGE := 8.0
var fuel := 0.0
var burning := false
var heat := 0.0
var interact_radius := 1.5
var _fire_fx: Node3D
var _fire_tick := 0.0


func _ready() -> void:
	var k: Dictionary = KINDS[kind]
	hp = k["hp"]
	break_speed = k["break_speed"]
	slowdown = k["slowdown"]
	collision_layer = Layers.PROP
	collision_mask = 0
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = k["size"]
	_shape.shape = box
	_shape.position.y = k["size"].y / 2
	add_child(_shape)
	_intact = _load_visual(kind)
	add_child(_intact)
	_broken_visual = _load_visual(kind + "_broken", true)
	if _broken_visual:
		add_child(_broken_visual)
		_broken_visual.visible = false
	if "light" in k["effects"]:
		var l := OmniLight3D.new()
		l.name = "Light"
		var lp: Array = AssetMeta.get_asset("lamp_post").get("light_pos_godot", [0.0, 4.2, -1.2])
		l.position = AssetMeta.vec(lp) + Vector3.DOWN * 0.3
		l.light_color = Color(1.0, 0.82, 0.55)
		l.omni_range = 11.0
		l.light_energy = 0.0
		l.shadow_enabled = false
		add_child(l)
		add_to_group("street_light")
	fuel = k.get("fuel", 0.0)
	if fuel > 0.0:
		add_to_group("flammable")
		add_to_group("interactable")
	if persist_id != "":
		Game.register(self)


func interact_position() -> Vector3:
	return global_position


func interact_options(actor: Humanoid) -> Array:
	if broken or burning or fuel <= 0.0 or not actor.inventory.any(func(id): return Items.def(id).get("ignites", false)):
		return []
	return [{"action": "interact_alt", "label": "Set fire to " + kind.replace("_", " "), "crime": true}]


func interact(actor: Humanoid, action: String) -> void:
	if interact_options(actor).is_empty() or action != "interact_alt":
		return
	Game.world.law.commit(actor, "arson", global_position, owner_faction)
	ignite()


func ignite() -> void:
	if burning or broken or fuel <= 0.0:
		return
	burning = true
	_fire_fx = _make_fire()
	add_child(_fire_fx)
	Sfx.play_at("crash", global_position, -6.0, 0.6)


func _physics_process(delta: float) -> void:
	if not burning:
		heat = maxf(heat - delta * 0.5, 0.0)
		if heat >= IGNITE_HEAT:
			ignite()
		return
	fuel -= delta
	_fire_tick -= delta
	if _fire_tick <= 0.0:
		_fire_tick = 0.5
		_spread_heat(0.5)
	if fuel <= 0.0:
		_burn_out()


func _spread_heat(dt: float) -> void:
	for n in get_tree().get_nodes_in_group("flammable"):
		if n != self and not n.burning and not n.broken:
			var d := global_position.distance_to(n.global_position)
			if d < SPREAD_RADIUS:
				n.heat += dt * 2.0 * (1.0 - d / SPREAD_RADIUS) * 2.0
	for h in get_tree().get_nodes_in_group("humanoid"):
		if not h.dead and h.vehicle == null and not h.inside and h.global_position.distance_to(global_position) < 1.3:
			h.take_damage(BURN_DAMAGE * dt, null, h.global_position + Vector3.UP, h.global_position - global_position)
	Events.noise.emit(global_position + Vector3.UP, 14.0, "fire", null)


func _burn_out() -> void:
	burning = false
	fuel = 0.0
	if _fire_fx:
		_fire_fx.queue_free()
		_fire_fx = null
	if not broken:
		_apply_broken(true)
		Events.prop_broken.emit(self, null)


func _make_fire() -> Node3D:
	var root := Node3D.new()
	var flames := CPUParticles3D.new()
	flames.amount = 60
	flames.lifetime = 0.8
	flames.direction = Vector3.UP
	flames.spread = 20.0
	flames.initial_velocity_min = 1.0
	flames.initial_velocity_max = 2.4
	flames.gravity = Vector3(0, 1.5, 0)
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flames.emission_sphere_radius = 0.3
	flames.scale_amount_min = 1.0
	flames.scale_amount_max = 2.2
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.7, 0.2, 1.0))
	grad.add_point(0.4, Color(1.0, 0.35, 0.05, 0.8))
	grad.set_color(2, Color(0.5, 0.08, 0.02, 0.0))
	flames.color_ramp = grad
	var fm := SphereMesh.new()
	fm.radius = 0.12
	fm.height = 0.24
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.material = mat
	flames.mesh = fm
	flames.position.y = KINDS[kind]["size"].y * 0.6
	root.add_child(flames)
	var smoke := CPUParticles3D.new()
	smoke.amount = 20
	smoke.lifetime = 3.0
	smoke.direction = Vector3.UP
	smoke.spread = 12.0
	smoke.initial_velocity_min = 1.0
	smoke.initial_velocity_max = 1.8
	smoke.gravity = Vector3(0.3, 0.4, 0)
	smoke.scale_amount_min = 1.5
	smoke.scale_amount_max = 3.5
	var sm := SphereMesh.new()
	sm.radius = 0.25
	sm.height = 0.5
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.32, 0.31, 0.3, 0.28)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.material = smat
	smoke.mesh = sm
	smoke.position.y = KINDS[kind]["size"].y + 0.4
	root.add_child(smoke)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 2.5
	light.omni_range = 7.0
	light.position.y = 1.0
	root.add_child(light)
	var tw := light.create_tween().set_loops()
	tw.tween_property(light, "light_energy", 1.6, 0.13)
	tw.tween_property(light, "light_energy", 2.8, 0.17)
	return root


func _load_visual(name_: String, optional := false) -> Node3D:
	var path := "res://assets/generated/%s.glb" % name_
	if ResourceLoader.exists(path):
		var n: Node3D = (load(path) as PackedScene).instantiate()
		for body in n.find_children("*", "StaticBody3D", true, false):
			body.get_parent().remove_child(body)
			body.free()
		return n
	if optional:
		return null
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = KINDS[kind]["size"]
	m.mesh = bm
	m.position.y = bm.size.y / 2
	var mat := StandardMaterial3D.new()
	mat.albedo_color = KINDS[kind]["debris"]
	if kind == "window":
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color.a = 0.35
		mat.roughness = 0.05
	m.material_override = mat
	return m


func take_damage(amount: float, source: Node, _at: Vector3, dir: Vector3) -> void:
	if broken:
		return
	hp -= amount
	if hp <= 0.0:
		smash(source, dir * 8.0)


func smash(cause: Node, impulse: Vector3) -> void:
	if broken:
		return
	_apply_broken(true)
	var k: Dictionary = KINDS[kind]
	var at: Vector3 = global_position + Vector3.UP * k["size"].y * 0.5
	var dir := impulse.normalized() if impulse.length() > 0.1 else Vector3.UP
	Fx.burst(at, dir + Vector3.UP * 0.5, k["debris"], 18, 3.0 + impulse.length() * 0.3, 0.12, 1.2)
	if "glass" in k["effects"]:
		Sfx.play_at("glass", at, 4.0)
		Fx.burst(at, dir, Color(0.85, 0.95, 1.0), 30, 4.0, 0.06, 0.9)
	else:
		Sfx.play_at("crash", at, -2.0)
	Events.noise.emit(at, 18.0, "glass" if "glass" in k["effects"] else "crash", cause)
	Events.prop_broken.emit(self, cause)


func _apply_broken(v: bool) -> void:
	broken = v
	_intact.visible = not v
	if _broken_visual:
		_broken_visual.visible = v
	_shape.set_deferred("disabled", v)
	var k: Dictionary = KINDS[kind]
	if v and "light" in k["effects"]:
		remove_from_group("street_light")
		$Light.light_energy = 0.0
	if v and "water" in k["effects"]:
		_fx.append(_water_jet())
	if v and "litter" in k["effects"]:
		_fx.append(_litter())


func _water_jet() -> Node:
	var p := CPUParticles3D.new()
	p.amount = 60
	p.lifetime = 1.1
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 7.0
	p.initial_velocity_max = 9.0
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.6
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.14
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.7, 0.85, 1.0, 0.7)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.05
	sm.material = mat
	p.mesh = sm
	p.position.y = 0.3
	add_child(p)
	var puddle := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 2.2
	pm.bottom_radius = 2.2
	pm.height = 0.02
	puddle.mesh = pm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.25, 0.32, 0.38, 0.6)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.02
	wm.metallic = 0.3
	puddle.material_override = wm
	puddle.position.y = 0.17
	add_child(puddle)
	return p


func _litter() -> Node:
	var root := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(persist_id)
	for i in 10:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(rng.randf_range(0.1, 0.3), 0.02, rng.randf_range(0.1, 0.3))
		m.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.from_hsv(rng.randf(), 0.25, rng.randf_range(0.5, 0.9))
		m.material_override = mat
		m.position = Vector3(rng.randf_range(-1.2, 1.2), 0.17, rng.randf_range(-1.2, 1.2))
		m.rotation.y = rng.randf() * TAU
		root.add_child(m)
	add_child(root)
	return root


func save_state() -> Dictionary:
	return {"broken": broken, "hp": hp, "burning": burning, "fuel": snappedf(fuel, 0.01), "heat": snappedf(heat, 0.01)}


func load_state(d: Dictionary) -> void:
	hp = d["hp"]
	fuel = d.get("fuel", fuel)
	heat = d.get("heat", 0.0)
	if d.get("burning", false) and not burning:
		ignite()
	if d["broken"] != broken:
		_apply_broken(d["broken"])
