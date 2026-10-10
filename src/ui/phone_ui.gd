class_name PhoneUi
extends CanvasLayer
## The phone in the player's hand: Tab opens it, A/D switch apps, W/S move
## through a list, Enter acts, Tab closes. While it is open the player stands
## still. A view of Phone, the bank and Property; only Enter changes anything.

## Marker kinds on the map app.
const MARKERS := {
	"you": {"color": Color("ffffff"), "radius": 7.0},
	"atm": {"color": Color("6fc0d8"), "radius": 5.0, "glyph": "$"},
	"home": {"color": Color("6fa85a"), "radius": 6.0, "glyph": "H"},
	"owned": {"color": Color("e8b83a"), "radius": 6.0, "glyph": "*"},
	"for_sale": {"color": Color(0.96, 0.94, 0.9, 0.7), "radius": 5.0, "glyph": "?"},
	"contact": {"color": Color("c58cd8"), "radius": 4.0},
}
const WIDTH := 400.0
const MAP_HEIGHT := 300.0
## How long the body stays still after each frame the phone is open.
const HOLD := 0.15

var app := 0
var selected := 0
var _open := false
var _panel: PanelContainer
var _tabs: Label
var _map: Control
var _list: VBoxContainer
var _lines: Array[String] = []
var _items: Array = []
var _status := ""
var _level := ""
var _roads: Array = []
var _blocks: Array = []
var _extent := Rect2()


func _ready() -> void:
	layer = 11
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	add_child(root)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.box(Color(0.05, 0.055, 0.065, 0.94), 26, Vector4(18, 18, 18, 22)))
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Under the cash and clock, above the weapon slot.
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.offset_left = -WIDTH - 28
	_panel.offset_right = -28
	_panel.offset_top = 196
	_panel.offset_bottom = 196
	root.add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_panel.add_child(col)
	_tabs = UiTheme.label("", 20, UiTheme.ACCENT, true, 0)
	_tabs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_tabs)
	_map = Control.new()
	_map.custom_minimum_size = Vector2(WIDTH - 36, MAP_HEIGHT)
	_map.clip_contents = true
	_map.draw.connect(_draw_map)
	col.add_child(_map)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 2)
	col.add_child(_list)
	_panel.visible = false


func is_open() -> bool:
	return _open


func app_id() -> String:
	return Phone.APPS[app]["id"]


## The open app's text, one entry per line (what tests and screenshots read).
func lines() -> Array[String]:
	return _lines


func toggle() -> void:
	_open = not _open
	_panel.visible = _open
	selected = 0
	_status = ""
	_refresh()


func _process(_delta: float) -> void:
	if Game.world == null or Game.player == null:
		return
	if Input.is_action_just_pressed("phone") and Talk.box == null and not Game.player.dead:
		toggle()
	if not _open:
		return
	if Game.player.dead or Game.player.restrained:
		toggle()
		return
	Game.player.busy = maxf(Game.player.busy, HOLD)
	var was := [app, selected]
	if Input.is_action_just_pressed("move_right"):
		_switch(1)
	elif Input.is_action_just_pressed("move_left"):
		_switch(-1)
	if Input.is_action_just_pressed("move_back"):
		selected = mini(selected + 1, maxi(_items.size() - 1, 0))
	elif Input.is_action_just_pressed("move_forward"):
		selected = maxi(selected - 1, 0)
	if Input.is_action_just_pressed("phone_select"):
		_act()
	if [app, selected] != was or Engine.get_process_frames() % 30 == 0:
		_refresh()


func _switch(step: int) -> void:
	app = posmod(app + step, Phone.APPS.size())
	selected = 0
	_status = ""


func _act() -> void:
	if app_id() != "bank" or _items.is_empty():
		return
	var id: String = _items[selected]
	var property: Property = Game.world.economy.property
	var why := property.cannot_buy(id)
	_status = "Bought." if property.buy(id) else "Can't buy: " + why
	_refresh()


func _refresh() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_lines.clear()
	_items.clear()
	if not _open:
		return
	var phone: Phone = Game.world.economy.phone
	_tabs.text = "   ".join(Phone.APPS.map(func(a): return ("[%s]" if a == Phone.APPS[app] else "%s") % a["title"]))
	_map.visible = app_id() == "map"
	match app_id():
		"map":
			_line("Map", 26, UiTheme.ACCENT)
			for m in markers():
				if m["kind"] != "you":
					_line("%s  %s" % [MARKERS[m["kind"]].get("glyph", "o"), m["label"]], 18, MARKERS[m["kind"]]["color"])
			_map.queue_redraw()
		"contacts":
			_line("Contacts", 26, UiTheme.ACCENT)
			var cs := phone.contacts()
			if cs.is_empty():
				_line("Nobody yet. Talk to people (T) and they end up here.", 19, UiTheme.DIM)
			for c in cs:
				_items.append(c["id"])
				_line("%s %s   %s" % [_cursor(_items.size() - 1), c["name"], _regard_word(c["regard"])], 21, UiTheme.INK)
		"messages":
			_line("Messages", 26, UiTheme.ACCENT)
			if phone.messages.is_empty():
				_line("No messages.", 19, UiTheme.DIM)
			for i in range(phone.messages.size() - 1, -1, -1):
				var m: Dictionary = phone.messages[i]
				_items.append(i)
				_line("%s %s  %s" % [_cursor(_items.size() - 1), m["name"], _when(m["at"])], 20, UiTheme.ACCENT if not m["read"] else UiTheme.INK)
				_line("   " + m["text"], 18, UiTheme.INK)
			phone.mark_read()
		"bank":
			var economy: Economy = Game.world.economy
			_line("Bank", 26, UiTheme.ACCENT)
			_line("Balance  $%d" % economy.balance(Economy.bank_of(Game.player)), 24, UiTheme.INK)
			_line("Cash on you  $%d" % Game.player.money, 20, UiTheme.DIM)
			_line("", 8, UiTheme.INK)
			_line("Property (Enter to buy)", 21, UiTheme.INK)
			for id in Property.ROWS:
				var row: Dictionary = Property.ROWS[id]
				_items.append(id)
				var state := "owned" if economy.property.owns(id) else "$%d" % row["price"]
				_line("%s %s  %s" % [_cursor(_items.size() - 1), row["title"], state], 20, UiTheme.ACCENT if economy.property.owns(id) else UiTheme.INK)
				_line("   " + row["blurb"], 17, UiTheme.DIM)
			if _status != "":
				_line(_status, 19, UiTheme.ACCENT)
	_line("A/D apps   W/S select   Enter act   Tab close", 16, UiTheme.DIM)


