class_name Destructible
extends StaticBody3D
## A prop that breaks from gunfire or ramming and stays broken. Each kind is a
## row in KINDS; effects are named so a kind can opt into consequences like
## a dead street light or a burst hydrant without its own script.
## The remaining keys are the kind's properties for Verbs: mass (liftable and
## throwable), capacity (a container), hide, climb, sit, push, wedge (blocks a
## door it rests against) and mesh (a visual other than the kind's own).

const KINDS := {
	"lamp_post": {"hp": 80.0, "break_speed": 6.0, "slowdown": 0.8, "size": Vector3(0.3, 4.5, 0.3), "effects": ["light"], "debris": Color(0.25, 0.27, 0.3)},
	"hydrant": {"hp": 60.0, "break_speed": 4.0, "slowdown": 0.9, "size": Vector3(0.4, 0.8, 0.4), "effects": ["water"], "debris": Color(0.75, 0.2, 0.15)},
	"trash_bin": {"hp": 25.0, "break_speed": 3.0, "slowdown": 0.95, "size": Vector3(0.6, 1.0, 0.6), "effects": ["litter"], "debris": Color(0.3, 0.4, 0.33), "fuel": 30.0,
		"mass": 8.0, "capacity": 6},
	"traffic_cone": {"hp": 10.0, "break_speed": 1.5, "slowdown": 0.99, "size": Vector3(0.4, 0.7, 0.4), "effects": [], "debris": Color(0.95, 0.45, 0.1), "mass": 2.0},
	"newspaper_box": {"hp": 30.0, "break_speed": 3.0, "slowdown": 0.95, "size": Vector3(0.5, 1.1, 0.5), "effects": ["litter"], "debris": Color(0.2, 0.35, 0.6), "fuel": 20.0,
		"push": true, "capacity": 4},
	"bench": {"hp": 50.0, "break_speed": 5.0, "slowdown": 0.9, "size": Vector3(1.8, 0.9, 0.6), "effects": [], "debris": Color(0.45, 0.32, 0.2), "fuel": 45.0, "sit": true},
	"window": {"hp": 1.0, "break_speed": 2.0, "slowdown": 0.9, "size": Vector3(3.5, 1.8, 0.08), "effects": ["glass"], "debris": Color(0.75, 0.88, 0.95)},
	"dumpster": {"hp": 300.0, "break_speed": 14.0, "slowdown": 0.5, "size": Vector3(2.06, 1.25, 1.17), "effects": [], "debris": Color(0.22, 0.36, 0.28),
		"capacity": 20, "hide": true, "climb": true, "push": true},
	"chair": {"hp": 20.0, "break_speed": 2.5, "slowdown": 0.97, "size": Vector3(0.4, 0.78, 0.4), "effects": [], "debris": Color(0.5, 0.36, 0.22), "fuel": 15.0,
		"mesh": "stool", "mass": 5.0, "sit": true, "wedge": true},
	## Beds sleep (the rented apartment, Goods.APARTMENT); the stash is that apartment's shelf.
	"stash": {"hp": 300.0, "break_speed": 30.0, "slowdown": 0.3, "size": Vector3(2.0, 1.6, 0.5), "effects": [], "debris": Color(0.45, 0.32, 0.2),
		"mesh": "shelf", "capacity": 12},
	# Generated interiors (src/world/interiors): sizes match the GLBs' footprints.
	"bed": {"hp": 60.0, "break_speed": 6.0, "slowdown": 0.8, "size": Vector3(1.5, 0.55, 2.1), "effects": [], "debris": Color(0.55, 0.42, 0.3), "fuel": 60.0,
		"sleep": true},
	"sofa": {"hp": 50.0, "break_speed": 5.0, "slowdown": 0.85, "size": Vector3(2.0, 0.85, 0.85), "effects": [], "debris": Color(0.25, 0.5, 0.52), "fuel": 50.0,
		"sit": true, "push": true},
	"wardrobe": {"hp": 70.0, "break_speed": 6.0, "slowdown": 0.8, "size": Vector3(1.0, 2.0, 0.6), "effects": [], "debris": Color(0.52, 0.38, 0.26), "fuel": 40.0,
		"hide": true, "capacity": 6},
	"fridge": {"hp": 120.0, "break_speed": 8.0, "slowdown": 0.7, "size": Vector3(1.2, 2.0, 0.8), "effects": [], "debris": Color(0.85, 0.86, 0.84), "capacity": 8},
	"shelf": {"hp": 40.0, "break_speed": 4.0, "slowdown": 0.85, "size": Vector3(2.0, 1.6, 0.5), "effects": ["litter"], "debris": Color(0.5, 0.4, 0.3), "fuel": 30.0,
		"capacity": 10},
	"desk": {"hp": 40.0, "break_speed": 4.0, "slowdown": 0.85, "size": Vector3(1.1, 0.76, 0.7), "effects": [], "debris": Color(0.85, 0.84, 0.8), "fuel": 20.0,
		"mesh": "diner_table", "climb": true, "capacity": 3},
	"counter": {"hp": 80.0, "break_speed": 6.0, "slowdown": 0.8, "size": Vector3(2.4, 1.0, 0.7), "effects": [], "debris": Color(0.6, 0.55, 0.5), "fuel": 25.0,
		"climb": true, "capacity": 6},
	"mailboxes": {"hp": 90.0, "break_speed": 6.0, "slowdown": 0.8, "size": Vector3(1.2, 1.6, 0.4), "effects": [], "debris": Color(0.4, 0.42, 0.45), "capacity": 12},
	"planter": {"hp": 50.0, "break_speed": 4.0, "slowdown": 0.85, "size": Vector3(1.6, 0.45, 0.6), "effects": [], "debris": Color(0.4, 0.38, 0.35), "push": true},
	"crates": {"hp": 30.0, "break_speed": 3.0, "slowdown": 0.9, "size": Vector3(1.2, 1.02, 1.0), "effects": ["litter"], "debris": Color(0.7, 0.55, 0.35), "fuel": 35.0,
		"climb": true, "push": true, "capacity": 8},
	## dailylife: a cash machine against a wall (Economy bank accounts). No art
	## kit piece exists, so `parts` builds it from boxes: [size, center, color].
	"atm": {"hp": 150.0, "break_speed": 10.0, "slowdown": 0.6, "size": Vector3(0.8, 1.7, 0.55), "effects": ["glass"], "debris": Color(0.3, 0.33, 0.36),
		"atm": true, "parts": [
			[Vector3(0.8, 1.7, 0.55), Vector3(0, 0.85, 0), Color("3a4048")],
			[Vector3(0.6, 0.42, 0.04), Vector3(0, 1.28, -0.285), Color("6fc0d8")],
			[Vector3(0.66, 0.08, 0.2), Vector3(0, 1.0, -0.36), Color("23262b")],
			[Vector3(0.8, 0.16, 0.57), Vector3(0, 1.62, 0), Color("c2463a")],
		]},
}
## Damage a thrown prop deals per kg per m/s of impact speed.
const THROW_DAMAGE := 0.5
## Fall acceleration of a thrown prop (m/s^2), the same as a falling body's.
const GRAVITY := 22.0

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
## Fuel poured on it (Verbs pour): it burns even if its kind does not.
var soaked := false
var interact_radius := 1.5
var _fire_fx: Node3D
var _fire_tick := 0.0

