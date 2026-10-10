class_name IsoCamera
extends Camera3D
## Angled orthographic follow camera with zoom, rotation steps, velocity
## look-ahead and trauma-based shake. The step and wheel sensitivity are the
## player's settings.

const PITCH := -40.0
const DISTANCE := 60.0
const ZOOM_MIN := 12.0
const ZOOM_MAX := 42.0
## Wheel zoom per notch at sensitivity 1.0.
const ZOOM_STEP := 2.0

var target: Node3D
var yaw := 45.0
var zoom := 22.0
## Degrees below the horizon; steeper looks down between tall buildings.
var pitch := PITCH
var _pitch_smooth := PITCH
var _yaw_smooth := 45.0
var _zoom_smooth := 22.0
var _focus := Vector3.ZERO
var _trauma := 0.0


func _ready() -> void:
	projection = PROJECTION_ORTHOGONAL
	near = 1.0
	far = 200.0
	current = true


func shake(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)


func rotate_step(dir: int) -> void:
	yaw += float(Settings.value("rotate_step")) * dir


func zoom_step(dir: int) -> void:
	zoom = clampf(zoom + ZOOM_STEP * float(Settings.value("zoom_sensitivity")) * dir, ZOOM_MIN, ZOOM_MAX)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("zoom_in"):
		zoom_step(-1)
	elif event.is_action_pressed("zoom_out"):
		zoom_step(1)
	elif event.is_action_pressed("cam_rotate_left"):
		rotate_step(-1)
	elif event.is_action_pressed("cam_rotate_right"):
		rotate_step(1)


## The camera's ground-plane basis: forward and right as seen on screen.
func ground_axes() -> Array[Vector3]:
	var y := deg_to_rad(_yaw_smooth)
	var fwd := Vector3(-sin(y), 0, -cos(y))
	var right := Vector3(cos(y), 0, -sin(y))
	return [fwd, right]


func snap() -> void:
	_yaw_smooth = yaw
	_zoom_smooth = zoom
	_pitch_smooth = pitch
	if target:
		_focus = _target_point()
	_place()


func _target_point() -> Vector3:
	var p := target.global_position
	var v := Vector3.ZERO
	if "linear_velocity" in target:
		v = target.linear_velocity
	elif "velocity" in target:
		v = target.velocity
	v.y = 0
	return p + v.limit_length(20.0) * 0.35


func _process(delta: float) -> void:
	_yaw_smooth = lerpf(_yaw_smooth, yaw, clampf(delta * 8.0, 0, 1))
	_pitch_smooth = lerpf(_pitch_smooth, pitch, clampf(delta * 4.0, 0, 1))
	var speed_zoom := 0.0
	if target and "linear_velocity" in target:
		speed_zoom = clampf(target.linear_velocity.length() * 0.35, 0, 10)
	_zoom_smooth = lerpf(_zoom_smooth, zoom + speed_zoom, clampf(delta * 3.0, 0, 1))
	if target:
		_focus = _focus.lerp(_target_point(), clampf(delta * 6.0, 0, 1))
	_trauma = maxf(_trauma - delta * 2.5, 0.0)
	_place()


func _place() -> void:
	size = _zoom_smooth
	var basis := Basis.from_euler(Vector3(deg_to_rad(_pitch_smooth), deg_to_rad(_yaw_smooth), 0))
	var shake_off := Vector3.ZERO
	if _trauma > 0.0:
		var t := _trauma * _trauma
		shake_off = basis * Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * t * 0.6
	global_transform = Transform3D(basis, _focus + basis.z * DISTANCE + shake_off)
