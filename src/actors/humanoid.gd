class_name Humanoid
extends CharacterBody3D
## A body that walks, carries things, shoots, drives and dies. It has no will:
## a controller (PlayerController or NpcBrain) sets move_dir/gait/aim each tick.

enum Gait { WALK, RUN, SPRINT }
const SPEED := {Gait.WALK: 1.9, Gait.RUN: 4.6, Gait.SPRINT: 7.2}
const ACCEL := 38.0
const DECEL := 30.0
const TURN_RATE := 14.0
const EYE_HEIGHT := 1.65
const MUZZLE_HEIGHT := 1.38
## Humanoids do not collide with each other; they separate softly instead,
## so a crowd in a doorway shuffles past rather than deadlocking.
const BODY_MASK := Layers.WORLD | Layers.VEHICLE | Layers.PROP
const PERSONAL_SPACE := 0.7
## The pistol row, for callers written before the weapon table.
const GUN: Dictionary = Items.WEAPONS["pistol"]
## Seconds after switching weapons before the new one can be used.
const SWITCH_TIME := 0.25
## Extra spread per m/s of the shooter's own speed.
const MOVING_SPREAD := 0.008
## Camera trauma added for the player: firing, landing a punch, being hit
## (scaled by damage between hurt_min and hurt_max).
const SHAKE := {"fire": 0.1, "punch": 0.18, "hurt_min": 0.18, "hurt_max": 0.45}
## After a hit the body staggers: it moves at STAGGER_SPEED of its pace.
const STAGGER_TIME := 0.3
const STAGGER_SPEED := 0.35
## Chest height of a seated occupant above the seat, and how close a shot
## entering the car must pass to hit them.
const SEATED_CHEST := 0.75
const OCCUPANT_RADIUS := 0.4
const CABIN_DEPTH := 3.0

signal died_signal
## For the rig: a hit landed on this body (kind: a Law.HARM key).
signal hurt(amount: float, dir: Vector3, kind: String)
## For the rig: this body fired ("gun") or swung ("melee").
signal attacked(kind: String)

@export var persist_id := ""
@export var display_name := "Person"
@export var faction := ""
var palette := {}

var move_dir := Vector3.ZERO
var gait := Gait.RUN
var aiming := false
var aim_point := Vector3.ZERO

var hp := 100.0
var max_hp := 100.0
var dead := false
var money := 0
## 0 = fed, 100 = starving. Rises with time; eating lowers it.
var hunger := 20.0
var inventory: Array[String] = []
## One entry per stolen item in the inventory: evidence of theft.
var stolen: Array[String] = []
## A prop in the hands (Verbs lift); it follows the body.
var carrying: Destructible = null
## Seconds left committed to a verb; controllers do not move the body meanwhile.
var busy := 0.0
## In hand (an Items.WEAPONS key), and everything carried in slot order.
var weapon := "fists"
var weapons: Array[String] = ["fists"]
## Loaded and spare rounds by weapon id. Spare rounds are kept for weapons not
## carried, so ammo picked up before its gun is not lost.
var rounds := {}
var reserves := {}
## Holding a gun. Setting it true puts a gun in hand (a pistol if none is
## carried); setting it false takes every gun away, as an arrest does.
var armed: bool:
	get:
		return Items.WEAPONS[weapon]["kind"] == "gun"
	set(v):
		if v and not armed:
			var guns := weapons.filter(func(w): return Items.WEAPONS[w]["kind"] == "gun")
			give_weapon(guns[0] if not guns.is_empty() else "pistol")
		elif not v:
			weapons.assign(weapons.filter(func(w): return Items.WEAPONS[w]["kind"] != "gun"))
			if armed:
				weapon = "fists"
## Rounds loaded in, and spare for, the weapon in hand.
var ammo: int:
	get:
		return rounds.get(weapon, 0)
	set(v):
		rounds[weapon] = v
var reserve: int:
	get:
		return reserves.get(weapon, 0)
	set(v):
		reserves[weapon] = v
var vehicle: Node = null
## Set while an outcome (arrest) is playing; controllers must not act.
var restrained := false
## Seated on a bench or similar; the rig poses accordingly.
var sitting := false
## Inside a building: not rendered, not colliding, not simulated (low fidelity).
var inside := false