## Verb state: what it holds, who hides in it (and where they climbed in
## from), who carries it, and its velocity while thrown.
var contents: Array = []
var occupant := ""
var exit_at := Vector3.ZERO
var carrier: Humanoid = null:
	set(v):
		carrier = v
		_sync_shape()
var _flight := Vector3.ZERO
var _thrower: Node = null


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
	_intact = _load_visual(k.get("mesh", kind))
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
	if k.get("wedge", false):
		add_to_group("door_block")
	add_to_group("interactable")
	interact_radius = maxf(1.5, 0.9 + maxf(k["size"].x, k["size"].z) / 2.0)
	if persist_id != "":
		Game.register(self)


func interact_position() -> Vector3:
	return global_position


func size() -> Vector3:
	return KINDS[kind]["size"]


func display_name() -> String:
	return kind.replace("_", " ")


func verb_props(actor: Humanoid) -> Dictionary:
	if carrier or _flight != Vector3.ZERO:
		return {}
	var k: Dictionary = KINDS[kind]
	var whole := not broken
	return {
		"name": display_name(), "owned": owner_faction != "",
		"breakable": whole and not burning,
		"flammable": whole and not burning and fuel > 0.0,
		"soakable": whole and not burning,
		"liftable": whole and not burning and k.has("mass") and occupant == "",
		"container": whole and k.has("capacity"),
		"has_room": contents.size() < k.get("capacity", 0),
		"has_contents": not contents.is_empty(),
		"content": Items.display_name(contents[-1]["id"]) if not contents.is_empty() else "",
		"hideable": whole and k.get("hide", false),
		"occupied": occupant != "",
		"hiding_me": occupant != "" and occupant == actor.persist_id,
		"climbable": whole and k.get("climb", false),
		"sittable": whole and k.get("sit", false),
		"pushable": whole and k.get("push", false) and occupant == "",
		"sleepable": whole and k.get("sleep", false),
		"rented": Game.world.economy.property.has_home(),
		"atm": whole and k.get("atm", false),
		"bank": Game.world.economy.balance(Economy.bank_of(actor)),
		"cash": actor.money,
		"atm_note": Economy.ATM_NOTE,
		"bank_funds": Game.world.economy.balance(Economy.bank_of(actor)) > 0,
		"cash_on_hand": actor.money > 0,
	}


