class_name World
extends Node3D
## Root of a playable world: owns the systems, builds the level from data and
## a seed, and runs world-level rules (day cycle, death and arrest outcomes).

const DAY_SECONDS := 900.0
const START_HOUR := 16.5
## Sky and ambient grade through the day, interpolated by hour (wraps at 24).
## top/horizon: sky colors, fog: depth-fog color, ambient: sky light energy.
const GRADE := [
	{"h": 0.0, "top": Color("1a2a4a"), "horizon": Color("2c3a58"), "fog": Color("1a2230"), "ambient": 0.32},
	{"h": 5.0, "top": Color("1e2a46"), "horizon": Color("3a3a4a"), "fog": Color("2a2c38"), "ambient": 0.32},
	{"h": 6.5, "top": Color("4a6588"), "horizon": Color("e0a878"), "fog": Color("b09080"), "ambient": 0.4},
	{"h": 9.0, "top": Color("5d7fa3"), "horizon": Color("c9c0b0"), "fog": Color("a8a296"), "ambient": 0.55},
	{"h": 15.5, "top": Color("5d7fa3"), "horizon": Color("c9b9a3"), "fog": Color("a89f92"), "ambient": 0.55},
	{"h": 17.3, "top": Color("56638a"), "horizon": Color("f0a060"), "fog": Color("c8906a"), "ambient": 0.5},
	{"h": 18.4, "top": Color("343a62"), "horizon": Color("d0684a"), "fog": Color("80565a"), "ambient": 0.36},
	{"h": 19.6, "top": Color("1a2a4a"), "horizon": Color("2c3a58"), "fog": Color("1e2534"), "ambient": 0.32},
]
## Overcast grade blended in by weather wetness.
const OVERCAST := {"top": Color("6a7380"), "horizon": Color("8c9096"), "fog": Color("7c8088")}
const SATURATION := 1.08
## Energy of the light a lit shopfront throws on the sidewalk at full night.
const SHOP_SPILL := 2.2
## What full rain does to the light: sun energy and shadow opacity scale, sky
## ambient scale (the cloud light replaces the sun), grade saturation, and how
## far the sky and fog move toward OVERCAST.
const RAIN_LIGHT := {"sun": 0.18, "shadow": 0.3, "ambient": 1.6, "saturation": 0.8, "overcast": 0.9}

@export var world_seed := 1337
## Which level _build_content builds: "micro" (LevelMicro) or an imported
## area named in NycLevel.AREAS.
@export var level := "micro"

var camera: IsoCamera
var law: Law
var factions: Factions
var economy: Economy
var hud: Node
var nav: NavigationRegion3D
var sun: DirectionalLight3D
var env: Environment
var sky_material: ProceduralSkyMaterial
var weather: Weather
## 0 by day, 1 at night: how strongly lit windows and signs glow.
var night_glow := 0.0
var player: Humanoid
var spawn_points := {}
var _content: Node3D
var _outcome_t := -1.0


func _ready() -> void:
	Game.world = self
	_build_environment()
	camera = IsoCamera.new()
	add_child(camera)
	hud = preload("res://src/ui/hud.gd").new()
	add_child(hud)
	var ambience := AudioStreamPlayer.new()
	ambience.name = "Ambience"
	ambience.stream = Sfx.stream("city")
	ambience.volume_db = -16.0
	ambience.autoplay = true
	add_child(ambience)
	Events.wanted_changed.connect(func(level): Sfx.play("alert" if level > 0 else "relief", null, -8.0))
	Events.died.connect(_on_died)
	Events.player_busted.connect(_on_busted)
	_build_content()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("save_game"):
		SaveSystem.save()
	elif event.is_action_pressed("load_game"):
		SaveSystem.load_slot.call_deferred()


func _build_content() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	_content = Node3D.new()
	_content.name = "Content"
	add_child(_content)
	Game.world = self
	factions = Factions.new()
	_content.add_child(factions)
	law = Law.new()
	_content.add_child(law)
	economy = Economy.new()
	_content.add_child(economy)
	weather = Weather.new()
	weather.name = "Weather"
	_content.add_child(weather)
	nav = NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = Layers.WORLD | Layers.PROP
	# Static geometry lives under the region and props elsewhere; both join this
	# group. Doors stay out so a closed door never cuts the navmesh.
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = &"nav_source"
	nm.cell_size = 0.15
	nm.cell_height = 0.1
	nm.agent_radius = 0.3
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.3
	var data := NycLevel.data(level) if NycLevel.AREAS.has(level) else LevelMicro.data()
	var ext: Rect2 = data.get("extent", LevelMicro.EXTENT)
	nm.filter_baking_aabb = AABB(Vector3(ext.position.x, -2, ext.position.y), Vector3(ext.size.x, 8, ext.size.y))
	nav.navigation_mesh = nm
	nav.add_to_group("nav_source")
	_content.add_child(nav)
	spawn_points = data["spawn_points"]
	if NycLevel.AREAS.has(level):
		NycBuilder.build(_content, nav, data, rng)
		NycBuilder.bake_tiles(nav, ext, level)
	else:
		WorldBuilder.build(_content, nav, data, rng)
		Interiors.build_micro(_content, nav, data)
		GroundDetail.scatter(_content, data, world_seed)
		nav.bake_navigation_mesh(false)
	_spawn_player(data["player"])
	camera.target = player
	camera.snap()


