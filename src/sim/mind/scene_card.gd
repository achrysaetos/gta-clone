class_name SceneCard
extends RefCounted
## The model's whole view of the world for one request: at most MAX entities
## with short handles, chosen by relevance, as sentences plus a handle table.

const MAX := 24

var handles: Dictionary = {}          ## "@priya" -> eid; scoped to this request
var lines: PackedStringArray          ## "@priya: person, your neighbor, lives at @priya_home"


static func build(_view: Store, _actor: int, _text: String, _partner := -1) -> SceneCard:
	assert(false, "not implemented")
	return null
