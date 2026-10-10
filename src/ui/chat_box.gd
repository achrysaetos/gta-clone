class_name ChatBox
extends CanvasLayer
## The conversation view: who you are talking to, the transcript, and a line
## to type into. Enter sends; Esc or an empty Enter leaves.

signal submitted(line: String)
signal closed()

const LINES_KEPT := 6

var title := ""
var input: LineEdit
var _log: VBoxContainer
var _waiting: Label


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
	panel.offset_top = -330
	panel.offset_bottom = -150
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	col.add_child(UiTheme.label(title, 24, UiTheme.ACCENT, true, 0))
	_log = VBoxContainer.new()
	_log.add_theme_constant_override("separation", 4)
	col.add_child(_log)
	_waiting = UiTheme.label("thinking...", 22, UiTheme.DIM, false, 0)
	_waiting.visible = false
	_waiting.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_waiting.custom_minimum_size.x = 716
	col.add_child(_waiting)
	input = LineEdit.new()
	input.placeholder_text = "Say anything. Enter to send, Esc to leave."
	input.add_theme_font_size_override("font_size", 24)
	input.max_length = 200
	input.keep_editing_on_text_submit = true
	input.text_submitted.connect(_on_submit)
	input.gui_input.connect(_on_input_key)
	col.add_child(input)
	input.grab_focus.call_deferred()


func add_line(who: String, text: String) -> void:
	var l := UiTheme.label("%s: %s" % [who, text], 22, UiTheme.INK if who != "You" else UiTheme.DIM, false, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 716
	_log.add_child(l)
	while _log.get_child_count() > LINES_KEPT:
		_log.get_child(0).free()


func lines() -> Array:
	return _log.get_children().map(func(l): return l.text)


## The reply as it streams in, shown where "thinking..." was.
func set_partial(text: String) -> void:
	_waiting.text = text
	_waiting.add_theme_color_override("font_color", UiTheme.INK)


func set_waiting(v: bool) -> void:
	_waiting.text = "thinking..."
	_waiting.add_theme_color_override("font_color", UiTheme.DIM)
	_waiting.visible = v
	input.editable = not v
	if not v:
		input.grab_focus()
		input.edit()


func _on_submit(text: String) -> void:
	input.clear()
	if text.strip_edges() == "":
		closed.emit()
	else:
		submitted.emit(text)


func _on_input_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		input.accept_event()
		closed.emit()
