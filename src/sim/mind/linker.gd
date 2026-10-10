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
			var named := view.resolve_alias(w)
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
			if n == 1 and (phrase in SKIP or phrase.length() < 2):
				continue
			var ids := view.resolve_alias(phrase)
			if ids.is_empty():
				continue
			out[phrase] = ids[0]
			if kind_of(view, ids[0]) == &"person":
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
		return home_of(view, owner)
	if noun in DOOR:
		return door_of(view, home_of(view, owner))
	for e in view.resolve_alias(noun):
		if view.get_c(e, &"owner").get("by", -1) == owner:
			return e
	return -1


## The place a person owns, or -1.
static func home_of(view: Store, person: int) -> int:
	if person < 0:
		return -1
	var places := view.with_c(&"place")
	var owners := view.with_c(&"owner")
	for e in owners:
		if places.has(e) and owners[e].get("by", -1) == person:
			return e
	return -1


static func door_of(view: Store, place: int) -> int:
	return view.get_c(place, &"place").get("door", -1) if place >= 0 else -1


## The entity's kind, from the components only that kind carries (request M3
## asks track K for a Store read).
static func kind_of(view: Store, e: int) -> StringName:
	for c in [[&"place", &"place"], [&"claim", &"info"], [&"terms", &"commitment"], [&"proc", &"process"], [&"needs", &"person"]]:
		if view.has_c(e, c[0]):
			return c[1]
	if view.has_c(e, &"mind"):
		return &"group" if view.has_c(e, &"cat") else &"person"
	return &"object"
