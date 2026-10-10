class_name Splitter
## Deterministic clause splitting: "and then", "then", "; " and ", and" always
## split; a bare "and" splits only before a verb whose clause does not point
## back at the first one. "write a letter and slip it under her door" stays one
## clause because "it" is the letter.

const VERBS := [
	"ask", "bake", "borrow", "break", "bribe", "build", "buy", "call", "carry", "clean", "climb", "close", "collect",
	"come", "convince", "cook", "dance", "deliver", "draw", "drink", "drive", "drop", "eat", "find", "fix", "follow",
	"get", "give", "go", "grab", "help", "hide", "hire", "hit", "hug", "insult", "invite", "juggle", "kiss", "knock",
	"leave", "lend", "lock", "make", "meet", "open", "paint", "pawn", "pay", "perform", "pick", "plant", "play",
	"post", "put", "read", "rent", "run", "say", "sell", "send", "set", "show", "sing", "sit", "sleep", "slip",
	"spread", "start", "steal", "stop", "take", "talk", "tell", "thank", "throw", "visit", "wait", "walk", "warn",
	"wash", "watch", "wear", "work", "write",
]
## Words in a second clause that point back at the first one's object.
const BACKREFS := ["it", "them", "that", "there"]
const ALWAYS := [" and then ", "; ", ", then ", " then ", ", and "]


static func split(text: String) -> PackedStringArray:
	var parts := PackedStringArray([text.strip_edges()])
	for sep in ALWAYS:
		var next := PackedStringArray()
		for p in parts:
			next.append_array(_cut(p, sep, false))
		parts = next
	var out := PackedStringArray()
	for p in parts:
		out.append_array(_cut(p, " and ", true))
	return out


## Cuts `text` at `sep` where the next word is a verb (or always, for the
## unconditional separators that a verb follows).
static func _cut(text: String, sep: String, need_free_verb: bool) -> PackedStringArray:
	var out := PackedStringArray()
	var rest := text
	var from := 0
	while true:
		var i := rest.to_lower().find(sep, from)
		if i < 0:
			break
		var right := rest.substr(i + sep.length()).strip_edges()
		var words := right.to_lower().split(" ", false)
		var verb := not words.is_empty() and words[0] in VERBS
		var free: bool = Array(words.slice(1, 3)).all(func(w): return not w.trim_suffix(",") in BACKREFS)
		if verb and (free or not need_free_verb):
			out.append(rest.substr(0, i).strip_edges().trim_suffix(","))
			rest = right
			from = 0
		else:
			from = i + sep.length()
	out.append(rest.strip_edges())
	return PackedStringArray(Array(out).filter(func(s): return s != ""))
