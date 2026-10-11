extends "res://tools/tour/tour.gd"
## The demo reel (see demo_main.gd): the tour's stops plus crime, fire,
## weather and Manhattan, each opened by a title card and narrated by a
## caption. Model waits show a real-time counter and are logged by frame, so
## the edit can trim them and the viewer still sees how long they took.
## Writes <shots>/demo.json: {fps, segments: [{name, frame}], waits: [{start, end, real_s, what}]}.

const REEL := ["title", "day", "letter", "rumor", "deed", "talk", "phone", "sledgehammer", "crime", "fire", "night", "nyc", "metlife"]
const CARD_SECONDS := 2.2

var _layer: CanvasLayer
var _card_root: Control
var _card_title: Label
var _card_sub: Label
var _cap: Label
var _cap_box: PanelContainer
var _wait_label: Label
var _wait_t0 := -1
var _wait_what := ""
var _card_frame := 0
var marks := {"fps": 30, "segments": [], "waits": []}
## Walking and elevator helpers shared with the interiors suite.
var _nyc_walk = preload("res://tests/test_interiors.gd").new()


## Hides the reel's captions from stills, so screenshots show only the game.
class DemoHarness extends GameHarness:
	var overlay: CanvasLayer

	func shot(name_: String) -> void:
		overlay.visible = false
		super(name_)
		overlay.visible = true


func _process(_delta: float) -> void:
	if _wait_t0 >= 0:
		_wait_label.text = "%s  %.1f s (real time)" % [_wait_what, (Time.get_ticks_msec() - _wait_t0) / 1000.0]


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var shots := "evidence/demo"
	var only: PackedStringArray = REEL
	for i in args.size():
		if args[i] == "--shots":
			shots = args[i + 1]
		elif args[i] == "--only":
			only = args[i + 1].split(",")
	DirAccess.make_dir_recursive_absolute(shots)
	_build_overlay()
	front = (load(Front.SCENE) as PackedScene).instantiate()
	get_tree().root.add_child(front)
	h = DemoHarness.new(get_tree())
	h.overlay = _layer
	h.shots_dir = shots
	h.world = front.world
	for stop in REEL:
		if stop in only or stop == "title":
			var t0 := Time.get_ticks_msec()
			_say("== %s at frame %d" % [stop, Engine.get_process_frames()])
			await call("_reel_" + stop)
			_say("   %s took %.1f s" % [stop, (Time.get_ticks_msec() - t0) / 1000.0])
	_caption("")
	await h.seconds(0.5)
	marks["end"] = Engine.get_process_frames()
	for f in h.failures:
		_say("FAILED: " + f)
	marks["log"] = log_rows
	marks["failures"] = h.failures
	var out := FileAccess.open(shots + "/demo.json", FileAccess.WRITE)
	out.store_string(JSON.stringify(marks, "\t"))
	out.close()
	await h.teardown()
	get_tree().quit(0)


func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 120
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child.call_deferred(_layer)
	_card_root = ColorRect.new()
	(_card_root as ColorRect).color = Color(0.03, 0.03, 0.04, 0.88)
	_card_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_root.visible = false
	_layer.add_child(_card_root)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 14)
	_card_root.add_child(col)
	_card_title = UiTheme.label("", 76, UiTheme.INK, true, 0)
	_card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_card_title)
	_card_sub = UiTheme.label("", 32, UiTheme.ACCENT, false, 0)
	_card_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_sub.custom_minimum_size = Vector2(1100, 0)
	_card_sub.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_card_sub)
	var top := VBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.position.y = 18
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.alignment = BoxContainer.ALIGNMENT_BEGIN
	_layer.add_child(top)
	_cap_box = PanelContainer.new()
	_cap_box.add_theme_stylebox_override("panel", UiTheme.box(Color(0.04, 0.04, 0.05, 0.8), 8, Vector4(18, 8, 18, 10)))
	_cap_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_cap_box.visible = false
	top.add_child(_cap_box)
	_cap = UiTheme.label("", 30, UiTheme.INK, true, 0)
	_cap_box.add_child(_cap)
	_wait_label = UiTheme.label("", 26, UiTheme.ACCENT, true, 6)
	_wait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wait_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	top.add_child(_wait_label)


