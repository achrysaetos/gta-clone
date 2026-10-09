extends RefCounted
## Cars and walkers share crossings (backlog 2.11). A car never shoulders
## through people; walkers step around a car that waits for them.

const LONGEST_STOP := 20.0
const LONGEST_PINNED := 12.0


func _drivers(h: GameHarness) -> Array:
	return h.tree.get_nodes_in_group("traffic_driver")


## Two minutes of lunchtime streets: no car stands still for longer than a
## signal cycle plus a junction wait, and no walker stays pinned against a car.
func test_no_crossing_deadlock_at_lunch(h: GameHarness) -> void:
	await h.set_hour(12.2)
	var stopped := {}
	var longest := {}
	var pinned := {}
	var worst_pin := 0.0
	var worst_who := ""
	for d in _drivers(h):
		stopped[d] = 0.0
		longest[d] = 0.0
	for i in 120 * 60:
		await h.step()
		for d in _drivers(h):
			stopped[d] = stopped[d] + 1.0 / 60.0 if d.driving() and d.car.speed() < 0.3 else 0.0
			longest[d] = maxf(longest[d], stopped[d])
		if i % 6 == 0:
			for n in h.tree.get_nodes_in_group("npc"):
				if n.inside or n.vehicle or n.dead or n.sitting or n.move_dir.length() < 0.5:
					pinned.erase(n)
					continue
				var against: bool = n.velocity.length() < 0.3 and _touching_car(h, n)
				pinned[n] = pinned.get(n, 0.0) + 0.1 if against else 0.0
				if pinned[n] > worst_pin:
					worst_pin = pinned[n]
					worst_who = "%s at %s" % [n.persist_id, str(n.global_position.snapped(Vector3.ONE * 0.1))]
	var summary := []
	for d in _drivers(h):
		summary.append("%s %.1f s" % [d.car.persist_id, longest[d]])
	h.note("longest stop per car: %s; longest walker pinned against a car %.1f s %s" % [", ".join(summary), worst_pin, worst_who])
	for d in _drivers(h):
		h.check(longest[d] < LONGEST_STOP, "%s never waits more than %.0f s (%.1f s)" % [d.car.persist_id, LONGEST_STOP, longest[d]])
	h.check(worst_pin < LONGEST_PINNED, "no walker stays pinned against a car (%.1f s, %s)" % [worst_pin, worst_who])


func _touching_car(h: GameHarness, n: Humanoid) -> bool:
	for d in _drivers(h):
		var local: Vector3 = d.car.global_transform.affine_inverse() * n.global_position
		if absf(local.x) < 1.4 and absf(local.z) < 2.6:
			return true
	return false
