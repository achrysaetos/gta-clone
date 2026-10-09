extends CanvasLayer
## In-game HUD: radar and health bottom-left, cash, wanted stars and clock
## top-right, the weapon or vehicle slot bottom-right, contextual prompts as
## key chips bottom-center, toasts, the outcome banner and the pause menu.
## Laid out for 1600x900; the project's canvas_items stretch scales it.

const HELP := """WASD  move        Shift  sprint        Esc  pause
Mouse  aim        LMB  fire     RMB  aim     R  reload
E  interact / drive / exit     G  steal / set fire
Q  use healing item     Z / C  rotate camera     Wheel  zoom
F5  quicksave     F9  quickload     H  this card"""
const MAP_SIZE := 216.0
## Zoom step at sensitivity 1.0, matching IsoCamera's own wheel step.
const ZOOM_STEP := 2.0

var minimap: Minimap
var stars: WantedStars
var pause: Node
var _money: Label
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
var _toasts: VBoxContainer
var _items: Label
var _banner: Label
var _help: Label
var _help_t := 12.0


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

	_toasts = VBoxContainer.new()
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(root, _toasts, Control.PRESET_TOP_LEFT, Rect2(28, 24, 700, 300))

	_banner = UiTheme.label("", 120, UiTheme.DANGER, true, 22)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_place(root, _banner, Control.PRESET_CENTER, Rect2(-600, -100, 1200, 200))

	_help = UiTheme.label(HELP, 19, UiTheme.INK, false, 6)
	_place(root, _help, Control.PRESET_CENTER_TOP, Rect2(-360, 24, 720, 170))

	pause = preload("res://src/ui/pause.gd").new()
	add_child(pause)

	Events.toast.connect(toast)


## Anchors `c` to a preset and offsets it by `r` (position relative to the anchor, size).
func _place(root: Control, c: Control, preset: int, r: Rect2) -> void:
	root.add_child(c)
	c.set_anchors_preset(preset)
	c.offset_left = r.position.x
	c.offset_top = r.position.y
	c.offset_right = r.position.x + r.size.x
	c.offset_bottom = r.position.y + r.size.y


func toast(text: String) -> void:
	var l := UiTheme.label(text, 22, UiTheme.INK, false, 6)
	_toasts.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(2.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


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


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("help"):
		_help_t = 0.0 if _help.visible and _help.modulate.a > 0.5 else 3600.0
	elif _camera_input(event):
		get_viewport().set_input_as_handled()


## Applies the player's camera settings to wheel zoom and rotate steps. The HUD
## sits after the camera in the tree, so it sees these events first.
func _camera_input(event: InputEvent) -> bool:
	var cam: IsoCamera = Game.world.camera if Game.world else null
	if cam == null:
		return false
	var zoom := ZOOM_STEP * float(Settings.value("zoom_sensitivity"))
	var step: float = Settings.value("rotate_step")
	if event.is_action_pressed("zoom_in"):
		cam.zoom = clampf(cam.zoom - zoom, IsoCamera.ZOOM_MIN, IsoCamera.ZOOM_MAX)
	elif event.is_action_pressed("zoom_out"):
		cam.zoom = clampf(cam.zoom + zoom, IsoCamera.ZOOM_MIN, IsoCamera.ZOOM_MAX)
	elif event.is_action_pressed("cam_rotate_left"):
		cam.yaw -= step
	elif event.is_action_pressed("cam_rotate_right"):
		cam.yaw += step
	else:
		return false
	return true


func _process(delta: float) -> void:
	_help_t -= delta
	_help.visible = _help_t > 0.0
	_help.modulate.a = clampf(_help_t, 0.0, 1.0)
	var p: Humanoid = Game.player
	if p == null:
		return
	_update_money(p.money, delta)
	_update_health(p.hp / p.max_hp, delta)
	stars.set_level(Game.world.law.wanted)
	var h: float = Game.world.hour()
	_clock.text = "%02d:%02d" % [int(h), int(fmod(h, 1.0) * 60.0)]
	if p.vehicle:
		_slot_name.text = "KM/H"
		_ammo.text = "%d" % int(p.vehicle.speed() * 3.6)
	elif p.armed:
		_slot_name.text = "PISTOL"
		_ammo.text = "%d / %d" % [p.ammo, p.reserve]
		_ammo.add_theme_color_override("font_color", UiTheme.DANGER if p.ammo == 0 else UiTheme.INK)
	else:
		_slot_name.text = "UNARMED"
		_ammo.text = "Fists"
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


func _update_prompt(p: Humanoid) -> void:
	var opts := []
	var pc: PlayerController = p.get_node("Controller")
	if pc.focus:
		for opt in pc.focus.interact_options(p):
			var key := "E" if opt["action"] == "interact" else "G"
			var label: String = opt["label"]
			if not opt.get("enabled", true) and opt.has("reason"):
				label += "  (%s)" % opt["reason"]
			opts.append([key, label, opt.get("enabled", true)])
	elif p.vehicle:
		opts.append(["E", "Exit", true])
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
			var cap := PanelContainer.new()
			cap.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.INK, 5, Vector4(10, 2, 10, 4)))
			cap.add_child(UiTheme.label(o[0], 22, Color(0.08, 0.08, 0.09), true, 0))
			chip.add_child(cap)
		chip.add_child(UiTheme.label(o[1], 24, UiTheme.INK, true, 8))
		_prompt.add_child(chip)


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
