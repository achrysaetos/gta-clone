extends CanvasLayer
## In-game HUD: radar and health bottom-left, cash, wanted stars and clock
## top-right, the weapon or vehicle slot bottom-right, contextual prompts as
## key chips bottom-center, toasts, the outcome banner and the pause menu.
## Laid out for 1600x900; the project's canvas_items stretch scales it.

## Help card rows: a label and the actions it covers. Keys come from
## Game.ACTIONS, and an action missing here still gets a row (help_rows), so
## the card cannot drift from the bindings.
const HELP := [
	["Move", ["move_forward", "move_left", "move_back", "move_right"]],
	["Say what you do", ["intent"]],
	["Talk", ["talk"]],
	["Journal", ["journal"]],
	["Sprint", ["sprint"]],
	["Aim", ["aim"]],
	["Fire / swing", ["fire"]],
	["Punch / melee", ["melee"]],
	["Reload", ["reload"]],
	["Weapon slots", ["weapon_1", "weapon_2", "weapon_3", "weapon_4", "weapon_5"]],
	["Next weapon", ["weapon_next"]],
	["Act (hold: verbs)", ["interact"]],
	["Steal / burn / throw", ["interact_alt"]],
	["Handbrake", ["handbrake"]],
	["Eat or heal", ["use_item"]],
	["Rotate camera", ["cam_rotate_left", "cam_rotate_right"]],
	["Zoom", ["zoom_in", "zoom_out"]],
	["Quicksave", ["save_game"]],
	["Quickload", ["load_game"]],
	["Toggle rain", ["toggle_weather"]],
	["Pause", ["pause"]],
	["Show this card", ["help"]],
	["Phone", ["phone"]],
	["Phone: act", ["phone_select"]],
]
const MOUSE_NAMES := {MOUSE_BUTTON_LEFT: "LMB", MOUSE_BUTTON_RIGHT: "RMB", MOUSE_BUTTON_WHEEL_UP: "Wheel", MOUSE_BUTTON_WHEEL_DOWN: "Wheel"}
## The card shows once per launch as a tip; it fades this long after the
## first gameplay input, or after TIP_SECONDS without any.
const TIP_SECONDS := 8.0
const TIP_FADE := 0.5
## Notification feed: accent per kind, how long a row stays, most rows shown.
const NOTICE_COLORS := {"info": UiTheme.INK, "wanted": UiTheme.ACCENT, "fail": UiTheme.DANGER}
const NOTICE_SECONDS := 3.5
const NOTICE_MAX := 4
const MAP_SIZE := 216.0

static var _tip_shown := false

