class_name Settings
## Player preferences, one row per setting. The settings menu is generated
## from ROWS; values persist to a ConfigFile in user://.

const ROWS := [
	{"key": "master", "label": "Master volume", "kind": "slider", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.8},
	{"key": "music", "label": "Music volume", "kind": "slider", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.7},
	{"key": "sfx", "label": "Effects volume", "kind": "slider", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.9},
	{"key": "fullscreen", "label": "Fullscreen", "kind": "toggle", "default": false},
	{"key": "rotate_step", "label": "Camera rotate step", "kind": "choice", "options": [45.0, 90.0], "suffix": "°", "default": 90.0},
	{"key": "zoom_sensitivity", "label": "Zoom sensitivity", "kind": "slider", "min": 0.25, "max": 2.0, "step": 0.25, "default": 1.0},
]
## Volume settings drive the audio bus of the same name.
const BUSES := {"master": "Master", "music": "Music", "sfx": "SFX"}

static var path := "user://settings.cfg"
static var _values := {}


static func row(key: String) -> Dictionary:
	for r in ROWS:
		if r["key"] == key:
			return r
	assert(false, "unknown setting %s" % key)
	return {}


static func value(key: String) -> Variant:
	return _values.get(key, row(key)["default"])


static func set_value(key: String, v: Variant) -> void:
	_values[key] = v
	_apply(key)
	save()


static func load_file() -> void:
	_values.clear()
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		for r in ROWS:
			var v = cfg.get_value("settings", r["key"], r["default"])
			if r["default"] is float and (v is int or v is float):
				_values[r["key"]] = float(v)
			elif typeof(v) == typeof(r["default"]):
				_values[r["key"]] = v
	for r in ROWS:
		_apply(r["key"])


static func save() -> void:
	var cfg := ConfigFile.new()
	for r in ROWS:
		cfg.set_value("settings", r["key"], value(r["key"]))
	cfg.save(path)


static func reset() -> void:
	_values.clear()
	for r in ROWS:
		_apply(r["key"])


static func _apply(key: String) -> void:
	if BUSES.has(key):
		var bus := AudioServer.get_bus_index(BUSES[key])
		if bus >= 0:
			var lin: float = value(key)
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(lin, 0.0001)))
			AudioServer.set_bus_mute(bus, lin <= 0.001)
	elif key == "fullscreen" and DisplayServer.get_name() != "headless":
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if value(key) else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
