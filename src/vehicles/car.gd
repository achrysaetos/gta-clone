class_name Car
extends VehicleBody3D
## Arcade-tuned drivable car. Ramming is resolved through a bumper sensor so
## pedestrians and breakable props get hit instead of acting as walls.

const BODY_PATH := "res://assets/generated/car_sedan.glb"
const WHEEL_PATH := "res://assets/generated/wheel.glb"
const WHEELS := {
	"fl": Vector3(-0.8, 0.36, -1.38), "fr": Vector3(0.8, 0.36, -1.38),
	"rl": Vector3(-0.8, 0.36, 1.32), "rr": Vector3(0.8, 0.36, 1.32),
}
const WHEEL_RADIUS := 0.36
const MAX_ENGINE := 5200.0
const MAX_BRAKE := 95.0
const MAX_STEER := 0.55
const TOP_SPEED := 30.0
const GRIP := 2.4
const CARJACK_SPEED := 4.0

@export var persist_id := ""
@export var paint := Color("3f7f86")
@export var owner_faction := ""

var throttle := 0.0
var steer := 0.0
var handbrake := false
var driver: Humanoid = null
var health := 100.0
var wheels := {}

var _steer_smooth := 0.0
var _prev_velocity := Vector3.ZERO
var _engine: AudioStreamPlayer3D
var _smoke: CPUParticles3D
var _visual: Node3D


func _ready() -> void:
	add_to_group("interactable")
	mass = 1150.0
	collision_layer = Layers.VEHICLE
	collision_mask = Layers.WORLD | Layers.VEHICLE | Layers.PROP
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.05, 0)
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	_build_body()
	_build_wheels()
	_build_bumper()
	_engine = AudioStreamPlayer3D.new()
	_engine.stream = Sfx.stream("engine")
	_engine.volume_db = -14.0
	add_child(_engine)
	_smoke = CPUParticles3D.new()
	_smoke.amount = 24
	_smoke.lifetime = 1.6
	_smoke.direction = Vector3.UP
	_smoke.spread = 15.0
	_smoke.initial_velocity_min = 1.0
	_smoke.initial_velocity_max = 2.0
	_smoke.gravity = Vector3(0, 0.6, 0)
	_smoke.scale_amount_min = 1.0
	_smoke.scale_amount_max = 2.5
	var sm := SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.4
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.2, 0.2, 0.2, 0.55)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.material = smat
	_smoke.mesh = sm
	_smoke.position = Vector3(0, 1.0, -1.6)
	_smoke.emitting = false
	add_child(_smoke)
	if persist_id != "":
		Game.register(self)


func _build_body() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 0.8, 4.3)
	shape.shape = box
	shape.position = Vector3(0, 0.75, 0)
	add_child(shape)
	var cabin := CollisionShape3D.new()
	var cbox := BoxShape3D.new()
	cbox.size = Vector3(1.6, 0.5, 2.2)
	cabin.shape = cbox
	cabin.position = Vector3(0, 1.4, 0.2)
	add_child(cabin)
	if ResourceLoader.exists(BODY_PATH):
		_visual = (load(BODY_PATH) as PackedScene).instantiate()
		for mi in _visual.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				var m: Material = mi.mesh.surface_get_material(s)
				if m and m.resource_name == "CarPaint":
					var pm := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
					pm.albedo_color = paint
					mi.set_surface_override_material(s, pm)
				elif m and m.resource_name == "Glass":
					var gm := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
					gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					gm.albedo_color.a = 0.55
					mi.set_surface_override_material(s, gm)
	else:
		_visual = Node3D.new()
		var lower := MeshInstance3D.new()
		var lb := BoxMesh.new()
		lb.size = Vector3(1.8, 0.7, 4.3)
		lower.mesh = lb
		lower.position.y = 0.7
		var mat := StandardMaterial3D.new()
		mat.albedo_color = paint
		mat.roughness = 0.35
		lower.material_override = mat
		var upper := MeshInstance3D.new()
		var ub := BoxMesh.new()
		ub.size = Vector3(1.55, 0.5, 2.1)
		upper.mesh = ub
		upper.position = Vector3(0, 1.3, 0.2)
		var gmat := StandardMaterial3D.new()
		gmat.albedo_color = Color(0.2, 0.25, 0.3)
		upper.material_override = gmat
		_visual.add_child(lower)
		_visual.add_child(upper)
	add_child(_visual)