## How the last hit was dealt (a Law.HARM key).
var last_hit_kind := "weapon"

var rig: HumanoidRig
var _cooldown := 0.0
var _reloading := 0.0
var _stagger := 0.0
## Weapon spread draws from this, seeded from the world seed and the body's id,
## so the same inputs fire the same shots on every run.
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	collision_layer = Layers.ACTOR
	collision_mask = BODY_MASK
	# Curbs and slab edges (12 cm) must climb: a rounded capsule meets them at ~53 degrees.
	floor_max_angle = deg_to_rad(60.0)
	add_to_group("humanoid")
	add_to_group("interactable")
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)
	rig = HumanoidRig.new()
	add_child(rig)
	rig.build(palette)
	rig.footstep.connect(_on_footstep)
	hurt.connect(rig.on_hurt)
	attacked.connect(rig.on_attacked)
	_rng.seed = hash(persist_id) ^ (Game.world.world_seed if Game.world else 0)
	if persist_id != "":
		Game.register(self)


func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	busy = maxf(busy - delta, 0.0)
	if _reloading > 0.0:
		_reloading -= delta
		if _reloading <= 0.0:
			_finish_reload()
	if inside:
		return
	if vehicle:
		global_transform = vehicle.seat_transform()
		rig.animate(delta, 0.0, false, false, "driving")
		return
	if sitting:
		velocity = Vector3.ZERO
		rig.animate(delta, 0.0, false, false, "seated")
		return
	if dead:
		move_dir = Vector3.ZERO
	var target: Vector3 = move_dir.limit_length(1.0) * SPEED[gait]
	if aiming and armed:
		target *= 0.55
	if _stagger > 0.0:
		_stagger -= delta
		target *= STAGGER_SPEED
	if busy > 0.0:
		target = Vector3.ZERO
	var hv := Vector3(velocity.x, 0, velocity.z)
	var rate := ACCEL if target.length() > hv.length() else DECEL
	hv = hv.move_toward(target, rate * delta)
	hv += _separation() * delta
	velocity.x = hv.x
	velocity.z = hv.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - 22.0 * delta
	move_and_slide()

	var face := Vector3.ZERO
	if aiming and armed and not dead:
		face = aim_point - global_position
	elif hv.length() > 0.3:
		face = hv
	face.y = 0
	if face.length() > 0.01:
		var want := atan2(-face.x, -face.z)
		rotation.y = lerp_angle(rotation.y, want, clampf(TURN_RATE * delta, 0, 1))
	var moved := get_real_velocity()
	rig.animate(delta, Vector2(moved.x, moved.z).length(), aiming, armed and not dead, HumanoidRig.pose_for(self), aim_point)


func _separation() -> Vector3:
	var push := Vector3.ZERO
	for other in Crowd.near(get_tree(), global_position, PERSONAL_SPACE):
		if other == self or other.dead or other.vehicle:
			continue
		var away: Vector3 = global_position - other.global_position
		away.y = 0
		var d := away.length()
		if d < PERSONAL_SPACE and d > 0.001:
			push += away / d * (PERSONAL_SPACE - d) * 40.0
	return push


func _on_footstep(strength: float) -> void:
	var near_player := self == Game.player or (Game.player and global_position.distance_to(Game.player.global_position) < 14.0)
	if near_player:
		Sfx.play("step", global_position, lerpf(-22.0, -10.0, strength) + (2.0 if self == Game.player else 0.0))


var interact_radius := 1.6


func interact_position() -> Vector3:
	return global_position


## As a verb target: a person, or a body to search. Asked about itself, the
## actor's own state.
func verb_props(actor: Humanoid) -> Dictionary:
	if actor == self:
		return {"self": true, "carrying": carrying != null, "hidden": inside}
	if inside or vehicle:
		return {}
	return {"name": display_name, "person": not dead, "searchable": dead and (money > 0 or not inventory.is_empty())}


## Takes a prop into the hands, or (null) lets go of the one held. The prop
## follows its carrier until it is set down.
func carry(prop: Destructible) -> void:
	if carrying:
		carrying.carrier = null
	carrying = prop
	if prop:
		prop.carrier = self


