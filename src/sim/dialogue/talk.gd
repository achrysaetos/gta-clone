extends Node
## The player's conversations (autoload). The talk action opens one with the
## nearest NPC who can talk; each submitted line is one Dialogue turn. The NPC
## answers in a speech bubble, the HUD feed and the chat box.

signal replied(npc: NpcBrain, reply: Dictionary)

## The backend in use. Scripted unless a configured LLM server answers.
var backend: DialogueBackend = ScriptedBackend.new()
var dialogue := Dialogue.new()
var partner: NpcBrain = null
var box: ChatBox = null
var _controller: Node = null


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
	return true


## One turn: the player's line in, the NPC's validated reply executed.
func say(line: String) -> Dictionary:
	var brain := partner
	if brain == null or line.strip_edges() == "":
		return {}
	var player: Humanoid = Game.player
	box.add_line("You", line)
	box.set_waiting(true)
	_bubble(brain.body, "...")
	var raw: Variant = await backend.reply(dialogue.context(brain, player), line)
	if partner != brain:
		return {}
	box.set_waiting(false)
	var reply := dialogue.validate(raw, brain, player, line)
	brain.remember_talk(dialogue.execute(reply, brain, player, line))
	var who := brain.body.display_name
	_bubble(brain.body, reply["line"])
	Game.world.hud.notify("%s: %s" % [who, reply["line"]])
	box.add_line(who, reply["line"])
	if not brain.talking_to(player):
		close()
	replied.emit(brain, reply)
	return reply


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


## A speech bubble that wraps and stays up long enough to read.
func _bubble(who: Node3D, text: String) -> void:
	for old in who.get_children():
		if old.has_meta("talk_bubble"):
			old.queue_free()
	var l := Label3D.new()
	l.set_meta("talk_bubble", true)
	l.text = text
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
	var tw := l.create_tween()
	tw.tween_interval(2.5 + text.length() / 18.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.5)
	tw.tween_callback(l.queue_free)