func _build_wheels() -> void:
	var hubs: Dictionary = AssetMeta.get_asset("car_sedan").get("wheel_hubs_godot", {})
	var hub_names := {"fl": "Front_Left", "fr": "Front_Right", "rl": "Rear_Left", "rr": "Rear_Right"}
	for key in WHEELS:
		var w := VehicleWheel3D.new()
		w.name = "wheel_" + key
		w.position = AssetMeta.vec(hubs[hub_names[key]]) if hubs.has(hub_names[key]) else WHEELS[key]
		w.wheel_radius = WHEEL_RADIUS
		w.wheel_rest_length = 0.16
		w.suspension_travel = 0.18
		w.suspension_stiffness = 38.0
		w.suspension_max_force = 9000.0
		w.damping_compression = 0.45
		w.damping_relaxation = 0.6
		w.wheel_friction_slip = GRIP
		w.wheel_roll_influence = 0.08
		w.use_as_steering = key.begins_with("f")
		w.use_as_traction = key.begins_with("r")
		if ResourceLoader.exists(WHEEL_PATH):
			w.add_child((load(WHEEL_PATH) as PackedScene).instantiate())
		else:
			var m := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = WHEEL_RADIUS
			cyl.bottom_radius = WHEEL_RADIUS
			cyl.height = 0.24
			m.mesh = cyl
			m.rotation_degrees.z = 90
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.08, 0.08, 0.09)
			m.material_override = mat
			w.add_child(m)
		add_child(w)
		wheels[key] = w


func _build_bumper() -> void:
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = Layers.ACTOR | Layers.PROP
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.1, 1.2, 4.9)
	shape.shape = box
	shape.position.y = 0.8
	area.add_child(shape)
	add_child(area)
	area.body_entered.connect(_on_bumper)


func speed() -> float:
	return linear_velocity.length()


func forward_speed() -> float:
	return -global_basis.z.dot(linear_velocity)


func set_driver(h: Humanoid) -> void:
	driver = h
	if h:
		_engine.play()
	else:
		_engine.stop()
		throttle = 0.0
		steer = 0.0
		handbrake = true


func seat_transform() -> Transform3D:
	return global_transform * Transform3D(Basis.IDENTITY, Vector3(-0.38, 0.35, 0.25))


func exit_position() -> Vector3:
	return global_transform * Vector3(-1.7, 0.1, 0.2)


func disabled() -> bool:
	return health <= 0.0


func _physics_process(delta: float) -> void:
	var fwd_speed := forward_speed()
	var t := throttle if not disabled() else 0.0
	var speed_factor := clampf(1.0 - absf(fwd_speed) / TOP_SPEED, 0.0, 1.0)
	if t > 0.0 and fwd_speed < -1.0 or t < 0.0 and fwd_speed > 1.0:
		engine_force = 0.0
		brake = MAX_BRAKE * absf(t)
	else:
		# VehicleBody3D pushes along +Z; this car's front is -Z.
		engine_force = -t * MAX_ENGINE * (0.35 + 0.65 * speed_factor) * (1.0 if t > 0 else 0.6)
		brake = 0.0
	if driver == null and throttle == 0.0:
		brake = 8.0
	var steer_limit := MAX_STEER * lerpf(1.0, 0.22, clampf(absf(fwd_speed) / 22.0, 0, 1))
	_steer_smooth = move_toward(_steer_smooth, steer * steer_limit, delta * 3.2)
	steering = _steer_smooth
	for key in ["rl", "rr"]:
		wheels[key].wheel_friction_slip = GRIP * 0.4 if handbrake else GRIP
		wheels[key].brake = 25.0 if handbrake else 0.0
	# Downforce and roll damping keep the arcade car planted at speed.
	apply_central_force(Vector3.DOWN * linear_velocity.length() * 90.0)
	var roll_rate := global_basis.z.dot(angular_velocity)
	apply_torque(-global_basis.z * roll_rate * mass * 1.5)
	_engine.pitch_scale = 0.7 + absf(fwd_speed) / TOP_SPEED * 1.6 + absf(t) * 0.15
	_smoke.emitting = health < 40.0
	_prev_velocity = linear_velocity


