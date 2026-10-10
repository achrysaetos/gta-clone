class_name DialogueBackend
extends RefCounted
## What an NPC says back. A backend sees only the context Dialogue builds and
## the player's line; it proposes {line, action, args} and never touches the
## world. Dialogue.validate decides whether the proposal stands. reply may be
## a coroutine, so callers always await it.


func reply(_context: Dictionary, _player_line: String) -> Dictionary:
	return {}
