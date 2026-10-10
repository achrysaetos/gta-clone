extends Node
## The player's conversations (autoload). The talk action opens one with the
## nearest NPC who can talk; each submitted line is one Dialogue turn. The NPC
## answers in a speech bubble, the HUD feed and the chat box.

signal replied(npc: NpcBrain, reply: Dictionary)
signal spoke_first(npc: NpcBrain, opener: Dictionary)

## NPCs speak first (Openers) from this close when they can see the player,
## at most one opener per GAP seconds overall and one per NPC per REPEAT.
const OPENER_RANGE := 6.0
const OPENER_GAP := 20.0
const OPENER_REPEAT := 180.0
const OPENER_SCAN := 0.5
## A chat opened this soon after an opener starts from it.
const OPENER_FRESH := 30.0
## An NPC with nothing to say is asked again after this long.
const OPENER_RECHECK := 3.0

## The backend in use. Scripted unless a configured LLM server answers.
var backend: DialogueBackend = ScriptedBackend.new()
var dialogue := Dialogue.new()
var partner: NpcBrain = null
var box: ChatBox = null
var _controller: Node = null
var openers := Openers.new()
## npc id -> {kind, line, time} of its latest opener.
var opened := {}
var _last_opener := -INF
## npc id -> when it last had nothing to say.
var _quiet := {}
var _clock := 0.0
var _scan_t := 0.0


func _ready() -> void:
	var url := OS.get_environment("FAULTLINE_LLM_URL")
	if url == "":
		url = ProjectSettings.get_setting("faultline/dialogue/llm_url", "")
	if url != "":
		_select(url)


func _select(url: String) -> void:
	var http := HttpBackend.new(url)
	if await http.probe():
		backend = http


func _physics_process(_delta: float) -> void:
	if partner and not (is_instance_valid(partner) and partner.talking_to(Game.player)):
		close()
	if box == null and Input.is_action_just_pressed("talk"):
		open_nearest()
	_scan_t -= get_physics_process_delta_time()
	if box == null and _scan_t <= 0.0:
		_scan_t = OPENER_SCAN
		speak_first()


## The nearest NPC in view with something to say to the player says it.
## Returns the brain that spoke, or null.
func speak_first() -> NpcBrain:
	if Game.sim_time < _clock:
		reset_openers()
	_clock = Game.sim_time
	if Game.world == null or not is_instance_valid(Game.player):
		return null
	var player: Humanoid = Game.player
	if player.dead or player.vehicle or player.inside or Game.sim_time - _last_opener < OPENER_GAP:
		return null
	var near := []
	for n in get_tree().get_nodes_in_group("npc"):
		var d: float = n.global_position.distance_to(player.global_position)
		var brain: NpcBrain = n.get_node("Brain")
		if not n.dead and d < OPENER_RANGE and brain.can_talk() and brain.state != NpcBrain.State.FOLLOW \
				and Game.sim_time - opened.get(n.persist_id, {"time": -INF})["time"] >= OPENER_REPEAT \
				and Game.sim_time - _quiet.get(n.persist_id, -INF) >= OPENER_RECHECK and brain.can_see_actor(player):
			near.append([d, brain])
	near.sort_custom(func(a, b): return a[0] < b[0])
	for pair in near:
		var brain: NpcBrain = pair[1]
		var o := openers.pick(dialogue.context(brain, player))
		if o.is_empty():
			_quiet[brain.body.persist_id] = Game.sim_time
			continue
		o["time"] = Game.sim_time
		opened[brain.body.persist_id] = o
		_last_opener = Game.sim_time
		_bubble(brain.body, o["line"])
		Game.world.hud.notify("%s: %s" % [brain.body.display_name, o["line"]])
		spoke_first.emit(brain, o)
		return brain
	return null


## Forgets who spoke first and when: for a new or reloaded world, whose
## clock starts again.
func reset_openers() -> void:
	opened.clear()
	_quiet.clear()
	_last_opener = -INF


## The opener this NPC said to the player moments ago, or "".
func fresh_opener(brain: NpcBrain) -> String:
	var o: Dictionary = opened.get(brain.body.persist_id, {})
	return o["line"] if not o.is_empty() and Game.sim_time - o["time"] < OPENER_FRESH else ""


