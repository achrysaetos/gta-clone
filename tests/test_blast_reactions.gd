extends RefCounted
## How people react to a car blowing up (backlog 4.3.2, 4.3.11).

const BLAST_CAR_AT := Vector3(0, 0.5, -1.8)


func _blast_car() -> Car:
	var car: Car = Game.entity("car_civ_1")
	car.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2), BLAST_CAR_AT)
	car.linear_velocity = Vector3.ZERO
	return car


func _stand(id: String, at: Vector3, facing: Vector3) -> Humanoid:
	var ped: Humanoid = Game.entity(id)
	var brain: NpcBrain = ped.get_node("Brain")
	brain.routine = []
	brain.schedule = []
	ped.global_position = at
	ped.velocity = Vector3.ZERO
	ped.move_dir = Vector3.ZERO
	ped.rotation.y = atan2(-facing.x, -facing.z)
	return ped


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func test_pedestrian_flees_a_distant_explosion(h: GameHarness) -> void:
	var car := _blast_car()
	h.player.global_position = Vector3(-30, 0.12, -30)
	var ped := _stand("npc_ped_1", BLAST_CAR_AT + Vector3(20, -0.38, -5.2), Vector3.LEFT)
	await h.step(5)
	var d0 := _flat_distance(ped.global_position, car.global_position)
	car.fire.explode()
	await h.step(12)
	h.check_eq(ped.get_node("Brain").state, NpcBrain.State.FLEE, "a pedestrian %.0f m from the blast runs" % d0)
	await h.seconds(3.0)
	var d1 := _flat_distance(ped.global_position, car.global_position)
	h.check(d1 > d0 + 6.0, "away from it (%.1f m -> %.1f m)" % [d0, d1])


## The bomber stands behind the bystander: the bystander flees the arsonist
## it saw, which is toward the blast. The blast still throws it back and it
## does not run into the fire.
func test_blast_push_survives_the_flee_brain(h: GameHarness) -> void:
	var car := _blast_car()
	car.fire.cause = h.player
	h.player.global_position = BLAST_CAR_AT + Vector3(12, -0.38, 0)
	var ped := _stand("npc_ped_1", BLAST_CAR_AT + Vector3(5, -0.38, 0), Vector3.LEFT)
	await h.step(5)
	var d0 := _flat_distance(ped.global_position, car.global_position)
	car.fire.explode()
	var nearest := INF
	for i in 90:
		await h.step()
		nearest = minf(nearest, _flat_distance(ped.global_position, car.global_position))
	var d1 := _flat_distance(ped.global_position, car.global_position)
	h.note("bystander %.1f m from the blast, nearest %.1f m, %.1f m after 1.5 s, state %d" % [d0, nearest, d1, ped.get_node("Brain").state])
	h.check(nearest > d0 - 0.1, "the bystander never moves toward the blast (nearest %.1f m from %.1f m)" % [nearest, d0])
	h.check(d1 > d0 + 0.5, "it ends up farther away (%.1f m -> %.1f m)" % [d0, d1])
