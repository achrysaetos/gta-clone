class_name Phone
extends Node
## The player's phone as a system: a message log any system fills by emitting
## Events.phone_message, and the contacts list. Contacts are not stored: they
## are the NPCs the player has talked to (NpcBrain.talks). PhoneUi is the view.

signal changed

## The apps, in the order A/D steps through them.
const APPS := [
	{"id": "map", "title": "Map"},
	{"id": "contacts", "title": "Contacts"},
	{"id": "messages", "title": "Messages"},
	{"id": "bank", "title": "Bank"},
]
const KEPT := 40

var persist_id := "phone"
## Oldest first: {from, name, text, kind, at (absolute game hour), read}.
var messages: Array = []


func _ready() -> void:
	Game.register(self)
	Events.phone_message.connect(_receive)


func _receive(from: String, name_: String, text: String, kind: String) -> void:
	messages.append({"from": from, "name": name_, "text": text, "kind": kind, "at": snappedf(Economy.abs_hour(), 0.01), "read": false})
	if messages.size() > KEPT:
		messages.pop_front()
	Events.toast.emit("Text from %s" % name_)
	if Game.player:
		Sfx.play("click", Game.player.global_position, -6.0, 1.6)
	changed.emit()


func unread() -> int:
	return messages.filter(func(m): return not m["read"]).size()


func mark_read() -> void:
	for m in messages:
		m["read"] = true
	changed.emit()


## NPCs the player has talked to: [{id, name, regard, body}], by name.
func contacts() -> Array:
	var out := []
	for n in get_tree().get_nodes_in_group("npc"):
		if not n.has_node("Brain") or n.get_node("Brain").talks.is_empty():
			continue
		out.append({"id": n.persist_id, "name": n.display_name, "regard": Dialogue.opinion(n.get_node("Brain"), Game.player.persist_id), "body": n})
	out.sort_custom(func(a, b): return a["name"] < b["name"])
	return out


func save_state() -> Dictionary:
	return {"messages": messages.duplicate(true)}


func load_state(d: Dictionary) -> void:
	messages = d["messages"].duplicate(true)
	changed.emit()