## The closest NPC within reach who can stop to talk, or null.
func nearest() -> NpcBrain:
	var player: Humanoid = Game.player
	if player == null or player.dead or player.restrained or player.vehicle:
		return null
	var best: NpcBrain = null
	var best_d := NpcBrain.TALK_RANGE
	for n in get_tree().get_nodes_in_group("npc"):
		var brain: NpcBrain = n.get_node("Brain")
		var d: float = n.global_position.distance_to(player.global_position)
		if not n.dead and d < best_d and brain.can_talk():
			best_d = d
			best = brain
	return best


func open_nearest() -> bool:
	var brain := nearest()
	return brain != null and open(brain)


func open(brain: NpcBrain) -> bool:
	if partner or not brain.begin_talk(Game.player):
		return false
	partner = brain
	_controller = Game.player.get_node("Controller")
	_controller.set_physics_process(false)
	_controller.focus = null
	Game.player.move_dir = Vector3.ZERO
	Game.player.aiming = false
	box = ChatBox.new()
	box.title = "%s  ·  %s" % [brain.body.display_name, brain.role]
	box.submitted.connect(say)
	box.closed.connect(close)
	Game.world.add_child(box)
	if fresh_opener(brain) != "":
		box.add_line(brain.body.display_name, fresh_opener(brain))
	backend.prefill(_context(brain))
	return true


## One turn: the player's line in, the NPC's validated reply executed.
func say(line: String) -> Dictionary:
	var brain := partner
	if brain == null or line.strip_edges() == "":
		return {}
	var player: Humanoid = Game.player
	box.add_line("You", line)
	box.set_waiting(true)
	_bubble(brain.body, "...", false)
	var who := brain.body.display_name
	var streaming := backend
	var on_partial := func(text: String) -> void:
		if partner == brain:
			_bubble(brain.body, text, false)
			box.set_partial("%s: %s" % [who, text])
	streaming.partial.connect(on_partial)
	dialogue.hear(brain, line)
	var context := _context(brain)
	context["can"] = dialogue.available(brain, player, line)
	var raw: Variant = await streaming.reply(context, line)
	streaming.partial.disconnect(on_partial)
	if partner != brain:
		return {}
	box.set_waiting(false)
	var reply := dialogue.validate(raw, brain, player, line)
	brain.remember_talk(dialogue.execute(reply, brain, player, line))
	_bubble(brain.body, reply["line"])
	Game.world.hud.notify("%s: %s" % [who, reply["line"]])
	box.add_line(who, reply["line"])
	if not brain.talking_to(player):
		close()
	replied.emit(brain, reply)
	return reply


## What the backend is told about this NPC, with the line it just called out.
func _context(brain: NpcBrain) -> Dictionary:
	var c := dialogue.context(brain, Game.player)
	if fresh_opener(brain) != "":
		c["you_said_first"] = fresh_opener(brain)
	return c


func close() -> void:
	if partner and is_instance_valid(partner):
		partner.end_talk()
	partner = null
	if is_instance_valid(box):
		box.queue_free()
	box = null
	if is_instance_valid(_controller):
		_controller.set_physics_process(true)
	_controller = null


## A speech bubble that wraps and stays up long enough to read. A line still
## streaming in (fade false) stays until the next call replaces its text.
func _bubble(who: Node3D, text: String, fade := true) -> void:
	var l: Label3D = null
	for c in who.get_children():
		if c.has_meta("talk_bubble") and not c.is_queued_for_deletion():
			l = c
	if l == null:
		l = Label3D.new()
		l.set_meta("talk_bubble", true)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.font_size = 36
		l.outline_size = 10
		l.pixel_size = 0.011
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.width = 520.0
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		l.position = Vector3(0, 2.3, 0)
		who.add_child(l)
	l.text = text
	l.modulate.a = 1.0
	if l.has_meta("fade"):
		(l.get_meta("fade") as Tween).kill()
		l.remove_meta("fade")
	if not fade:
		return
	var tw := l.create_tween()
	l.set_meta("fade", tw)
	tw.tween_interval(2.5 + text.length() / 18.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.5)
	tw.tween_callback(l.queue_free)
