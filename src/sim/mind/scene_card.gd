class_name SceneCard
extends RefCounted
## The model's whole view of the world for one request: at most MAX entities
## with short handles, chosen by relevance, as sentences plus a handle table.
## Relevance order: the actor, what the words mention, their homes, doors and
## owners, the partner, then what is near the actor.

const MAX := 24
const NEAR := 40.0

var handles: Dictionary = {}          ## "@priya" -> eid; scoped to this request
var lines: PackedStringArray          ## "@priya: person, Priya. Home @priya_home; its door @priya_door."
var kinds: Dictionary = {}            ## handle -> Ontology kind
var tags: Dictionary = {}             ## handle -> PackedStringArray of tags it carries
var names: Dictionary = {}            ## eid -> display name
var mentions: Dictionary = {}         ## Linker.link of the text: mention -> eid
var _of: Dictionary = {}              ## eid -> handle


static func build(view: Store, actor: int, text: String, partner := -1) -> SceneCard:
	var card := SceneCard.new()
	card.mentions = Linker.link(view, actor, text)
	var order: Array[int] = [actor]
	for e in card.mentions.values():
		order.append(e)
	if partner >= 0:
		order.append(partner)
	var i := 0
	while i < order.size():
		var e := order[i]
		var home := view.home_of(e) if view.kind_of(e) == &"person" else -1
		var place := e if view.kind_of(e) == &"place" else home
		for x in [home, Linker.door_of(view, place), view.get_c(e, &"owner").get("by", -1)]:
			if x >= 0 and not x in order:
				order.append(x)
		i += 1
	var body := view.node_of(actor)
	if body is Node3D:
		for e in view.near(body.global_position, NEAR):
			if not e in order and view.kind_of(e) in [&"person", &"place"]:
				order.append(e)
	order = order.slice(0, MAX)
	# A door takes its home's name, so homes get theirs first.
	for e in order:
		if card._door_owner(view, e) < 0:
			card._add(view, e, actor)
	for e in order:
		card._add(view, e, actor)
	for e in order:
		card.lines.append(card._describe(view, e, actor))
	return card


func handle_of(e: int) -> String:
	return _of.get(e, "")


func _add(view: Store, e: int, actor: int) -> void:
	if _of.has(e):
		return
	var nm: Dictionary = view.get_c(e, &"name")
	names[e] = "you" if e == actor else nm.get("text", "something")
	var h := "$self"
	if e != actor:
		var owner: int = view.get_c(e, &"owner").get("by", -1)
		var door_of := _door_owner(view, e)
		var aliases: Array = Array(nm.get("aliases", PackedStringArray()))
		var private: bool = not view.get_c(e, &"place").get("public", true)
		if view.kind_of(e) == &"person":
			h = "@" + _slug(String(names[e]).to_lower().trim_prefix("the "))
		elif private and owner >= 0 and _of.has(owner) and view.home_of(owner) == e:
			h = "%s_home" % _slug_of(owner)
		elif door_of >= 0 and _of.has(door_of):
			h = "%s_door" % _of[door_of].trim_suffix("_home")
		elif not aliases.is_empty():
			h = "@" + _slug(aliases[0])
		else:
			h = "@" + _slug(names[e])
		var base := h
		var n := 2
		while handles.has(h):
			h = "%s_%d" % [base, n]
			n += 1
	handles[h] = e
	_of[e] = h
	kinds[h] = view.kind_of(e)
	var t := PackedStringArray()
	for k in view.get_c(e, &"tags"):
		if view.get_c(e, &"tags")[k]:
			t.append(k)
	tags[h] = t


func _slug_of(e: int) -> String:
	return _of[e] if _of[e] != "$self" else "@my"


## The place whose door this is, or -1.
func _door_owner(view: Store, e: int) -> int:
	var places := view.with_c(&"place")
	for p in places:
		if places[p].get("door", -1) == e:
			return p
	return -1


static func _slug(text: String) -> String:
	var out := ""
	for ch in text.to_lower():
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	return out.trim_prefix("_").trim_suffix("_")


func _describe(view: Store, e: int, actor: int) -> String:
	var h: String = _of[e]
	if e == actor:
		var home := view.home_of(actor)
		return "$self: you, the player. You have $%d.%s" % [view.qty(actor, &"cash"),
			(" You live at %s." % _of[home]) if _of.has(home) else ""]
	var k: StringName = kinds[h]
	var s := "%s: %s, %s." % [h, k, names[e]]
	var cat: StringName = view.get_c(e, &"cat").get("is", &"")
	if cat != &"":
		s += " A %s." % cat
	var owner: int = view.get_c(e, &"owner").get("by", -1)
	if owner >= 0 and _of.has(owner):
		s += " Belongs to %s." % _of[owner]
	if k == &"person":
		var home := view.home_of(e)
		if _of.has(home):
			s += " Lives at %s." % _of[home]
	var door := Linker.door_of(view, e) if k == &"place" else -1
	if _of.has(door):
		s += " Its door is %s." % _of[door]
	var shown: PackedStringArray = tags[h]
	if not shown.is_empty():
		s += " (%s)" % ", ".join(shown)
	return s
