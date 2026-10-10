class_name Verbs
## Everything an actor can do to a thing, as rows. A row applies when the
## target's properties (verb_props), the held thing's properties (held_props)
## and the actor's own properties match its clauses; its effect calls the
## system that owns the consequence. See docs/tracks/verbs.md.

## Rows are in priority order: E and G take the first enabled row with their key.
const ROWS := [
	{"id": "drive", "key": "interact", "label": "{drive_label}", "target": {"drivable": true}, "effect": "_drive"},
	{"id": "leave", "key": "interact", "label": "Climb out of {name}", "target": {"hiding_me": true}, "actor": {"hidden": true}, "effect": "_leave"},
	{"id": "unlock", "key": "interact", "label": "Unlock {name}", "target": {"locked": true, "key_side": true}, "effect": "_unlock"},
	{"id": "wedge", "key": "interact", "label": "Wedge {held} under {name}", "target": {"door": true, "open": false}, "held": {"carried": true, "wedge": true}, "duration": 0.5, "noise": 6.0, "effect": "_wedge"},
	{"id": "open", "key": "interact", "label": "Open {name}", "target": {"door": true, "open": false}, "require": {"unlocked": "locked", "unwedged": "wedged shut"}, "effect": "_open"},
	{"id": "close", "key": "interact", "label": "Close {name}", "target": {"door": true, "open": true}, "effect": "_close"},
	{"id": "lock", "key": "", "label": "Lock {name}", "target": {"lockable": true, "key_side": true, "open": false, "locked": false}, "effect": "_lock"},
	{"id": "buy", "key": "interact", "label": "Buy {name}  ${price}", "target": {"for_sale": true}, "require": {"affordable": "not enough cash"}, "effect": "_buy"},
	{"id": "take", "key": "interact", "label": "Take {name}", "target": {"item": true, "owned": false}, "effect": "_take"},
	{"id": "steal", "key": "interact_alt", "label": "Steal {name}", "target": {"item": true, "owned": true}, "crime": "theft", "effect": "_steal"},
	{"id": "search", "key": "interact", "label": "Search {name}", "target": {"searchable": true}, "crime": "looting", "effect": "_search"},
	{"id": "give", "key": "interact", "label": "Give {held} to {name}", "target": {"person": true}, "held": {"item": true}, "effect": "_give"},
	{"id": "take_out", "key": "interact", "label": "Take {content} from {name}", "target": {"has_contents": true}, "duration": 0.3, "effect": "_take_out"},
	{"id": "put_in", "key": "", "label": "Put {held} in {name}", "target": {"container": true}, "held": {"item": true}, "require": {"has_room": "full"}, "duration": 0.3, "effect": "_put_in"},
	{"id": "hide", "key": "interact", "label": "Hide in {name}", "target": {"hideable": true, "occupied": false}, "actor": {"hidden": false, "carrying": false}, "duration": 0.6, "noise": 4.0, "effect": "_hide"},
	{"id": "lift", "key": "interact", "label": "Pick up {name}", "target": {"liftable": true}, "actor": {"hidden": false, "carrying": false}, "effect": "_lift"},
	{"id": "sit", "key": "interact", "label": "Sit on {name}", "target": {"sittable": true}, "actor": {"hidden": false, "carrying": false}, "effect": "_sit"},
	{"id": "ignite", "key": "interact_alt", "label": "Set fire to {name}", "target": {"flammable": true}, "held": {"ignites": true}, "crime": "arson", "effect": "_ignite"},
	{"id": "pour", "key": "interact_alt", "label": "Pour {held} on {name}", "target": {"soakable": true}, "held": {"liquid_fuel": true}, "duration": 0.8, "effect": "_pour"},
	{"id": "climb", "key": "interact_alt", "label": "Climb onto {name}", "target": {"climbable": true}, "actor": {"hidden": false, "carrying": false}, "duration": 0.5, "effect": "_climb"},
	{"id": "push", "key": "", "label": "Push {name}", "target": {"pushable": true}, "actor": {"hidden": false, "carrying": false}, "duration": 0.4, "noise": 10.0, "effect": "_push"},
	{"id": "break", "key": "", "label": "Smash {name}", "target": {"breakable": true}, "actor": {"hidden": false, "carrying": false}, "duration": 0.3, "effect": "_break"},
	{"id": "drop", "key": "interact", "label": "Put down {held}", "target": {"self": true}, "held": {"carried": true}, "effect": "_drop"},
	{"id": "throw", "key": "interact_alt", "label": "Throw {held}", "target": {"self": true}, "held": {"carried": true}, "noise": 8.0, "effect": "_throw"},
	{"id": "eat", "key": "", "label": "Eat {held}", "target": {"self": true}, "held": {"edible": true}, "effect": "_consume"},
	{"id": "drink", "key": "", "label": "Drink {held}", "target": {"self": true}, "held": {"drinkable": true}, "effect": "_consume"},
	{"id": "treat", "key": "", "label": "Use {held}", "target": {"self": true}, "held": {"medical": true}, "effect": "_consume"},
	{"id": "pick_lock", "key": "interact_alt", "label": "Pick the lock on {name}", "target": {"locked": true, "key_side": false}, "held": {"picks_locks": true},
		"crime": "trespass", "duration": 2.5, "noise": 3.0, "effect": "_unlock"},
	{"id": "wear", "key": "", "label": "Wear {held}", "target": {"self": true}, "held": {"wear": true}, "duration": 1.0, "effect": "_wear"},
	{"id": "sleep", "key": "interact", "label": "Sleep until morning", "target": {"sleepable": true}, "require": {"rented": "not your bed"}, "effect": "_sleep"},
	{"id": "withdraw", "key": "interact", "label": "Withdraw ${atm_note} (bank ${bank})", "target": {"atm": true}, "require": {"bank_funds": "bank account empty"}, "duration": 0.6, "effect": "_withdraw"},
	{"id": "deposit", "key": "interact_alt", "label": "Deposit ${cash} cash", "target": {"atm": true}, "require": {"cash_on_hand": "no cash on you"}, "duration": 0.6, "effect": "_deposit"},
	{"id": "ride_up", "key": "interact", "label": "Ride {name} up to floor {up_to}", "target": {"elevator": true, "can_up": true}, "effect": "_ride_up"},
	{"id": "ride_down", "key": "interact_alt", "label": "Ride {name} down to {down_to}", "target": {"elevator": true, "can_down": true}, "effect": "_ride_down"},
	{"id": "breach", "key": "interact_alt", "label": "Smash the {name} with {held}", "target": {"breachable": true}, "held": {"breaches": true},
		"duration": 0.6, "effect": "_breach"},
]
const CONSUME := ["eat", "drink", "treat"]
## A hungrier receiver eats a gift at once; giving raises their regard.
const GIFT_EATEN_ABOVE := 40.0
const GIFT_REGARD := 25.0
const PUSH_STEP := 0.9
const THROW_SPEED := 11.0
## A blocking prop wedges a door while it rests this close to the doorway.
const WEDGE_REACH := 1.0


