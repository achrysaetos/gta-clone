extends RefCounted
## Track W perf cuts: perception is spread over Senses.SLICES frames, and
## neighbor lookups (separation, gossip) go through the Crowd grid.


func test_perception_is_spread_across_frames(h: GameHarness) -> void:
	await h.step(30)
	var brains := h.tree.get_nodes_in_group("npc").filter(func(n): return n.has_node("Brain"))
	var cap := ceili(brains.size() / float(Senses.SLICES)) + 1
	var per_frame: Array[int] = []
	for i in Senses.SLICES * 4:
		var before := NpcBrain.perceptions
		await h.step()
		per_frame.append(NpcBrain.perceptions - before)
	h.note("%d brains, perceptions per frame %s" % [brains.size(), per_frame])
	h.check(per_frame.max() <= cap, "at most %d brains perceive in one frame (got %d)" % [cap, per_frame.max()])
	h.check(per_frame.reduce(func(a, b): return a + b) >= brains.size(), "every brain still perceives about every 0.2 s")


func test_bodies_on_top_of_each_other_step_apart(h: GameHarness) -> void:
	await h.set_hour(4.0)
	var a: Humanoid = Game.entity("npc_ped_1")
	var b: Humanoid = Game.entity("npc_ped_2")
	for n in [a, b]:
		(n.get_node("Brain") as NpcBrain).routine = []
		n.velocity = Vector3.ZERO
		n.move_dir = Vector3.ZERO
	a.global_position = Vector3(-6, 0.15, 7.5)
	b.global_position = Vector3(-6.1, 0.15, 7.5)
	await h.seconds(1.0)
	var gap := Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()
	h.check(gap > 0.5, "two pedestrians in one spot pushed apart to %.2f m" % gap)


func test_crowd_finds_every_body_in_reach_and_skips_far_ones(h: GameHarness) -> void:
	await h.step(2)
	var at := h.player.global_position
	var found := Crowd.near(h.tree, at, 3.0)
	for n in h.tree.get_nodes_in_group("humanoid"):
		var d := Vector2(n.global_position.x - at.x, n.global_position.z - at.z).length()
		if d <= 3.0:
			h.check(found.has(n), "%s at %.1f m is in the crowd query" % [n.name, d])
		elif d > 3.0 + Crowd.SLACK + Crowd.CELL * 2.0:
			h.check(not found.has(n), "%s at %.1f m is not" % [n.name, d])

