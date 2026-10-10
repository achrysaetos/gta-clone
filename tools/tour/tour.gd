extends Node
## The MVP tour (see main.gd). Each stop stages a scene with the test kits,
## plays it through the keyboard, takes shots and prints what happened. The
## model is whatever the game picked at start: the live server when it
## answers, else the scripted fallback. Writes <shots>/tour.json.

const STOPS := ["title", "letter", "rumor", "deed", "talk", "phone", "sledgehammer", "extras"]
## Typed at the corner by the shop; {who} is a resident out near the player.
const EXTRAS := [
	"buy a notebook from Marta",
	"leave {who} a note",
	"start a rumor that the diner is closing",
	"sing a song for {who}",
	"insult {who}",
	"help {who}",
	"make a lemonade stand",
	"dance on the sidewalk",
	"give {who} a flower",
	"bake a cake for my neighbor",
]

var h: GameHarness
var front: Front
var log_rows: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_go.call_deferred()


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var shots := "evidence/tour"
	var only: PackedStringArray = STOPS
	for i in args.size():
		if args[i] == "--shots":
			shots = args[i + 1]
		elif args[i] == "--only":
			only = args[i + 1].split(",")
	DirAccess.make_dir_recursive_absolute(shots)
	front = (load(Front.SCENE) as PackedScene).instantiate()
	get_tree().root.add_child(front)
	h = GameHarness.new(get_tree())
	h.shots_dir = shots
	h.world = front.world
	for stop in STOPS:
		if stop in only:
			var t0 := Time.get_ticks_msec()
			_say("== %s" % stop)
			await call("_" + stop)
			_say("   %s took %.1f s" % [stop, (Time.get_ticks_msec() - t0) / 1000.0])
	for f in h.failures:
		_say("FAILED: " + f)
	var out := FileAccess.open(shots + "/tour.json", FileAccess.WRITE)
	out.store_string(JSON.stringify({"log": log_rows, "failures": h.failures, "notes": h.notes}, "\t"))
	out.close()
	await h.teardown()
	get_tree().quit(1 if not h.failures.is_empty() else 0)


func _say(line: String) -> void:
	print(line)
	log_rows.append(line)


func _intent() -> Intent:
	return Interp.of().intent


func _pc() -> PlayerController:
	return h.player.get_node("Controller")


func _title() -> void:
	await h.step(30)
	h.shot("tour_title")
	var new_game: Button = null
	for b in front.find_children("*", "Button", true, false):
		if b.text == "New game":
			new_game = b
	h.check(new_game != null, "the title offers New game")
	new_game.pressed.emit()
	await h.seconds(3.0)
	h.check(not get_tree().paused, "New game unpaused the world")
	await IntentKit.until(h, func(): return _intent().backend is LlamaModel and Talk.backend is HttpBackend, 5.0)
	_say("intent backend: %s, talk backend: %s" % [_intent().backend.get_script().resource_path.get_file(), Talk.backend.get_script().resource_path.get_file()])
	h.shot("tour_new_game")


func _type(text: String, enter := true) -> void:
	await IntentKit.key(h, KEY_ENTER)
	await IntentKit.type_keys(h, text, enter)


## The card for the last typed intent, waiting up to `seconds` for the model.
func _card(seconds := 90.0) -> PlanCard:
	var t0 := Time.get_ticks_msec()
	await IntentKit.until(h, func(): return _pc().plan_card != null, seconds)
	var pc := _pc().plan_card
	_say("   card after %.1f s: %s" % [(Time.get_ticks_msec() - t0) / 1000.0, " | ".join(pc.lines()) if pc else "none"])
	return pc


## Presses Enter on a waiting card, then waits out the model's PROSE.
func _confirm(pc: PlanCard) -> void:
	if pc == null or not pc.outcome.needs_confirm:
		return
	var t0 := Time.get_ticks_msec()
	await IntentKit.key(h, KEY_ENTER)
	await IntentKit.until(h, func(): return not is_instance_valid(pc) or not pc.busy, 90.0)
	_say("   confirmed, ran after %.1f s" % [(Time.get_ticks_msec() - t0) / 1000.0])


## Walks the player to wherever the player's runs point, until none is left.
func _follow(seconds := 60.0) -> void:
	var it := _intent()
	var t := 0.0
	while t < seconds:
		var me := it.world().eid_of(h.player)
		var mine: Array = it.runs.keys().filter(func(id): return it.runs[id] == me)
		if mine.is_empty() and it._chains.is_empty():
			return
		if not mine.is_empty():
			var bi := it.body_intent(mine[0])
			if bi != null and bi.kind != IR.BodyIntent.Kind.IDLE:
				await h.walk_to(bi.pos, 8.0, 1.0)
		await h.seconds(0.25)
		t += 0.5