func _cursor(i: int) -> String:
	return ">" if i == selected else " "


static func _regard_word(r: float) -> String:
	return "friend" if r >= Dialogue.FRIENDLY else "cold" if r < 0.0 else "acquaintance"


static func _when(abs_h: float) -> String:
	var h := fposmod(abs_h, 24.0)
	var days := floori(Economy.abs_hour() / 24.0) - floori(abs_h / 24.0)
	return ("" if days == 0 else "yesterday " if days == 1 else "%dd ago " % days) + "%02d:%02d" % [int(h), int(fmod(h, 1.0) * 60.0)]


func _line(text: String, size: int, color: Color) -> void:
	var l := UiTheme.label(text, size, color, false, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH - 36
	_list.add_child(l)
	_lines.append(text)


## What the map app marks: [{kind, label, pos}].
func markers() -> Array:
	var out := [{"kind": "you", "label": "You", "pos": Game.player.global_position}]
	var economy: Economy = Game.world.economy
	for n in get_tree().get_nodes_in_group("interactable"):
		if n is Destructible and Destructible.KINDS[n.kind].get("atm", false) and not n.broken:
			out.append({"kind": "atm", "label": "ATM", "pos": n.global_position})
	for id in Property.ROWS:
		var row: Dictionary = Property.ROWS[id]
		var owned := economy.property.owns(id)
		var kind := ("home" if row["kind"] == "home" else "owned") if owned else "for_sale"
		out.append({"kind": kind, "label": row["title"] + ("" if owned else " (for sale)"), "pos": row["at"]})
	if economy.career.rented() and not economy.property.owns("arbor_apartment"):
		out.append({"kind": "home", "label": "Your rented room", "pos": Property.ROWS["arbor_apartment"]["at"]})
	for c in economy.phone.contacts():
		if not c["body"].dead:
			out.append({"kind": "contact", "label": c["name"], "pos": c["body"].global_position})
	return out


func _load_level() -> void:
	_level = Game.world.level
	var data := NycLevel.data(_level) if NycLevel.AREAS.has(_level) else LevelMicro.data()
	_extent = data.get("extent", LevelMicro.EXTENT)
	_roads.clear()
	var nodes: Dictionary = data["lanes"]["nodes"]
	for e in data["lanes"]["edges"]:
		_roads.append([nodes[e["from"]]["pos"], nodes[e["to"]]["pos"]])
	_blocks.clear()
	for b in data["buildings"]:
		_blocks.append(Rect2(b["pos"].x - b["size"].x / 2, b["pos"].z - b["size"].z / 2, b["size"].x, b["size"].z))


## World x, z to map pixels, the whole level fitted to the map, north up.
func _to_map(p: Vector3) -> Vector2:
	var s := minf(_map.size.x / _extent.size.x, _map.size.y / _extent.size.y)
	var off := (_map.size - _extent.size * s) / 2.0
	return off + (Vector2(p.x, p.z) - _extent.position) * s


func _draw_map() -> void:
	if Game.world == null or Game.player == null:
		return
	if _level != Game.world.level:
		_load_level()
	_map.draw_rect(Rect2(Vector2.ZERO, _map.size), Color(0.11, 0.12, 0.13))
	for b in _blocks:
		var a := _to_map(Vector3(b.position.x, 0, b.position.y))
		var c := _to_map(Vector3(b.end.x, 0, b.end.y))
		_map.draw_rect(Rect2(a, c - a), Color(0.27, 0.28, 0.3))
	var s := minf(_map.size.x / _extent.size.x, _map.size.y / _extent.size.y)
	for r in _roads:
		_map.draw_line(_to_map(r[0]), _to_map(r[1]), Color(0.55, 0.53, 0.48), maxf(8.6 * s * 0.5, 2.0))
	var font := UiTheme.font(true)
	for m in markers():
		var style: Dictionary = MARKERS[m["kind"]]
		var at := _to_map(m["pos"])
		_map.draw_circle(at, style["radius"] + 2.0, Color(0, 0, 0, 0.7))
		_map.draw_circle(at, style["radius"], style["color"])
		if style.has("glyph"):
			_map.draw_string(font, at + Vector2(-4, 5), style["glyph"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.05, 0.05, 0.06))