func _on_body_entered(other: Node) -> void:
	var dv := (_prev_velocity - linear_velocity).length()
	if dv < 4.0:
		return
	var at := global_position + Vector3.UP
	health = maxf(health - dv * 2.2, 0.0)
	Sfx.play_at("crash", at, clampf(dv - 6.0, -10.0, 6.0))
	Fx.burst(at, Vector3.UP, Color(0.6, 0.6, 0.62), 10, dv * 0.5, 0.08, 0.7)
	Events.noise.emit(at, 20.0 + dv * 2.0, "crash", driver)
	if driver == Game.player:
		Fx.shake(clampf(dv * 0.05, 0.1, 0.8))


## Closing speed (m/s) above which hitting a person hurts them. Brushing past
## someone beside the car closes slowly and only shoves them.
const HIT_SPEED := 4.0


func _on_bumper(other: Node) -> void:
	var v := linear_velocity.length()
	if other is Humanoid and other.vehicle == null:
		var to: Vector3 = other.global_position - global_position
		to.y = 0
		var closing := linear_velocity.dot(to.normalized())
		var dir := linear_velocity.normalized()
		if closing > HIT_SPEED:
			other.take_damage(closing * 7.0, driver, other.global_position + Vector3.UP, dir)
			other.velocity += dir * closing * 0.8 + Vector3.UP * 3.0
			linear_velocity *= 0.92
		elif v > 0.5:
			other.velocity += to.normalized() * 2.0
	elif other.has_method("smash") and v > other.break_speed:
		other.smash(driver, linear_velocity)
		linear_velocity *= other.slowdown
		health = maxf(health - 4.0, 0.0)


func take_damage(amount: float, source: Node, at: Vector3, _dir: Vector3) -> void:
	health = maxf(health - amount * 0.25, 0.0)
	var owner_id: String = Game.world.factions.owner_of(self)
	if source and owner_id != "" and owner_id != source.get("persist_id"):
		Game.world.law.commit(source, "vandalism", at, owner_faction)
	Fx.burst(at, Vector3.UP, Color(1, 0.8, 0.4), 6, 5.0, 0.04, 0.2)
	Sfx.play_at("impact", at)


func save_state() -> Dictionary:
	return {
		"pos": SaveSystem.arr(global_position), "basis": [SaveSystem.arr(global_basis.x), SaveSystem.arr(global_basis.y), SaveSystem.arr(global_basis.z)],
		"health": health,
	}


func load_state(d: Dictionary) -> void:
	var b := Basis(SaveSystem.v3(d["basis"][0]), SaveSystem.v3(d["basis"][1]), SaveSystem.v3(d["basis"][2])).orthonormalized()
	global_transform = Transform3D(b, SaveSystem.v3(d["pos"]))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	health = d["health"]


func interact_position() -> Vector3:
	return exit_position()


var interact_radius := 2.2


func interact_options(actor: Humanoid) -> Array:
	if actor.vehicle or disabled():
		return []
	if driver:
		if speed() > CARJACK_SPEED:
			return []
		return [{"action": "interact", "label": "Carjack", "crime": true}]
	if owner_faction != "" and Game.world.factions.owner_of(self) != actor.persist_id:
		return [{"action": "interact", "label": "Steal car", "crime": true}]
	return [{"action": "interact", "label": "Drive"}]


func interact(actor: Humanoid, action: String) -> void:
	var opts := interact_options(actor)
	if opts.is_empty() or action != "interact":
		return
	if driver:
		# Pulled out first, so the victim is on foot to witness the theft.
		var victim := driver
		victim.exit_vehicle()
		victim.global_position -= global_basis.x * 0.8
	if opts[0].get("crime", false):
		Game.world.law.commit(actor, "car_theft", global_position, owner_faction)
		Game.world.factions.transfer(self, actor.persist_id)
	actor.enter_vehicle(self)
	Sfx.play_at("door", global_position)
