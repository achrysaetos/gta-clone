class_name Dispatch
extends Node
## Sends patrol cars when the wanted level calls for them. Each unit is a row
## in level data naming the stars that bring it out. Units wait parked off the
## map and come in at the lane entry nearest the suspect's last known position;
## when the wanted level clears they drive off and park again.

var units: Array[PoliceDriver] = []


static func build(world: Node3D, data: Dictionary, p_graph: LaneGraph, seed_value: int) -> void:
	var d := Dispatch.new()
	d.name = "Dispatch"
	world.add_child(d)
	var rows: Array = data["police"]
	for i in rows.size():
		var u: Dictionary = rows[i]
		var car := Car.new()
		car.persist_id = u["id"]
		car.model = "police"
		car.paint = u["paint"]
		car.owner_faction = "security"
		car.position = PoliceDriver.GARAGE + Vector3(i * 8.0, 0.0, 0.0)
		world.add_child(car)
		var o: Dictionary = u["officer"]
		var h := Humanoid.new()
		h.persist_id = o["id"]
		h.display_name = o["name"]
		h.faction = "security"
		h.palette = o["palette"]
		h.armed = true
		h.position = car.position
		h.add_to_group("npc")
		var brain := NpcBrain.new()
		brain.name = "Brain"
		brain.setup("guard", [], hash(o["id"]) ^ seed_value)
		h.add_child(brain)
		var driver := PoliceDriver.new()
		driver.name = "Police"
		driver.persist_id = o["id"] + "_unit"
		driver.setup(p_graph, car, u["stars"], i)
		h.add_child(driver)
		world.add_child(h)
		h.enter_vehicle(car)
		d.units.append(driver)


func _ready() -> void:
	Events.wanted_changed.connect(_on_wanted)


func _on_wanted(level: int) -> void:
	for u in units:
		if u.body.dead or u.car.disabled():
			continue
		if level == 0:
			u.stand_down()
		elif level >= u.stars:
			if u.mode == PoliceDriver.Mode.PARKED:
				u.deploy_toward(Game.world.law.last_known(PoliceDriver.case_id()))
			elif u.mode == PoliceDriver.Mode.RETURN:
				u.resume()
