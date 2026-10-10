class_name IntentBox
extends CanvasLayer
## The line the player types what they do into. Enter sends; Esc or an empty
## Enter closes. While the words are being read it says so. While it is open
## the game's key bindings are lifted: Godot updates polled actions before the
## line edit takes the key, so typing "t" would otherwise open a chat.

signal submitted(text: String)
signal closed()

var input: LineEdit
var _status: Label
var _lifted := {}                     ## action -> its key events, while open


func _enter_tree() -> void:
	for action in Game.ACTIONS:
		var keys := InputMap.action_get_events(action).filter(func(e): return e is InputEventKey)
		for e in keys:
			InputMap.action_erase_event(action, e)
		if not keys.is_empty():
			_lifted[action] = keys


func _exit_tree() -> void:
	for action in _lifted:
		for e in _lifted[action]:
			InputMap.action_add_event(action, e)
	_lifted = {}


func _ready() -> void:
	layer = 11
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	add_child(root)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PANEL, 8, Vector4(22, 16, 22, 18)))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.custom_minimum_size = Vector2(760, 0)
	panel.offset_left = -380
	panel.offset_right = 380
	panel.offset_top = -200
	panel.offset_bottom = -110
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	col.add_child(UiTheme.label("What do you do?", 24, UiTheme.ACCENT, true, 0))
	input = LineEdit.new()
	input.placeholder_text = "Anything. Enter to do it, Esc to cancel."
	input.add_theme_font_size_override("font_size", 24)
	input.max_length = 200
	input.text_submitted.connect(_on_submit)
	input.gui_input.connect(_on_key)
	col.add_child(input)
	_status = UiTheme.label("thinking...", 20, UiTheme.DIM, false, 0)
	_status.visible = false
	col.add_child(_status)
	input.grab_focus.call_deferred()


func set_waiting(v: bool) -> void:
	_status.visible = v
	input.editable = not v


func _on_submit(text: String) -> void:
	if text.strip_edges() == "":
		closed.emit()
	else:
		submitted.emit(text.strip_edges())


func _on_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		input.accept_event()
		closed.emit()