var minimap: Minimap
var stars: WantedStars
var pause: Node
var journal: Journal
var phone: PhoneUi
var _money: Label
var _bank: Label
var _money_delta: Label
var _money_shown := 0.0
var _money_seen := -1
var _hp_fill: ColorRect
var _hp_lag: ColorRect
var _hp_back: Control
var _hp_shown := 1.0
var _clock: Label
var _slot: PanelContainer
var _slot_name: Label
var _ammo: Label
var _prompt: HBoxContainer
var _prompt_sig := ""
var _picker: VBoxContainer
var _picker_sig := ""
var _toasts: VBoxContainer
var _items: Label
var _banner: Label
var _help: PanelContainer
var _help_t := 0.0
var _help_pinned := false


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	add_child(root)

	var mask := Panel.new()
	var disc := StyleBoxFlat.new()
	disc.set_corner_radius_all(int(MAP_SIZE / 2.0))
	mask.add_theme_stylebox_override("panel", disc)
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(root, mask, Control.PRESET_BOTTOM_LEFT, Rect2(28, -MAP_SIZE - 52, MAP_SIZE, MAP_SIZE))
	minimap = Minimap.new()
	minimap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mask.add_child(minimap)

	_hp_back = Control.new()
	_hp_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(root, _hp_back, Control.PRESET_BOTTOM_LEFT, Rect2(36, -38, MAP_SIZE - 16, 10))
	var trough := ColorRect.new()
	trough.color = Color(0, 0, 0, 0.6)
	trough.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hp_back.add_child(trough)
	_hp_lag = ColorRect.new()
	_hp_lag.color = Color(0.95, 0.9, 0.85, 0.85)
	_hp_back.add_child(_hp_lag)
	_hp_fill = ColorRect.new()
	_hp_fill.color = UiTheme.HEALTH
	_hp_back.add_child(_hp_fill)

	var top_right := VBoxContainer.new()
	top_right.alignment = BoxContainer.ALIGNMENT_BEGIN
	top_right.add_theme_constant_override("separation", 2)
	top_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(root, top_right, Control.PRESET_TOP_RIGHT, Rect2(-428, 22, 400, 160))
	_money = UiTheme.label("$0", 46, UiTheme.ACCENT)
	_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_right.add_child(_money)
	_bank = UiTheme.label("", 20, UiTheme.DIM, false, 6)
	_bank.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_right.add_child(_bank)
	_money_delta = UiTheme.label("", 26, UiTheme.INK, true, 6)
	_money_delta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_money_delta.modulate.a = 0.0
	stars = WantedStars.new()
	stars.size_flags_horizontal = Control.SIZE_SHRINK_END
	top_right.add_child(stars)
	_clock = UiTheme.label("", 22, UiTheme.DIM, false, 6)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_right.add_child(_clock)
	top_right.add_child(_money_delta)

	_slot = PanelContainer.new()
	_slot.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PANEL, 8, Vector4(18, 10, 18, 12)))
	_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slot.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_slot.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_place(root, _slot, Control.PRESET_BOTTOM_RIGHT, Rect2(-228, -110, 200, 82))
	var slot_col := VBoxContainer.new()
	slot_col.add_theme_constant_override("separation", -4)
	_slot.add_child(slot_col)
	_slot_name = UiTheme.label("", 18, UiTheme.DIM, true, 0)
	_slot_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slot_col.add_child(_slot_name)
	_ammo = UiTheme.label("", 38, UiTheme.INK, true, 0)
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slot_col.add_child(_ammo)

	_items = UiTheme.label("", 20, UiTheme.INK, false, 6)
	_items.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(root, _items, Control.PRESET_BOTTOM_RIGHT, Rect2(-828, -150, 800, 32))

	_prompt = HBoxContainer.new()
	_prompt.alignment = BoxContainer.ALIGNMENT_CENTER
	_prompt.add_theme_constant_override("separation", 28)
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(root, _prompt, Control.PRESET_CENTER_BOTTOM, Rect2(-500, -150, 1000, 52))

	var picker_panel := PanelContainer.new()
	picker_panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PANEL, 8, Vector4(18, 12, 18, 12)))
	picker_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picker_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	picker_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_place(root, picker_panel, Control.PRESET_CENTER_BOTTOM, Rect2(-220, -170, 440, 0))
	_picker = VBoxContainer.new()
	_picker.add_theme_constant_override("separation", 6)
	picker_panel.add_child(_picker)
	_picker.visibility_changed.connect(func(): picker_panel.visible = _picker.visible)
	picker_panel.visible = false

	_toasts = VBoxContainer.new()
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(root, _toasts, Control.PRESET_TOP_LEFT, Rect2(28, 24, 700, 300))

	_banner = UiTheme.label("", 120, UiTheme.DANGER, true, 22)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_place(root, _banner, Control.PRESET_CENTER, Rect2(-600, -100, 1200, 200))

	_help = PanelContainer.new()
	_help.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PANEL, 8, Vector4(24, 16, 24, 18)))
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help.grow_horizontal = Control.GROW_DIRECTION_BOTH
	# Three pairs to a row keep the card above the player at the screen centre.
	_place(root, _help, Control.PRESET_CENTER_TOP, Rect2(-480, 24, 960, 0))
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	_help.add_child(grid)
	for r in help_rows():
		var chip := _key_chip(r["keys"], 17)
		chip.size_flags_horizontal = Control.SIZE_SHRINK_END
		grid.add_child(chip)
		var l := UiTheme.label(r["label"], 19, UiTheme.INK, false, 0)
		l.custom_minimum_size.x = 200
		grid.add_child(l)
	_help.visible = false
	if not _tip_shown:
		_tip_shown = true
		show_tip()

	pause = preload("res://src/ui/pause.gd").new()
	add_child(pause)
	journal = Journal.new()
	add_child(journal)
	phone = PhoneUi.new()
	add_child(phone)

	Events.toast.connect(notify)
	Events.wanted_changed.connect(_on_wanted_changed)
	Events.player_busted.connect(_on_busted)
	Events.died.connect(_on_died)