## Covers the screen with a title card while the segment stages its scene.
func _begin(name_: String, title: String, sub: String) -> void:
	marks["segments"].append({"name": name_, "title": title, "frame": Engine.get_process_frames()})
	_caption("")
	_card_title.text = title
	_card_sub.text = sub
	_card_root.modulate.a = 1.0
	_card_root.visible = true
	_card_frame = Engine.get_process_frames()
	await get_tree().process_frame


## Holds the card for CARD_SECONDS of video, then fades it into the scene.
func _open(caption := "") -> void:
	var fps: int = marks["fps"]
	while Engine.get_process_frames() - _card_frame < int(CARD_SECONDS * fps):
		await get_tree().process_frame
	_caption(caption)
	for i in 8:
		_card_root.modulate.a = 1.0 - (i + 1) / 8.0
		await get_tree().process_frame
	_card_root.visible = false


func _caption(text: String) -> void:
	_cap.text = text
	_cap_box.visible = text != ""


func _wait_begin(what: String) -> void:
	_wait_what = what
	_wait_t0 = Time.get_ticks_msec()
	marks["waits"].append({"start": Engine.get_process_frames(), "what": what})


func _wait_end() -> void:
	if _wait_t0 < 0:
		return
	var w: Dictionary = marks["waits"][-1]
	w["end"] = Engine.get_process_frames()
	w["real_s"] = (Time.get_ticks_msec() - _wait_t0) / 1000.0
	_say("   wait '%s' %.1f s real, %d frames" % [_wait_what, w["real_s"], w["end"] - w["start"]])
	_wait_t0 = -1
	_wait_label.text = ""


