class_name PlayerController
extends Node
## Turns player input into intents on the Humanoid (on foot) or its vehicle.
## Tests drive it through the same input actions, plus aim_override for aim.

## Number keys 1..SLOTS select the weapon in that Items.WEAPONS slot.
const SLOTS := 5

var body: Humanoid
var focus: Node = null
## When set, replaces mouse aim. Used by automated tests.
var aim_override: Variant = null
## Last cursor position seen in a mouse-motion event.
var _cursor := Vector2.ZERO


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_cursor = event.position


func _ready() -> void:
	body = get_parent()


func _physics_process(_delta: float) -> void:
	if body.dead or body.restrained:
		focus = null
		body.move_dir = Vector3.ZERO
		body.aiming = false
		return
	if body.vehicle:
		_drive()
		return
	var axes: Array[Vector3] = Game.world.camera.ground_axes()
	var v := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	body.move_dir = axes[1] * v.x + axes[0] * v.y
	body.gait = Humanoid.Gait.SPRINT if Input.is_action_pressed("sprint") else Humanoid.Gait.RUN
	body.aim_point = _aim()
	body.aiming = Input.is_action_pressed("aim") or Input.is_action_pressed("fire")
	if Input.is_action_pressed("fire") and body.armed:
		body.fire_at(body.aim_point)
	if Input.is_action_just_pressed("melee") or Input.is_action_just_pressed("fire") and not body.armed:
		body.swing()
	if Input.is_action_just_pressed("reload"):
		body.reload()
	_switch_weapon()
	if Input.is_action_just_pressed("use_item"):
		var used := body.use_best_item()
		if used != "":
			Events.toast.emit("Used " + Items.display_name(used))
	focus = _find_focus()
	for action in ["interact", "interact_alt"]:
		if Input.is_action_just_pressed(action) and focus:
			focus.interact(body, action)
			break


func _switch_weapon() -> void:
	var held := body.weapon
	for slot in range(1, SLOTS + 1):
		if Input.is_action_just_pressed("weapon_%d" % slot):
			body.select_slot(slot)
	if Input.is_action_just_pressed("weapon_next"):
		body.cycle_weapon(1)
	if body.weapon != held:
		Events.toast.emit(Items.weapon(body.weapon)["name"])


func _drive() -> void:
	var car: Node = body.vehicle
	car.throttle = Input.get_axis("move_back", "move_forward")
	car.steer = Input.get_axis("move_right", "move_left")
	car.handbrake = Input.is_action_pressed("handbrake")
	focus = null
	if Input.is_action_just_pressed("interact") and car.linear_velocity.length() < 6.0:
		body.exit_vehicle()


func _aim() -> Vector3:
	if aim_override != null:
		return aim_override
	return aim_from_screen(_cursor)


## The point at muzzle height under a screen position.
func aim_from_screen(screen: Vector2) -> Vector3:
	var cam: Camera3D = Game.world.camera
	var origin := cam.project_ray_origin(screen)
	var dir := cam.project_ray_normal(screen)
	var plane := Plane(Vector3.UP, body.global_position.y + Humanoid.MUZZLE_HEIGHT)
	var hit = plane.intersects_ray(origin, dir)
	return hit if hit != null else body.global_position + body.forward() * 5.0


## Best interactable in reach, preferring what the player faces.
func _find_focus() -> Node:
	var best: Node = null
	var best_score := INF
	for n in get_tree().get_nodes_in_group("interactable"):
		if n.interact_options(body).is_empty():
			continue
		var to: Vector3 = n.interact_position() - body.global_position
		to.y = 0
		var d := to.length()
		if d > n.interact_radius:
			continue
		var facing := body.forward().dot(to.normalized()) if d > 0.05 else 1.0
		var score := d - facing * 0.6
		if score < best_score:
			best_score = score
			best = n
	return best
