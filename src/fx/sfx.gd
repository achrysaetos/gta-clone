extends Node
## Sound bank and mixer. Every sound is a named cue in CUES; systems call
## Sfx.play(name, position) for one-shots and Sfx.attach(name, node) for loops
## that follow a body. A new sound is a new row, never a new branch.

const DIR := "res://assets/third_party/audio/"
## Cue rows:
##   files     sample basenames in DIR, one picked at random per play
##   surfaces  per-surface file lists replacing `files`; the ground under the
##             position picks one (see surface_at)
##   layers    files mixed in sync into one looping stream (ambience)
##   bus       mixer bus; db base volume; pitch random pitch spread (±)
##   loop      the stream loops; range audible distance in meters
##   voices    most simultaneous plays of this cue
##   fade      seconds a bed (see BEDS) takes to fade fully in or out
const CUES := {
	"gunshot": {"files": ["pistol_1", "pistol_2", "pistol_3"], "bus": "SFX", "db": 0.0, "pitch": 0.04, "range": 140.0},
	"impact": {"files": ["impact_1", "impact_2", "impact_3"], "bus": "SFX", "db": -4.0, "pitch": 0.1, "range": 50.0},
	"glass": {"files": ["glass"], "bus": "SFX", "db": 0.0, "pitch": 0.06, "range": 70.0},
	"crash": {"files": ["crash_1", "crash_2"], "bus": "SFX", "db": 0.0, "pitch": 0.08, "range": 90.0},
	"pickup": {"files": ["pickup"], "bus": "SFX", "db": -4.0, "pitch": 0.04, "range": 30.0},
	"coins": {"files": ["coins"], "bus": "SFX", "db": -4.0, "pitch": 0.05, "range": 30.0},
	"cash": {"files": ["register"], "bus": "SFX", "db": -4.0, "pitch": 0.02, "range": 30.0},
	"door": {"files": ["door_open"], "bus": "SFX", "db": -4.0, "pitch": 0.06, "range": 40.0},
	"door_close": {"files": ["door_close"], "bus": "SFX", "db": -4.0, "pitch": 0.06, "range": 40.0},
	"hurt": {"files": ["hurt_1", "hurt_2"], "bus": "SFX", "db": -2.0, "pitch": 0.08, "range": 50.0},
	"click": {"files": ["ui_click"], "bus": "SFX", "db": -2.0, "pitch": 0.03, "range": 20.0},
	"step": {"surfaces": {
		"concrete": ["step_concrete_1", "step_concrete_2", "step_concrete_3", "step_concrete_4"],
		"wood": ["step_wood_1", "step_wood_2", "step_wood_3", "step_wood_4"],
		"grass": ["step_grass_1", "step_grass_2", "step_grass_3", "step_grass_4"],
	}, "bus": "SFX", "db": 0.0, "pitch": 0.08, "range": 30.0, "voices": 10},
	"crowd_panic": {"files": ["crowd_panic"], "bus": "SFX", "db": -2.0, "pitch": 0.1, "range": 70.0, "voices": 2},
	"engine": {"files": ["engine_loop"], "bus": "SFX", "loop": true, "range": 60.0},
	"skid": {"files": ["skid"], "bus": "SFX", "loop": true, "range": 60.0},
	"siren": {"files": ["siren_loop"], "bus": "SFX", "loop": true, "range": 160.0},
	"city": {"layers": ["amb_day_loop", "amb_night_loop", "crowd_murmur_loop"], "bus": "Ambience", "loop": true},
	"alert": {"files": ["alert"], "bus": "UI", "db": 0.0},
	"relief": {"files": ["relief"], "bus": "UI", "db": 0.0},
	"ui_move": {"files": ["ui_move"], "bus": "UI", "db": -8.0, "voices": 2},
	"ui_click": {"files": ["ui_click"], "bus": "UI", "db": -4.0},
	"ui_back": {"files": ["ui_back"], "bus": "UI", "db": -4.0},
	"music_day": {"files": ["music_day"], "bus": "Music", "db": -6.0, "loop": true, "fade": 3.0},
	"music_night": {"files": ["music_night"], "bus": "Music", "db": -4.0, "loop": true, "fade": 3.0},
	"music_chase": {"files": ["music_chase"], "bus": "Music", "db": -6.0, "loop": true, "fade": 3.0},
	"rain": {"files": ["rain_loop"], "bus": "Ambience", "db": -3.0, "loop": true},
}
## Flat loops that run under everything. Each bed's gain follows the world
## (see bed_targets), reaching it over the row's `fade` seconds or at once.
const BEDS := ["music_day", "music_night", "music_chase", "rain"]
## Buses built at startup: name -> the bus it sends to. Master carries a limiter.
const BUSES := {"Music": "Master", "SFX": "Master", "UI": "SFX", "Ambience": "SFX"}
## World noises the crowd reacts to audibly, and how often at most (seconds).
const CROWD_REACTS := {"gunshot": "crowd_panic"}
const CROWD_COOLDOWN := 4.0