## As the thing in an actor's hands.
func held_props() -> Dictionary:
	var k: Dictionary = KINDS[kind]
	return {"name": display_name(), "carried": true, "wedge": k.get("wedge", false)}


func ignite() -> void:
	if burning or broken or fuel <= 0.0:
		return
	burning = true
	_fire_fx = _make_fire()
	add_child(_fire_fx)
	Sfx.play("crash", global_position, -6.0, 0.6)


## Poured fuel: more to burn, and a prop that had none now can.
func soak(amount: float) -> void:
	fuel += amount
	soaked = true
	add_to_group("flammable")


## Sets the prop down at a point, on whatever floor is under it.
func place(at: Vector3, yaw: float) -> void:
	_flight = Vector3.ZERO
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * 3.0, Layers.WORLD | Layers.PROP, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	global_position = hit.position if hit else at
	rotation = Vector3(0, yaw, 0)
	_sync_shape()


## Slides the prop along the ground by `offset` unless something is in the way.
func shove(offset: Vector3) -> void:
	var mid := global_position + Vector3.UP * size().y * 0.5
	var reach := offset.length() + maxf(size().x, size().z) * 0.5
	var q := PhysicsRayQueryParameters3D.create(mid, mid + offset.normalized() * reach, Layers.WORLD | Layers.PROP | Layers.VEHICLE, [get_rid()])
	if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		global_position += offset


func launch(velocity: Vector3, thrower: Node) -> void:
	_flight = velocity
	_thrower = thrower
	_sync_shape()


func _sync_shape() -> void:
	if _shape:
		_shape.set_deferred("disabled", broken or carrier != null or _flight != Vector3.ZERO)


func _physics_process(delta: float) -> void:
	if carrier:
		global_transform = Transform3D(carrier.global_basis, carrier.global_position + carrier.forward() * 0.6 + Vector3.UP * 0.55)
	elif _flight != Vector3.ZERO:
		_fly(delta)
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


## Ballistic flight: whatever it strikes takes the blow; something that
## breaks lets it through, anything else stops it and it drops there.
func _fly(delta: float) -> void:
	_flight.y -= GRAVITY * delta
	var from := global_position + Vector3.UP * size().y * 0.5
	var exclude: Array[RID] = [get_rid()]
	if _thrower is CollisionObject3D:
		exclude.append(_thrower.get_rid())
	var q := PhysicsRayQueryParameters3D.create(from, from + _flight * delta, Layers.SHOT_MASK, exclude)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		global_position += _flight * delta
		return
	var target: Object = hit.collider
	if target.has_method("take_damage"):
		var amount: float = KINDS[kind].get("mass", 5.0) * _flight.length() * THROW_DAMAGE
		if target is Humanoid:
			target.take_damage(minf(amount, 25.0), _thrower, hit.position, _flight.normalized(), "melee")
		else:
			target.take_damage(amount, _thrower, hit.position, _flight.normalized())
		Sfx.play("impact", hit.position, -2.0, 0.7)
	if target is Destructible and target.broken:
		_flight *= 0.6
		global_position += _flight * delta
		return
	var back: Vector3 = hit.position - _flight.normalized() * maxf(size().x, size().z) * 0.6
	_thrower = null
	place(Vector3(back.x, hit.position.y, back.z), rotation.y)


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
	add_child(Fx.smolder(KINDS[kind]["size"]))


