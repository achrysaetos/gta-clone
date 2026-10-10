class_name Ontology
## What the world store can hold: entity kinds, component columns with the
## writer class of every field, the category tree, and the closed tag and
## claim vocabularies. Rows only; ops and rules read them. See
## docs/design/interpreter.md section 5.

const KINDS := [&"person", &"object", &"place", &"group", &"info", &"commitment", &"process", &"account"]

## Who may write a field: "describe" (the model, through make or set),
## "op:<name>" (only that op), "rule" (only reaction or world rules) or
## "sensor" (only the node mirrors).
const WRITERS := [&"describe", &"op", &"rule", &"sensor"]

const COMPONENTS := {
	&"name":  {"on": KINDS, "fields": {"text": [TYPE_STRING, "describe"], "aliases": [TYPE_PACKED_STRING_ARRAY, "describe"]}},
	&"cat":   {"on": [&"object", &"place", &"group"], "fields": {"is": [TYPE_STRING_NAME, "op:make"]}},
	&"at":    {"on": [&"person", &"object"], "fields": {"in": [TYPE_INT, "op:move"], "how": [TYPE_STRING_NAME, "op:move"]}},
	&"owner": {"on": [&"object", &"place", &"account"], "fields": {"by": [TYPE_INT, "op:own"]}},
	&"qty":   {"on": [&"person", &"object", &"account", &"group"], "conserved": true, "fields": {"cash": [TYPE_INT, "op:transfer"], "units": [TYPE_INT, "op:transfer"]}},
	# Open: each tag in TAGS is a boolean field with writer "describe".
	&"tags":  {"on": KINDS, "open": true, "vocab": "TAGS", "fields": {}},
	&"text":  {"on": [&"object", &"info"], "max": 600, "fields": {"body": [TYPE_STRING, "describe"], "carries": [TYPE_INT, "describe"]}},
	&"claim": {"on": [&"info"], "fields": {"s": [TYPE_INT, "op:claim"], "p": [TYPE_STRING_NAME, "op:claim"], "o": [TYPE_INT, "op:claim"], "true": [TYPE_BOOL, "rule"], "origin": [TYPE_INT, "op:claim"]}},
	&"offer": {"on": [&"object", &"person", &"place"], "fields": {"what": [TYPE_INT, "describe"], "price": [TYPE_INT, "describe"], "unit": [TYPE_STRING_NAME, "describe"]}},
	&"place": {"on": [&"place"], "fields": {"public": [TYPE_BOOL, "sensor"], "claimed_by": [TYPE_INT, "rule"], "hours": [TYPE_VECTOR2, "sensor"], "door": [TYPE_INT, "sensor"], "status": [TYPE_STRING_NAME, "rule"]}},
	&"terms": {"on": [&"commitment"], "fields": {"parties": [TYPE_PACKED_INT64_ARRAY, "op:commit"], "open": [TYPE_BOOL, "op:commit"], "pred": [TYPE_DICTIONARY, "op:commit"], "window": [TYPE_VECTOR2, "op:commit"], "kept": [TYPE_DICTIONARY, "op:commit"], "broken": [TYPE_DICTIONARY, "op:commit"], "reward": [TYPE_STRING, "op:commit"], "state": [TYPE_STRING_NAME, "rule"], "acc": [TYPE_FLOAT, "rule"]}},
	&"proc":  {"on": [&"process"], "fields": {"row": [TYPE_STRING_NAME, "op:start"], "subject": [TYPE_INT, "op:start"], "next_at": [TYPE_FLOAT, "rule"], "on": [TYPE_BOOL, "op:stop"]}},
	&"mind":  {"on": [&"person", &"group"], "fields": {"traits": [TYPE_PACKED_STRING_ARRAY, "sensor"], "goal_run": [TYPE_INT, "rule"]}},
	&"needs": {"on": [&"person"], "fields": {"hunger": [TYPE_FLOAT, "sensor"], "sleep": [TYPE_FLOAT, "sensor"], "lonely": [TYPE_FLOAT, "sensor"], "thirst": [TYPE_FLOAT, "sensor"]}},
	&"body":  {"on": [&"person", &"object"], "fields": {"node": [TYPE_STRING, "sensor"]}},
}

## Edge kinds in Store._out/_in. `relate` writes them; reaction rules read them.
const EDGES := [&"regard", &"close", &"kin", &"rival", &"member", &"employs", &"frequents", &"knows"]

