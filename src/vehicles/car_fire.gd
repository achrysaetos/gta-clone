class_name CarFire
extends Node3D
## A wreck's fire. It burns from the engine bay and heats flammable neighbors
## the way a burning prop does, then explodes after FUSE seconds: blast damage
## and push, nearby flammables catch, other cars take damage (and may go up in
## turn), and a scorch mark stays. The husk smolders for AFTERBURN seconds.

const FUSE := 7.0
const AFTERBURN := 25.0
const TICK := 0.5
const HEAT_RADIUS := 4.5
const HEAT_RATE := 4.0
const BURN_DAMAGE := 8.0
const BLAST_RADIUS := 7.0
const BLAST_DAMAGE := 140.0
const BLAST_CAR_DAMAGE := 60.0
## Speed change pushed into a body at the blast center, falling off with distance.
const BLAST_PUSH := 9.0
## Fx.fire footprints: the engine bay before the blast, the whole husk after.
const ENGINE_FIRE := Vector3(1.4, 0.0, 1.1)
const BIG_FIRE := Vector3(2.0, 0.6, 2.0)

## Seconds since the car caught fire; negative while it has not.
var time := -1.0
var exploded := false
var cause: Node = null
var scorch_at := Vector3.ZERO

var _tick := 0.0
var _flames: Node3D
var _scorch: Decal


func car() -> Car:
	return get_parent()


func burning() -> bool:
	return time >= 0.0 and time < FUSE + AFTERBURN


func ignite(by: Node) -> void:
	if time >= 0.0:
		return
	cause = by
	time = 0.0
	_tick = 0.0
	_show_flames()
	Sfx.play("crash", car().global_position, -4.0, 0.6)


func _physics_process(delta: float) -> void:
	if time < 0.0:
		return
	var was_burning := burning()
	time += delta
	if not exploded and time >= FUSE:
		explode()
	if not burning():
		if was_burning:
			_show_flames()
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = TICK
		_spread(TICK)


func _spread(dt: float) -> void:
	var at := car().global_position
	for n in get_tree().get_nodes_in_group("flammable"):
		if not n.burning and not n.broken:
			var d := at.distance_to(n.global_position)
			if d < HEAT_RADIUS:
				n.heat += dt * HEAT_RATE * (1.0 - d / HEAT_RADIUS)
	for h in get_tree().get_nodes_in_group("humanoid"):
		if not h.dead and h.vehicle == null and not h.inside and h.global_position.distance_to(at) < 2.6:
			h.take_damage(BURN_DAMAGE * dt, null, h.global_position + Vector3.UP, h.global_position - at)
	Events.noise.emit(at + Vector3.UP, 16.0, "fire", null)


func explode() -> void:
	var c := car()
	exploded = true
	time = maxf(time, FUSE)
	var at := c.global_position + Vector3.UP * 0.8
	for h: Humanoid in get_tree().get_nodes_in_group("humanoid"):
		if h.dead or h.inside:
			continue
		var d := (h.global_position + Vector3.UP).distance_to(at)
		if d >= BLAST_RADIUS:
			continue
		var falloff := 1.0 - d / BLAST_RADIUS
		if h.vehicle == c:
			h.exit_vehicle()
		var dir := _away(h.global_position, at)
		h.take_damage(BLAST_DAMAGE * falloff, cause, h.global_position + Vector3.UP, dir)
		h.velocity += dir * BLAST_PUSH * falloff + Vector3.UP * 4.0 * falloff
	for other: Car in get_tree().get_nodes_in_group("car"):
		var d := other.global_position.distance_to(at)
		if other == c or d >= BLAST_RADIUS or not other.visible:
			continue
		var falloff := 1.0 - d / BLAST_RADIUS
		other.apply_central_impulse((_away(other.global_position, at) + Vector3.UP * 0.5) * other.mass * BLAST_PUSH * 0.5 * falloff)
		other.hurt(BLAST_CAR_DAMAGE * falloff, cause)
	for n in get_tree().get_nodes_in_group("flammable"):
		var d: float = n.global_position.distance_to(at)
		if d < BLAST_RADIUS and not n.broken:
			n.heat += Destructible.IGNITE_HEAT * 1.5 * (1.0 - d / BLAST_RADIUS)
	c.apply_central_impulse(Vector3.UP * c.mass * 4.0)
	c.apply_torque_impulse(c.global_basis.z * c.mass * 1.2)
	c.lose_part("BumperFront")
	c.lose_part("BumperRear")
	scorch_at = Vector3(c.global_position.x, 0.0, c.global_position.z)
	_place_scorch()
	_show_flames()
	CarFx.explosion(at)
	if Game.player and Game.player.global_position.distance_to(at) < 30.0:
		Fx.shake(clampf(1.2 - Game.player.global_position.distance_to(at) / 30.0, 0.2, 1.0))
	Events.noise.emit(at, 60.0, "explosion", cause)
	Events.exploded.emit(c, at, cause)
	if cause is Humanoid:
		Game.world.law.commit(cause, "arson", at, c.owner_faction)


static func _away(pos: Vector3, from: Vector3) -> Vector3:
	var dir := pos - from
	dir.y = 0.0
	return dir.normalized() if dir.length() > 0.05 else Vector3.FORWARD


func _show_flames() -> void:
	if _flames:
		_flames.queue_free()
		_flames = null
	if not burning():
		return
	var big := exploded
	_flames = Fx.fire(BIG_FIRE if big else ENGINE_FIRE)
	var front: float = AssetMeta.vec(car()._meta["headlights_godot"][0]).z
	_flames.position = Vector3(0, 0.75, 0.0 if big else front + 0.9)
	add_child(_flames)


func _place_scorch() -> void:
	if _scorch:
		return
	_scorch = CarFx.scorch()
	car().get_parent().add_child(_scorch)
	_scorch.global_position = scorch_at


func save_state() -> Dictionary:
	return {"time": snappedf(time, 0.01), "exploded": exploded, "scorch": SaveSystem.arr(scorch_at)}


func load_state(d: Dictionary) -> void:
	if d.is_empty():
		return
	time = d["time"]
	exploded = d["exploded"]
	scorch_at = SaveSystem.v3(d["scorch"])
	if exploded:
		_place_scorch()
	_show_flames()
