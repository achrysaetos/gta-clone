class_name PlayerController
extends Node
## Turns player input into intents on the Humanoid (on foot) or its vehicle.
## Tests drive it through the same input actions, plus aim_override for aim.

## Number keys 1..SLOTS select the weapon in that Items.WEAPONS slot.
const SLOTS := 5
## Holding E this long opens the verb picker.
const PICKER_HOLD := 0.3
## A picker-only target (nothing on E or G) must be this much nearer to win focus.
const PICKER_ONLY_PENALTY := 1.0
## A running plan's card stays up this long.
const CARD_SECONDS := 6.0
## A run's body step is done once the player is this close to where it points.
const REACH := 1.6

var body: Humanoid
var focus: Node = null
## The open verb picker's options and the highlighted one; empty when closed.
var picker: Array = []
var picked := 0
## When set, replaces mouse aim. Used by automated tests.
var aim_override: Variant = null
## Last cursor position seen in a mouse-motion event.
var _cursor := Vector2.ZERO
## Seconds E has been held on foot; -1 when the press began elsewhere.
var _e_held := -1.0
## Enter opens the intent box; what the words became shows on the plan card.
var intent_box: IntentBox = null
var plan_card: PlanCard = null
var _card_t := 0.0
## The number key that picked from the card must not also switch weapons.
var _key_taken := false


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_cursor = event.position


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("intent") and can_type():
		get_viewport().set_input_as_handled()
		open_intent_box()


## Free to type an intent: nothing else has the keyboard and the body is free.
func can_type() -> bool:
	return intent_box == null and (plan_card == null or not plan_card.outcome.needs_confirm) and Talk.box == null \
			and body.busy <= 0.0 and not body.dead and not body.restrained and Interp.of() != null


func open_intent_box() -> void:
	_close_card()
	intent_box = IntentBox.new()
	intent_box.submitted.connect(_on_intent)
	intent_box.closed.connect(_close_box)
	Game.world.add_child(intent_box)


func _close_box() -> void:
	if is_instance_valid(intent_box):
		intent_box.queue_free()
	intent_box = null


func _on_intent(text: String) -> void:
	intent_box.set_waiting(true)
	var it: Intent = Interp.of().intent
	var out: IR.Outcome = await it.interpret(it.world().eid_of(body), text)
	_close_box()
	plan_card = PlanCard.new()
	plan_card.outcome = out
	for alt in out.alternatives:
		plan_card.alt_labels.append("just do it" if String(alt.id).begins_with("deed_") else it.about(alt.id))
	plan_card.chosen.connect(_on_chosen)
	plan_card.dismissed.connect(func():
		it.dismiss(out)
		_close_card())
	_card_t = CARD_SECONDS
	Game.world.add_child(plan_card)


func _on_chosen(pick: int) -> void:
	_key_taken = true
	var card := plan_card
	card.busy = true
	card.refresh()
	await Interp.of().intent.confirm(card.outcome, pick)
	_card_t = CARD_SECONDS
	if is_instance_valid(card):
		card.busy = false
		card.refresh()


## Drops a card that waits on nothing; a conversation's box takes its place.
func clear_card() -> void:
	if plan_card != null and not plan_card.outcome.needs_confirm and not plan_card.busy:
		_close_card()


func _close_card() -> void:
	if is_instance_valid(plan_card):
		plan_card.queue_free()
	plan_card = null


## The plan card times out once nothing waits on it; the player's runs that
## point their body somewhere advance when the body gets there.
func _follow_plans(delta: float) -> void:
	if plan_card != null and not plan_card.outcome.needs_confirm and not plan_card.busy:
		_card_t -= delta
		if _card_t <= 0.0:
			_close_card()
	var interp := Interp.of()
	if interp == null or interp.intent.runs.is_empty():
		return
	var me := interp.intent.world().eid_of(body)
	for id in interp.intent.runs.keys():
		if interp.intent.runs[id] != me:
			continue
		var bi: IR.BodyIntent = interp.intent.body_intent(id)
		if bi == null or bi.kind == IR.BodyIntent.Kind.IDLE:
			continue
		var to := bi.pos - body.global_position
		to.y = 0.0
		if to.length() <= REACH:
			interp.intent.report_ready(id)


