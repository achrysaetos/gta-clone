class_name Menu
extends Control
## A stack of menu pages over a dimmed screen. A page is a title plus rows;
## a row is {label, press: Callable, enabled := true}. Pages are driven by the
## ui_* actions (keyboard, gamepad) or the mouse; ui_cancel pops a page and
## emits `backed_out` from the root page.

signal backed_out

var dim := true
var _pages: Array[Control] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	if dim:
		var shade := ColorRect.new()
		shade.color = Color(0.02, 0.02, 0.03, 0.55)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shade.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(shade)


func push(title: String, rows: Array) -> Control:
	var page := _page(title)
	var col: VBoxContainer = page.get_meta("column")
	for r in rows:
		var b := Button.new()
		b.text = r["label"]
		b.disabled = not r.get("enabled", true)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(380, 0)
		b.pressed.connect(func(): Sfx.play("ui_click"); r["press"].call())
		_sound_on_focus(b)
		col.add_child(b)
	_show(page)
	return page


func push_settings() -> Control:
	var page := _page("Settings")
	var col: VBoxContainer = page.get_meta("column")
	for r in Settings.ROWS:
		col.add_child(_setting_row(r))
	_show(page)
	return page


func pop() -> void:
	if _pages.size() <= 1:
		backed_out.emit()
		return
	Sfx.play("ui_back")
	_pages.pop_back().queue_free()
	_pages[-1].visible = true
	_focus_first(_pages[-1])


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _pages.is_empty():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		pop()


func _page(title: String) -> Control:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)
	if title != "":
		var heading := UiTheme.label(title.to_upper(), 40, UiTheme.ACCENT, true, 0)
		heading.custom_minimum_size = Vector2(0, 64)
		col.add_child(heading)
	center.set_meta("column", col)
	return center


func _show(page: Control) -> void:
	if _pages:
		_pages[-1].visible = false
	_pages.append(page)
	add_child(page)
	_focus_first.call_deferred(page)


func _focus_first(page: Control) -> void:
	if not is_instance_valid(page):
		return
	for c in page.get_meta("column").get_children():
		var f := _focusable(c)
		if f:
			f.grab_focus()
			return


func _focusable(c: Node) -> Control:
	if c is BaseButton and not c.disabled:
		return c
	if c is Range:
		return c
	for k in c.get_children():
		var f := _focusable(k)
		if f:
			return f
	return null


func _sound_on_focus(c: Control) -> void:
	c.focus_entered.connect(func(): Sfx.play("ui_move"))


func _setting_row(r: Dictionary) -> Control:
	var key: String = r["key"]
	match r["kind"]:
		"slider":
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 18)
			var name_ := UiTheme.label(r["label"], 24, UiTheme.INK, false, 0)
			name_.custom_minimum_size = Vector2(260, 0)
			row.add_child(name_)
			var s := HSlider.new()
			s.name = key
			s.min_value = r["min"]
			s.max_value = r["max"]
			s.step = r["step"]
			s.value = Settings.value(key)
			s.custom_minimum_size = Vector2(220, 32)
			s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var shown := UiTheme.label("", 22, UiTheme.DIM, false, 0)
			shown.custom_minimum_size = Vector2(70, 0)
			var show_value := func(v: float): shown.text = ("%d%%" % roundi(v * 100.0)) if r["max"] <= 1.0 else ("%.2f×" % v)
			show_value.call(s.value)
			s.value_changed.connect(func(v): Settings.set_value(key, v); show_value.call(v); Sfx.play("ui_move"))
			s.focus_entered.connect(func(): name_.add_theme_color_override("font_color", UiTheme.ACCENT))
			s.focus_exited.connect(func(): name_.add_theme_color_override("font_color", UiTheme.INK))
			row.add_child(s)
			row.add_child(shown)
			return row
		"toggle":
			var b := CheckButton.new()
			b.name = key
			b.text = r["label"]
			b.button_pressed = Settings.value(key)
			b.toggled.connect(func(on): Sfx.play("ui_click"); Settings.set_value(key, on))
			_sound_on_focus(b)
			return b
		_:
			var b := Button.new()
			b.name = key
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			var opts: Array = r["options"]
			var caption := func(): b.text = "%s    %s%s" % [r["label"], str(Settings.value(key)).trim_suffix(".0"), r.get("suffix", "")]
			caption.call()
			b.pressed.connect(func():
				Sfx.play("ui_click")
				var i := opts.find(Settings.value(key))
				Settings.set_value(key, opts[(i + 1) % opts.size()])
				caption.call())
			_sound_on_focus(b)
			return b