func _make_fire() -> Node3D:
	return Fx.fire(KINDS[kind]["size"])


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
	if KINDS[kind].has("parts"):
		return _parts(KINDS[kind]["parts"])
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


## A visual built from colored boxes, for kinds with no art kit piece.
static func _parts(parts: Array) -> Node3D:
	var root := Node3D.new()
	for p in parts:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[0]
		m.mesh = bm
		m.position = p[1]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = p[2]
		m.material_override = mat
		root.add_child(m)
	return root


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
		Sfx.play("glass", at, 4.0)
		Fx.burst(at, dir, Color(0.85, 0.95, 1.0), 30, 4.0, 0.06, 0.9)
	else:
		Sfx.play("crash", at, -2.0)
	Events.noise.emit(at, 18.0, "glass" if "glass" in k["effects"] else "crash", cause)
	Events.prop_broken.emit(self, cause)


func _apply_broken(v: bool) -> void:
	broken = v
	_intact.visible = not v
	if _broken_visual:
		_broken_visual.visible = v
	if v and carrier:
		carrier.carry(null)
	if v and occupant != "" and Game.entity(occupant):
		Verbs.run(Game.entity(occupant), {"verb": "leave", "target": self, "held": null})
	_sync_shape()
	var k: Dictionary = KINDS[kind]
	if v and "light" in k["effects"]:
		remove_from_group("street_light")
		$Light.light_energy = 0.0
	if v and "water" in k["effects"]:
		_fx.append(_water_jet())
	if v and "litter" in k["effects"]:
		_fx.append(_litter())
	if v and (k.has("fuel") or soaked) and fuel <= 0.0:
		_fx.append(_char())


## Burnt out: the wreck is charred but keeps its shape, over a scorch mark.
func _char() -> Node:
	var charred := StandardMaterial3D.new()
	charred.albedo_color = Color(0.04, 0.035, 0.03, 0.62)
	charred.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	charred.roughness = 1.0
	var wreck := _broken_visual if _broken_visual else _intact
	for mi: MeshInstance3D in wreck.find_children("*", "MeshInstance3D", true, false):
		mi.material_overlay = charred
	var scorch := CarFx.scorch()
	var foot: float = maxf(KINDS[kind]["size"].x, KINDS[kind]["size"].z)
	scorch.size = Vector3(foot + 1.6, 2.0, foot + 1.6)
	add_child(scorch)
	return scorch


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
	return {"broken": broken, "hp": hp, "burning": burning, "fuel": snappedf(fuel, 0.01), "heat": snappedf(heat, 0.01),
		"soaked": soaked, "pos": SaveSystem.arr(global_position), "rot": rotation.y, "contents": contents.duplicate(true),
		"occupant": occupant, "exit_at": SaveSystem.arr(exit_at)}


func load_state(d: Dictionary) -> void:
	hp = d["hp"]
	fuel = d.get("fuel", fuel)
	heat = d.get("heat", 0.0)
	if d.get("soaked", false):
		soak(0.0)
	if d.has("pos"):
		_flight = Vector3.ZERO
		global_position = SaveSystem.v3(d["pos"])
		rotation.y = d["rot"]
		contents = d["contents"].duplicate(true)
		occupant = d["occupant"]
		exit_at = SaveSystem.v3(d["exit_at"])
	if d.get("burning", false) and not burning:
		ignite()
	if d["broken"] != broken:
		_apply_broken(d["broken"])
	_sync_shape()
