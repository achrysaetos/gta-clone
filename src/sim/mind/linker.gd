class_name Linker
## Deterministic mention resolution through Store aliases plus pronoun and
## possessive rules ("her door" -> priya.home.door).

const SELF := ["i", "me", "myself"]
const MINE := ["my", "mine"]
const POSSESSIVE := ["her", "his", "their"]
## Possessed nouns that name a person's home, and its door.
const HOME := ["home", "house", "apartment", "flat", "place"]
const DOOR := ["door", "doorstep"]
const SKIP := ["a", "an", "the", "to", "at", "in", "on", "of", "for", "and", "with", "that", "is", "it", "up", "out"]


## Mention text -> eid for every mention it can resolve in the clause, in the
## order they appear.
static func link(view: Store, actor: int, clause: String) -> Dictionary:
	var words := words_of(clause)
	var out := {}
	var last_person := -1
	var i := 0
	while i < words.size():
		var w: String = words[i]
		var owner := -1
		if w in MINE:
			owner = actor
		elif w in POSSESSIVE:
			owner = last_person
		elif i + 1 < words.size() and words[i + 1] == "'s":
			var named := resolve(view, w)
			owner = named[0] if not named.is_empty() else -1
		if owner >= 0:
			var j := i + (2 if words.size() > i + 1 and words[i + 1] == "'s" else 1)
			var noun: String = words[j] if j < words.size() else ""
			var thing := possessed(view, owner, noun)
			if thing >= 0:
				out[" ".join(words.slice(i, j + 1))] = thing
				i = j + 1
				continue
		if w in SELF:
			out[w] = actor
			i += 1
			continue
		var hit := false
		for n in [3, 2, 1]:
			if i + n > words.size():
				continue
			var phrase := " ".join(words.slice(i, i + n))
			if words[i + n - 1] in SKIP or n == 1 and phrase.length() < 2:
				continue
			var ids := resolve(view, phrase)
			if ids.is_empty():
				continue
			out[phrase] = ids[0]
			if view.kind_of(ids[0]) == &"person":
				last_person = ids[0]
			i += n
			hit = true
			break
		if not hit:
			i += 1
	return out


## Lowercase words with possessive 's split off and punctuation dropped.
static func words_of(text: String) -> PackedStringArray:
	var t := text.to_lower().replace("’", "'")
	for p in [",", ".", "!", "?", ";", ":", "\""]:
		t = t.replace(p, " ")
	t = t.replace("'s ", " 's ")
	if t.ends_with("'s"):
		t = t.trim_suffix("'s") + " 's"
	return t.split(" ", false)


## What `owner`'s noun names: their home, its door, or a thing they own
## whose alias is the noun.
static func possessed(view: Store, owner: int, noun: String) -> int:
	if noun in HOME:
		return view.home_of(owner)
	if noun in DOOR:
		return door_of(view, view.home_of(owner))
	for e in resolve(view, noun):
		if view.get_c(e, &"owner").get("by", -1) == owner:
			return e
	return -1


## Entities a phrase names: their aliases, else their name ("Priya", "the
## guard", "Corner Shop"), which the store does not index.
## An exact alias or name comes first, then people and places, before things
## that only share a word ("the diner" is Sal's Diner, not "bench diner 1").
static func resolve(view: Store, phrase: String) -> PackedInt64Array:
	var ids := view.resolve_alias(phrase)
	if not ids.is_empty():
		var want := phrase.to_lower().trim_prefix("the ")
		var rank := func(e: int) -> int:
			var nm := view.get_c(e, &"name")
			var exact: bool = want in Array(nm.get("aliases", PackedStringArray())) or String(nm.get("text", "")).to_lower().trim_prefix("the ") == want
			return (0 if exact else 2) + (0 if view.kind_of(e) in [&"person", &"place"] else 1)
		var ranked := Array(ids)
		ranked.sort_custom(func(a, b): return rank.call(a) < rank.call(b) or rank.call(a) == rank.call(b) and a < b)
		return PackedInt64Array(ranked)
	var want := phrase.to_lower().trim_prefix("the ")
	var names := view.with_c(&"name")
	for e in names:
		var n: String = String(names[e].get("text", "")).to_lower().trim_prefix("the ")
		if n == want or n.get_slice(" ", 0) == want and view.kind_of(e) == &"person":
			ids.append(e)
	ids.sort()
	return ids


static func door_of(view: Store, place: int) -> int:
	return view.get_c(place, &"place").get("door", -1) if place >= 0 else -1

