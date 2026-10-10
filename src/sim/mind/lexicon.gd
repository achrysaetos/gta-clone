class_name Lexicon
extends RefCounted
## Skeletons ("write a {tone} letter to {recipient}") learned from confirmed
## routes and macro triggers. A hit binds a MacroCall with no model call.
## A slot captures a mention the scene card resolved, or a word that is a tag
## or a claim; whatever a learned entry did not capture it keeps as fixed.

var skeletons: Dictionary = {}        ## skeleton -> {macro: id, fixed: {param: value}}
var _regex: Dictionary = {}           ## skeleton -> [RegEx, param names in order]


## Every trigger of every row becomes a skeleton.
func seed(catalog: Dictionary) -> void:
	for id in catalog:
		for trigger in catalog[id].get("triggers", []):
			_add(normalize(trigger), {"macro": id, "fixed": {}})


## The call the text names, or null on a miss. The call may be missing params
## the skeleton does not mention.
func lookup(text: String, card: SceneCard) -> IR.MacroCall:
	var said := normalize(text)
	var keys := skeletons.keys()
	keys.sort_custom(func(a, b): return a.length() > b.length())
	for sk in keys:
		var m: RegExMatch = _regex[sk][0].search(said)
		if m == null:
			continue
		var call := IR.MacroCall.new()
		call.id = skeletons[sk]["macro"]
		call.args = skeletons[sk]["fixed"].duplicate()
		var whole := true
		var names: Array = _regex[sk][1]
		for i in names.size():
			var v: Variant = resolve(m.get_string(i + 1), card)
			if v == null:
				whole = false
				break
			call.args[names[i]] = v
		if whole:
			return call
	return null


func learn(text: String, call: IR.MacroCall, card: SceneCard) -> void:
	var said := " %s " % normalize(text)
	var fixed := {}
	for p in call.args:
		var v: Variant = call.args[p]
		if v is int:
			var mention := ""
			for k in card.mentions:
				if card.mentions[k] == v and said.contains(" %s " % k) and k.length() > mention.length():
					mention = k
			if mention != "":
				said = said.replace(" %s " % mention, " {%s} " % p)
		elif v is StringName:
			fixed[p] = v
	if said.contains("{"):
		_add(said.strip_edges(), {"macro": call.id, "fixed": fixed})


## A captured phrase as a value: the eid of a mention, else a tag or claim.
static func resolve(phrase: String, card: SceneCard) -> Variant:
	var p := phrase.strip_edges()
	for article in ["the ", "a ", "an "]:
		if not card.mentions.has(p) and p.begins_with(article):
			p = p.trim_prefix(article)
	if card.mentions.has(p):
		return card.mentions[p]
	if StringName(p) in Ontology.TAGS or StringName(p) in Ontology.CLAIMS:
		return StringName(p)
	return null


static func normalize(text: String) -> String:
	return " ".join(Linker.words_of(text))


func save_state() -> Dictionary:
	return skeletons.duplicate(true)


func load_state(d: Dictionary) -> void:
	for sk in d:
		var fixed := {}
		for p in d[sk]["fixed"]:
			fixed[p] = StringName(d[sk]["fixed"][p])
		_add(sk, {"macro": StringName(d[sk]["macro"]), "fixed": fixed})


func _add(sk: String, entry: Dictionary) -> void:
	var pattern := ""
	var names := []
	for w in sk.split(" ", false):
		if w.begins_with("{") and w.ends_with("}"):
			pattern += "(.+?) "
			names.append(StringName(w.substr(1, w.length() - 2)))
		else:
			pattern += _escape(w) + " "
	skeletons[sk] = entry
	_regex[sk] = [RegEx.create_from_string("^" + pattern.strip_edges() + "$"), names]


static func _escape(w: String) -> String:
	var out := ""
	for ch in w:
		out += ("\\" + ch) if ch in ".^$*+?()[]{}|\\" else ch
	return out
