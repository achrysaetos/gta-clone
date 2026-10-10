class_name PlanCard
extends CanvasLayer
## What the game made of the player's words, before or while it happens. A
## plan the model read waits: Enter does it, 1 and 2 pick another reading,
## the last number just does it as a deed, Esc drops it.

signal chosen(pick: int)
signal dismissed()

const HEADS := {&"route": "Plan", &"deed": "Just do it", &"none": "Can't do that"}

var outcome: IR.Outcome
## One label per alternative, in outcome.alternatives order.
var alt_labels: PackedStringArray = []
## A choice was made and the model is still writing (PROSE, a second BIND):
## the card says so and takes no more keys.
var busy := false
var _col: VBoxContainer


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
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 6)
	panel.add_child(_col)
	refresh()


## Redraws from `outcome`; call after it changes.
func refresh() -> void:
	if _col == null:
		return
	for c in _col.get_children():
		c.free()
	var refused := not outcome.ok() and not outcome.needs_confirm
	var head: String = "Working on it..." if busy else HEADS[&"none"] if refused else "Doing" if outcome.ok() else HEADS.get(outcome.source, "Plan")
	_col.add_child(UiTheme.label(head, 24, UiTheme.ACCENT, true, 0))
	for line in outcome.card:
		_col.add_child(_wrapped(line, 22, UiTheme.INK))
	if outcome.needs_confirm and not busy:
		var keys := PackedStringArray(["Enter: do it"])
		for i in alt_labels.size():
			keys.append("%d: %s" % [i + 1, alt_labels[i]])
		keys.append("Esc: cancel")
		_col.add_child(_wrapped("   ".join(keys), 18, UiTheme.DIM))


func lines() -> PackedStringArray:
	var out := PackedStringArray()
	for c in _col.get_children():
		out.append(c.text)
	return out


func _wrapped(text: String, size: int, color: Color) -> Label:
	var l := UiTheme.label(text, size, color, false, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 716
	return l


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if busy:
		if event.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]:
			get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		dismissed.emit()
		return
	if not outcome.needs_confirm:
		return
	if event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		chosen.emit(-1)
		return
	var n: int = event.keycode - KEY_1
	if n >= 0 and n < alt_labels.size():
		get_viewport().set_input_as_handled()
		chosen.emit(n)