var _streams := {}
var _cue_of_stream := {}
var _active := {}
var _interiors: Array[WeakRef] = []
var _crowd_t := -INF
var _beds := {}
var _bed_gain := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_buses()
	for name in CUES:
		_streams[name] = _load_cue(CUES[name])
		for s in _all_streams(name):
			_cue_of_stream[s] = name
	get_tree().node_added.connect(_on_node_added)
	Events.noise.connect(_on_noise)
	for name in BEDS:
		var p := AudioStreamPlayer.new()
		p.name = "Bed_" + name
		p.stream = _streams[name][0]
		p.bus = CUES[name]["bus"]
		add_child(p)
		_beds[name] = p
		_bed_gain[name] = 0.0
	Settings.load_file()


## First stream of a cue (for a caller that owns its own player).
func stream(name: String) -> AudioStream:
	var s = _streams[name]
	return s[0] if s is Array else (s.values()[0][0] if s is Dictionary else s)


## Plays a cue once. With a position it is heard in the world from there;
## without one it plays flat (UI, stingers). Returns the player, or null when
## the cue is at its voice limit or there is no world to place it in.
func play(name: String, at: Variant = null, volume_db := 0.0, pitch := 1.0) -> Node:
	var row: Dictionary = CUES[name]
	if _active.get(name, 0) >= row.get("voices", 16):
		return null
	var p: Node
	if at == null:
		var flat := AudioStreamPlayer.new()
		flat.stream = _pick(name, Vector3.ZERO)
		add_child(flat)
		p = flat
	else:
		if Game.world == null:
			return null
		var pos: Vector3 = at
		var spatial := AudioStreamPlayer3D.new()
		spatial.stream = _pick(name, pos)
		spatial.unit_size = 12.0
		spatial.max_distance = row.get("range", 80.0)
		spatial.position = Game.world.to_local(pos)
		Game.world.add_child(spatial)
		p = spatial
	p.bus = row["bus"]
	p.volume_db = row.get("db", 0.0) + volume_db
	p.pitch_scale = pitch * (1.0 + randf_range(-1.0, 1.0) * row.get("pitch", 0.0))
	_active[name] = _active.get(name, 0) + 1
	p.tree_exiting.connect(func(): _active[name] -= 1)
	p.finished.connect(p.queue_free)
	p.play()
	return p


## Starts a looping cue that rides along with `node` until stopped or freed.
## The caller keeps the player to set pitch or stop it (sirens, engines, skids).
func attach(name: String, node: Node3D, volume_db := 0.0) -> AudioStreamPlayer3D:
	var row: Dictionary = CUES[name]
	var p := AudioStreamPlayer3D.new()
	p.name = "Sfx_" + name
	p.stream = _pick(name, node.global_position if node.is_inside_tree() else Vector3.ZERO)
	p.bus = row["bus"]
	p.volume_db = row.get("db", 0.0) + volume_db
	p.unit_size = 12.0
	p.max_distance = row.get("range", 80.0)
	p.autoplay = true
	node.add_child(p)
	return p


## Positional one-shot. Its last caller is npc_brain.gd, owned by the ai track;
## delete this once that line calls play().
func play_at(name: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	play(name, pos, volume_db, pitch)


## Ground material at a point: a collider's "surface" meta wins, then any
## building interior counts as wood, else concrete.
func surface_at(pos: Vector3) -> String:
	if Game.world:
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.4, pos + Vector3.DOWN * 0.6, Layers.WORLD | Layers.PROP)
		var hit: Dictionary = Game.world.get_world_3d().direct_space_state.intersect_ray(q)
		if hit and hit["collider"].has_meta("surface"):
			return hit["collider"].get_meta("surface")
	for w in _interiors:
		var b: Building = w.get_ref()
		if b and b.interior.has_point(pos + Vector3.UP * 0.5):
			return "wood"
	return "concrete"


## Ambience mix by hour: [day, night, crowd] as linear gains.
static func ambience_mix(hour: float) -> PackedFloat32Array:
	var day := smoothstep(5.0, 8.0, hour) * (1.0 - smoothstep(19.0, 22.0, hour))
	return PackedFloat32Array([day, 1.0 - day, 0.15 + 0.6 * day])