func _spawn_player(p: Dictionary) -> void:
	player = Humanoid.new()
	player.persist_id = "player"
	player.display_name = "You"
	player.palette = {"skin": Color("d6a07c"), "shirt": Color("e9e4d8"), "pants": Color("33405a"), "shoes": Color("2b2b2b"), "hair": Color("3b2a1e")}
	player.money = p["money"]
	player.armed = p["armed"]
	player.position = p["pos"]
	player.rotation.y = p["rot"]
	var pc := PlayerController.new()
	pc.name = "Controller"
	player.add_child(pc)
	_content.add_child(player)
	Game.player = player


func after_load() -> void:
	law.after_load()
	if player.dead:
		_on_died(player, null)


## Tears down and rebuilds all content from a seed. Systems re-register.
func rebuild(seed_value: int) -> void:
	world_seed = seed_value
	_outcome_t = -1.0
	hud.banner("")
	remove_child(_content)
	_content.free()
	Game.reset()
	Game.world = self
	_build_content()
	await get_tree().physics_frame


func _build_environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.ground_horizon_color = Color("a89a88")
	sm.ground_bottom_color = Color("4a4540")
	sky.sky_material = sm
	sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color("a89f92")
	env.fog_depth_begin = 70.0
	env.fog_depth_end = 160.0
	env.fog_density = 1.0
	env.adjustment_enabled = true
	env.adjustment_saturation = SATURATION
	env.adjustment_contrast = 1.05
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	sun.light_angular_distance = 1.0
	add_child(sun)


## Moves the clock forward to the next time it reads `h` (never backwards).
func set_hour(h: float) -> void:
	Game.sim_time += fposmod(h - hour(), 24.0) / 24.0 * DAY_SECONDS
	for n in get_tree().get_nodes_in_group("npc"):
		n.get_node("Brain").settle_into_schedule()


func hour() -> float:
	return fmod(START_HOUR + Game.sim_time / DAY_SECONDS * 24.0, 24.0)


func _process(_delta: float) -> void:
	var h := hour()
	var day := clampf(sin((h - 6.0) / 12.0 * PI), -1.0, 1.0)
	var elev := lerpf(-10.0, 62.0, clampf(day, 0.0, 1.0))
	sun.rotation_degrees = Vector3(-maxf(elev, 6.0), -35.0 + (h - 12.0) * 8.0, 0)
	var warm := 1.0 - clampf(day * 1.6, 0.0, 1.0)
	var moon := 1.0 - smoothstep(-0.05, 0.12, day)
	sun.light_color = Color(1.0, 0.95, 0.88).lerp(Color(1.0, 0.58, 0.34), warm).lerp(Color(0.55, 0.65, 0.9), moon)
	var wet := weather.wet if weather else 0.0
	sun.light_energy = clampf(day * 1.8 + 0.12, 0.1, 1.4) * lerpf(1.0, RAIN_LIGHT["sun"], wet)
	sun.shadow_opacity = lerpf(1.0, RAIN_LIGHT["shadow"], wet)
	_apply_grade(h, wet)
	var night := day < 0.18
	night_glow = 1.0 - smoothstep(0.05, 0.3, day)
	RenderingServer.global_shader_parameter_set("night_glow", night_glow)
	for l in get_tree().get_nodes_in_group("street_light"):
		l.get_node("Light").light_energy = 2.6 if night else 0.0
	for l: OmniLight3D in get_tree().get_nodes_in_group("shop_light"):
		l.light_energy = SHOP_SPILL * night_glow
	_update_occluders()
	if _outcome_t >= 0.0:
		_outcome_t -= _delta
		if _outcome_t < 0.0:
			_respawn()


var _graded := Vector2(-1, -1)