func forward() -> Vector3:
	return -global_basis.z


func eye_position() -> Vector3:
	return global_position + Vector3.UP * EYE_HEIGHT


func muzzle_position() -> Vector3:
	return global_position + Vector3.UP * MUZZLE_HEIGHT + forward() * 0.55


func can_fire() -> bool:
	return armed and not dead and vehicle == null and _cooldown <= 0.0 and _reloading <= 0.0


## Fires the gun in hand toward point: one hitscan ray per pellet. Returns the
## first pellet's hit result (empty on a miss or when nothing fired).
func fire_at(point: Vector3) -> Dictionary:
	if not can_fire() or not armed:
		return {}
	var w := Items.weapon(weapon)
	if ammo <= 0:
		_cooldown = w["interval"] * 2.0
		reload()
		Sfx.play("click", global_position)
		return {}
	ammo -= 1
	_cooldown = w["interval"]
	var from := muzzle_position()
	var aim := (point - from)
	aim.y = clampf(aim.y, -aim.length() * 0.3, aim.length() * 0.3)
	aim = aim.normalized()
	var spread: float = w["spread"] + Vector3(velocity.x, 0, velocity.z).length() * MOVING_SPREAD
	var first := {}
	# Pellets that hit the same body add up to one blow, so a point-blank
	# shotgun blast staggers and knocks back once, hard.
	var blows := {}
	for i in w["pellets"]:
		var dir := (aim + Vector3(_rng.randf_range(-spread, spread), _rng.randf_range(-spread, spread) * 0.3, _rng.randf_range(-spread, spread))).normalized()
		var hit := _trace_pellet(from, dir, w["range"], blows)
		if i == 0:
			first = hit
	Fx.muzzle(from, aim)
	Sfx.play("gunshot", from, 2.0, w["pitch"])
	Events.noise.emit(from, w["noise"], "gunshot", self)
	attacked.emit("gun")
	if self == Game.player:
		Fx.shake(SHAKE["fire"] * sqrt(float(w["pellets"])))
	for target in blows:
		var blow: Dictionary = blows[target]
		var amount: float = w["damage"] * blow["pellets"]
		if target is Humanoid:
			target.take_damage(amount, self, blow["at"], blow["dir"], w["harm"])
			target.velocity += Vector3(blow["dir"].x, 0, blow["dir"].z).normalized() * w["knockback"]
		else:
			target.take_damage(amount, self, blow["at"], blow["dir"])
	if ammo == 0:
		reload()
	return first


## Casts one pellet, draws it, and books what it struck into `blows`
## (target -> {pellets, at, dir}).
func _trace_pellet(from: Vector3, dir: Vector3, reach: float, blows: Dictionary) -> Dictionary:
	var to := from + dir * reach
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.SHOT_MASK, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	Fx.tracer(from, hit.position if hit else to)
	if not hit:
		return hit
	var target: Object = hit.collider
	Fx.impact(hit.position, hit.normal, surface_of(target))
	if not target is Humanoid:
		Sfx.play("impact", hit.position, -6.0)
	if target.has_method("take_damage"):
		_book(blows, target, hit.position, dir)
	var occupant := _occupant_in_line(target, hit.position, dir)
	if occupant:
		Fx.impact(occupant.global_position + occupant.global_basis.y * SEATED_CHEST, -dir, "flesh")
		_book(blows, occupant, hit.position, dir)
	return hit


static func _book(blows: Dictionary, target: Object, at: Vector3, dir: Vector3) -> void:
	if blows.has(target):
		blows[target]["pellets"] += 1
	else:
		blows[target] = {"pellets": 1, "at": at, "dir": dir}


## What a shot or blow hitting `target` looks like (an Fx.SURFACES key).
static func surface_of(target: Object) -> String:
	if target is Humanoid:
		return "flesh"
	if target is VehicleBody3D:
		return "metal"
	return "stone"


