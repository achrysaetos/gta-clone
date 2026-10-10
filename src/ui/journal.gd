class_name Journal
extends CanvasLayer
## The player's plans: a tracker under the clock naming the current step of
## each active job, and on J a page listing every job's steps, reputation and
## the apartment's rent. A view of Career; it changes nothing.

const MARKS := {"done": "[x]", "now": "[>]", "todo": "[ ]"}

var _tracker: VBoxContainer
var _page: PanelContainer
var _body: VBoxContainer
var _career: Career = null
var _lines: Array[String] = []


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	add_child(root)
	_tracker = VBoxContainer.new()
	_tracker.add_theme_constant_override("separation", 0)
	_tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracker.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_tracker.offset_left = -528
	_tracker.offset_right = -28
	_tracker.offset_top = 196
	root.add_child(_tracker)
	_page = PanelContainer.new()
	_page.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PANEL, 8, Vector4(28, 20, 28, 22)))
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_page.offset_left = -360
	_page.offset_right = 360
	_page.offset_top = 90
	_page.grow_horizontal = Control.GROW_DIRECTION_BOTH
	root.add_child(_page)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 4)
	_page.add_child(_body)
	_page.visible = false


func _process(_delta: float) -> void:
	var career: Career = Game.world.economy.career if Game.world and Game.world.economy else null
	if career != _career:
		_career = career
		if career:
			career.changed.connect(_refresh)
		_refresh()
	if Input.is_action_just_pressed("journal") and Talk.box == null:
		toggle()


func toggle() -> void:
	_page.visible = not _page.visible
	_refresh()


func is_open() -> bool:
	return _page.visible


## The page's text, one entry per line (what tests and screenshots read).
func lines() -> Array[String]:
	return _lines


func tracker_text() -> Array:
	return _tracker.get_children().map(func(l): return l.text)


func _refresh() -> void:
	for c in _tracker.get_children() + _body.get_children():
		c.queue_free()
		c.get_parent().remove_child(c)
	_lines.clear()
	if _career == null:
		return
	for id in _career.active():
		var row := Jobs.row(id)
		var at: int = _career.jobs[id]["step"]
		var next: String = row["steps"][at]["text"] if at < row["steps"].size() else "Go back to %s" % _career.giver_name(id)
		_tracker_line(row["title"], 22, UiTheme.ACCENT, true)
		_tracker_line(next, 20, UiTheme.INK, false)
	_page_line("JOURNAL", 30, UiTheme.ACCENT, true)
	var jobs: Array = _career.jobs.keys()
	jobs.sort_custom(func(a, b): return _rank(a) < _rank(b))
	if jobs.is_empty():
		_page_line("No work yet. Ask around: people with jobs say so when you talk to them (T).", 20, UiTheme.DIM, false)
	for id in jobs:
		_job_lines(id)
	_page_line("", 10, UiTheme.INK, false)
	_page_line("Reputation  street %+d  civic %+d" % [roundi(_career.rep["street"]), roundi(_career.rep["civic"])], 22, UiTheme.INK, true)
	var home := "Apartment  %.1f days paid at Arbor Court" % _career.days_left() if _career.rented() \
		else "Apartment  none (Mrs. Okafor at Arbor Court rents by the week, $%d)" % Goods.APARTMENT["rent"]
	_page_line(home, 20, UiTheme.INK, false)
	_news_lines()
	_page_line("J to close", 18, UiTheme.DIM, false)


## What the neighborhood has been through lately (Storyteller.headlines).
func _news_lines() -> void:
	var life: Life = Game.world.economy.life
	_page_line("", 10, UiTheme.INK, false)
	_page_line("Around the neighborhood", 22, UiTheme.INK, true)
	var news: Array = life.storyteller.headlines(4)
	if news.is_empty():
		_page_line("  Quiet so far.", 20, UiTheme.DIM, false)
	for line in news:
		_page_line("  " + line, 20, UiTheme.INK, false)


func _rank(id: String) -> int:
	return ["active", "offered", "done", "failed"].find(_career.state(id))


func _job_lines(id: String) -> void:
	var row := Jobs.row(id)
	var j: Dictionary = _career.jobs[id]
	var giver := _career.giver_name(id)
	var color := UiTheme.ACCENT if j["state"] == "active" else UiTheme.DIM
	_page_line("%s  (%s, for %s)" % [row["title"], j["state"], giver], 24, color, true)
	if j["state"] != "active":
		return
	var at: int = j["step"]
	for i in row["steps"].size():
		var mark: String = MARKS["done"] if i < at else (MARKS["now"] if i == at else MARKS["todo"])
		_page_line("  %s %s" % [mark, row["steps"][i]["text"]], 20, UiTheme.INK if i >= at else UiTheme.DIM, false)
	var back: String = MARKS["now"] if at >= row["steps"].size() else MARKS["todo"]
	_page_line("  %s Go back to %s for $%d" % [back, giver, row["reward"].get("money", 0)], 20, UiTheme.INK, false)


func _tracker_line(text: String, size: int, color: Color, bold: bool) -> void:
	var l := UiTheme.label(text, size, color, bold, 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tracker.add_child(l)


func _page_line(text: String, size: int, color: Color, bold: bool) -> void:
	var l := UiTheme.label(text, size, color, bold, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 664
	_body.add_child(l)
	_lines.append(text)
