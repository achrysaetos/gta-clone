extends RefCounted
## Weapons are rows in Items.WEAPONS; each one's defining behavior is driven
## through the player's input actions.

const OPEN_ROAD := Vector3(6.0, 0.05, -1.0)
## The shop's side wall from point blank, where nobody walks between.
const WALL_SPOT := Vector3(-14.0, 0.15, -7.6)
const WALL_AIM := Vector3(-14.0, 1.4, -10.0)


func test_shot_costs_no_simulation_time(h: GameHarness) -> void:
	if not h.windowed() or h.shots_dir == "":
		h.note("windowed-only: run WINDOWED=1 tools/test.sh test_weapons --shots evidence/shots")
		return
	DirAccess.remove_absolute("%s/weapons_00_harness.png" % h.shots_dir)
	var sim := Game.sim_time
	var frames := Engine.get_physics_frames()
	var t0 := Time.get_ticks_msec()
	await h.shot("weapons_00_harness")
	h.check_eq(Game.sim_time, sim, "simulation time across a shot")
	h.check_eq(Engine.get_physics_frames(), frames, "physics frames across a shot")
	h.check(Time.get_ticks_msec() - t0 < 1000, "a shot returns within a second (%d ms)" % (Time.get_ticks_msec() - t0))
	WorkerThreadPool.wait_for_task_completion(h._saves[-1])
	h.check(FileAccess.file_exists("%s/weapons_00_harness.png" % h.shots_dir), "the shot is written")


## Stands a pedestrian, mindless so it neither flees nor wanders, `d` metres
## in front of the player on the open road, with the player facing it.
func _victim(h: GameHarness, id: String, d: float) -> Humanoid:
	var v: Humanoid = Game.entity(id)
	v.get_node("Brain").process_mode = Node.PROCESS_MODE_DISABLED
	v.move_dir = Vector3.ZERO
	h.player.global_position = OPEN_ROAD
	v.global_position = OPEN_ROAD + Vector3(0, 0, -d)
	await h.step(10)
	h.player.rotation.y = 0.0
	return v


## Amounts of each blow the player lands on target from now on.
func _blows_on(h: GameHarness, target: Humanoid) -> Array:
	var blows := []
	Events.damaged.connect(func(t, amount, s, _p): if t == target and s == h.player: blows.append(amount))
	return blows


func _select(h: GameHarness, slot: int) -> void:
	await h.tap("weapon_%d" % slot)
	await h.seconds(Humanoid.SWITCH_TIME)


func test_number_keys_and_cycle_select_carried_weapons(h: GameHarness) -> void:
	for id in ["smg", "bat", "shotgun"]:
		h.player.give_weapon(id)
	h.check_eq(h.player.weapons, ["fists", "bat", "pistol", "shotgun", "smg"] as Array[String], "carried in slot order")
	for slot in [1, 2, 3, 4, 5]:
		await h.tap("weapon_%d" % slot)
		h.check_eq(Items.weapon(h.player.weapon)["slot"], slot, "key %d selects slot %d" % [slot, slot])
	await h.tap("weapon_next")
	h.check_eq(h.player.weapon, "fists", "cycling past the last weapon wraps to fists")
	await h.tap("weapon_next")
	h.check_eq(h.player.weapon, "bat", "cycling steps to the next carried weapon")
	h.check(not h.player.armed, "a bat is not a gun")
	h.player.armed = false
	h.check_eq(h.player.weapons, ["fists", "bat"] as Array[String], "disarming takes the guns and keeps the bat")
	await h.tap("weapon_4")
	h.check_eq(h.player.weapon, "bat", "an empty slot's key changes nothing")


func test_shotgun_blast_is_eight_pellets_that_spread(h: GameHarness) -> void:
	h.player.give_weapon("shotgun")
	var w := Items.weapon("shotgun")
	var near := await _victim(h, "npc_ped_1", 1.5)
	var blows := _blows_on(h, near)
	await h.seconds(Humanoid.SWITCH_TIME)
	h.aim_at(near.global_position + Vector3.UP * 1.2)
	var shells := h.player.ammo
	await h.tap("fire")
	h.check_eq(h.player.ammo, shells - 1, "one shell per blast")
	h.check_eq(blows, [w["damage"] * 8], "all eight pellets of one blast land as one blow at 1.5 m")
	await h.shot("weapons_01_shotgun_point_blank")

	near.global_position = OPEN_ROAD + Vector3(6, 0, 6)
	var far := await _victim(h, "npc_ped_2", 8.0)
	var far_blows := _blows_on(h, far)
	h.aim_at(far.global_position + Vector3.UP * 1.2)
	await h.seconds(w["interval"])
	await h.tap("fire")
	var landed: float = far_blows[0] / w["damage"] if far_blows.size() == 1 else 0.0
	h.note("shotgun at 8 m: %.0f of 8 pellets hit" % landed)
	h.check(landed > 0 and landed < 8, "the pellets spread: some but not all of them hit at 8 m (%s)" % str(far_blows))


