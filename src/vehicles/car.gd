class_name Car
extends VehicleBody3D
## Arcade-tuned drivable car. Ramming is resolved through a bumper sensor so
## pedestrians and breakable props get hit instead of acting as walls.
## Health drives the look: smoke, darkened panels and lost bumpers as it
## drops; at zero the car is a wreck that burns, then explodes (CarFire).

const WHEEL_PATH := "res://assets/generated/wheel.glb"
const WHEEL_RADIUS := 0.36
## model -> asset and handling. Shape numbers (hubs, lights, collision) come
## from the asset's AssetMeta entry.
const MODELS := {
	"sedan": {"asset": "car_sedan", "mass": 1150.0, "engine": 5200.0, "top_speed": 30.0},
	"hatch": {"asset": "car_hatch", "mass": 980.0, "engine": 4500.0, "top_speed": 28.0},
	"van": {"asset": "car_van", "mass": 1650.0, "engine": 6600.0, "top_speed": 25.0},
	"police": {"asset": "car_police", "mass": 1250.0, "engine": 6900.0, "top_speed": 36.0},
}
const MAX_BRAKE := 95.0
const MAX_STEER := 0.55
const GRIP := 2.4
## Sideways speed (m/s) past which the tires squeal.
const SKID_SLIDE := 3.0
const CARJACK_SPEED := 4.0
const SMOKE_HEALTH := 60.0
const HEAVY_SMOKE_HEALTH := 30.0
## A hit with this speed change knocks off the bumper on that end.
const BUMPER_DV := 10.0
const BURNT := Color(0.07, 0.06, 0.055)
## Body lean from weight transfer: radians per m/s^2 of acceleration (pitch
## from braking and throttle, roll from cornering), capped, and how fast the
## springs settle (1/s).
const LEAN := {"pitch": 0.0045, "roll": 0.006, "max": 0.06, "rate": 7.0}

@export var persist_id := ""
@export var model := "sedan"
@export var paint := Color("3f7f86")
@export var owner_faction := ""

var throttle := 0.0
var steer := 0.0
var handbrake := false
## Intent: run the light bar and siren (police models only).
var siren := false
var driver: Humanoid = null
var health := 100.0
var wheels := {}
## Bumper node names knocked off this car.
var lost_parts: Array[String] = []
var fire: CarFire

var _spec: Dictionary
var _meta: Dictionary
var _steer_smooth := 0.0
var _prev_velocity := Vector3.ZERO
var _braking := false
var _engine: AudioStreamPlayer3D
var _skid: AudioStreamPlayer3D
var _smoke: CPUParticles3D
var _visual: Node3D
var _paint_mats: Array[StandardMaterial3D] = []
var _glass_mats: Array[StandardMaterial3D] = []
var _head_mat: StandardMaterial3D
var _tail_mat: StandardMaterial3D
var _headlights: Array[SpotLight3D] = []
var _siren_lights: Array[OmniLight3D] = []
var _siren_mats: Array[StandardMaterial3D] = []
var _siren_audio: AudioStreamPlayer3D
var _look := []
var _last_attacker: Node = null
## Rear wheel -> ground point where its current skid mark started.
var _mark_from := {}


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("car")
	_spec = MODELS[model]
	_meta = AssetMeta.get_asset(_spec["asset"])
	mass = _spec["mass"]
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
	_build_lights()
	_engine = AudioStreamPlayer3D.new()
	_engine.stream = Sfx.stream("engine")
	_engine.volume_db = -14.0
	add_child(_engine)
	_skid = AudioStreamPlayer3D.new()
	_skid.stream = Sfx.stream("skid")
	_skid.volume_db = -8.0
	add_child(_skid)
	_smoke = _make_smoke()
	add_child(_smoke)
	fire = CarFire.new()
	fire.name = "Fire"
	add_child(fire)
	if persist_id != "":
		Game.register(self)