func _ready() -> void:
	body = get_parent()


func _physics_process(delta: float) -> void:
	_follow_plans(delta)
	if intent_box != null or plan_card != null and plan_card.outcome.needs_confirm:
		body.move_dir = Vector3.ZERO
		body.aiming = false
		focus = null
		return
	if body.dead or body.restrained or body.vehicle:
		focus = null
		picker = []
		_e_held = -1.0
		body.move_dir = Vector3.ZERO
		body.aiming = false
		if body.vehicle and not body.dead and not body.restrained:
			_drive()
		return
	var axes: Array[Vector3] = Game.world.camera.ground_axes()
	var v := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	body.move_dir = axes[1] * v.x + axes[0] * v.y
	if body.sitting and v.length() > 0.3:
		body.sitting = false
		body.global_position += body.forward() * 0.7
	body.gait = Humanoid.Gait.SPRINT if Input.is_action_pressed("sprint") else Humanoid.Gait.RUN
	body.aim_point = _aim()
	var hands_free := body.carrying == null
	body.aiming = hands_free and (Input.is_action_pressed("aim") or Input.is_action_pressed("fire"))
	if Input.is_action_pressed("fire") and body.armed and hands_free:
		body.fire_at(body.aim_point)
	if hands_free and (Input.is_action_just_pressed("melee") or Input.is_action_just_pressed("fire") and not body.armed):
		body.swing()
	if Input.is_action_just_pressed("reload"):
		body.reload()
	if picker.is_empty() and not _key_taken:
		_switch_weapon()
	_key_taken = false
	if Input.is_action_just_pressed("use_item"):
		var item := body.best_heal_item()
		for opt in Verbs.options(body, body):
			if opt["held"] == item and opt["verb"] in Verbs.CONSUME:
				Verbs.run(body, opt)
				Events.toast.emit("Used " + Items.display_name(item))
				break
	focus = _find_focus()
	_act(delta)


## Verbs: tapping E or G runs the first enabled option bound to that key;
## holding E opens the picker over every option, X (or the number keys)
## moves through it, and letting go of E runs the highlighted one.
func _act(delta: float) -> void:
	if Input.is_action_just_pressed("interact"):
		_e_held = 0.0
	elif Input.is_action_pressed("interact") and _e_held >= 0.0:
		_e_held += delta
		if _e_held >= PICKER_HOLD and picker.is_empty():
			picker = options()
			picked = 0
	if not picker.is_empty():
		if Input.is_action_just_pressed("weapon_next"):
			picked = posmod(picked + 1, picker.size())
		for i in range(mini(picker.size(), SLOTS)):
			if Input.is_action_just_pressed("weapon_%d" % (i + 1)):
				picked = i
	if _e_held >= 0.0 and not Input.is_action_pressed("interact"):
		var chosen: Variant = picker[picked] if not picker.is_empty() else _first("interact")
		picker = []
		_e_held = -1.0
		if chosen != null and chosen["enabled"]:
			Verbs.run(body, chosen)
	if Input.is_action_just_pressed("interact_alt"):
		var alt: Variant = _first("interact_alt")
		if alt != null:
			Verbs.run(body, alt)


## Everything the player can do now: to the focus, then to themselves.
func options() -> Array:
	return (Verbs.options(body, focus) if focus else []) + Verbs.options(body, body)


func _first(key: String) -> Variant:
	for opt in options():
		if opt["key"] == key and opt["enabled"]:
			return opt
	return null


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


## Best thing in reach to act on, preferring what the player faces and what
## E or G does something to.
func _find_focus() -> Node:
	var best: Node = null
	var best_score := INF
	for n in get_tree().get_nodes_in_group("interactable"):
		if n == body:
			continue
		var to: Vector3 = n.interact_position() - body.global_position
		to.y = 0
		var d := to.length()
		if d > n.interact_radius:
			continue
		var opts := Verbs.options(body, n)
		if opts.is_empty():
			continue
		var facing := body.forward().dot(to.normalized()) if d > 0.05 else 1.0
		var score := d - facing * 0.6
		if not opts.any(func(o): return o["key"] != ""):
			score += PICKER_ONLY_PENALTY
		if score < best_score:
			best_score = score
			best = n
	return best
