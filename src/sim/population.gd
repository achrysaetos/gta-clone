class_name Population
## Generates the neighborhood's residents from the world seed: a home, maybe a
## job, a look, and a daily schedule. Output rows have the same shape as
## authored NPC rows in LevelMicro, plus "schedule".

const FIRST := ["Ana", "Ben", "Chen", "Dara", "Eli", "Fay", "Gus", "Hana", "Ivo", "Jade", "Kofi", "Lena", "Milo", "Nia", "Omar", "Pia",
	"Quinn", "Rosa", "Sami", "Tess", "Umar", "Vera", "Wes", "Yara", "Zoe", "Abel", "Bea", "Cyrus", "Dina", "Ezra"]
const SKIN := ["f1c8a5", "e0b48f", "c58c6a", "a8735a", "8d5a3c", "6b4430"]
const SHIRT := ["e8b83a", "5a8a6a", "3f7f86", "c2463a", "e9e4d8", "7b6aa8", "d98b4a", "4a6fa5", "9aa38f"]
const PANTS := ["2e3440", "3a4a5c", "ddd6c8", "5b4a3a", "1d2333", "6a6f5a"]
const HAIR := ["1a1310", "3b2a1e", "8a6a3a", "b7a58a", "2a1d17", "d8d0c0"]

## Archetype -> schedule template: [hour, activity, place-kind]. Place kinds
## resolve to a concrete place per resident ("home", "work", "shop" picks one
## of the places marked "food", or a named pool).
const ARCHETYPES := {
	"worker": [[0.0, "home", "home"], [7.5, "work", "work"], [12.0, "shop", "shop"], [12.9, "sit", "bench"], [13.3, "work", "work"],
		[17.5, "stroll", "stroll"], [19.0, "shop", "shop"], [19.5, "home", "home"]],
	"retiree": [[0.0, "home", "home"], [9.0, "stroll", "stroll"], [10.5, "shop", "shop"], [11.0, "sit", "bench"], [14.0, "stroll", "stroll"],
		[17.0, "home", "home"]],
	"night_owl": [[0.0, "stroll", "stroll"], [3.0, "home", "home"], [14.0, "stroll", "stroll"], [16.5, "sit", "bench"], [18.0, "shop", "shop"],
		[18.5, "stroll", "stroll"]],
}


static func generate(rng: RandomNumberGenerator, places: Dictionary, count: int) -> Array:
	var homes := _keys_with(places, "home_")
	var works := _keys_with(places, "work_")
	var benches := _keys_with(places, "bench_")
	var foods := places.keys().filter(func(k): return places[k].get("food", false))
	foods.sort()
	var archetypes := ARCHETYPES.keys()
	var out := []
	for i in count:
		var arch: String = archetypes[[0, 0, 0, 1, 2][rng.randi() % 5]]
		var resolve := {"home": homes[rng.randi() % homes.size()], "work": works[rng.randi() % works.size()],
			"bench": benches[rng.randi() % benches.size()], "shop": foods[rng.randi() % foods.size()], "stroll": "stroll"}
		var jitter := rng.randf_range(-0.4, 0.4)
		var schedule := []
		for row in ARCHETYPES[arch]:
			schedule.append({"at": fposmod(row[0] + (jitter if row[0] > 0.0 else 0.0), 24.0), "do": row[1], "place": resolve[row[2]]})
		out.append({
			"id": "res_%02d" % i, "name": FIRST[i % FIRST.size()], "role": "resident", "faction": "civilian", "armed": false,
			"pos": places[resolve["home"]]["pos"], "routine": [], "schedule": schedule, "archetype": arch,
			"palette": {"skin": Color(SKIN[rng.randi() % SKIN.size()]), "shirt": Color(SHIRT[rng.randi() % SHIRT.size()]),
				"pants": Color(PANTS[rng.randi() % PANTS.size()]), "shoes": Color("222222"), "hair": Color(HAIR[rng.randi() % HAIR.size()])},
		})
	return out


static func _keys_with(places: Dictionary, prefix: String) -> Array:
	var keys := places.keys().filter(func(k): return k.begins_with(prefix))
	keys.sort()
	return keys


## The schedule row in force at `hour` (rows are sorted by "at").
static func current(schedule: Array, hour: float) -> int:
	var idx := schedule.size() - 1
	for i in schedule.size():
		if schedule[i]["at"] <= hour:
			idx = i
	return idx


## The archetype whose template produced `schedule` ("" for none).
static func archetype_of(schedule: Array) -> String:
	var does := schedule.map(func(r): return r["do"])
	for arch in ARCHETYPES:
		if does == ARCHETYPES[arch].map(func(r): return r[1]):
			return arch
	return ""