func _build_body() -> void:
	for box in _meta["collision_godot"]:
		var shape := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = AssetMeta.vec(box["size"])
		shape.shape = b
		shape.position = AssetMeta.vec(box["center"])
		add_child(shape)
	_visual = (load("res://assets/generated/%s.glb" % _spec["asset"]) as PackedScene).instantiate()
	for mi: MeshInstance3D in _visual.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m: Material = mi.mesh.surface_get_material(s)
			if m == null:
				continue
			var own := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
			match m.resource_name:
				"CarPaint":
					own.albedo_color = paint
					_paint_mats.append(own)
				"Glass":
					own.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					own.albedo_color.a = 0.55
					_glass_mats.append(own)
				"Headlight":
					own.emission_enabled = true
					own.emission = Color(1.0, 0.95, 0.8)
					own.emission_energy_multiplier = 0.0
					_head_mat = own
				"Taillight":
					own.emission_enabled = true
					own.emission = Color(1.0, 0.1, 0.06)
					own.emission_energy_multiplier = 0.0
					_tail_mat = own
				"AccentRed", "GoodsBlue":
					own.emission_enabled = true
					own.emission = own.albedo_color
					own.emission_energy_multiplier = 0.0
					_siren_mats.append(own)
				_:
					continue
			mi.set_surface_override_material(s, own)
	add_child(_visual)


func _build_wheels() -> void:
	var hubs: Dictionary = _meta["wheel_hubs_godot"]
	var hub_names := {"fl": "Front_Left", "fr": "Front_Right", "rl": "Rear_Left", "rr": "Rear_Right"}
	var wheel_scene := load(WHEEL_PATH) as PackedScene
	for key in hub_names:
		var w := VehicleWheel3D.new()
		w.name = "wheel_" + key
		w.position = AssetMeta.vec(hubs[hub_names[key]])
		w.wheel_radius = WHEEL_RADIUS
		w.wheel_rest_length = 0.16
		w.suspension_travel = 0.18
		w.suspension_stiffness = 38.0 * mass / 1150.0
		w.suspension_max_force = 9000.0 * mass / 1150.0
		w.damping_compression = 0.45
		w.damping_relaxation = 0.6
		w.wheel_friction_slip = GRIP
		w.wheel_roll_influence = 0.08
		w.use_as_steering = key.begins_with("f")
		w.use_as_traction = key.begins_with("r")
		w.add_child(wheel_scene.instantiate())
		add_child(w)
		wheels[key] = w


func _build_bumper() -> void:
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = Layers.ACTOR | Layers.PROP
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var size: Vector3 = AssetMeta.vec(_meta["size_godot"])
	box.size = Vector3(size.x + 0.25, 1.2, size.z + 0.5)
	shape.shape = box
	shape.position.y = 0.8
	area.add_child(shape)
	add_child(area)
	area.body_entered.connect(_on_bumper)


func _build_lights() -> void:
	for p in _meta["headlights_godot"]:
		var l := SpotLight3D.new()
		l.position = AssetMeta.vec(p) + Vector3(0, 0, -0.1)
		l.rotation.x = deg_to_rad(-9.0)
		l.light_color = Color(1.0, 0.94, 0.8)
		l.light_energy = 8.0
		l.spot_range = 22.0
		l.spot_angle = 32.0
		l.spot_attenuation = 0.8
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_headlights.append(l)
	if not _meta.has("siren_red_godot"):
		return
	for key in ["siren_red_godot", "siren_blue_godot"]:
		var l := OmniLight3D.new()
		l.position = AssetMeta.vec(_meta[key]) + Vector3.UP * 0.3
		l.light_color = Color(1.0, 0.12, 0.1) if key == "siren_red_godot" else Color(0.15, 0.35, 1.0)
		l.light_energy = 0.0
		l.omni_range = 9.0
		l.shadow_enabled = false
		add_child(l)
		_siren_lights.append(l)
	_siren_audio = AudioStreamPlayer3D.new()
	_siren_audio.stream = Sfx.stream("siren")
	_siren_audio.volume_db = -4.0
	_siren_audio.unit_size = 20.0
	_siren_audio.max_distance = 140.0
	add_child(_siren_audio)


func _make_smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 24
	p.lifetime = 1.6
	p.direction = Vector3.UP
	p.spread = 15.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.0
	p.gravity = Vector3(0, 0.6, 0)
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.5
	var sm := SphereMesh.new()
	sm.radius = 0.32
	sm.height = 0.64
	sm.radial_segments = 8
	sm.rings = 4
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.2, 0.2, 0.2, 0.55)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.material = smat
	p.mesh = sm
	var front: float = AssetMeta.vec(_meta["headlights_godot"][0]).z
	p.position = Vector3(0, 1.0, front + 0.6)
	p.emitting = false
	return p


func speed() -> float:
	return linear_velocity.length()


func forward_speed() -> float:
	return -global_basis.z.dot(linear_velocity)


func top_speed() -> float:
	return _spec["top_speed"]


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


func headlights_on() -> bool:
	return _headlights[0].visible


func brake_lights_on() -> bool:
	return _tail_mat.emission_energy_multiplier >= 2.0