## Anchors `c` to a preset and offsets it by `r` (position relative to the anchor, size).
func _place(root: Control, c: Control, preset: int, r: Rect2) -> void:
	root.add_child(c)
	c.set_anchors_preset(preset)
	c.offset_left = r.position.x
	c.offset_top = r.position.y
	c.offset_right = r.position.x + r.size.x
	c.offset_bottom = r.position.y + r.size.y


## Card rows in HELP order, then one per action HELP leaves out:
## [{keys, label, actions}].
static func help_rows() -> Array:
	var rows := []
	var covered := {}
	for r in HELP:
		rows.append({"keys": _keys_text(r[1]), "label": r[0], "actions": r[1]})
		for a in r[1]:
			covered[a] = true
	for a in Game.ACTIONS:
		if not covered.has(a):
			rows.append({"keys": _keys_text([a]), "label": str(a).capitalize(), "actions": [a]})
	return rows


## Primary binding of an action as printed on a key cap.
static func key_name(action: String) -> String:
	var code: int = Game.ACTIONS[action][0]
	if MOUSE_NAMES.has(code) and code < 10:
		return MOUSE_NAMES[code]
	var s := OS.get_keycode_string(code)
	return "Esc" if s == "Escape" else s


## "WASD" for letter clusters, "1-5" for a digit run, "Z / C" otherwise.
static func _keys_text(actions: Array) -> String:
	var names := []
	for a in actions:
		var n := key_name(a)
		if n not in names:
			names.append(n)
	if names.size() > 2 and names.all(func(n): return n.length() == 1):
		var digits: bool = names.all(func(n): return n.is_valid_int())
		return "%s-%s" % [names[0], names[-1]] if digits else "".join(names)
	return " / ".join(names)


func _key_chip(text: String, size: int) -> PanelContainer:
	var cap := PanelContainer.new()
	cap.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.INK, 5, Vector4(10, 2, 10, 4)))
	cap.add_child(UiTheme.label(text, size, Color(0.08, 0.08, 0.09), true, 0))
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return cap


## Shows the card as a tip that fades on the first gameplay input.
func show_tip() -> void:
	_help_pinned = false
	_help_t = TIP_SECONDS


func help_visible() -> bool:
	return _help.visible