## Changing the sky re-renders its radiance map, so the grade only updates
## once the clock or the weather has moved enough to show.
func _apply_grade(h: float, wet: float) -> void:
	if absf(h - _graded.x) < 0.05 and absf(wet - _graded.y) < 0.03:
		return
	_graded = Vector2(h, wet)
	var i := GRADE.size() - 1
	while i > 0 and GRADE[i]["h"] > h:
		i -= 1
	var a: Dictionary = GRADE[i]
	var b: Dictionary = GRADE[(i + 1) % GRADE.size()]
	var span := fposmod(b["h"] - a["h"], 24.0)
	var t := clampf(fposmod(h - a["h"], 24.0) / span, 0.0, 1.0)
	var dark := 1.0 - clampf(a["ambient"] + (b["ambient"] - a["ambient"]) * t, 0.0, 1.0) / 0.55
	var mix_c := func(key: String) -> Color:
		var c: Color = a[key].lerp(b[key], t)
		return c.lerp(OVERCAST[key] * lerpf(1.0, 0.25, dark), wet * RAIN_LIGHT["overcast"])
	sky_material.sky_top_color = mix_c.call("top")
	sky_material.sky_horizon_color = mix_c.call("horizon")
	env.fog_light_color = mix_c.call("fog")
	env.fog_depth_begin = lerpf(70.0, 40.0, wet)
	env.ambient_light_energy = lerpf(a["ambient"], b["ambient"], t) * lerpf(1.0, RAIN_LIGHT["ambient"], wet * (1.0 - dark))
	env.adjustment_saturation = lerpf(SATURATION, RAIN_LIGHT["saturation"], wet)
	env.ssr_enabled = wet > 0.05


var _hidden_occluders := {}
## Off when the level keeps the player in view another way (NycView).
var hide_occluders := true


## Hides backdrop buildings standing between the camera and anyone the player
## must see: the player and NPCs engaged with them. Visibility only; collision
## keeps working.
func _update_occluders() -> void:
	if player == null:
		return
	if not hide_occluders:
		for root in _hidden_occluders:
			if is_instance_valid(root):
				root.visible = true
		_hidden_occluders = {}
		return
	var watched: Array[Node3D] = [player.vehicle if player.vehicle else player]
	for n in get_tree().get_nodes_in_group("npc"):
		if not n.dead and n.get_node("Brain").engaged() and n.global_position.distance_to(player.global_position) < 40.0:
			watched.append(n)
	var space := get_world_3d().direct_space_state
	var to_cam := camera.global_basis.z
	var now := {}
	for focus_node in watched:
		_collect_occluders(space, focus_node, to_cam, now)
	for root in _hidden_occluders:
		if is_instance_valid(root) and not now.has(root):
			root.visible = true
	for root in now:
		root.visible = false
	_hidden_occluders = now


func _collect_occluders(space: PhysicsDirectSpaceState3D, focus_node: Node3D, to_cam: Vector3, now: Dictionary) -> void:
	for h in [0.4, 1.6]:
		var from: Vector3 = focus_node.global_position + Vector3.UP * h
		var exclude: Array[RID] = []
		for i in 4:
			var q := PhysicsRayQueryParameters3D.create(from, from + to_cam * 80.0, Layers.WORLD, exclude)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				break
			exclude.append(hit.rid)
			var root := _occluder_root(hit.collider)
			if root:
				now[root] = true


func _occluder_root(n: Node) -> Node3D:
	while n and n != self:
		if n.is_in_group("occluder"):
			return n
		n = n.get_parent()
	return null


func speech(who: Node3D, text: String) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 40
	l.outline_size = 10
	l.pixel_size = 0.012
	l.position = Vector3(0, 2.3, 0)
	who.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(2.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.5)
	tw.tween_callback(l.queue_free)


var _pending_outcome := ""


func _on_died(entity: Node, _killer: Node) -> void:
	if entity == player:
		_pending_outcome = "wasted"
		_outcome_t = 3.0
		hud.banner("WASTED")


func _on_busted() -> void:
	if _outcome_t >= 0.0:
		return
	_pending_outcome = "busted"
	_outcome_t = 2.5
	player.restrained = true
	hud.banner("BUSTED")


## Outcome of death or arrest: lose carried items and some cash, wake elsewhere.
func _respawn() -> void:
	if player.vehicle:
		player.exit_vehicle()
	var busted := _pending_outcome == "busted"
	player.inventory.clear()
	player.money = int(player.money * 0.5)
	if busted:
		player.armed = false
	player.global_position = spawn_points["release" if busted else "hospital"]
	player.velocity = Vector3.ZERO
	if player.dead:
		player.dead = false
		player.collision_layer = Layers.ACTOR
		player.rig.revive()
	player.hp = player.max_hp
	player.restrained = false
	law.clear()
	camera.snap()
	hud.banner("")