## Target gain per bed: one music bed by mood (chase while wanted, else day
## or night by the hour) and rain by how wet the streets are.
static func bed_targets(hour: float, wanted: int, wet: float) -> Dictionary:
	var mood := "music_chase" if wanted > 0 else ("music_day" if ambience_mix(hour)[0] >= 0.5 else "music_night")
	var out := {"rain": wet}
	for name in ["music_day", "music_night", "music_chase"]:
		out[name] = 1.0 if name == mood else 0.0
	return out


## Current linear gain of a bed.
func bed_gain(name: String) -> float:
	return _bed_gain[name]


func bed(name: String) -> AudioStreamPlayer:
	return _beds[name]


func _process(delta: float) -> void:
	_mix_beds(delta)
	if Game.world == null:
		return
	var city: AudioStreamSynchronized = _streams["city"]
	var mix := ambience_mix(Game.world.hour())
	for i in mix.size():
		city.set_sync_stream_volume(i, linear_to_db(maxf(mix[i], 0.0001)))


func _mix_beds(delta: float) -> void:
	var targets := {}
	if Game.world:
		var weather := Game.entity("weather") as Weather
		targets = bed_targets(Game.world.hour(), Game.world.law.wanted, weather.wet if weather else 0.0)
	for name in BEDS:
		var target: float = targets.get(name, 0.0)
		var g: float = _bed_gain[name]
		var fade: float = CUES[name].get("fade", 0.0)
		g = move_toward(g, target, delta / fade) if fade > 0.0 else target
		_bed_gain[name] = g
		var p: AudioStreamPlayer = _beds[name]
		p.volume_db = CUES[name].get("db", 0.0) + linear_to_db(maxf(g, 0.0001))
		if g > 0.001 and not p.playing:
			p.play()
		elif g <= 0.001 and p.playing:
			p.stop()


func _pick(name: String, pos: Vector3) -> AudioStream:
	var s = _streams[name]
	if s is Dictionary:
		s = s.get(surface_at(pos), s.values()[0])
	return s.pick_random() if s is Array else s


func _all_streams(name: String) -> Array:
	var s = _streams[name]
	if s is Dictionary:
		var out := []
		for v in s.values():
			out.append_array(v)
		return out
	return s if s is Array else [s]


func _load_cue(row: Dictionary) -> Variant:
	if row.has("layers"):
		var sync := AudioStreamSynchronized.new()
		sync.stream_count = row["layers"].size()
		for i in sync.stream_count:
			sync.set_sync_stream(i, _load(row["layers"][i], true))
		return sync
	if row.has("surfaces"):
		var by := {}
		for surface in row["surfaces"]:
			by[surface] = row["surfaces"][surface].map(func(f): return _load(f, false))
		return by
	return row["files"].map(func(f): return _load(f, row.get("loop", false)))


func _load(file: String, loop: bool) -> AudioStream:
	var s: AudioStreamOggVorbis = load(DIR + file + ".ogg")
	s.loop = loop
	return s


func _build_buses() -> void:
	if AudioServer.get_bus_index("SFX") >= 0:
		return
	for name in BUSES:
		var i := AudioServer.bus_count
		AudioServer.add_bus(i)
		AudioServer.set_bus_name(i, name)
	for name in BUSES:
		AudioServer.set_bus_send(AudioServer.get_bus_index(name), BUSES[name])
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, limiter)


## Players other systems build around a cue's stream (the world's ambience,
## a car's engine) land on the cue's bus; interiors are remembered for
## footstep surfaces.
func _on_node_added(n: Node) -> void:
	if n is AudioStreamPlayer or n is AudioStreamPlayer3D:
		if n.bus == &"Master" and _cue_of_stream.has(n.stream):
			n.bus = CUES[_cue_of_stream[n.stream]]["bus"]
	elif n is Building:
		_interiors = _interiors.filter(func(w): return w.get_ref() != null)
		_interiors.append(weakref(n))


func _on_noise(pos: Vector3, radius: float, kind: String, _source: Node) -> void:
	if not CROWD_REACTS.has(kind) or _now() - _crowd_t < CROWD_COOLDOWN:
		return
	for n in get_tree().get_nodes_in_group("npc"):
		if not n.dead and not n.inside and n.global_position.distance_to(pos) < radius * 0.6:
			_crowd_t = _now()
			play(CROWD_REACTS[kind], n.global_position)
			return


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