## Adds a row to the notification feed, top-left: a coloured bar for `kind`
## (a NOTICE_COLORS key) and the text. The oldest row goes past NOTICE_MAX.
func notify(text: String, kind := "info") -> void:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PANEL, 6, Vector4(0, 0, 18, 0)))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	row.add_child(line)
	var bar := ColorRect.new()
	bar.color = NOTICE_COLORS[kind]
	bar.custom_minimum_size = Vector2(6, 40)
	line.add_child(bar)
	var l := UiTheme.label(text, 23, UiTheme.INK, kind != "info", 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(l)
	_toasts.add_child(row)
	var live := notices_nodes()
	if live.size() > NOTICE_MAX:
		live[0].queue_free()
	row.modulate.a = 0.0
	var tw := row.create_tween()
	tw.tween_property(row, "modulate:a", 1.0, 0.15)
	tw.tween_interval(NOTICE_SECONDS)
	tw.tween_property(row, "modulate:a", 0.0, 0.5)
	tw.tween_callback(row.queue_free)


func notices_nodes() -> Array:
	return _toasts.get_children().filter(func(c): return not c.is_queued_for_deletion())


## Texts in the feed, oldest first.
func notices() -> Array:
	return notices_nodes().map(func(r): return r.get_child(0).get_child(1).text)


func _on_wanted_changed(level: int) -> void:
	if level > 0:
		notify("Wanted level %d" % level, "wanted")


func _on_busted() -> void:
	notify("Busted. Guns, items and half your cash confiscated", "fail")


func _on_died(entity: Node, _killer: Node) -> void:
	if entity == Game.player:
		notify("Wasted. Items and half your cash lost", "fail")


func banner(text: String) -> void:
	_banner.text = text


func _inventory_text(p: Humanoid) -> String:
	if p.inventory.is_empty():
		return ""
	var counts := {}
	for id in p.inventory:
		counts[id] = counts.get(id, 0) + 1
	var parts := []
	for id in counts:
		parts.append(Items.display_name(id) + (" ×%d" % counts[id] if counts[id] > 1 else ""))
	var usable := p.inventory.any(func(id): return Items.def(id).has("heal")) and p.hp < p.max_hp
	return "   ".join(parts) + ("      [Q] use" if usable else "")


func _update_help(delta: float) -> void:
	if Input.is_action_just_pressed("help"):
		_help_pinned = not _help.visible
		_help_t = 0.0
	elif _help_t > TIP_FADE and _any_play_input():
		_help_t = TIP_FADE
	_help_t = maxf(_help_t - delta, 0.0)
	_help.visible = (_help_pinned or _help_t > 0.0) and not journal.is_open()
	_help.modulate.a = 1.0 if _help_pinned else clampf(_help_t / TIP_FADE, 0.0, 1.0)


func _any_play_input() -> bool:
	for a in Game.ACTIONS:
		if a != "help" and Input.is_action_pressed(a):
			return true
	return false


func _process(delta: float) -> void:
	_update_help(delta)
	var p: Humanoid = Game.player
	if p == null:
		return
	_update_money(p.money, delta)
	var unread: int = Game.world.economy.phone.unread()
	_bank.text = "BANK $%d%s" % [Game.world.economy.balance(Economy.bank_of(p)), ("   %d new text%s (Tab)" % [unread, "" if unread == 1 else "s"]) if unread > 0 else ""]
	_update_health(p.hp / p.max_hp, delta)
	stars.set_level(Game.world.law.wanted)
	var h: float = Game.world.hour()
	_clock.text = "%02d:%02d" % [int(h), int(fmod(h, 1.0) * 60.0)]
	if p.vehicle:
		_slot_name.text = "KM/H"
		_ammo.text = "%d" % int(p.vehicle.speed() * 3.6)
	elif p.armed:
		_slot_name.text = Items.weapon(p.weapon)["name"].to_upper()
		_ammo.text = "%d / %d" % [p.ammo, p.reserve]
		_ammo.add_theme_color_override("font_color", UiTheme.DANGER if p.ammo == 0 else UiTheme.INK)
	else:
		_slot_name.text = "MELEE"
		_ammo.text = Items.weapon(p.weapon)["name"]
		_ammo.add_theme_color_override("font_color", UiTheme.INK)
	_items.text = _inventory_text(p)
	_update_prompt(p)


func _update_money(money: int, delta: float) -> void:
	if _money_seen < 0:
		_money_shown = money
	elif money != _money_seen:
		var d := money - _money_seen
		_money_delta.text = ("+$%d" % d) if d > 0 else ("-$%d" % -d)
		_money_delta.add_theme_color_override("font_color", UiTheme.HEALTH if d > 0 else UiTheme.DANGER)
		_money_delta.modulate.a = 1.0
		var tw := _money_delta.create_tween()
		tw.tween_interval(1.4)
		tw.tween_property(_money_delta, "modulate:a", 0.0, 0.6)
	_money_seen = money
	_money_shown = move_toward(_money_shown, money, maxf(absf(money - _money_shown) * delta * 6.0, delta * 40.0))
	_money.text = "$%d" % roundi(_money_shown)


func _update_health(frac: float, delta: float) -> void:
	frac = clampf(frac, 0.0, 1.0)
	_hp_shown = frac if frac > _hp_shown else move_toward(_hp_shown, frac, delta * 0.35)
	var w := _hp_back.size.x
	_hp_fill.size = Vector2(w * frac, _hp_back.size.y)
	_hp_lag.size = Vector2(w * _hp_shown, _hp_back.size.y)
	var low := frac < 0.3
	_hp_fill.color = UiTheme.DANGER if low else UiTheme.HEALTH
	if low:
		_hp_fill.color.a = 0.6 + 0.4 * absf(sin(Time.get_ticks_msec() / 180.0))


## Prompt chips: the option E and G would run, and a hint when holding E
## offers more. While E is held the picker lists every option instead.
func _update_prompt(p: Humanoid) -> void:
	var opts := []
	var pc: PlayerController = p.get_node("Controller")
	_update_picker(pc)
	if p.vehicle:
		opts.append(["E", "Exit", true])
	elif pc.picker.is_empty():
		var all := pc.options()
		for key in ["interact", "interact_alt"]:
			var keyed := all.filter(func(o): return o["key"] == key)
			var enabled := keyed.filter(func(o): return o["enabled"])
			var opt: Variant = enabled[0] if not enabled.is_empty() else (keyed[0] if not keyed.is_empty() else null)
			if opt != null:
				opts.append(["E" if key == "interact" else "G", _option_text(opt), opt["enabled"]])
		var hidden := all.size() - opts.size()
		if (pc.focus or p.carrying) and hidden > 0:
			var rest := all.filter(func(o): return o["key"] == "")
			var label: String = rest[0]["label"] if not rest.is_empty() else "More"
			opts.append(["Hold E", label + ("  +%d" % (hidden - 1) if hidden > 1 else ""), true])
	var sig := str(opts)
	if sig == _prompt_sig:
		return
	_prompt_sig = sig
	for c in _prompt.get_children():
		c.queue_free()
	for o in opts:
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 10)
		chip.modulate.a = 1.0 if o[2] else 0.5
		if o[2]:
			chip.add_child(_key_chip(o[0], 22))
		chip.add_child(UiTheme.label(o[1], 24, UiTheme.INK, true, 8))
		_prompt.add_child(chip)


