class_name NycCrowd
extends Node
## Simulation LOD for scheduled NYC residents. A resident far from the
## player, or indoors, sleeps: no body physics, no brain. One indoors wakes
## when its schedule moves on, and walks out. One coming back into range
## after its schedule moved on is settled where the schedule says it is now,
## so the city keeps its daily rhythm without simulating every walker.

const FAR := 90.0
## Waking happens nearer than sleeping so a resident at the edge does not flicker.
const NEAR := 75.0
const CHECK_EVERY := 0.5

## Sleeping resident -> the schedule row it fell asleep in.
var asleep := {}
var _check := 0.0


func _physics_process(delta: float) -> void:
	var player: Humanoid = Game.player
	if player == null:
		return
	_check -= delta
	if _check > 0.0:
		return
	_check = CHECK_EVERY
	var at := player.global_position
	var hour: float = Game.world.hour()
	for n: Humanoid in get_tree().get_nodes_in_group("npc"):
		var brain: NpcBrain = n.get_node("Brain")
		if brain.schedule.is_empty() or n.vehicle != null or n.dead:
			continue
		var row := Population.current(brain.schedule, hour)
		var d := n.global_position.distance_to(at)
		if asleep.has(n):
			if n.inside and row != asleep[n] and d < FAR:
				_wake(n, brain, false)
			elif d < NEAR and not n.inside:
				_wake(n, brain, row != asleep[n])
		elif not brain.engaged() and (d > FAR or n.inside):
			asleep[n] = row
			n.process_mode = Node.PROCESS_MODE_DISABLED


func _wake(n: Humanoid, brain: NpcBrain, settle: bool) -> void:
	asleep.erase(n)
	n.process_mode = Node.PROCESS_MODE_INHERIT
	if settle:
		brain.settle_into_schedule()