func siren_lit() -> bool:
	return _siren_lights.any(func(l): return l.light_energy > 0.0)


func siren_sounding() -> bool:
	return _siren_audio != null and _siren_audio.playing


## Bumper parts still attached, by node name.
func has_part(part: String) -> bool:
	return part not in lost_parts


func _physics_process(delta: float) -> void:
	var fwd_speed := forward_speed()
	var top: float = _spec["top_speed"]
	var t := throttle if not disabled() else 0.0
	var speed_factor := clampf(1.0 - absf(fwd_speed) / top, 0.0, 1.0)
	_braking = false
	if t > 0.0 and fwd_speed < -1.0 or t < 0.0 and fwd_speed > 1.0:
		engine_force = 0.0
		brake = MAX_BRAKE * absf(t)
		_braking = true
	else:
		# VehicleBody3D pushes along +Z; this car's front is -Z.
		engine_force = -t * _spec["engine"] * (0.35 + 0.65 * speed_factor) * (1.0 if t > 0 else 0.6)
		brake = 0.0
	if driver == null and throttle == 0.0:
		brake = 8.0
	var steer_limit := MAX_STEER * lerpf(1.0, 0.22, clampf(absf(fwd_speed) / 22.0, 0, 1))
	_steer_smooth = move_toward(_steer_smooth, steer * steer_limit, delta * 3.2)
	steering = _steer_smooth
	for key in ["rl", "rr"]:
		wheels[key].wheel_friction_slip = GRIP * 0.4 if handbrake else GRIP
		wheels[key].brake = 25.0 if handbrake else 0.0
	_braking = _braking or handbrake and absf(fwd_speed) > 0.5
	# Downforce and roll damping keep the arcade car planted at speed.
	apply_central_force(Vector3.DOWN * linear_velocity.length() * 90.0)
	var roll_rate := global_basis.z.dot(angular_velocity)
	apply_torque(-global_basis.z * roll_rate * mass * 1.5)
	_engine.pitch_scale = 0.7 + absf(fwd_speed) / top * 1.6 + absf(t) * 0.15
	var sliding := absf(global_basis.x.dot(linear_velocity)) > SKID_SLIDE or handbrake and absf(fwd_speed) > SKID_SLIDE
	sliding = sliding and not disabled() and wheels["rl"].is_in_contact()
	if sliding != _skid.playing:
		if sliding:
			_skid.play()
		else:
			_skid.stop()
	_mark(sliding)
	_lean(delta)
	_prev_velocity = linear_velocity
	_update_look()


func _lean(delta: float) -> void:
	var accel := (linear_velocity - _prev_velocity) / delta
	var cap: float = LEAN["max"]
	var want := Vector3(
		clampf(-global_basis.z.dot(accel) * LEAN["pitch"], -cap, cap), 0.0,
		clampf(global_basis.x.dot(accel) * LEAN["roll"], -cap, cap))
	if disabled():
		want = Vector3.ZERO
	_visual.rotation = _visual.rotation.lerp(want, 1.0 - exp(-delta * LEAN["rate"]))


func _mark(sliding: bool) -> void:
	for key in ["rl", "rr"]:
		var w: VehicleWheel3D = wheels[key]
		if not sliding or not w.is_in_contact() or Game.world == null:
			_mark_from.erase(key)
			continue
		var at := w.global_position + Vector3.DOWN * (WHEEL_RADIUS - 0.02)
		if not _mark_from.has(key):
			_mark_from[key] = at
		elif at.distance_to(_mark_from[key]) >= SkidMarks.STEP:
			SkidMarks.of(Game.world).lay(_mark_from[key], at)
			_mark_from[key] = at