static func _option_text(opt: Dictionary) -> String:
	return opt["label"] + ("  (%s)" % opt["reason"] if not opt["enabled"] else "")


func _update_picker(pc: PlayerController) -> void:
	var sig := str(pc.picker.map(func(o): return _option_text(o))) + str(pc.picked)
	if sig == _picker_sig:
		return
	_picker_sig = sig
	for c in _picker.get_children():
		c.queue_free()
	_picker.visible = not pc.picker.is_empty()
	for i in pc.picker.size():
		var o: Dictionary = pc.picker[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.modulate.a = 1.0 if o["enabled"] else 0.5
		row.add_child(_key_chip(str(i + 1) if i < PlayerController.SLOTS else " ", 18))
		var color := UiTheme.ACCENT if i == pc.picked else (UiTheme.DANGER if o["crime"] else UiTheme.INK)
		row.add_child(UiTheme.label(_option_text(o), 22, color, true, 6))
		_picker.add_child(row)


## Picker rows as text, for tests: "> Open door" marks the highlighted one.
func picker_text() -> Array:
	var out := []
	for row in _picker.get_children():
		if row.is_queued_for_deletion():
			continue
		var l: Label = row.get_child(1)
		out.append(("> " if l.get_theme_color("font_color") == UiTheme.ACCENT else "") + l.text)
	return out


## Visible prompt text, for tests: "[E] Enter   [G] Steal".
func prompt_text() -> String:
	var parts := []
	for chip in _prompt.get_children():
		if chip.is_queued_for_deletion():
			continue
		var bits := []
		for c in chip.get_children():
			bits.append("[%s]" % c.get_child(0).text if c is PanelContainer else c.text)
		parts.append(" ".join(bits))
	return "   ".join(parts)