static func row(id: String) -> Dictionary:
	for r in ROWS:
		if r["id"] == id:
			return r
	assert(false, "no verb " + id)
	return {}


## Options for an actor acting on a target: {verb, key, label, enabled,
## reason, crime, target, held}. Rows with a held clause yield one option per
## held thing that fits (the carried prop first, then pockets in order).
static func options(actor: Humanoid, target: Node) -> Array:
	var tp := props_of(target, actor)
	if tp.is_empty():
		return []
	var ap: Dictionary = actor.verb_props(actor)
	var out := []
	for r in ROWS:
		if not _match(tp, r["target"]) or not _match(ap, r.get("actor", {"hidden": false})):
			continue
		var helds: Array = [null] if not r.has("held") else _held_things(actor).filter(func(h): return _match(held_props(h), r["held"]))
		for h in helds:
			out.append(_option(r, target, tp, h))
	return out


static func props_of(target: Node, actor: Humanoid) -> Dictionary:
	if target.has_method("verb_props"):
		return target.verb_props(actor)
	# Cars keep their own enter/steal/carjack rules (vehicles scope).
	var opts: Array = target.interact_options(actor)
	if opts.is_empty():
		return {}
	return {"drivable": true, "drive_label": opts[0]["label"], "car_crime": opts[0].get("crime", false), "name": "car"}


## Carried prop first, then each distinct item in the pockets.
static func _held_things(actor: Humanoid) -> Array:
	var out: Array = []
	if actor.carrying:
		out.append(actor.carrying)
	for id in actor.inventory:
		if not id in out:
			out.append(id)
	return out


static func held_props(held: Variant) -> Dictionary:
	if held is String:
		var p: Dictionary = Items.def(held).duplicate()
		p["item"] = true
		return p
	return held.held_props()


static func _match(props: Dictionary, want: Dictionary) -> bool:
	for k in want:
		if bool(props.get(k, false)) != want[k]:
			return false
	return true


static func _option(r: Dictionary, target: Node, tp: Dictionary, held: Variant) -> Dictionary:
	var words := tp.duplicate()
	if held != null:
		words["held"] = held_props(held)["name"]
	var reason := ""
	for k in r.get("require", {}):
		if not tp.get(k, false):
			reason = r["require"][k]
			break
	return {"verb": r["id"], "key": r["key"], "label": r["label"].format(words), "enabled": reason == "",
		"reason": reason, "crime": r.has("crime") or tp.get("car_crime", false), "target": target, "held": held}


