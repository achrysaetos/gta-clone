class_name Traffic
## Builds the lane graph and the traffic from level data: each entry is a car
## placed on a lane and a civilian seated in it, with an NpcBrain for when
## they are on foot and a TrafficDriver for while they drive. Police units
## share the lane graph and are built by Dispatch.


static func build(world: Node3D, data: Dictionary, seed_value: int) -> void:
	var graph := LaneGraph.new(data["lanes"])
	for t in data["traffic"]:
		var e := graph.edge_index(t["lane"])
		assert(e >= 0, "traffic %s starts on unknown lane %s" % [t["id"], t["lane"]])
		var car := Car.new()
		car.persist_id = t["id"]
		car.model = t.get("model", "sedan")
		car.paint = t["paint"]
		car.owner_faction = t["owner"]
		var dir := graph.dir_at(e, t["at"])
		car.transform = Transform3D(Basis.looking_at(dir), graph.point_at(e, t["at"]) + Vector3.UP * 0.5)
		world.add_child(car)
		var d: Dictionary = t["driver"]
		var h := Humanoid.new()
		h.persist_id = d["id"]
		h.display_name = d["name"]
		h.faction = t["owner"]
		h.palette = d["palette"]
		h.money = 10 + absi(hash(d["id"])) % 40
		h.position = car.exit_position()
		h.add_to_group("npc")
		var brain := NpcBrain.new()
		brain.name = "Brain"
		brain.setup("driver", [], hash(d["id"]) ^ seed_value)
		h.add_child(brain)
		var driver := TrafficDriver.new()
		driver.name = "Driver"
		driver.persist_id = d["id"] + "_driving"
		driver.setup(graph, car, e, hash(t["id"]) ^ seed_value)
		driver.crossings = data["crossings"]
		h.add_child(driver)
		world.add_child(h)
		h.enter_vehicle(car)
	Dispatch.build(world, data, graph, seed_value)