## Swings the melee weapon in hand (fists while holding a gun) at whoever
## stands within its reach in front. Returns who was hit.
func swing() -> Humanoid:
	if dead or restrained or vehicle or _cooldown > 0.0:
		return null
	var w := Items.weapon("fists" if armed else weapon)
	_cooldown = w["interval"]
	attacked.emit("melee")
	var target := _melee_target(w["reach"], w["arc"])
	if target == null:
		return null
	var dir := target.global_position - global_position
	dir.y = 0.0
	dir = dir.normalized()
	var at := target.global_position + Vector3.UP * 1.35
	Fx.impact(at, -dir, "flesh")
	Sfx.play("impact", at, -2.0, 1.4 if weapon == "fists" else 0.9)
	target.take_damage(w["damage"], self, at, dir, w["harm"])
	target.velocity += dir * w["knockback"]
	Events.noise.emit(at, w["noise"], "scuffle", self)
	if self == Game.player:
		Fx.shake(SHAKE["punch"])
	return target


## The nearest standing person within reach and inside the swing's arc (dot
## with facing).
func _melee_target(reach: float, arc: float) -> Humanoid:
	var best: Humanoid = null
	var best_d := reach
	for other in get_tree().get_nodes_in_group("humanoid"):
		if other == self or other.dead or other.inside or other.vehicle:
			continue
		var to: Vector3 = other.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d < best_d and (d < 0.3 or forward().dot(to / d) > arc):
			best = other
			best_d = d
	return best


## Adds a weapon and puts it in hand at once (no switch time). A gun arrives
## loaded with its spare rounds; one already carried yields only the spare
## rounds.
func give_weapon(id: String) -> void:
	var w := Items.weapon(id)
	if w["kind"] == "gun":
		if not id in weapons:
			rounds[id] = rounds.get(id, w["mag"])
		reserves[id] = reserves.get(id, 0) + w["spare"]
	if not id in weapons:
		weapons.append(id)
		weapons.sort_custom(func(a, b): return Items.WEAPONS[a]["slot"] < Items.WEAPONS[b]["slot"])
	if id != weapon:
		weapon = id
		_reloading = 0.0


## Puts a carried weapon in hand. Returns false if it is not carried.
func select_weapon(id: String) -> bool:
	if not id in weapons or dead:
		return false
	if id != weapon:
		weapon = id
		_reloading = 0.0
		_cooldown = maxf(_cooldown, SWITCH_TIME)
	return true


## Puts the carried weapon with this slot number in hand.
func select_slot(slot: int) -> bool:
	for id in weapons:
		if Items.WEAPONS[id]["slot"] == slot:
			return select_weapon(id)
	return false


## Steps through carried weapons in slot order, wrapping around.
func cycle_weapon(step: int) -> void:
	select_weapon(weapons[posmod(weapons.find(weapon) + step, weapons.size())])


## The seated occupant a shot entering `target` (a car) at `entry` passes
## through, if any. Occupants have no collider of their own while seated.
func _occupant_in_line(target: Object, entry: Vector3, dir: Vector3) -> Humanoid:
	var occupant: Humanoid = target.get("driver") if target is VehicleBody3D else null
	if occupant == null or occupant == self or occupant.dead:
		return null
	var chest := occupant.global_position + occupant.global_basis.y * SEATED_CHEST
	var along := (chest - entry).dot(dir)
	if along < 0.0 or along > CABIN_DEPTH:
		return null
	return occupant if (entry + dir * along).distance_to(chest) < OCCUPANT_RADIUS else null


func reload() -> void:
	if not armed or _reloading > 0.0 or reserve <= 0 or ammo == Items.weapon(weapon)["mag"]:
		return
	_reloading = Items.weapon(weapon)["reload"]


func _finish_reload() -> void:
	var take := mini(Items.weapon(weapon)["mag"] - ammo, reserve)
	ammo += take
	reserve -= take


## kind: a Law.HARM key, so the law can tell a punch from a shooting.
func take_damage(amount: float, source: Node, at: Vector3, dir: Vector3, kind := "weapon") -> void:
	if dead:
		return
	last_hit_kind = kind
	hp -= amount
	rig.flinch()
	hurt.emit(amount, dir, kind)
	_stagger = STAGGER_TIME
	velocity += Vector3(dir.x, 0, dir.z).normalized() * 2.5
	Sfx.play("hurt", at, -4.0)
	if kind == "weapon":
		Fx.blood(global_position, dir)
	if self == Game.player:
		Fx.shake(clampf(amount / 100.0, SHAKE["hurt_min"], SHAKE["hurt_max"]))
	Events.damaged.emit(self, amount, source, at)
	if hp <= 0.0:
		die(source)