func test_pistol_fires_one_round_per_shot(h: GameHarness) -> void:
	var v := await _victim(h, "npc_ped_1", 1.5)
	var blows := _blows_on(h, v)
	h.aim_at(v.global_position + Vector3.UP * 1.2)
	await h.tap("fire")
	h.check_eq(blows, [Items.weapon("pistol")["damage"]], "a pistol shot is one round")


func test_smg_empties_rounds_far_faster_than_the_pistol_when_held(h: GameHarness) -> void:
	h.player.global_position = WALL_SPOT
	h.aim_at(WALL_AIM)
	await h.step(2)
	var pistol := h.player.ammo
	await h.hold("fire", 1.0)
	pistol -= h.player.ammo
	h.player.give_weapon("smg")
	await _select(h, 5)
	var smg := h.player.ammo
	await h.hold("fire", 1.0)
	smg -= h.player.ammo
	h.note("rounds in one held second: pistol %d, smg %d" % [pistol, smg])
	h.check(pistol >= 4 and pistol <= 7, "the pistol fires about six rounds a second (%d)" % pistol)
	h.check(smg >= 12, "the SMG keeps firing while fire is held, 12+ rounds a second (%d)" % smg)
	await h.shot("weapons_02_smg")


func test_bat_reaches_and_hits_harder_than_fists(h: GameHarness) -> void:
	var w_bat := Items.weapon("bat")
	var w_fists := Items.weapon("fists")
	var gap: float = (w_bat["reach"] + w_fists["reach"]) / 2.0
	var v := await _victim(h, "npc_ped_1", gap)
	var blows := _blows_on(h, v)
	h.player.armed = false
	await h.tap("melee")
	h.check(blows.is_empty(), "fists miss at %.2f m" % gap)
	h.player.give_weapon("bat")
	h.player.rotation.y = 0.0
	v.global_position = OPEN_ROAD + Vector3(0, 0, -gap)
	await h.seconds(w_fists["interval"])
	await h.tap("fire")
	h.check_eq(blows, [w_bat["damage"]], "the bat connects at %.2f m" % gap)
	h.check(w_bat["damage"] > w_fists["damage"], "a bat hits harder than a fist")
	await h.shot("weapons_03_bat")


func test_level_pickups_arm_the_player_and_top_up_ammo(h: GameHarness) -> void:
	var gun: Pickup = Game.entity("pickup_shotgun_1")
	var shells: Pickup = Game.entity("pickup_ammo_shotgun_1")
	h.player.global_position = gun.global_position + Vector3(-3.0, 0, 0)
	await h.step(5)
	h.check(await h.walk_to(gun.global_position, 5.0, 0.6), "walked to the shotgun")
	await h.tap("interact")
	h.check_eq(h.player.weapon, "shotgun", "taking a gun puts it in hand")
	h.check_eq([h.player.ammo, h.player.reserve], [Items.weapon("shotgun")["mag"], Items.weapon("shotgun")["spare"]], "it arrives loaded with spare shells")
	h.check(gun.taken, "the pickup is gone")
	await h.shot("weapons_04_pickup")
	h.check(await h.walk_to(shells.global_position, 5.0, 0.6), "walked to the shells")
	await h.tap("interact")
	h.check_eq(h.player.reserve, Items.weapon("shotgun")["spare"] + Items.def("ammo_shotgun")["rounds"], "shells top up the reserve")
	var bat: Pickup = Game.entity("pickup_bat_1")
	h.check_eq(bat.interact_options(h.player)[0]["label"], "Take Baseball Bat", "other weapons lie in the street")
	for id in ["pickup_bat_1", "pickup_ammo_pistol_1", "pickup_smg_1"]:
		h.player.global_position = Game.entity(id).global_position + Vector3(-2.0, 0, 0)
		await h.step(3)
		h.world.camera.snap()
		await h.step(2)
		await h.shot("weapons_05_" + id)