## Material and particle setters dirty GPU state even when the value is
## unchanged, so the look is applied only when its inputs change.
func _update_look() -> void:
	var lit := driver != null and not disabled()
	var night := _night()
	var siren_on := siren and not disabled() and not _siren_lights.is_empty()
	var red_phase := fmod(Game.sim_time * 2.5, 1.0) < 0.5
	var smoke := 0 if health >= SMOKE_HEALTH or fire.burning() else (2 if health < HEAVY_SMOKE_HEALTH else 1)
	var wear := 1.0 if fire.exploded else snappedf(clampf((SMOKE_HEALTH - health) / SMOKE_HEALTH, 0.0, 1.0) * 0.45, 0.05)
	var look := [lit and night, _braking and lit, night and lit, siren_on, siren_on and red_phase, smoke, wear]
	if look == _look:
		return
	_look = look
	for l in _headlights:
		l.visible = lit and night
	_head_mat.emission_energy_multiplier = 3.0 if lit and night else 0.0
	_tail_mat.emission_energy_multiplier = (3.0 if _braking else (0.7 if night else 0.0)) if lit else 0.0
	_smoke.emitting = smoke > 0
	if smoke > 0:
		_smoke.amount = 32 if smoke == 2 else 16
		(_smoke.mesh.material as StandardMaterial3D).albedo_color = Color(0.1, 0.1, 0.1, 0.7) if smoke == 2 else Color(0.55, 0.55, 0.55, 0.45)
	if not _siren_lights.is_empty():
		_siren_lights[0].light_energy = 6.0 if siren_on and red_phase else 0.0
		_siren_lights[1].light_energy = 6.0 if siren_on and not red_phase else 0.0
		_siren_mats[0].emission_energy_multiplier = 4.0 if siren_on and red_phase else 0.0
		_siren_mats[1].emission_energy_multiplier = 4.0 if siren_on and not red_phase else 0.0
		if siren_on != _siren_audio.playing:
			if siren_on:
				_siren_audio.play()
			else:
				_siren_audio.stop()
	for m in _paint_mats:
		m.albedo_color = paint.lerp(BURNT, wear)
		m.roughness = lerpf(0.35, 1.0, wear)
		m.metallic = lerpf(0.2, 0.0, wear)
	if fire.exploded:
		for m in _glass_mats:
			m.albedo_color = Color(0.04, 0.04, 0.04, 0.9)


## Same rule as World's street lights: lamps are on while the sun is low.
static func _night() -> bool:
	if Game.world == null:
		return false
	var day := sin((Game.world.hour() - 6.0) / 12.0 * PI)
	return day < 0.18


## The one path every kind of damage takes. A car brought to zero becomes
## a wreck and starts to burn.
func hurt(amount: float, cause: Node = null) -> void:
	if cause:
		_last_attacker = cause
	if disabled():
		return
	health = maxf(health - amount, 0.0)
	if disabled():
		fire.ignite(_last_attacker)


func lose_part(part: String) -> void:
	if part in lost_parts:
		return
	lost_parts.append(part)
	var node := _visual.get_node_or_null(part) as Node3D
	if node == null:
		return
	node.visible = false
	var at: Vector3 = node.global_position + Vector3.UP * 0.3
	Fx.burst(at, Vector3.UP, Color(0.15, 0.16, 0.17), 14, 4.0, 0.16, 1.2)


func _on_body_entered(other: Node) -> void:
	if other is WallBody:
		other.rammed.call_deferred(self, _prev_velocity)
	var dv_vec := _prev_velocity - linear_velocity
	var dv := dv_vec.length()
	if dv < 4.0:
		return
	var at := global_position + Vector3.UP
	hurt(dv * 2.2, null)
	if dv >= BUMPER_DV or health < HEAVY_SMOKE_HEALTH:
		lose_part("BumperFront" if (global_basis.inverse() * dv_vec).z < 0.0 else "BumperRear")
	Sfx.play("crash", at, clampf(dv - 6.0, -10.0, 6.0))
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
		hurt(4.0, null)


func take_damage(amount: float, source: Node, at: Vector3, _dir: Vector3) -> void:
	hurt(amount * 0.25, source)
	var owner_id: String = Game.world.factions.owner_of(self)
	if source and owner_id != "" and owner_id != source.get("persist_id"):
		Game.world.law.commit(source, "vandalism", at, owner_faction)
	Fx.burst(at, Vector3.UP, Color(1, 0.8, 0.4), 6, 5.0, 0.04, 0.2)
	Sfx.play("impact", at)


func save_state() -> Dictionary:
	return {
		"pos": SaveSystem.arr(global_position), "basis": [SaveSystem.arr(global_basis.x), SaveSystem.arr(global_basis.y), SaveSystem.arr(global_basis.z)],
		"health": health, "lost": lost_parts.duplicate(), "fire": fire.save_state(),
	}


func load_state(d: Dictionary) -> void:
	var b := Basis(SaveSystem.v3(d["basis"][0]), SaveSystem.v3(d["basis"][1]), SaveSystem.v3(d["basis"][2])).orthonormalized()
	global_transform = Transform3D(b, SaveSystem.v3(d["pos"]))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	health = d["health"]
	for part in d.get("lost", []):
		lose_part(part)
	fire.load_state(d.get("fire", {}))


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
	Sfx.play("door", global_position)