## Movie Maker renders frames as fast as it can, so a game-time timeout would
## expire while the model is still working. These waits use wall time.
func _until_real(done: Callable, seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		if done.call():
			return true
		await h.step()
	return done.call()


func _card(seconds := 90.0) -> PlanCard:
	var t0 := Time.get_ticks_msec()
	_wait_begin("Local model reading the intent")
	await _until_real(func(): return _pc().plan_card != null, seconds)
	_wait_end()
	var pc := _pc().plan_card
	_say("   card after %.1f s: %s" % [(Time.get_ticks_msec() - t0) / 1000.0, " | ".join(pc.lines()) if pc else "none"])
	if pc != null and pc.outcome.needs_confirm:
		await h.seconds(2.5)
	return pc


func _confirm(pc: PlanCard) -> void:
	if pc == null or not pc.outcome.needs_confirm:
		return
	var t0 := Time.get_ticks_msec()
	await IntentKit.key(h, KEY_ENTER)
	_wait_begin("Local model writing")
	await _until_real(func(): return not is_instance_valid(pc) or not pc.busy, 90.0)
	_wait_end()
	_say("   confirmed, ran after %.1f s" % [(Time.get_ticks_msec() - t0) / 1000.0])


func _reel_title() -> void:
	await _begin("title", "FAULTLINE", "A city you can talk to. Recorded live in Godot 4.7 against a local Qwen3.5-4B model.")
	await _open()
	for i in 75:
		await get_tree().process_frame
	await _title()


func _reel_day() -> void:
	await _begin("day", "The neighborhood by day", "Residents keep routines: work, shop, eat, go home.")
	await h.set_hour(10.5)
	h.player.global_position = Vector3(-8.0, LevelMicro.CURB, -7.0)
	h.world.camera.snap()
	await _open("Walking the block")
	await h.walk_to(Vector3(12.0, LevelMicro.CURB, -7.0), 14.0, 1.0)
	await h.walk_to(Vector3(24.0, LevelMicro.CURB, -7.5), 8.0, 1.0)
	h.shot("demo_day")
	h.world.camera.zoom = 34.0
	await h.seconds(2.5)
	h.world.camera.zoom = 22.0


func _reel_letter() -> void:
	await _begin("letter", "Say what you do", "Enter opens a box. The model reads the words, finds what is missing and makes a plan.")
	await _open("Enter: \"write a love letter to ... and slip it under her door\"")
	await _letter()


func _reel_rumor() -> void:
	await _begin("rumor", "A rumor spreads", "A known phrasing runs at once. Then people pass it on.")
	await _open("\"tell ... that the diner is closing\"")
	await _rumor()
	await h.seconds(1.5)


## The tour's rumor stop, with the camera close on the group and a live count of believers.
func _rumor() -> void:
	await h.set_hour(10.0)
	var s := Interp.of().store
	var diner := s.eid_for("seed:place:diner")
	var owner: int = s.get_c(diner, &"owner").get("by", -1)
	var crowd := WorldKit.strangers(h, s, [owner], 4)
	if not h.check(crowd.size() == 4, "four strangers to talk to"):
		return
	var base := Vector3(-3.0, 0.15, 7.5)
	for i in crowd.size():
		WorldKit.pin(s.node_of(crowd[i]), base + Vector3(cos(i * TAU / 4.0), 0, sin(i * TAU / 4.0)) * 1.0)
	h.player.global_position = base + Vector3(1.4, 0, 1.0)
	h.world.camera.zoom = 15.0
	await h.step(2)
	var name: String = s.get_c(crowd[0], &"name")["text"]
	await _type("tell %s that the diner is closing" % name)
	await _card(30.0)
	await _follow(30.0)
	var rumor := -1
	for info in s.edges(crowd[0], &"knows"):
		if s.get_c(info, &"claim").get("s") == diner and s.get_c(info, &"claim").get("p") == &"closing":
			rumor = info
	if not h.check(rumor >= 0, "%s heard the diner is closing" % name):
		return
	var told := s.edges_in(rumor, &"knows").size()
	for i in 60 * 40:
		await h.step()
		var n := s.edges_in(rumor, &"knows").size()
		_caption("People who believe the diner is closing: %d" % n)
		if n >= told + 3:
			break
	_say("   believers %d -> %d" % [told, s.edges_in(rumor, &"knows").size()])
	await h.seconds(1.0)
	h.shot("demo_rumor")
	h.world.camera.zoom = 22.0


func _reel_deed() -> void:
	await _begin("deed", "Anything else is a deed", "Nothing models juggling, so it becomes a plain action with a tone people react to.")
	await _open("\"juggle three oranges\"")
	await _deed()
	await h.seconds(1.0)


func _reel_talk() -> void:
	await _begin("talk", "Talk", "T starts a conversation. The reply streams word by word from the model.")
	var marta: Humanoid = Game.entity("npc_shopkeeper")
	DialogueScenes.freeze(marta)
	await DialogueScenes.stand_by(h, marta)
	await _open("T, then: \"Hi Marta, what do you sell here?\"")
	await h.tap("talk")
	if not h.check(Talk.box != null, "T opened a conversation with Marta"):
		return
	var final := []
	Talk.replied.connect(func(_b, r): final.append(r), CONNECT_ONE_SHOT)
	for ch in "Hi Marta, what do you sell here?":
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.unicode = ch.unicode_at(0)
		Input.parse_input_event(ev)
		await h.step(1)
	await h.seconds(0.5)
	var before := ""
	for c in marta.get_children():
		if c is Label3D and c.has_meta("talk_bubble"):
			before = c.text
	await IntentKit.key(h, KEY_ENTER)
	_wait_begin("Local model, first word")
	var t0 := Time.get_ticks_msec()
	var bubbles := [before, "..."]
	var shot := false
	while final.is_empty() and Time.get_ticks_msec() - t0 < 60000:
		for c in marta.get_children():
			if c is Label3D and c.has_meta("talk_bubble") and c.text != "" and bubbles[-1] != c.text:
				if bubbles.size() == 2:
					_wait_end()
				bubbles.append(c.text)
				if not shot and c.text.split(" ").size() >= 4:
					shot = true
					h.shot("demo_talk_streaming")
		await h.step()
	_wait_end()
	_say("   reply after %.1f s: %s" % [(Time.get_ticks_msec() - t0) / 1000.0, str(final)])
	h.check(not final.is_empty(), "Marta answered")
	await h.seconds(3.0)
	h.shot("demo_talk_reply")
	await IntentKit.key(h, KEY_ESCAPE)
	await h.step(5)


func _reel_phone() -> void:
	await _begin("phone", "The phone", "Tab opens it. Map, contacts, messages and the bank.")
	h.player.global_position = Vector3(-2.0, LevelMicro.CURB, -7.0)
	await h.step(5)
	await _open("Tab: map, then contacts and messages")
	await h.tap("phone")
	await h.seconds(2.5)
	h.shot("demo_phone")
	for i in 3:
		await h.tap("move_right")
		await h.seconds(1.6)
		if i == 1:
			h.shot("demo_phone_messages")
	await h.tap("phone")
	await h.step(5)


func _reel_sledgehammer() -> void:
	await _begin("sledgehammer", "Breach a wall", "Buildings have generated interiors, cut away around you. A sledgehammer opens drywall.")
	await _fresh()
	await h.set_hour(14.0)
	await _open("G with a sledgehammer, facing an inside wall")
	await _sledgehammer()
	h.world.camera.zoom = 16.0
	await h.seconds(2.5)
	h.shot("demo_breach")
	h.world.camera.zoom = 22.0


func _reel_crime() -> void:
	await _begin("crime", "Crime, witnesses, police", "Gunfire is a crime only if someone sees or hears it and reports it.")
	await _fresh()
	await h.set_hour(11.0)
	var guard: Humanoid = Game.entity("npc_guard")
	guard.global_position = Vector3(140, 0.12, 140)
	var car: Car = Game.entity("car_player")
	h.player.global_position = car.exit_position() + Vector3(0, 0, -1.5)
	for i in [1, 2]:
		var ped: Humanoid = Game.entity("npc_ped_%d" % i)
		(ped.get_node("Brain") as NpcBrain).routine = []
		ped.global_position = h.player.global_position + Vector3(4.0 + i * 2.0, 0, -1.0 + i)
		ped.velocity = Vector3.ZERO
		ped.move_dir = Vector3.ZERO
	h.world.camera.target = h.player
	h.world.camera.snap()
	await h.step(5)
	var reported := []
	Events.crime_reported.connect(func(r, c): reported.append([r.name, c["type"]]))
	await _open("Shots fired near two pedestrians")
	h.aim_at(h.player.global_position + Vector3(-6.0, 0.3, -4.0))
	for i in 3:
		await h.tap("fire")
		await h.seconds(0.35)
	h.aim_at(null)
	var t := 0.0
	while h.world.law.wanted < 2 and t < 10.0:
		await h.seconds(0.25)
		t += 0.25
	_say("   reports %s, wanted %d after %.1f s" % [str(reported), h.world.law.wanted, t])
	h.check(h.world.law.wanted >= 2, "a witness reported the shots")
	_caption("A witness reports it: two stars, a patrol car is sent")
	await h.seconds(1.5)
	h.shot("demo_reported")
	await h.tap("interact")
	h.check(h.player.vehicle == car, "player is in the car")
	var unit: PoliceDriver = Game.entity("npc_officer_1").get_node("Police")
	t = 0.0
	while unit.car.global_position.distance_to(h.player.global_position) > 45.0 and t < 30.0:
		await h.seconds(0.25)
		t += 0.25
	_say("   patrol car within 45 m after %.1f s" % t)
	_caption("Getaway: the patrol car gives chase")
	h.world.camera.zoom = 28.0
	await h.drive_route([Vector3(60.0, 0, LevelMicro.LANE), Vector3(100.0, 0, LevelMicro.LANE)], 20.0, 6.0, 18.0)
	h.shot("demo_chase")
	await h.drive_route([Vector3(130.0, 0, LevelMicro.LANE)], 10.0, 6.0, 18.0)
	_say("   gap %.1f m, wanted %d" % [unit.car.global_position.distance_to(car.global_position), h.world.law.wanted])
	h.release_all()
	h.world.camera.zoom = 22.0


func _reel_fire() -> void:
	await _begin("fire", "Car fire", "A shot-up car burns, then the tank goes. The blast throws people and damages what is near.")
	await _fresh()
	var car: Car = Game.entity("car_civ_1")
	var neighbor: Car = Game.entity("car_player")
	for pair in [[car, Vector3(9, 0.5, 3.4)], [neighbor, Vector3(3.5, 0.5, 3.4)]]:
		var c: Car = pair[0]
		c.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2), pair[1])
		c.linear_velocity = Vector3.ZERO
		c.angular_velocity = Vector3.ZERO
	h.player.global_position = Vector3(9, 0.15, -7.5)
	await h.set_hour(18.6)
	var guard: Humanoid = Game.entity("npc_guard")
	guard.global_position = Vector3(140, 0.12, 140)
	h.world.camera.snap()
	await h.step(5)
	await _open("Dusk: firing into a parked car")
	h.aim_at(car.global_position + Vector3.UP * 0.8)
	h.press("fire")
	for i in 8 * 60:
		await h.step()
		if car.disabled():
			break
	h.release("fire")
	h.aim_at(null)
	h.player.global_position = Vector3(9, 0.15, -14.0)
	h.world.camera.target = car
	h.world.camera.zoom = 18.0
	h.world.camera.yaw = 225.0
	h.world.camera.snap()
	_caption("Wrecked: it catches fire")
	var ped: Humanoid = Game.entity("npc_ped_1")
	(ped.get_node("Brain") as NpcBrain).routine = []
	ped.global_position = car.global_position + Vector3(-1.0, -0.35, -4.5)
	while car.fire.time < CarFire.FUSE - 1.5:
		await h.step()
	h.shot("demo_car_burning")
	var blasts := []
	Events.exploded.connect(func(_v, _at, _c): blasts.append(1))
	while car.fire.time < CarFire.FUSE - 0.3:
		await h.step()
	_caption("The tank goes (slow motion)")
	Engine.time_scale = 0.3
	while blasts.is_empty() and car.fire.time < CarFire.FUSE + 3.0:
		await h.step()
	await h.step(3)
	h.shot("demo_explosion")
	await h.seconds(0.6)
	Engine.time_scale = 1.0
	_caption("The tank goes")
	h.check(not blasts.is_empty(), "the wreck exploded")
	await h.seconds(3.5)
	h.world.camera.target = h.player
	h.world.camera.yaw = 45.0
	h.world.camera.zoom = 22.0


