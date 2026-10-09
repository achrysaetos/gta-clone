extends Node
## Saves and restores world state. The world is rebuilt deterministically from
## its seed, then every registered entity applies its saved state by persist_id.
## Persistent entities are never freed during play; they change state instead,
## so the set of ids is identical between a fresh build and a save.

const VERSION := 1
const DIR := "user://saves"


func path_for(slot: String) -> String:
	return "%s/%s.json" % [DIR, slot]


func snapshot() -> Dictionary:
	var entities := {}
	for id in Game.entities():
		entities[id] = Game.entity(id).save_state()
	return {
		"version": VERSION,
		"seed": Game.world.world_seed,
		"sim_time": Game.sim_time,
		"entities": entities,
	}


func save(slot := "quick") -> Error:
	DirAccess.make_dir_recursive_absolute(DIR)
	var f := FileAccess.open(path_for(slot), FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(snapshot(), "\t"))
	Events.toast.emit("Game saved")
	return OK


func read(slot := "quick") -> Dictionary:
	if not FileAccess.file_exists(path_for(slot)):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path_for(slot)))
	if not parsed is Dictionary or parsed.get("version") != VERSION:
		push_error("save %s unreadable or wrong version" % slot)
		return {}
	return parsed


## Rebuilds the world and applies the slot. Returns false if the slot is missing.
func load_slot(slot := "quick") -> bool:
	var data := read(slot)
	if data.is_empty():
		return false
	await Game.world.rebuild(int(data["seed"]))
	apply(data)
	Events.toast.emit("Game loaded")
	return true


func apply(data: Dictionary) -> void:
	Game.sim_time = data["sim_time"]
	var entities: Dictionary = data["entities"]
	for id in entities:
		var e := Game.entity(id)
		if e == null:
			push_warning("save references unknown entity %s" % id)
			continue
		e.load_state(entities[id])
	Game.world.after_load()


static func v3(a: Variant) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func arr(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]
