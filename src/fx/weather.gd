class_name Weather
extends Node3D
## Rain state of the world. `raining` is the persisted fact; `wet` follows it
## over a few seconds and drives the shared `wetness` shader global, the rain
## particles around the camera and the overcast grade in World.

## Seconds for the streets to soak through or dry out.
const SOAK_SECONDS := 8.0

var persist_id := "weather"
var raining := false:
	set(v):
		raining = v
		if is_inside_tree():
			_rain.emitting = v
			_rain.visible = v
var wet := 0.0

var _rain: GPUParticles3D


func _ready() -> void:
	_rain = GPUParticles3D.new()
	_rain.name = "Rain"
	_rain.amount = 6000
	_rain.lifetime = 0.9
	_rain.preprocess = 0.9
	_rain.visibility_aabb = AABB(Vector3(-45, -30, -45), Vector3(90, 60, 90))
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(40, 1, 40)
	pm.direction = Vector3(0.12, -1, 0.05)
	pm.spread = 2.0
	pm.initial_velocity_min = 26.0
	pm.initial_velocity_max = 32.0
	pm.gravity = Vector3.ZERO
	_rain.process_material = pm
	var streak := QuadMesh.new()
	streak.size = Vector2(0.025, 0.7)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.78, 0.84, 0.92, 0.35)
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	sm.billboard_keep_scale = true
	streak.material = sm
	_rain.draw_pass_1 = streak
	_rain.emitting = raining
	_rain.visible = raining
	add_child(_rain)
	Game.register(self)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_weather"):
		raining = not raining
		Events.toast.emit("Rain" if raining else "Clear skies")


func _process(delta: float) -> void:
	wet = move_toward(wet, 1.0 if raining else 0.0, delta / SOAK_SECONDS)
	RenderingServer.global_shader_parameter_set("wetness", wet)
	var cam := get_viewport().get_camera_3d()
	if cam and Game.world and Game.world.camera:
		var focus: Vector3 = Game.world.camera.target.global_position if Game.world.camera.target else cam.global_position
		_rain.global_position = focus + Vector3.UP * 22.0


func save_state() -> Dictionary:
	return {"raining": raining}


func load_state(d: Dictionary) -> void:
	raining = d["raining"]
	wet = 1.0 if raining else 0.0
	_rain.restart()
	_rain.emitting = raining
	_rain.visible = raining
