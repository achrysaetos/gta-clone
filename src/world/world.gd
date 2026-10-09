class_name World
extends Node3D
## Root of a playable world: owns the systems, builds the level from data and
## a seed, and runs world-level rules (day cycle, death and arrest outcomes).

const DAY_SECONDS := 900.0
const START_HOUR := 16.5

@export var world_seed := 1337

var camera: IsoCamera
var law: Law
var factions: Factions
var hud: Node
var nav: NavigationRegion3D
var sun: DirectionalLight3D
var env: Environment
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
	Events.died.connect(_on_died)
	Events.player_busted.connect(_on_busted)
	_build_content()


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
	nav = NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = Layers.WORLD | Layers.PROP
	nm.cell_size = 0.25
	nm.cell_height = 0.1
	nm.agent_radius = 0.25
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.3
	nav.navigation_mesh = nm
	_content.add_child(nav)
	var data := LevelMicro.data()
	spawn_points = data["spawn_points"]
	WorldBuilder.build(_content, nav, data, rng)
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


## Tears down and rebuilds all content from a seed. Systems re-register.
func rebuild(seed_value: int) -> void:
	world_seed = seed_value
	_outcome_t = -1.0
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
	sm.sky_top_color = Color("5d7fa3")
	sm.sky_horizon_color = Color("c9b9a3")
	sm.ground_horizon_color = Color("a89a88")
	sm.ground_bottom_color = Color("4a4540")
	sky.sky_material = sm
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
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.05
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	sun.light_angular_distance = 1.0
	add_child(sun)


func hour() -> float:
	return fmod(START_HOUR + Game.sim_time / DAY_SECONDS * 24.0, 24.0)


func _process(_delta: float) -> void:
	var h := hour()
	var day := clampf(sin((h - 6.0) / 12.0 * PI), -1.0, 1.0)
	var elev := lerpf(-10.0, 62.0, clampf(day, 0.0, 1.0))
	sun.rotation_degrees = Vector3(-maxf(elev, 6.0), -35.0 + (h - 12.0) * 8.0, 0)
	var warm := 1.0 - clampf(day * 1.6, 0.0, 1.0)
	sun.light_color = Color(1.0, 0.95, 0.88).lerp(Color(1.0, 0.62, 0.38), warm)
	sun.light_energy = clampf(day * 1.8 + 0.12, 0.08, 1.4)
	env.ambient_light_energy = lerpf(0.18, 0.6, clampf(day + 0.2, 0, 1))
	var night := day < 0.18
	for l in get_tree().get_nodes_in_group("street_light"):
		l.get_node("Light").light_energy = 2.2 if night else 0.0
	if _outcome_t >= 0.0:
		_outcome_t -= _delta
		if _outcome_t < 0.0:
			_respawn()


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