func _letter() -> void:
	var s := Interp.of().store
	await h.set_hour(13.0)
	var r := WorldKit.away_resident(h, s)
	if not h.check(not r.is_empty(), "a resident is out, away from home"):
		return
	var who: int = r["mind"]
	var home: int = r["home"]
	var name: String = s.get_c(who, &"name")["text"]
	var cash0: int = Game.player.money
	await _type("write a love letter to %s and slip it under her door" % name, false)
	await h.step(5)
	h.shot("tour_intent_box")
	await IntentKit.key(h, KEY_ENTER)
	var pc := await _card()
	if not h.check(pc != null, "the letter got a card"):
		return
	h.shot("tour_plan_card")
	await _confirm(pc)
	await _follow(90.0)
	var letter := s.find_one({"cat": &"paper", "at_in": home})
	var door: int = s.get_c(home, &"place")["door"]
	_say("   home %s at %s, door at %s, player at %s" % [s.get_c(home, &"name").get("text"), s.pos_of(home), s.pos_of(door), h.player.global_position])
	_say("   cash %d -> %d; letter in %s's home: %s; text: %s" % [cash0, Game.player.money, name, letter >= 0,
		str(s.get_c(letter, &"text").get("body")) if letter >= 0 else ""])
	h.check(letter >= 0, "a letter lies inside %s's home" % name)
	await h.step(10)
	h.shot("tour_letter_delivered")
	# The camera looks at the door from inside the building, which it cuts
	# away; Z twice turns it to face the building's front, as a player would.
	for i in 2:
		await IntentKit.key(h, KEY_Z)
	await h.seconds(1.5)
	h.shot("tour_letter_at_door")
	for i in 2:
		await IntentKit.key(h, KEY_C)
	await h.seconds(1.0)


func _rumor() -> void:
	await h.set_hour(10.0)
	var s := Interp.of().store
	var diner := s.eid_for("seed:place:diner")
	var owner: int = s.get_c(diner, &"owner").get("by", -1)
	var crowd := WorldKit.strangers(h, s, [owner], 4)
	if not h.check(crowd.size() == 4, "four strangers to talk to"):
		return
	var base := Vector3(-3.0, 0.15, 7.5)
	for i in crowd.size():
		WorldKit.pin(s.node_of(crowd[i]), base + Vector3(cos(i * TAU / 4.0), 0, sin(i * TAU / 4.0)) * 1.0)
	h.player.global_position = base + Vector3(1.4, 0, 1.0)
	await h.step(2)
	var name: String = s.get_c(crowd[0], &"name")["text"]
	await _type("tell %s that the diner is closing" % name)
	await _card(30.0)
	await _follow(30.0)
	var rumor := -1
	for info in s.edges(crowd[0], &"knows"):
		if s.get_c(info, &"claim").get("s") == diner and s.get_c(info, &"claim").get("p") == &"closing":
			rumor = info
	if not h.check(rumor >= 0, "%s heard the diner is closing" % name):
		return
	var told := s.edges_in(rumor, &"knows").size()
	for i in 60 * 40:
		await h.step()
		if s.edges_in(rumor, &"knows").size() >= told + 3:
			break
	_say("   believers %d -> %d" % [told, s.edges_in(rumor, &"knows").size()])
	h.shot("tour_rumor")


func _deed() -> void:
	var deeds := []
	var on_deed := func(_actor: int, tags: PackedStringArray, _cell: Vector2i): deeds.append(tags)
	Events.deed.connect(on_deed)
	h.player.global_position = Vector3(-2.0, LevelMicro.CURB, -7.0)
	await h.step(5)
	await _type("juggle three oranges")
	var pc := await _card()
	if pc != null:
		h.shot("tour_deed_card")
		await _confirm(pc)
		await _follow(15.0)
	Events.deed.disconnect(on_deed)
	_say("   deeds: %s" % str(deeds))
	h.check(not deeds.is_empty(), "the deed reached the world")
	h.shot("tour_deed_done")


