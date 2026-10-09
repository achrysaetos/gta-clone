extends CanvasLayer
## Minimal HUD: vitals and cash, wanted stars and clock, contextual prompt,
## ammo or speed, toasts and a full-screen outcome banner.

const INK := Color(0.96, 0.94, 0.9)
const DIM := Color(0.96, 0.94, 0.9, 0.55)
const ACCENT := Color("e8b83a")
const DANGER := Color("d4483b")

var _hp_bar: ProgressBar
var _money: Label
var _stars: Label
var _clock: Label
var _prompt: Label
var _ammo: Label
var _toasts: VBoxContainer
var _items: Label
var _banner: Label
var _help: Label
var _help_t := 12.0

const HELP := """WASD  move        Shift  sprint
Mouse  aim        LMB  fire     RMB  aim     R  reload
E  interact / drive / exit     G  steal / set fire
Q  use healing item     Z / C  rotate camera     Wheel  zoom
F5  quicksave     F9  quickload     H  this card"""
var _wanted := 0
var _flash := 0.0


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var vitals := _panel(root, Control.PRESET_TOP_LEFT, Vector2(24, 24))
	var vb := VBoxContainer.new()
	vitals.add_child(vb)
	_money = _label(vb, "$0", 30, ACCENT)
	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(220, 10)
	_hp_bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.45)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color("6fa85a")
	_hp_bar.add_theme_stylebox_override("background", bg)
	_hp_bar.add_theme_stylebox_override("fill", fg)
	vb.add_child(_hp_bar)

	var right := _panel(root, Control.PRESET_TOP_RIGHT, Vector2(-24, 24))
	var rb := VBoxContainer.new()
	rb.alignment = BoxContainer.ALIGNMENT_END
	right.add_child(rb)
	_stars = _label(rb, "", 30, ACCENT)
	_stars.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock = _label(rb, "", 18, DIM)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_prompt = _label(root, "", 22, INK)
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.offset_top = -120
	_prompt.offset_bottom = -70
	_prompt.offset_left = -400
	_prompt.offset_right = 400
	_prompt.add_theme_constant_override("outline_size", 8)
	_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))

	_ammo = _label(root, "", 24, INK)
	_ammo.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_ammo.offset_left = -260
	_ammo.offset_top = -70
	_ammo.offset_right = -28
	_ammo.offset_bottom = -28
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo.add_theme_constant_override("outline_size", 8)
	_ammo.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))

	_items = _label(root, "", 18, INK)
	_items.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_items.offset_left = 28
	_items.offset_top = -64
	_items.offset_right = 700
	_items.offset_bottom = -28
	_items.add_theme_constant_override("outline_size", 6)
	_items.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))

	_toasts = VBoxContainer.new()
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_toasts.offset_left = 28
	_toasts.offset_top = -40
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_toasts)

	_banner = _label(root, "", 96, DANGER)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_banner.offset_left = -500
	_banner.offset_right = 500
	_banner.offset_top = -80
	_banner.offset_bottom = 80
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_constant_override("outline_size", 18)
	_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))

	_help = _label(root, HELP, 17, INK)
	_help.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_help.offset_left = -330
	_help.offset_right = 330
	_help.offset_top = 24
	_help.offset_bottom = 160
	_help.add_theme_constant_override("outline_size", 6)
	_help.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))

	Events.toast.connect(toast)
	Events.wanted_changed.connect(func(_l): _flash = 1.5)


func _panel(root: Control, preset: int, offset: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.08, 0.55)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(p)
	p.set_anchors_and_offsets_preset(preset)
	if offset.x < 0:
		p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.position += offset
	return p


func _label(parent: Control, text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func toast(text: String) -> void:
	var l := _label(_toasts, text, 20, INK)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	var tw := l.create_tween()
	tw.tween_interval(2.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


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


func banner(text: String) -> void:
	_banner.text = text


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("help"):
		_help_t = 0.0 if _help.visible and _help.modulate.a > 0.5 else 3600.0


func _process(delta: float) -> void:
	_help_t -= delta
	_help.visible = _help_t > 0.0
	_help.modulate.a = clampf(_help_t, 0.0, 1.0)
	var p: Humanoid = Game.player
	if p == null:
		return
	_money.text = "$%d" % p.money
	_hp_bar.value = p.hp / p.max_hp * 100.0
	_flash = maxf(_flash - delta, 0.0)
	_wanted = Game.world.law.wanted
	var star_text := "★".repeat(_wanted) + "☆".repeat(3 - _wanted) if _wanted > 0 else ""
	_stars.text = star_text
	_stars.modulate.a = 0.4 + 0.6 * absf(sin(_flash * 8.0)) if _flash > 0.0 else 1.0
	var h: float = Game.world.hour()
	_clock.text = "%02d:%02d" % [int(h), int(fmod(h, 1.0) * 60.0)]
	if p.vehicle:
		_ammo.text = "%d km/h" % int(p.vehicle.speed() * 3.6)
	elif p.armed:
		_ammo.text = "%d / %d" % [p.ammo, p.reserve]
	else:
		_ammo.text = ""
	_items.text = _inventory_text(p)
	var pc: PlayerController = p.get_node("Controller")
	var lines := []
	if pc.focus:
		for opt in pc.focus.interact_options(p):
			var key := "E" if opt["action"] == "interact" else "G"
			var txt: String = "[%s]  %s" % [key, opt["label"]]
			if not opt.get("enabled", true):
				txt = opt["label"] + ("  (%s)" % opt["reason"] if opt.has("reason") else "")
			lines.append(txt)
	elif p.vehicle:
		lines.append("[E]  Exit")
	_prompt.text = "      ".join(lines)