func heal(amount: float) -> void:
	hp = minf(hp + amount, max_hp)


## announce=false when restoring a save, so nobody reacts to an old death.
func die(killer: Node, announce := true) -> void:
	if dead:
		return
	dead = true
	hp = 0.0
	aiming = false
	collision_layer = 0
	if carrying:
		var prop := carrying
		carry(null)
		prop.place(global_position + forward() * 0.6, rotation.y)
	if vehicle:
		vehicle.throttle = 0.0
		vehicle.handbrake = true
	rig.die()
	died_signal.emit()
	if announce:
		Events.died.emit(self, killer)


## The most useful carried item to heal with: the smallest heal that is not
## wasted, else the biggest. "" when unhurt or nothing heals.
func best_heal_item() -> String:
	var missing := max_hp - hp
	if missing < 1.0:
		return ""
	var heals := inventory.filter(func(id): return Items.def(id).get("heal", 0.0) > 0.0)
	if heals.is_empty():
		return ""
	heals.sort_custom(func(a, b): return Items.def(a)["heal"] < Items.def(b)["heal"])
	var enough := heals.filter(func(id): return Items.def(id)["heal"] >= missing)
	return enough[0] if not enough.is_empty() else heals[-1]


func add_item(id: String) -> void:
	var d := Items.def(id)
	if d.has("money"):
		money += d["money"]
	elif d.has("weapon"):
		give_weapon(d["weapon"])
	elif d.has("ammo"):
		reserves[d["ammo"]] = reserves.get(d["ammo"], 0) + d["rounds"]
	else:
		inventory.append(id)


func set_inside(v: bool) -> void:
	inside = v
	visible = not v
	collision_layer = 0 if v else Layers.ACTOR
	velocity = Vector3.ZERO
	sitting = false


func enter_vehicle(car: Node) -> void:
	vehicle = car
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	car.set_driver(self)


func exit_vehicle() -> void:
	var car := vehicle
	vehicle = null
	car.set_driver(null)
	global_transform = Transform3D(Basis(Vector3.UP, car.global_rotation.y), car.exit_position())
	collision_layer = Layers.ACTOR
	collision_mask = BODY_MASK


func save_state() -> Dictionary:
	return {
		"pos": SaveSystem.arr(global_position), "rot": rotation.y, "hp": hp, "dead": dead,
		"money": money, "hunger": snappedf(hunger, 0.1), "inventory": inventory.duplicate(), "stolen": stolen.duplicate(),
		"carrying": carrying.persist_id if carrying else "",
		"weapon": weapon, "weapons": weapons.duplicate(), "rounds": rounds.duplicate(), "reserves": reserves.duplicate(),
		"vehicle": vehicle.persist_id if vehicle else "",
		"brain": get_node("Brain").save_state() if has_node("Brain") else {},
		"inside": inside,
	}


func load_state(d: Dictionary) -> void:
	if vehicle:
		exit_vehicle()
	global_position = SaveSystem.v3(d["pos"])
	rotation.y = d["rot"]
	velocity = Vector3.ZERO
	hp = d["hp"]
	money = int(d["money"])
	hunger = d.get("hunger", hunger)
	inventory.assign(d["inventory"])
	stolen.assign(d.get("stolen", []))
	busy = 0.0
	var held: String = d.get("carrying", "")
	carry(Game.entity(held) if held != "" else null)
	weapons.assign(d["weapons"])
	weapon = d["weapon"]
	rounds.clear()
	reserves.clear()
	for id in d["rounds"]:
		rounds[id] = int(d["rounds"][id])
	for id in d["reserves"]:
		reserves[id] = int(d["reserves"][id])
	if d["dead"] and not dead:
		die(null, false)
	if d.get("inside", false) != inside:
		set_inside(d.get("inside", false))
	if d["vehicle"] != "":
		enter_vehicle(Game.entity(d["vehicle"]))
	if has_node("Brain"):
		get_node("Brain").load_state(d["brain"])