## Performs a verb if it is currently an enabled option. Returns whether it ran.
static func perform(actor: Humanoid, verb: String, target: Node, held: Variant = null) -> bool:
	for opt in options(actor, target):
		if opt["verb"] == verb and opt["enabled"] and (held == null or opt["held"] == held):
			run(actor, opt)
			return true
	return false


## Applies an option: crime first (so the victim sees the act), then effect.
static func run(actor: Humanoid, opt: Dictionary) -> void:
	var r := row(opt["verb"])
	var target: Node = opt["target"]
	var at: Vector3 = target.global_position
	if r.has("crime"):
		var victim: String = target.owner_faction if "owner_faction" in target else target.faction
		Game.world.law.commit(actor, r["crime"], at, victim)
	Callable(Verbs, r["effect"]).call(actor, target, opt["held"])
	actor.busy = maxf(actor.busy, r.get("duration", 0.0))
	if r.get("noise", 0.0) > 0.0:
		Events.noise.emit(at, r["noise"], r["id"], actor)


static func _drive(actor: Humanoid, car: Node, _held: Variant) -> void:
	car.interact(actor, "interact")


static func _open(_actor: Humanoid, door: Door, _held: Variant) -> void:
	door.set_open(true)
	Sfx.play("door", door.global_position)


static func _close(_actor: Humanoid, door: Door, _held: Variant) -> void:
	door.set_open(false)
	Sfx.play("door_close", door.global_position)


static func _lock(_actor: Humanoid, door: Door, _held: Variant) -> void:
	door.locked = true
	Sfx.play("click", door.global_position)


static func _unlock(_actor: Humanoid, door: Door, _held: Variant) -> void:
	door.locked = false
	Sfx.play("click", door.global_position)


## Sets the prop down against the doorway on the actor's side; the door is
## blocked for as long as it rests there (Door.wedged).
static func _wedge(actor: Humanoid, door: Door, prop: Destructible) -> void:
	actor.carry(null)
	var side := signf(door.to_local(actor.global_position).z)
	prop.place(door.interact_position() + door.global_basis.z * side * 0.45, door.global_rotation.y)


static func _buy(actor: Humanoid, pickup: Pickup, held: Variant) -> void:
	var price: int = Items.def(pickup.item_id)["price"]
	actor.money -= price
	Game.world.economy.deposit(pickup.owner_faction, price)
	Sfx.play("cash", pickup.global_position)
	_take(actor, pickup, held)


static func _take(actor: Humanoid, pickup: Pickup, _held: Variant) -> void:
	pickup.take(actor)


static func _steal(actor: Humanoid, pickup: Pickup, _held: Variant) -> void:
	var pockets := actor.inventory.size()
	pickup.take(actor)
	if actor.inventory.size() > pockets:
		actor.stolen.append(pickup.item_id)


static func _search(actor: Humanoid, body: Humanoid, _held: Variant) -> void:
	actor.money += body.money
	var found := "$%d" % body.money if body.money > 0 else ""
	for id in body.inventory:
		actor.add_item(id)
		found += (", " if found != "" else "") + Items.display_name(id)
	body.money = 0
	body.inventory.clear()
	Sfx.play("pickup", body.global_position)
	if actor == Game.player:
		Events.toast.emit("Found " + found)


static func _give(actor: Humanoid, receiver: Humanoid, id: String) -> void:
	var was_stolen := actor.stolen.has(id)
	actor.inventory.erase(id)
	actor.stolen.erase(id)
	if Items.def(id).get("nutrition", 0.0) > 0.0 and receiver.hunger > GIFT_EATEN_ABOVE:
		_consume(receiver, receiver, id)
	else:
		receiver.inventory.append(id)
		if was_stolen:
			receiver.stolen.append(id)
	if receiver.has_node("Brain"):
		receiver.get_node("Brain")._hold_against(actor.persist_id, -GIFT_REGARD)
	if actor == Game.player:
		Events.toast.emit("Gave " + Items.display_name(id))


static func _consume(actor: Humanoid, _self: Node, id: String) -> void:
	var d := Items.def(id)
	actor.inventory.erase(id)
	actor.stolen.erase(id)
	actor.heal(d.get("heal", 0.0))
	actor.hunger = maxf(actor.hunger - d.get("nutrition", 0.0), 0.0)
	Sfx.play("pickup", actor.global_position, -4.0, 0.7)


static func _put_in(actor: Humanoid, box: Destructible, id: String) -> void:
	var stolen := actor.stolen.has(id)
	actor.inventory.erase(id)
	actor.stolen.erase(id)
	box.contents.append({"id": id, "stolen": stolen})
	Sfx.play("pickup", box.global_position, -6.0, 0.8)