## What can be made. `parent` chains end at &"" and never loop. `mesh` is one of
## the 16 generic looks; group categories have no mesh. `inputs` maps a category
## or a QtyKey to the amount `make` consumes.
const CATEGORIES := {
	&"item":       {"parent": &"",         "size": &"small",  "tags": [],                                   "inputs": {},                 "minutes": 0,  "mesh": &"misc",       "icon": &"box"},
	&"document":   {"parent": &"item",     "size": &"flat",   "tags": [&"readable", &"flat", &"flammable"], "inputs": {},                 "minutes": 10, "mesh": &"sheet",      "icon": &"note"},
	&"paper":      {"parent": &"document", "size": &"flat",   "tags": [&"readable", &"flat", &"flammable"], "inputs": {&"paper": 1},      "minutes": 20, "mesh": &"door_note",  "icon": &"note"},
	&"art":        {"parent": &"item",     "size": &"medium", "tags": [&"readable", &"artistic"],           "inputs": {&"cash": 5},       "minutes": 60, "mesh": &"flag",       "icon": &"art"},
	&"sign":       {"parent": &"item",     "size": &"medium", "tags": [&"readable"],                        "inputs": {&"cash": 2},       "minutes": 15, "mesh": &"sign",       "icon": &"sign"},
	&"furniture":  {"parent": &"item",     "size": &"large",  "tags": [&"sittable"],                        "inputs": {&"cash": 10},      "minutes": 30, "mesh": &"box",        "icon": &"chair"},
	&"stall":      {"parent": &"furniture", "size": &"large", "tags": [&"surface", &"sells"],               "inputs": {&"cash": 15},      "minutes": 40, "mesh": &"stand",      "icon": &"stall"},
	&"food":       {"parent": &"item",     "size": &"small",  "tags": [&"edible"],                          "inputs": {&"ingredient": 1}, "minutes": 10, "mesh": &"food",       "icon": &"food"},
	&"drink":      {"parent": &"item",     "size": &"small",  "tags": [&"drinkable"],                       "inputs": {&"ingredient": 1}, "minutes": 5,  "mesh": &"bottle",     "icon": &"cup"},
	&"ingredient": {"parent": &"item",     "size": &"small",  "tags": [],                                   "inputs": {},                 "minutes": 0,  "mesh": &"bag",        "icon": &"bag"},
	&"container":  {"parent": &"item",     "size": &"medium", "tags": [&"container"],                       "inputs": {&"cash": 3},       "minutes": 5,  "mesh": &"box",        "icon": &"box"},
	&"plant":      {"parent": &"item",     "size": &"medium", "tags": [&"flammable"],                       "inputs": {&"cash": 2},       "minutes": 10, "mesh": &"flower",     "icon": &"plant"},
	&"clothing":   {"parent": &"item",     "size": &"small",  "tags": [&"wear"],                            "inputs": {&"cash": 8},       "minutes": 30, "mesh": &"bag",        "icon": &"shirt"},
	&"tool":       {"parent": &"item",     "size": &"small",  "tags": [],                                   "inputs": {&"cash": 6},       "minutes": 20, "mesh": &"tool",       "icon": &"tool"},
	&"misc":       {"parent": &"item",     "size": &"small",  "tags": [],                                   "inputs": {},                 "minutes": 5,  "mesh": &"misc",       "icon": &"box"},
	&"band":       {"parent": &"",         "size": &"none",   "tags": [&"performs"],                        "inputs": {},                 "minutes": 0,  "mesh": &"",           "icon": &"music"},
	&"business":   {"parent": &"",         "size": &"none",   "tags": [&"employs", &"sells"],               "inputs": {},                 "minutes": 0,  "mesh": &"",           "icon": &"shop"},
}

## The 16 generic looks a Thing can wear (candidate C's look categories).
const MESHES := [&"sheet", &"box", &"bottle", &"bag", &"stand", &"sign", &"instrument", &"food", &"tool", &"crowd_marker", &"coin", &"door_note", &"flag", &"flower", &"device", &"misc"]

## Closed tag vocabulary. The first block is every boolean key Verbs.ROWS
## matches today, so a tagged Thing answers the existing verbs.
const TAGS := [
	&"atm", &"breachable", &"breaches",
	&"drivable", &"hiding_me", &"hidden", &"locked", &"key_side", &"carried", &"wedge", &"door", &"open",
	&"lockable", &"for_sale", &"item", &"owned", &"searchable", &"person", &"has_contents", &"container",
	&"hideable", &"occupied", &"carrying", &"liftable", &"sittable", &"flammable", &"ignites", &"soakable",
	&"liquid_fuel", &"climbable", &"pushable", &"breakable", &"self", &"edible", &"drinkable", &"medical",
	&"picks_locks", &"wear", &"sleepable", &"elevator", &"can_up", &"can_down",
	&"readable", &"flat", &"surface", &"artistic", &"sells", &"performs", &"employs", &"permit", &"valuable",
	&"fragile", &"sentimental", &"illegal", &"loud",
	&"romantic", &"sincere", &"funny", &"skillful", &"angry", &"sad", &"threatening", &"generous", &"rude",
	&"polite", &"kind", &"cruel", &"brave", &"embarrassing", &"scary", &"impressive", &"strange",
]

## Closed predicates an `info` claim can assert: claim(s, p, o?).
const CLAIMS := [
	&"closing", &"loves", &"hates", &"likes", &"owes", &"stole", &"is_police", &"sick", &"cheating",
	&"hiring", &"dangerous", &"dirty", &"haunted", &"robbed", &"for_sale", &"open", &"closed", &"dead",
	&"alive", &"pregnant", &"married", &"divorced", &"broke", &"rich", &"lying", &"armed", &"drunk",
	&"wanted", &"innocent", &"guilty", &"moving_away", &"new_in_town", &"fired", &"promoted", &"engaged",
	&"rival_of", &"friend_of", &"works_at", &"lives_at", &"member_of",
]