func _talk() -> void:
	var marta: Humanoid = Game.entity("npc_shopkeeper")
	DialogueScenes.freeze(marta)
	await DialogueScenes.stand_by(h, marta)
	await h.tap("talk")
	if not h.check(Talk.box != null, "T opened a conversation with Marta"):
		return
	var final := []
	Talk.replied.connect(func(_b, r): final.append(r), CONNECT_ONE_SHOT)
	for ch in "Hi Marta, what do you sell here?":
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.unicode = ch.unicode_at(0)
		Input.parse_input_event(ev)
	await h.step(1)
	await IntentKit.key(h, KEY_ENTER)
	var t0 := Time.get_ticks_msec()
	var bubbles := []
	var streamed_shot := false
	while final.is_empty() and Time.get_ticks_msec() - t0 < 60000:
		for c in marta.get_children():
			if c is Label3D and c.has_meta("talk_bubble") and c.text != "" and (bubbles.is_empty() or bubbles[-1] != c.text):
				bubbles.append(c.text)
				if not streamed_shot and c.text.split(" ").size() >= 3:
					streamed_shot = true
					h.shot("tour_talk_streaming")
		await h.step()
	_say("   reply after %.1f s, first word at %d ms, %d bubble texts: %s; %s" % [(Time.get_ticks_msec() - t0) / 1000.0,
		Talk.backend.get("first_word_ms"), bubbles.size(), str(bubbles), str(final)])
	h.check(not final.is_empty(), "Marta answered")
	await h.step(10)
	h.shot("tour_talk_reply")
	await IntentKit.key(h, KEY_ESCAPE)
	await h.step(5)


func _phone() -> void:
	h.player.global_position = Vector3(-2.0, LevelMicro.CURB, -7.0)
	await h.step(5)
	await h.tap("phone")
	h.check(h.world.hud.phone.is_open(), "Tab opened the phone")
	await h.step(10)
	h.shot("tour_phone")
	await h.tap("move_right")
	await h.tap("move_right")
	await h.step(10)
	h.shot("tour_phone_messages")
	await h.tap("phone")
	await h.step(5)


func _sledgehammer() -> void:
	var b := Interiors.building("apt_nw")
	var fl: Dictionary = b.plan["floors"][0]
	var taken := {}
	for row in fl["furniture"]:
		for c in row["cells"]:
			taken[c] = true
	var wall := []
	for c in InteriorGen._mask_cells(b.plan):
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			if wall.is_empty() and b._wall_kind(0, c, d) == "int" and [-1, 0, 1, 2].all(func(k):
					var q: Vector2i = c + d * k
					return InteriorGen.inside(b.plan, q) and not taken.has(q) and fl["room_of"][InteriorGen.idx(b.plan, q)] >= 0):
				wall = [c, d]
	if not h.check(not wall.is_empty(), "the walk-up has a drywall wall between rooms"):
		return
	var cell := func(c: Vector2i) -> Vector3:
		var at := InteriorGen.center(b.plan, c)
		return b.to_global(Vector3(at.x, b.plan["levels"][0] + 0.05, at.y))
	var here: Vector3 = cell.call(wall[0])
	var there: Vector3 = cell.call(wall[0] + wall[1])
	h.player.global_position = here
	await h.step(10)
	h.player.add_item("sledgehammer")
	var key := InteriorBuilding.wall_key(0, wall[0], wall[1])
	var blows := 0
	while not b.diff.has(key) and blows < 6:
		var d := there - here
		h.player.rotation.y = atan2(-d.x, -d.z)
		await h.tap("interact_alt")
		await h.seconds(0.7)
		blows += 1
	_say("   wall broke after %d blows: %s" % [blows, b.diff.has(key)])
	h.check(b.diff.has(key), "the sledgehammer broke the wall")
	await h.seconds(1.0)
	h.shot("tour_sledgehammer")


## Each extra intent: the card it got, whether it ran, what the world did.
func _extras() -> void:
	var s := Interp.of().store
	var deeds := []
	Events.deed.connect(func(_a: int, tags: PackedStringArray, _c: Vector2i): deeds.append(tags))
	for raw in EXTRAS:
		await h.set_hour(11.0)
		h.player.global_position = Vector3(-2.0, LevelMicro.CURB, -7.0)
		var who := ""
		for m in WorldKit.strangers(h, s, [], 1):
			who = s.get_c(m, &"name")["text"]
			WorldKit.pin(s.node_of(m), h.player.global_position + Vector3(1.5, 0, 0.5))
		await h.step(5)
		var text: String = raw.replace("{who}", who)
		var cash0: int = Game.player.money
		deeds.clear()
		var journal0 := s.journal_seq
		await _type(text)
		var pc := await _card()
		await _confirm(pc)
		await _follow(40.0)
		await h.seconds(0.5)
		_say("   [%s] source %s, ran %s, cash %d -> %d, deeds %s, journal +%d" % [text, str(pc.outcome.source) if pc else "-",
			str(pc != null and (pc.outcome.ok() or pc.outcome.needs_confirm)), cash0, Game.player.money, str(deeds), s.journal_seq - journal0])
		h.shot("tour_extra_%d" % EXTRAS.find(raw))
		if is_instance_valid(_pc().plan_card):
			await IntentKit.key(h, KEY_ESCAPE)
		await h.step(5)
