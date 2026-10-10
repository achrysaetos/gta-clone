extends Node
## Session-wide state: input bindings, the active world, simulation clock and
## the registry of persistent entities keyed by their stable persist_id.

const ACTIONS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT],
	"interact": [KEY_E],
	"interact_alt": [KEY_G],
	"handbrake": [KEY_SPACE],
	"cam_rotate_left": [KEY_Z],
	"cam_rotate_right": [KEY_C],
	"reload": [KEY_R],
	"use_item": [KEY_Q],
	"help": [KEY_H],
	"save_game": [KEY_F5],
	"load_game": [KEY_F9],
	"toggle_weather": [KEY_F7],
	"fire": [MOUSE_BUTTON_LEFT],
	"aim": [MOUSE_BUTTON_RIGHT],
	"zoom_in": [MOUSE_BUTTON_WHEEL_UP],
	"zoom_out": [MOUSE_BUTTON_WHEEL_DOWN],
	"melee": [KEY_F],
	"pause": [KEY_ESCAPE, KEY_P],
	"weapon_1": [KEY_1],
	"weapon_2": [KEY_2],
	"weapon_3": [KEY_3],
	"weapon_4": [KEY_4],
	"weapon_5": [KEY_5],
	"weapon_next": [KEY_X],
	"talk": [KEY_T],
	"journal": [KEY_J],
	"phone": [KEY_TAB],
	"phone_select": [KEY_ENTER, KEY_KP_ENTER],
	"intent": [KEY_ENTER, KEY_KP_ENTER],
}

var world: Node = null
var player: Node = null
var sim_time := 0.0
var _entities := {}


func _init() -> void:
	for action in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for code in ACTIONS[action]:
			var ev: InputEvent
			if code is int and code < 10:
				ev = InputEventMouseButton.new()
				ev.button_index = code
			else:
				ev = InputEventKey.new()
				ev.physical_keycode = code
			InputMap.action_add_event(action, ev)


func _physics_process(delta: float) -> void:
	if world:
		sim_time += delta


func register(entity: Node) -> void:
	var id: String = entity.persist_id
	assert(not _entities.has(id), "duplicate persist_id %s" % id)
	_entities[id] = entity
	entity.tree_exiting.connect(func(): if _entities.get(id) == entity: _entities.erase(id))


func entity(id: String) -> Node:
	return _entities.get(id)


func entities() -> Dictionary:
	return _entities


func reset() -> void:
	_entities.clear()
	sim_time = 0.0
	world = null
	player = null