static func _take_out(actor: Humanoid, box: Destructible, _held: Variant) -> void:
	var e: Dictionary = box.contents.pop_back()
	actor.add_item(e["id"])
	if e["stolen"]:
		actor.stolen.append(e["id"])
	Sfx.play("pickup", box.global_position)
	if actor == Game.player:
		Events.toast.emit("+ " + Items.display_name(e["id"]))


static func _hide(actor: Humanoid, box: Destructible, _held: Variant) -> void:
	box.occupant = actor.persist_id
	box.exit_at = actor.global_position
	actor.global_position = box.global_position
	actor.set_inside(true)
	Sfx.play("door", box.global_position, -4.0, 0.6)


static func _leave(actor: Humanoid, box: Destructible, _held: Variant) -> void:
	box.occupant = ""
	actor.set_inside(false)
	actor.global_position = box.exit_at
	Sfx.play("door", box.global_position, -4.0, 0.6)


static func _climb(actor: Humanoid, prop: Destructible, _held: Variant) -> void:
	actor.global_position = prop.global_position + Vector3.UP * (prop.size().y + 0.05)
	actor.velocity = Vector3.ZERO


static func _sit(actor: Humanoid, prop: Destructible, _held: Variant) -> void:
	actor.global_position = prop.global_position
	actor.rotation.y = prop.global_rotation.y
	actor.velocity = Vector3.ZERO
	actor.sitting = true


static func _lift(actor: Humanoid, prop: Destructible, _held: Variant) -> void:
	actor.carry(prop)
	Sfx.play("pickup", prop.global_position, -2.0, 0.6)


static func _drop(actor: Humanoid, _self: Node, prop: Destructible) -> void:
	actor.carry(null)
	prop.place(actor.global_position + actor.forward() * 0.9, actor.global_rotation.y)


static func _throw(actor: Humanoid, _self: Node, prop: Destructible) -> void:
	actor.carry(null)
	var to := actor.aim_point - prop.global_position - Vector3.UP * prop.size().y * 0.5
	var flat := Vector3(to.x, 0.0, to.z)
	if flat.length() < 0.5:
		flat = actor.forward()
	# An arc that arrives at the aim point's height.
	var t := flat.length() / THROW_SPEED
	var rise := clampf(to.y / t + 0.5 * Destructible.GRAVITY * t, 0.0, 8.0)
	prop.launch(flat.normalized() * THROW_SPEED + Vector3.UP * rise, actor)
	Sfx.play("impact", actor.global_position, -10.0, 0.6)


static func _push(actor: Humanoid, prop: Destructible, _held: Variant) -> void:
	var dir := prop.global_position - actor.global_position
	dir.y = 0.0
	prop.shove(dir.normalized() * PUSH_STEP)
	Sfx.play("crash", prop.global_position, -12.0, 0.5)


static func _break(actor: Humanoid, prop: Destructible, _held: Variant) -> void:
	var w := Items.weapon("fists" if actor.armed else actor.weapon)
	actor.attacked.emit("melee")
	prop.take_damage(w["damage"] * 1.5, actor, prop.global_position + Vector3.UP, actor.forward())


static func _ignite(_actor: Humanoid, prop: Destructible, _held: Variant) -> void:
	prop.ignite()


static func _wear(actor: Humanoid, _self: Node, id: String) -> void:
	Game.world.economy.career.wear(actor, id)
	Sfx.play("pickup", actor.global_position, -6.0, 0.7)


static func _sleep(actor: Humanoid, _bed: Destructible, _held: Variant) -> void:
	Game.world.economy.career.sleep(actor)


static func _pour(actor: Humanoid, prop: Destructible, id: String) -> void:
	actor.inventory.erase(id)
	actor.stolen.erase(id)
	prop.soak(Items.def(id)["liquid_fuel"])
	Sfx.play("pickup", prop.global_position, -6.0, 0.5)


static func _ride_up(actor: Humanoid, lift: Elevator, _held: Variant) -> void:
	lift.ride(actor, 1)


static func _ride_down(actor: Humanoid, lift: Elevator, _held: Variant) -> void:
	lift.ride(actor, -1)


static func _withdraw(actor: Humanoid, atm: Destructible, _held: Variant) -> void:
	var got: int = Game.world.economy.withdraw(actor)
	Sfx.play("cash", atm.global_position)
	if actor == Game.player:
		Events.toast.emit("Withdrew $%d" % got)


static func _deposit(actor: Humanoid, atm: Destructible, _held: Variant) -> void:
	var put: int = Game.world.economy.deposit_cash(actor)
	Sfx.play("cash", atm.global_position)
	if actor == Game.player:
		Events.toast.emit("Deposited $%d" % put)


static func _breach(actor: Humanoid, _focus: BreachFocus, _held: Variant) -> void:
	Destruction.ensure().sledge(actor)