func _reel_night() -> void:
	await _begin("night", "Rain and night", "A day-night clock and weather. F7 toggles rain.")
	await _fresh()
	await h.set_hour(21.8)
	h.player.global_position = Vector3(-10.0, LevelMicro.CURB, -7.0)
	h.world.camera.zoom = 16.0
	h.world.camera.snap()
	await h.step(5)
	await IntentKit.key(h, KEY_F7)
	await h.seconds(1.5)
	await _open("Night, F7: rain")
	await h.walk_to(Vector3(4.0, LevelMicro.CURB, -7.0), 12.0, 1.0)
	h.shot("demo_night_rain")
	await IntentKit.key(h, KEY_F7)
	_caption("Rain off: lit windows and street lamps")
	h.world.camera.zoom = 30.0
	await h.seconds(3.0)
	h.shot("demo_night")
	h.world.camera.zoom = 22.0


## A fresh neighborhood from the same seed, so one segment's chaos does not leak into the next.
func _fresh() -> void:
	await h.world.rebuild(h.world.world_seed)
	await h.step(10)
	h.world.hud._help_t = 0.0
	h.world.camera.target = h.player
	h.world.camera.snap()


func _reel_nyc() -> void:
	await _begin("nyc", "Manhattan", "The Flatiron district, built from NYC open data: buildings, streets, trees, lanes.")
	await _load_nyc()
	var start := h.player.global_position
	h.world.env.fog_enabled = false
	h.player.global_position = Vector3(-86, NycLevel.CURB, 185)
	h.world.camera.yaw = 180.0
	h.world.camera.zoom = 115.0
	await h.set_hour(10.5)
	h.world.camera.snap()
	await h.seconds(0.6)
	await _open("The Flatiron at Broadway, Fifth Avenue and 23rd Street")
	h.shot("demo_flatiron")
	await h.seconds(3.0)
	h.world.env.fog_enabled = true
	h.player.global_position = start
	h.world.camera.yaw = 45.0
	h.world.camera.zoom = 24.0
	h.world.camera.snap()
	_caption("Street level on Fifth Avenue")
	await h.seconds(1.5)
	h.shot("demo_nyc_street")
	await h.walk_to(start + Vector3(0, 0, -16.0), 14.0, 1.0)
	var car: Car = Game.entity("car_player")
	await h.walk_to(car.exit_position(), 15.0, 0.8)
	await h.tap("interact")
	_caption("Driving south on Fifth Avenue")
	h.world.camera.zoom = 34.0
	await h.drive_route([Vector3(-82.0, 0, 235.0), Vector3(-90.0, 0, 290.0)], 25.0, 6.0, 14.0)
	h.shot("demo_nyc_drive")
	h.release_all()
	await h.seconds(1.0)


