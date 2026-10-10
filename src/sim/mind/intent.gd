class_name Intent
extends Node
## Turns words into runs. Cheapest tier first: Splitter and Linker, Lexicon,
## ROUTE+BIND+TAG, COMPOSE (caps only), Deed floor. Parses once, dry-runs, and
## asks for confirmation on model-derived plans. Never runs on a frame path.

var backend: ModelBackend = ModelBackend.new()


## A coroutine. The actor's words as an Outcome; a lexicon hit is submitted at
## once, a model-derived plan waits with needs_confirm.
func interpret(_actor: int, _text: String) -> IR.Outcome:
	assert(false, "not implemented")
	return null


## A coroutine. The listener's answer to one line: Consent decides, then the
## reply line is written.
func converse(_speaker: int, _listener: int, _line: String) -> IR.Outcome:
	assert(false, "not implemented")
	return null
