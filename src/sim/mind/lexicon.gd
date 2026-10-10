class_name Lexicon
extends RefCounted
## Skeletons ("write a {tone} letter to {recipient}") learned from confirmed
## routes and macro triggers. A hit binds a MacroCall with no model call.

var skeletons: Dictionary = {}        ## skeleton -> macro id


## The call the text names, or null on a miss.
func lookup(_text: String, _card: SceneCard) -> IR.MacroCall:
	assert(false, "not implemented")
	return null


func learn(_text: String, _call: IR.MacroCall, _card: SceneCard) -> void:
	assert(false, "not implemented")