## Rebuilds the world as Manhattan and waits for its navmesh (see test_nyc._boot).
func _load_nyc() -> void:
	h.world.level = "nyc"
	await h.world.rebuild(h.world.world_seed)
	await h.step(30)
	var map := h.world.get_world_3d().navigation_map
	var tiles := h.world.find_children("*", "NavigationRegion3D", true, false).map(func(r): return r.get_rid())
	for i in 600:
		if NavigationServer3D.map_get_closest_point_owner(map, h.player.global_position) in tiles:
			break
		await h.step(1)
	h.world.hud._help_t = 0.0


func _reel_metlife() -> void:
	await _begin("metlife", "Met Life tower", "Every tower is enterable, with its real floor count. Up the elevator to floor 40.")
	if h.world.level != "nyc":
		await _load_nyc()
	if h.player.vehicle:
		await h.tap("interact")
		await h.step(10)
	var nyc: NycInteriors = h.world.find_child("NycInteriors", true, false)
	var b := nyc.building("bin1016741")
	var door: Vector2 = NycLevel.data()["doors"]["bin1016741"]
	h.player.global_position = Vector3(door.x, NycLevel.CURB + 0.1, door.y)
	var frames := 0
	while not b.loaded and frames < 240:
		await h.step()
		frames += 1
	await h.step(5)
	var core: Dictionary = b.plan["core"]
	var path: Array = _nyc_walk._walk_in_points(b, core["elevator_front"])
	h.player.global_position = path[0]
	await h.step(5)
	await _open("Into the lobby")
	await _nyc_walk._walk(h, path)
	h.shot("demo_metlife_lobby")
	_caption("E rides up one floor at a time")
	var lift: Vector2 = InteriorGen.edge_mid(b.plan, core["elevator_front"], core["up"])
	var lift_at := b.to_global(Vector3(lift.x, 0, lift.y))
	for f in 40:
		await _nyc_walk._face(h, lift_at)
		await h.tap("interact")
		await h.step(4)
	_caption("Floor %d, about %.0f m up" % [b.floor_now, h.player.global_position.y])
	h.world.camera.zoom = 16.0
	await h.seconds(3.5)
	h.shot("demo_metlife_high")
	h.check_eq(b.floor_now, 40, "rode the Met Life elevator to floor 40")
