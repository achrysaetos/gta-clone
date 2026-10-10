class_name DialogueBackend
extends RefCounted
## What an NPC says back. A backend sees only the context Dialogue builds and
## the player's line; it proposes {line, action, args} and never touches the
## world. Dialogue.validate decides whether the proposal stands. reply may be
## a coroutine, so callers always await it.

## The spoken line so far, while a streaming backend is still generating.
## Only display may use it: the action is unknown until reply returns.
signal partial(line_so_far: String)


func reply(_context: Dictionary, _player_line: String) -> Dictionary:
	return {}


## A hint that a conversation with this context has started and a reply will
## be asked for soon. Backends that can get ready early do.
func prefill(_context: Dictionary) -> void:
	pass
