class_name NpcBrain
extends Node
## Autonomous NPC mind: a state machine fed by perception. Roles differ only by
## data (ROLES), so new NPC kinds are new rows, not new branches.

## AWAY: a vendor whose business has closed for the night (Economy.HOURS).
## CONFRONT: closing in on someone to hit them (a brave witness, revenge, a mugging).
enum State { ROUTINE, REPORT, FLEE, COWER, RESPOND, PURSUE, SEARCH, DEAD, SURRENDER, DETAINED, TALK, FOLLOW, AWAY, CONFRONT }

const SIGHT_RANGE := 24.0
const FOV_DOT := -0.2
const NEAR_SENSE := 4.0
## One perception per Senses.SLICES physics frames (0.2 s at 60 Hz), each brain
## on its own phase so the whole crowd never perceives on the same frame.
const PERCEIVE_INTERVAL := 0.2
## Past this from the player an idle brain thinks every LOD_FRAMES frames.
const LOD_RANGE := 40.0
const LOD_FRAMES := 4
const ARREST_RANGE := 1.7
const ARREST_TIME := 1.2
const GRIEVANCE_WINDOW := 2.0
const HUNGER_PER_HOUR := 4.0
const HUNGRY := 65.0
const WAGE := 35
const FOOD := ["chips", "soda"]
## Hunger one snack takes away.
const EAT := 45.0
const SHELF_REACH := 1.4
const CHAT_RANGE := 2.5
const CHAT_COOLDOWN := 8.0
## How much of a grievance survives each retelling.
const RUMOR_DECAY := 0.5
const VIOLENT := ["discharge", "assault", "murder", "assault_officer", "arson", "brawl"]
## A wanted NPC gives up when an officer chasing it gets this close.
const SURRENDER_RANGE := 4.0
const DETAIN_TIME := 6.0
## Security shoots from this wanted level, or at a suspect it heard fire
## within the last SHOT_MEMORY seconds; below it, it arrests.
const LETHAL_STARS := 3
## Walking pace, below Humanoid's WALK top speed so the walk clip plays near
## its authored cadence (backlog 4.2c).
const WALK_SPEED := 1.4
const SHOT_MEMORY := 30.0
## A blast this close knocks the body about: the brain lets go of it for
## KNOCK_TIME. Anyone who heard it runs from the blast, not from whoever set
## it off, for BLAST_FEAR seconds.
const KNOCK_RANGE := CarFire.BLAST_RADIUS + 1.0
const KNOCK_TIME := 0.6
const BLAST_FEAR := 4.0

## reports: crime types this role phones in. flees: crime types that scare it.
## reports_on_own_faction: any crime against its own faction is reported.
## wanders: with no routine or schedule, it strolls the sidewalks while on foot.
## shoplifts: hungry with no money, it steals food from the shop.
## Armed roles: reaction is the delay from acquiring a target to the first shot;
## burst shots then a burst_rest pause. Two shots per burst cannot kill a
## full-health player, so a player who is hit always has time to answer.
const ROLES := {
	"shopkeeper": {"reports": ["theft", "vandalism", "trespass"] + VIOLENT, "flees": VIOLENT, "cower": true, "report_time": 2.5, "standing_hit": 60.0},
	"pedestrian": {"reports": VIOLENT, "flees": VIOLENT, "cower": false, "report_time": 3.0, "standing_hit": 30.0},
	"resident": {"reports": VIOLENT, "flees": VIOLENT, "cower": false, "report_time": 3.0, "standing_hit": 30.0, "shoplifts": true},
	"guard": {"reports": ["theft", "car_theft", "vandalism", "trespass"] + VIOLENT, "flees": [], "cower": false, "report_time": 0.0, "standing_hit": 20.0,
		"reaction": 0.9, "burst": 2, "burst_rest": 1.0},
	"driver": {"reports": ["car_theft"] + VIOLENT, "flees": ["car_theft"] + VIOLENT, "cower": false, "report_time": 2.0, "standing_hit": 40.0, "wanders": true},
	## Job givers (Jobs.ROWS). The fence and his crew call nobody short of murder.
	"fence": {"reports": ["murder"], "flees": VIOLENT, "cower": false, "report_time": 3.0, "standing_hit": 20.0},
	"crew": {"reports": ["murder"], "flees": VIOLENT, "cower": false, "report_time": 3.0, "standing_hit": 20.0},
	"landlord": {"reports": VIOLENT, "flees": VIOLENT, "cower": false, "report_time": 3.0, "standing_hit": 30.0},
}

const LINES := {
	"report": ["Security! Someone's stealing!", "I'm calling it in!", "Help! Thief!"],
	"flee": ["Run!", "He's got a gun!", "Oh God!"],
	"pursue": ["Stop right there!", "Security! Freeze!", "Don't move!"],
	"arrest": ["You're coming with me."],
	"lost": ["Lost him.", "Where'd he go?"],
	"trespass": ["Get out of my store!", "You're not welcome here!"],
	"refuse": ["I'm not serving you."],
	"gossip": ["Did you hear what happened?", "You won't believe what I saw.", "Watch out for that one."],
	"confront": ["Leave them alone!", "Hey! Back off!", "Not on my street!"],
	"revenge": ["You killed them!", "This is for my family!"],
	"mug": ["Give me your wallet!", "Cash. Now."],
}

var body: Humanoid
var role := "pedestrian"
var routine: Array = []
## Daily schedule rows {at, do, place}; when set, it replaces `routine`.
var schedule: Array = []
var places := {}
var crossings: Array = []
var stroll_points: Array = []
var state := State.ROUTINE
var memory: Array = []
## Personal regard for actors (by id), used by individual-minded factions.
var opinions := {}
## Life.TRAITS names, assigned by Life from the seed.
var traits: Array = []
## Needs beyond hunger, 0..100: sleep debt and loneliness.
var sleep := 0.0
var lonely := 0.0
## Mood contributors from events: {why, amount, until (sim time)}.
var mood_rows: Array = []
## Until this sim time, work and leisure rows become home (a death in the family).
var mourning_until := -INF
## The killer of family this NPC means to hurt on sight.
var vendetta := ""
## A storyteller errand that overrides the schedule: {do, until, ...}. Not saved.
var story := {}

var _cfg: Dictionary
var _agent: NavigationAgent3D
var _routine_i := 0
var _wait := 0.0
var _state_time := 0.0
## Perceptions run by every brain so far; tests read it per frame.
static var perceptions := 0
var _phase := 0
var _lod_dt := 0.0
var _threat: Node = null
var _threat_pos := Vector3.ZERO
var _pending_crimes: Array = []
var _arrest_t := 0.0
var _fire_wait := 0.0
var _burst_left := 0
var _trespass_t := 0.0
var _rng := RandomNumberGenerator.new()
var _grievances := {}
## Security: the suspect id of the case this officer is working.
var _case := ""
## Security: actor id -> sim time this officer last heard them fire.
var _heard_fire := {}
var _knocked_until := -INF
var _blast_until := -INF


func setup(p_role: String, p_routine: Array, seed_value: int, p_schedule: Array = [], p_places := {}, p_stroll: Array = [], p_crossings: Array = []) -> void:
	crossings = p_crossings
	role = p_role
	routine = p_routine
	schedule = p_schedule
	places = p_places
	stroll_points = p_stroll
	_cfg = ROLES[role]
	_rng.seed = seed_value
	if _cfg.get("wanders", false) and stroll_points.is_empty():
		var level := LevelMicro.data()
		stroll_points = level["stroll"]
		crossings = level["crossings"]


func _ready() -> void:
	body = get_parent()
	# Spawn order within this world, so a rebuilt world gets the same phases.
	_phase = get_tree().get_nodes_in_group("npc").size() % Senses.SLICES
	_agent = NavigationAgent3D.new()
	_agent.path_desired_distance = 0.3
	_agent.target_desired_distance = 0.7
	_agent.radius = 0.35
	# Re-path once pushed off the path (a detour around a car), not after 5 m.
	_agent.path_max_distance = 1.0
	body.add_child.call_deferred(_agent)
	if role == "guard":
		add_to_group("security")
	body.died_signal.connect(func(): _enter(State.DEAD))
	Events.crime_committed.connect(_on_crime)
	Events.noise.connect(_on_noise)
	Game.world.law.arrested.connect(_on_arrested)


func _enter(s: State) -> void:
	state = s
	_state_time = 0.0
	_arrest_t = 0.0
	body.aiming = false
	body.restrained = s == State.DETAINED
	if s != State.TALK:
		_partner = null
	_hits_left = -1
	if s != State.ROUTINE:
		body.sitting = false
	match s:
		State.FLEE:
			body.gait = Humanoid.Gait.SPRINT
			_say("flee")
		State.REPORT:
			body.move_dir = Vector3.ZERO
			_say("report")
		State.PURSUE, State.RESPOND:
			body.gait = Humanoid.Gait.RUN
		State.CONFRONT:
			body.gait = Humanoid.Gait.SPRINT
		State.SEARCH:
			body.gait = Humanoid.Gait.WALK
		State.ROUTINE:
			body.gait = Humanoid.Gait.WALK
		State.DEAD, State.SURRENDER, State.DETAINED, State.TALK:
			body.move_dir = Vector3.ZERO


func _physics_process(delta: float) -> void:
	_state_time += delta
	if state == State.DEAD:
		return
	if _riding:
		_tick_ride()
		return
	if body.inside:
		_tick_inside()
		return
	if Game.sim_time < _knocked_until:
		body.move_dir = Vector3.ZERO
		return
	if (Engine.get_physics_frames() + _phase) % Senses.SLICES == 0:
		perceptions += 1
		_perceive()
	if state == State.ROUTINE and story.is_empty() and Game.player \
			and body.global_position.distance_squared_to(Game.player.global_position) > LOD_RANGE * LOD_RANGE:
		_lod_dt += delta
		if (Engine.get_physics_frames() + _phase) % LOD_FRAMES == 0:
			_tick_routine(_lod_dt)
			_lod_dt = 0.0
		return
	_lod_dt = 0.0
	match state:
		State.ROUTINE: _tick_routine(delta)
		State.REPORT: _tick_report()
		State.FLEE: _tick_flee()
		State.COWER: _tick_cower()
		State.RESPOND: _tick_respond()
		State.PURSUE: _tick_pursue(delta)
		State.SEARCH: _tick_search()
		State.SURRENDER: _tick_surrender()
		State.DETAINED: _tick_detained()
		State.TALK: _tick_talk()
		State.FOLLOW: _tick_follow()
		State.CONFRONT: _tick_confront()


# --- Perception -------------------------------------------------------------

func can_see(target_pos: Vector3, ignore: Array[RID] = []) -> bool:
	if body.dead:
		return false
	var eye := body.eye_position()
	var to := target_pos - eye
	var d := to.length()
	if d > SIGHT_RANGE:
		return false
	if d > NEAR_SENSE and body.forward().dot(Vector3(to.x, 0, to.z).normalized()) < FOV_DOT:
		return false
	var q := PhysicsRayQueryParameters3D.create(eye, target_pos, Layers.SIGHT_MASK, [body.get_rid()] + ignore)
	return body.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func can_see_actor(actor: Node3D) -> bool:
	if actor is Humanoid and actor.inside:
		return false
	if actor is Humanoid and actor.vehicle:
		var ignore: Array[RID] = [actor.vehicle.get_rid()]
		return can_see(actor.vehicle.global_position + Vector3.UP * 1.0, ignore)
	return can_see(actor.global_position + Vector3.UP * 1.0)


func _on_crime(crime: Dictionary) -> void:
	if state == State.DEAD or body.inside or crime["actor"] == body:
		return
	var actor: Node3D = crime["actor"]
	if not can_see_actor(actor) and not can_see(crime["position"] + Vector3.UP * 0.5):
		return
	remember("saw_" + crime["type"], crime["actor_id"], crime["position"], crime["severity"])
	Events.crime_witnessed.emit(body, crime)
	var against_us: bool = crime["victim_faction"] == body.faction and body.faction != ""
	if against_us or crime["type"] in VIOLENT:
		_hold_against(crime["actor_id"], _grievance(crime))
	if state in [State.SURRENDER, State.DETAINED]:
		return
	if role == "guard" or Game.sim_time >= _blast_until:
		_threat = actor
		_threat_pos = actor.global_position
	if role == "guard":
		Events.crime_reported.emit(body, crime)
		if state not in [State.PURSUE]:
			_case = crime["actor_id"]
			_enter(State.PURSUE)
			_say("pursue")
		return
	var reports_all: bool = trait_value("reports_all", false)
	var reports: bool = crime["type"] in _cfg["reports"] or against_us or reports_all
	if reports and not reports_all and _life() and _life().strength(body.persist_id, crime["actor_id"]) >= Life.LOYAL_AT:
		reports = false
	if reports:
		_pending_crimes.append(crime)
	if crime["type"] in VIOLENT and trait_value("confronts", false) and body.global_position.distance_to(actor.global_position) < CONFRONT_FROM:
		_enter(State.CONFRONT)
		_say("confront")
	elif crime["type"] in _cfg["flees"] or trait_value("flees_all", false):
		_enter(State.COWER if _cfg["cower"] else State.FLEE)
	elif reports and state != State.REPORT:
		_enter(State.REPORT)


## How much more to hold against the actor for this crime. One incident (a
## shot that wounds and then kills) raises several crimes within moments; the
## witness holds the worst of them, not their sum.
func _grievance(crime: Dictionary) -> float:
	var amount: float = _cfg["standing_hit"] * crime["severity"]
	var g: Dictionary = _grievances.get(crime["actor_id"], {"time": -INF, "held": 0.0})
	var held_before: float = g["held"] if crime["time"] - g["time"] <= GRIEVANCE_WINDOW else 0.0
	var held := maxf(held_before, amount)
	_grievances[crime["actor_id"]] = {"time": crime["time"], "held": held}
	return held - held_before


func _on_noise(at: Vector3, radius: float, kind: String, source: Node) -> void:
	if state == State.DEAD or body.inside or source == body or body.global_position.distance_to(at) > radius:
		return
	if role == "guard" and kind == "gunshot" and source is Humanoid:
		_heard_fire[source.persist_id] = Game.sim_time
	if kind == "explosion":
		if body.global_position.distance_to(at) < KNOCK_RANGE:
			_knocked_until = Game.sim_time + KNOCK_TIME
		if role != "guard" and body.vehicle == null and state not in [State.SURRENDER, State.DETAINED]:
			_threat = null
			_threat_pos = at
			_blast_until = Game.sim_time + BLAST_FEAR
			_enter(State.COWER if _cfg["cower"] else State.FLEE)
			return
	if kind in ["gunshot", "fire"] and role != "guard" and state in [State.ROUTINE, State.REPORT, State.TALK, State.FOLLOW]:
		_threat = source
		_threat_pos = at
		_enter(State.COWER if _cfg["cower"] else State.FLEE)
	elif role == "guard" and state == State.ROUTINE:
		_threat_pos = at
		_enter(State.SEARCH)


## Continuous perception: hostile actors in view, and the wanted suspect.
func _perceive() -> void:
	if role == "guard":
		_look_for_suspects()
		return
	var law: Law = Game.world.law
	if law.has_case(body.persist_id) and state not in [State.SURRENDER, State.DETAINED] and _officer_closing_in():
		_enter(State.SURRENDER)
		return
	if vendetta != "" and state == State.ROUTINE:
		_look_for_killer()
	var player: Humanoid = Game.player
	if player == null or player.dead:
		return
	if role in ["resident", "pedestrian"] and state == State.ROUTINE:
		_maybe_chat()
	var hostile := hostile_to(player.persist_id)
	if hostile and role == "shopkeeper" and not _in_home(player):
		for door in get_tree().get_nodes_in_group("door"):
			if door.owner_faction == body.faction:
				door.lock_against(player)
	if not hostile or not can_see_actor(player):
		_trespass_t = 0.0
		return
	var d := body.global_position.distance_to(player.global_position)
	if role == "pedestrian" and d < 8.0 and state == State.ROUTINE:
		_threat = player
		_threat_pos = player.global_position
		_enter(State.FLEE)
	elif role == "shopkeeper" and state == State.ROUTINE and _in_home(player):
		_trespass_t += PERCEIVE_INTERVAL
		if _trespass_t > 0.3 and _trespass_t < 0.5:
			_say("trespass")
		if _trespass_t > 5.0:
			_trespass_t = 0.0
			Game.world.law.commit(player, "trespass", player.global_position, body.faction)


## Security: reports every suspect in view to the law and chases one, keeping
## the current case while it stays in view.
func _look_for_suspects() -> void:
	var law: Law = Game.world.law
	var seen := ""
	for id in law.suspects():
		var s := Game.entity(id) as Humanoid
		# A suspect in other clothes than the report described passes, unless
		# this officer has kept them in sight.
		if s and not s.dead and not s.inside and can_see_actor(s) and (law.recognizes(id, s) or state == State.PURSUE and id == _case):
			law.suspect_seen(id, s.global_position, s)
			if seen == "" or id == _case:
				seen = id
	if seen == "" or state == State.PURSUE and law.has_case(_case) and seen != _case:
		return
	_case = seen
	_threat = Game.entity(seen)
	if state != State.PURSUE:
		_enter(State.PURSUE)
		_say("pursue")


## True when an officer chasing this NPC is close and in view.
func _officer_closing_in() -> bool:
	for g in get_tree().get_nodes_in_group("security"):
		var officer: Humanoid = g.body
		if g._case == body.persist_id and g.state == State.PURSUE and not officer.dead \
				and officer.global_position.distance_to(body.global_position) < SURRENDER_RANGE and can_see_actor(officer):
			return true
	return false


func _in_home(actor: Node3D) -> bool:
	var home = body.get_meta("home", null)
	return home != null and (home as AABB).has_point(actor.global_position + Vector3.UP * 0.5)


## True while this NPC is acting against or around the player in a way the
## player needs to see (chasing, responding, searching).
func engaged() -> bool:
	return state in [State.PURSUE, State.RESPOND, State.SEARCH]


## Organizations hold grudges collectively; individuals hold their own.
func _hold_against(actor_id: String, amount: float) -> void:
	if body.faction in Factions.INDIVIDUAL:
		opinions[actor_id] = clampf(opinions.get(actor_id, 0.0) - amount, -100.0, 100.0)
	else:
		Game.world.factions.adjust(body.faction, actor_id, -amount)


func hostile_to(actor_id: String) -> bool:
	return opinions.get(actor_id, 0.0) <= Factions.HOSTILE or Game.world.factions.is_hostile(body.faction, actor_id)


var _chat_cooldown := 0.0


## Idle neighbors pass on what they know about people: each retelling carries
## half the grievance, so a crime's reputation spreads and fades with distance.
func _maybe_chat() -> void:
	_chat_cooldown -= PERCEIVE_INTERVAL
	# Someone on the way to meet a friend does not stop to chat.
	if _chat_cooldown > 0.0 or memory.is_empty() and lonely < LONELY / 2.0 or not _meet.is_empty():
		return
	var reach: float = CHAT_RANGE * trait_value("chat_range", 1.0)
	for other in Crowd.near(get_tree(), body.global_position, reach):
		if other == body or not other.is_in_group("npc") or other.dead or other.inside or other.faction != body.faction:
			continue
		if other.global_position.distance_to(body.global_position) > reach:
			continue
		var them: NpcBrain = other.get_node("Brain")
		if them.state != State.ROUTINE or not them._meet.is_empty() or not memory.is_empty() and memory.all(func(m): return them.knows(m)):
			continue
		var told := false
		for m in memory:
			if them.hear(m, self):
				told = true
		_chat_cooldown = CHAT_COOLDOWN * trait_value("chat_cooldown", 1.0)
		lonely = maxf(lonely - CHAT_COMPANY, 0.0)
		them.lonely = maxf(them.lonely - CHAT_COMPANY, 0.0)
		if told:
			_say("gossip")
		return


## Learns of an incident from someone else. Returns false if already known.
func hear(m: Dictionary, teller: NpcBrain) -> bool:
	var base: String = m["kind"].trim_prefix("saw_").trim_prefix("heard_")
	if knows(m):
		return false
	var strength: float = m.get("strength", 1.0) * teller.trait_value("rumor_keep", RUMOR_DECAY)
	if strength < 0.2:
		return false
	memory.append({"kind": "heard_" + base, "subject": m["subject"], "pos": m["pos"], "time": snappedf(Game.sim_time, 0.1),
		"strength": strength, "severity": m.get("severity", 1.0), "from": teller.body.persist_id})
	if base in VIOLENT or base in ["theft", "looting"]:
		_hold_against(m["subject"], _cfg["standing_hit"] * m.get("severity", 1.0) * strength)
	return true


## Already knows of this incident, first or second hand.
func knows(m: Dictionary) -> bool:
	var base: String = m["kind"].trim_prefix("saw_").trim_prefix("heard_")
	return memory.any(func(x): return x["subject"] == m["subject"] and x["kind"].ends_with(base))


func remember(kind: String, subject: String, at: Vector3, severity := 1.0) -> void:
	memory.append({"kind": kind, "subject": subject, "pos": SaveSystem.arr(at), "time": snappedf(Game.sim_time, 0.1), "severity": severity})
	if memory.size() > 32:
		memory.pop_front()


func remembers(kind: String, subject: String) -> bool:
	return memory.any(func(m): return m["kind"] == kind and m["subject"] == subject)


# --- States -----------------------------------------------------------------

var _sched_row := -1
## The indoor place this NPC is in while body.inside.
var _inside_place := ""
var _strolling_instead := false
## The food place hunger sent this resident to outside its schedule.
var _errand := ""
## The food place this meal row goes to, picked when the row starts.
var _meal := ""
var _bought := false
var _dwell := 0.0
var _stroll_target := Vector3.ZERO
## Food a broke, hungry NPC is about to steal.
var _loot: Pickup = null


## Places the resident where its schedule says it is right now: at spawn and
## after a clock jump. Indoor rows put it inside at the door.
func settle_into_schedule() -> void:
	if schedule.is_empty() or state == State.DEAD:
		return
	_sched_row = Population.current(schedule, Game.world.hour())
	var row := _entry()
	var place: Dictionary = places.get(row["place"], {})
	if place.has("pos"):
		body.global_position = place["pos"]
		body.velocity = Vector3.ZERO
	body.set_inside(place.get("inside", false))
	_inside_place = row["place"] if body.inside else ""
	_enter(State.ROUTINE)


## Leaves the building once the schedule wants the NPC anywhere else.
func _tick_inside() -> void:
	if body.is_in_group("vendor") and Economy.HOURS.has(body.faction):
		_tick_away()
		return
	if schedule.is_empty():
		return
	_get_hungry(get_physics_process_delta_time())
	_tick_needs(get_physics_process_delta_time())
	if _entry().get("place", "") != _inside_place:
		if _inside_place.begins_with("work_"):
			body.money += WAGE
		body.set_inside(false)
		_inside_place = ""
		_enter(State.ROUTINE)


## Closing time: shut and lock the business's door and go home.
func _close_up() -> void:
	var door := Game.entity(Economy.HOURS[body.faction]["door"]) as Door
	if door:
		door.set_open(false)
		door.locked = true
	body.set_inside(true)
	_enter(State.AWAY)


## Home for the night; back behind the counter, door unlocked, at opening.
func _tick_away() -> void:
	if not Game.world.economy.is_open(body.faction):
		if state != State.AWAY:
			_enter(State.AWAY)
		return
	var door := Game.entity(Economy.HOURS[body.faction]["door"]) as Door
	if door:
		door.locked = false
	body.set_inside(false)
	if not routine.is_empty():
		body.global_position = routine[0]["pos"]
	_routine_i = 0
	_enter(State.ROUTINE)


func _get_hungry(delta: float) -> void:
	body.hunger = minf(body.hunger + HUNGER_PER_HOUR * delta / World.DAY_SECONDS * 24.0, 100.0)


## The vendor of a food place (its faction is named after the place), if at
## work and willing to serve this body.
func _open_vendor(place: String) -> Humanoid:
	for v in get_tree().get_nodes_in_group("vendor"):
		if v.faction == place and not v.dead and v.get_node("Brain").state == State.ROUTINE and not Game.world.factions.is_hostile(v.faction, body.persist_id):
			return v
	return null


## Walking detour over the straight line, for estimating arrival times.
const DETOUR := 1.4
## Time spent at a food place: walk in, buy, eat (see the "shop" row).
const MEAL_TIME := 6.0


## The nearest food place this body can walk to and eat at within `seconds`;
## with `open_only`, only places whose vendor would serve it. "" if none.
func _meal_place(seconds: float, open_only: bool) -> String:
	var best := ""
	var best_d := INF
	for id in places:
		if not places[id].get("food", false) or open_only and _open_vendor(id) == null:
			continue
		var d: float = body.global_position.distance_to(places[id]["pos"])
		if d < best_d:
			best_d = d
			best = id
	if best_d * DETOUR / WALK_SPEED + MEAL_TIME > seconds:
		return ""
	return best


## Seconds left in the schedule row in force.
func _row_left(row: int) -> float:
	var next: Dictionary = schedule[(row + 1) % schedule.size()]
	return fposmod(next["at"] - Game.world.hour(), 24.0) / 24.0 * World.DAY_SECONDS


func _food_price() -> int:
	return FOOD.map(func(id): return Items.def(id)["price"]).min()


## Buys and eats the cheapest food sold at `place`, if open and affordable.
func _buy_food(place: String) -> bool:
	var v := _open_vendor(place)
	var price := _food_price()
	if v == null or body.money < price:
		return false
	body.money -= price
	Game.world.economy.deposit(v.faction, price)
	_eat()
	Sfx.play("cash", body.global_position, -8.0)
	return true


func _eat() -> void:
	body.hunger = maxf(body.hunger - EAT, 0.0)


## The nearest food still on the shop's shelves.
func _food_on_shelf() -> Pickup:
	var best: Pickup = null
	for n in get_tree().get_nodes_in_group("interactable"):
		if n is Pickup and not n.taken and n.owner_faction != "" and n.item_id in FOOD \
				and (best == null or n.global_position.distance_to(body.global_position) < best.global_position.distance_to(body.global_position)):
			best = n
	return best


## Walks to the food and pockets it (a theft anyone watching may report),
## then eats it on the spot.
func _tick_shoplift() -> void:
	if _loot.taken:
		_loot = null
		return
	var shelf := _loot.global_position
	shelf.y = body.global_position.y
	if body.global_position.distance_to(shelf) > SHELF_REACH:
		_go_to(shelf, Humanoid.Gait.WALK)
		return
	body.move_dir = Vector3.ZERO
	Verbs.perform(body, "steal", _loot)
	var food: String = _loot.item_id
	_loot = null
	if food in body.inventory:
		body.inventory.erase(food)
		_eat()


func _tick_schedule(delta: float) -> void:
	_get_hungry(delta)
	_tick_needs(delta)
	var row := Population.current(schedule, Game.world.hour())
	var entry := _entry()
	var entry_key: String = entry["do"] + entry.get("place", "")
	if row != _sched_row or entry_key != _entry_key:
		_sched_row = row
		_entry_key = entry_key
		_dwell = 0.0
		_stroll_target = Vector3.ZERO
		_strolling_instead = false
		_bought = false
		_meal = ""
		body.sitting = false
	if not story.is_empty():
		_tick_story(delta)
		return
	if entry["do"] == "shop" and _meal == "" and not _strolling_instead:
		_meal = _meal_place(_row_left(row), false)
		if _meal == "":
			_go_stroll_instead(entry)
	var can_eat: bool = body.money >= _food_price() or _cfg.get("shoplifts", false)
	if _errand == "" and body.hunger > HUNGRY and entry["do"] in ["stroll", "sit"] and can_eat:
		_errand = _meal_place(INF, true)
		if _errand != "":
			body.sitting = false
	if _errand != "":
		entry = {"do": "shop", "place": _errand}
	elif entry["do"] == "shop" and _meal != "":
		entry = {"do": "shop", "place": _meal}
	if _loot:
		_tick_shoplift()
		return
	if entry["do"] == "stroll" or _strolling_instead:
		if _stroll_target == Vector3.ZERO or _go_to(_stroll_target, Humanoid.Gait.WALK):
			_stroll_target = stroll_points[_rng.randi() % stroll_points.size()]
		return
	var place: Dictionary = places[entry["place"]]
	if body.sitting:
		return
	if not _go_to(place["pos"], Humanoid.Gait.WALK) and not _at_door(place):
		return
	match entry["do"]:
		"home", "work":
			body.set_inside(true)
			_inside_place = entry["place"]
		"sit":
			var taken := _seats_taken(place)
			if taken >= place.get("seats", 1):
				_go_stroll_instead(entry)
				return
			body.sitting = true
			if place.has("seat"):
				body.global_position = place["seat"] + place["axis"] * (0.45 if taken == 0 else -0.45)
			if place.has("face"):
				body.rotation.y = atan2(-(place["face"].x - body.global_position.x), -(place["face"].z - body.global_position.z))
		"shop":
			_dwell += delta
			if _dwell > 2.0 and not _bought:
				_bought = true
				var greedy: bool = trait_value("steals_fed", false)
				if greedy or not _buy_food(entry["place"]):
					if _cfg.get("shoplifts", false) and body.hunger > HUNGRY and (body.money < _food_price() or greedy):
						_loot = _food_on_shelf()
					elif greedy:
						_buy_food(entry["place"])
			if _dwell > 6.0:
				_dwell = 0.0
				if _errand != "":
					_errand = ""
				else:
					_go_stroll_instead(entry)


## Close enough to an indoor place's door to step in: the stoop and jambs can
## hold a walker short of the exact door point.
const DOOR_REACH := 1.3


func _at_door(place: Dictionary) -> bool:
	var to: Vector3 = place["pos"] - body.global_position
	return place.get("inside", false) and Vector2(to.x, to.z).length() < DOOR_REACH


func _seats_taken(place: Dictionary) -> int:
	var n := 0
	for other in get_tree().get_nodes_in_group("npc"):
		if other != body and other.sitting and other.global_position.distance_to(place.get("seat", place["pos"])) < 1.5:
			n += 1
	return n


## A full bench: stroll for the rest of this slot. Transient, so the
## schedule (regenerated from the seed on load) never drifts.
func _go_stroll_instead(_entry: Dictionary) -> void:
	_strolling_instead = true
	_stroll_target = Vector3.ZERO


func _tick_routine(delta: float) -> void:
	if body.is_in_group("vendor") and not Game.world.economy.is_open(body.faction):
		_close_up()
		return
	if not schedule.is_empty():
		_tick_schedule(delta)
		return
	if body.vehicle:
		return
	if routine.is_empty():
		if _cfg.get("wanders", false):
			if _stroll_target == Vector3.ZERO or _go_to(_stroll_target, Humanoid.Gait.WALK):
				_stroll_target = stroll_points[_rng.randi() % stroll_points.size()]
		else:
			body.move_dir = Vector3.ZERO
		return
	var step: Dictionary = routine[_routine_i]
	var target: Vector3 = step["pos"]
	if _wait > 0.0:
		_wait -= delta
		body.move_dir = Vector3.ZERO
		if step.has("face"):
			_face(step["face"])
		if _wait <= 0.0:
			_routine_i = (_routine_i + 1) % routine.size()
		return
	if _go_to(target, Humanoid.Gait.WALK):
		_wait = _rng.randf_range(step.get("wait_min", 0.0), step.get("wait_max", 0.5))
		if _wait <= 0.0:
			_routine_i = (_routine_i + 1) % routine.size()


func _tick_report() -> void:
	body.move_dir = Vector3.ZERO
	if _threat:
		_face(_threat.global_position)
	if _state_time >= _cfg["report_time"]:
		for crime in _pending_crimes:
			Events.crime_reported.emit(body, crime)
		_pending_crimes.clear()
		_enter(State.ROUTINE)


func _tick_flee() -> void:
	if _threat and is_instance_valid(_threat) and can_see_actor(_threat):
		_threat_pos = _threat.global_position
	var away := body.global_position - _threat_pos
	away.y = 0
	if away.length() < 0.1:
		away = Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1))
	_go_to(body.global_position + away.normalized() * 6.0, Humanoid.Gait.SPRINT)
	if _state_time > 3.0 and not _pending_crimes.is_empty():
		_enter(State.REPORT)
	elif _state_time > 7.0:
		_enter(State.ROUTINE)


func _tick_cower() -> void:
	body.move_dir = Vector3.ZERO
	body.rig.flinch()
	if _state_time > 3.0 and not _pending_crimes.is_empty():
		_enter(State.REPORT)
	elif _state_time > 8.0:
		_enter(State.ROUTINE)


## Security only: called by Law when a crime by `suspect_id` is reported.
func dispatch(pos: Vector3, suspect_id: String) -> void:
	if state in [State.DEAD, State.PURSUE]:
		return
	_case = suspect_id
	_threat_pos = pos
	_enter(State.RESPOND)


## For a controller handing the body back in danger (a driver bailing out).
func flee_from(pos: Vector3) -> void:
	if state == State.DEAD:
		return
	_threat = null
	_threat_pos = pos
	_enter(State.FLEE)


## Security only: called by Law when a case closes.
func stand_down(suspect_id: String) -> void:
	if suspect_id == _case and state in [State.PURSUE, State.RESPOND, State.SEARCH]:
		_say("lost")
		_enter(State.ROUTINE)


func _tick_respond() -> void:
	if Game.world.law.has_case(_case):
		_threat_pos = Game.world.law.last_known(_case)
	if _go_to(_threat_pos, Humanoid.Gait.RUN):
		_enter(State.SEARCH)


func _tick_pursue(delta: float) -> void:
	var law: Law = Game.world.law
	var suspect: Humanoid = Game.entity(_case) if law.has_case(_case) else _threat
	if suspect == null or suspect.dead:
		_enter(State.ROUTINE)
		return
	var visible := can_see_actor(suspect)
	var last_known := law.last_known(_case) if law.has_case(_case) else _threat_pos
	var target_pos: Vector3 = (suspect.vehicle.global_position if suspect.vehicle else suspect.global_position) if visible else last_known
	var d := body.global_position.distance_to(target_pos)
	var stars := law.stars(_case)
	var lethal: bool = stars >= LETHAL_STARS or Game.sim_time - _heard_fire.get(_case, -INF) < SHOT_MEMORY
	if not visible:
		body.aiming = false
		if _go_to(target_pos, Humanoid.Gait.RUN):
			_enter(State.SEARCH)
		return
	if lethal and body.armed and d < 18.0:
		if not body.aiming:
			_fire_wait = _cfg["reaction"]
			_burst_left = _cfg["burst"]
		body.aim_point = target_pos + Vector3.UP * 1.0
		body.aiming = true
		body.move_dir = Vector3.ZERO if d < 9.0 else (target_pos - body.global_position).normalized() * 0.6
		_fire_wait -= delta
		if _fire_wait <= 0.0 and body.can_fire():
			body.fire_at(body.aim_point)
			_burst_left -= 1
			if _burst_left <= 0:
				_burst_left = _cfg["burst"]
				_fire_wait = _cfg["burst_rest"]
		return
	body.aiming = false
	# A driver can be pulled from a car that has stopped; a moving one escapes.
	var reach := ARREST_RANGE + (1.6 if suspect.vehicle else 0.0)
	var held: bool = suspect.vehicle == null or suspect.vehicle.speed() < 1.5
	if d > reach or not held:
		_arrest_t = 0.0
		_go_to(target_pos, Humanoid.Gait.SPRINT if stars >= 2 else Humanoid.Gait.RUN)
		return
	body.move_dir = Vector3.ZERO
	_face(target_pos)
	_arrest_t += delta
	if _arrest_t >= ARREST_TIME:
		_say("arrest")
		_enter(State.ROUTINE)
		law.arrest(suspect, body)


func _tick_surrender() -> void:
	body.move_dir = Vector3.ZERO
	if not Game.world.law.has_case(body.persist_id):
		_enter(State.ROUTINE)


func _on_arrested(suspect: Humanoid, _officer: Humanoid) -> void:
	if suspect == body and state != State.DEAD:
		_enter(State.DETAINED)


## Held in cuffs for a while, then let go.
func _tick_detained() -> void:
	body.move_dir = Vector3.ZERO
	if _state_time > DETAIN_TIME:
		_enter(State.ROUTINE)


func _tick_search() -> void:
	if _state_time > 14.0:
		_enter(State.ROUTINE)
		return
	var offset := Vector3(sin(_state_time * 0.7) * 5.0, 0, cos(_state_time * 0.5) * 5.0)
	_go_to(_threat_pos + offset, Humanoid.Gait.WALK)


# --- Conversation -------------------------------------------------------------

## Reach for opening a conversation, and how far the partner may drift before
## it ends.
const TALK_RANGE := 3.0
const TALK_LEAVE := 5.0
const TALKS_KEPT := 8
const FOLLOW_GAP := 2.2
## A follower boards the car of the one it follows from this close.
const BOARD_RANGE := 4.0
var _riding: Car = null

## Gists of past conversations, oldest first: [{gist, time}].
var talks: Array = []
## What the player told this NPC to call them ("" until they say).
var player_name := ""
var _partner: Humanoid = null
var _following: Humanoid = null


func can_talk() -> bool:
	return state in [State.ROUTINE, State.REPORT, State.FOLLOW] and not body.inside and body.vehicle == null


## Stops whatever the NPC was doing and turns to `partner`. Crimes it was
## about to report stay held until the conversation ends.
func begin_talk(partner: Humanoid) -> bool:
	if not can_talk():
		return false
	_enter(State.TALK)
	_partner = partner
	return true


func end_talk() -> void:
	if state != State.TALK:
		return
	if not _pending_crimes.is_empty():
		_enter(State.REPORT)
	elif _following:
		_enter(State.FOLLOW)
	else:
		_enter(State.ROUTINE)


func talking_to(actor: Node) -> bool:
	return state == State.TALK and _partner == actor


func _tick_talk() -> void:
	body.move_dir = Vector3.ZERO
	if _partner == null or _partner.dead or _partner.global_position.distance_to(body.global_position) > TALK_LEAVE:
		end_talk()
		return
	_face(_partner.global_position)


func remember_talk(gist: String) -> void:
	talks.append({"gist": gist, "time": snappedf(Game.sim_time, 0.1)})
	if talks.size() > TALKS_KEPT:
		talks.pop_front()


## Crimes this NPC saw and has not reported yet.
func held_crimes() -> Array:
	return _pending_crimes


## Reports held crimes now: all of them, or those of one type.
func report_held(type := "") -> void:
	for crime in _pending_crimes.duplicate():
		if type == "" or crime["type"] == type:
			Events.crime_reported.emit(body, crime)
			_pending_crimes.erase(crime)


func drop_held() -> void:
	_pending_crimes.clear()


func following() -> bool:
	return _following != null


## Takes effect when the conversation ends.
func follow(actor: Humanoid) -> void:
	_following = actor


func stop_following() -> void:
	_following = null
	if state == State.FOLLOW:
		_enter(State.ROUTINE)


func _tick_follow() -> void:
	if _following == null or not is_instance_valid(_following) or _following.dead or _following.inside:
		stop_following()
		return
	var car: Car = _following.vehicle
	if car and body.global_position.distance_to(car.global_position) < BOARD_RANGE:
		_riding = car
		body.set_inside(true)
		return
	var d := body.global_position.distance_to(_following.global_position)
	if d > FOLLOW_GAP:
		_go_to(_following.global_position, Humanoid.Gait.RUN if d > 6.0 else Humanoid.Gait.WALK)
	else:
		body.move_dir = Vector3.ZERO
		_face(_following.global_position)


## A passenger rides out of sight and gets out on the side opposite the
## driver's door when the driver it follows does.
func _tick_ride() -> void:
	body.global_position = _riding.global_position
	if _following and is_instance_valid(_following) and _following.vehicle == _riding:
		return
	var door: Vector3 = _riding.to_local(_riding.exit_position())
	body.set_inside(false)
	body.global_position = _riding.to_global(Vector3(-door.x, door.y, door.z))
	_riding = null


## Ends the conversation with a punch.
func strike(target: Humanoid) -> void:
	_enter(State.ROUTINE)
	var to := target.global_position - body.global_position
	body.rotation.y = atan2(-to.x, -to.z)
	body.swing()


# --- Movement helpers ---------------------------------------------------------

## Walkers cross roads at crossings: if a road lies between us and the target,
## head for the nearest crossing on our side, then straight over. The crossing
## itself may lie across another road, so the waypoint is routed the same way.
func _via_crossing(target: Vector3, depth := 0) -> Vector3:
	var w := _crossing_waypoint(target)
	if w == target or depth >= 3:
		return w
	return _via_crossing(w, depth + 1)


func _crossing_waypoint(target: Vector3) -> Vector3:
	var me := body.global_position
	for c in crossings:
		var along := "z" if c["axis"] == "z" else "x"
		var across := "x" if along == "z" else "z"
		var road: Vector2 = c["road"]
		var my_side := _side(me[along], road)
		var their_side := _side(target[along], road)
		if their_side == 0 or my_side == their_side:
			continue
		var exit_side := their_side
		var best: Variant = _nearest_crossing(me, c, across)
		if best == null:
			continue
		var near_line := absf(me[across] - best["at"]) < 1.0
		if near_line and my_side != 0 and (not Crossings.walk(best) or _car_on_band(best)):
			return me
		var p := me
		if my_side == 0 or near_line:
			p[across] = best["at"]
			p[along] = (road.y + 1.0) if exit_side > 0 else (road.x - 1.0)
		else:
			p[across] = best["at"]
			p[along] = (road.y + 1.0) if my_side > 0 else (road.x - 1.0)
		return p
	return target


## A car stands on the crossing's band (nose, middle or tail).
func _car_on_band(c: Dictionary) -> bool:
	for car: Car in get_tree().get_nodes_in_group("car"):
		if not car.visible:
			continue
		for end in [-2.0, 0.0, 2.0]:
			if Crossings.in_band(c, car.global_position + car.global_basis.z * end):
				return true
	return false


func _side(v: float, road: Vector2) -> int:
	if v > road.y:
		return 1
	if v < road.x:
		return -1
	return 0


## The crossing over this road nearest to `me` (crossings sharing axis and road).
func _nearest_crossing(me: Vector3, c: Dictionary, across: String) -> Variant:
	var best: Variant = null
	for o in crossings:
		if o["axis"] == c["axis"] and o["road"] == c["road"] and (best == null or absf(me[across] - o["at"]) < absf(me[across] - best["at"])):
			best = o
	return best


## Steers toward target via the navmesh. Returns true when arrived.
func _go_to(target: Vector3, gait: Humanoid.Gait) -> bool:
	body.gait = gait
	var final_target := target
	if gait == Humanoid.Gait.WALK and not crossings.is_empty():
		target = _via_crossing(target)
	var flat := target - body.global_position
	flat.y = 0
	if flat.length() < 0.8 and target == final_target:
		body.move_dir = Vector3.ZERO
		return true
	var next := target
	if _agent.is_inside_tree():
		if _agent.target_position.distance_to(target) > 0.5:
			_agent.target_position = target
		var p := _agent.get_next_path_position()
		if p.distance_to(body.global_position) > 0.05:
			next = p
	next = _around_cars(next, target)
	var dir := next - body.global_position
	dir.y = 0
	body.move_dir = dir.normalized() * (WALK_SPEED / Humanoid.SPEED[gait] if gait == Humanoid.Gait.WALK and not _on_road() else 1.0)
	return false


## Walkers hurry over the road at full walking speed, so a crossing clears
## within its walk phase.
func _on_road() -> bool:
	for c in crossings:
		var along: float = body.global_position.z if c["axis"] == "z" else body.global_position.x
		if along > c["road"].x and along < c["road"].y:
			return true
	return false


## Clearance kept from a car's body when walking around it.
const CAR_CLEARANCE := 0.6
const CAR_LOOKAHEAD := 3.0
const CAR_STOPPED := 2.0
const DETOUR_TIMEOUT := 4.0
## A detour corner is kept until reached, so the choice cannot flip-flop.
var _detour := Vector3.INF
var _detour_since := 0.0
## Extra distance a walker accepts to pass behind a car rather than in front.
const BEHIND_BIAS := 4.0


## A stopped car in the way (waiting on a crossing, parked) is walked around,
## behind it unless the front is much shorter: passing in front keeps a car
## that waits for us waiting. The navmesh does not know about cars, and
## pressing against a car that is itself waiting for us deadlocks both.
func _around_cars(next: Vector3, goal: Vector3) -> Vector3:
	var me := body.global_position
	if _detour != Vector3.INF:
		var left := _detour - me
		left.y = 0.0
		if left.length() > 0.4 and Game.sim_time - _detour_since < DETOUR_TIMEOUT:
			return _detour
		_detour = Vector3.INF
	var to := next - me
	to.y = 0.0
	if to.length() < 0.05:
		return next
	var from := me + Vector3.UP * 0.6
	var q := PhysicsRayQueryParameters3D.create(from, from + to.normalized() * minf(to.length(), CAR_LOOKAHEAD), Layers.VEHICLE)
	var hit := body.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not hit.collider is Car or hit.collider.speed() > CAR_STOPPED:
		return next
	var car: Car = hit.collider
	var half := _footprint(car) + Vector2.ONE * CAR_CLEARANCE
	var inv := car.global_transform.affine_inverse()
	var p := inv * me
	# The side to pass on comes from the goal: a navmesh waypoint can lie under the car.
	var t := inv * goal
	var best := next
	var best_len := INF
	for end in [-1.0, 1.0]:
		var corner: Vector3
		if absf(p.z) < half.y - 0.5:
			corner = Vector3(signf(p.x) * half.x, p.y, end * half.y)
		elif signf(p.z) == end:
			corner = Vector3((signf(t.x) if t.x != 0.0 else 1.0) * half.x, p.y, end * half.y)
		else:
			continue
		var length := Vector2(corner.x - p.x, corner.z - p.z).length() + Vector2(t.x - corner.x, t.z - corner.z).length()
		if end < 0.0:
			length += BEHIND_BIAS
		if length < best_len:
			best_len = length
			best = car.global_transform * corner
	if Vector2(best.x - me.x, best.z - me.z).length() < 0.4:
		return goal
	_detour = best
	_detour_since = Game.sim_time
	return best


## Half extents (x, z) of the car's collision boxes, in the car's frame.
static func _footprint(car: Car) -> Vector2:
	var half := Vector2.ZERO
	for s in car.get_children():
		if s is CollisionShape3D and s.shape is BoxShape3D:
			var e: Vector3 = s.shape.size / 2.0
			half.x = maxf(half.x, absf(s.position.x) + e.x)
			half.y = maxf(half.y, absf(s.position.z) + e.z)
	return half


func _face(pos: Vector3) -> void:
	var to := pos - body.global_position
	to.y = 0
	if to.length() > 0.1:
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-to.x, -to.z), 0.2)


func _say(kind: String) -> void:
	var lines: Array = LINES[kind]
	Game.world.speech(body, lines[_rng.randi() % lines.size()])


# --- Life: traits, needs, mood, stories ----------------------------------------

## A brave witness closes in on an attacker this near; farther off it flees.
const CONFRONT_FROM := 15.0
const CONFRONT_GIVE_UP := 18.0
const CONFRONT_TIME := 12.0
const VENDETTA_TIME := 30.0
const PUNCH_REACH := 1.2
## Per game hour: sleep debt awake and asleep, loneliness alone and in company.
const SLEEP_AWAKE := 6.25
const SLEEP_ASLEEP := 12.5
const TIRED := 80.0
const RESTED := 20.0
const LONELY_RISE := 4.0
const LONELY := 60.0
const COMPANY := 60.0
## Loneliness one chat takes away.
const CHAT_COMPANY := 25.0
const MEET_HOURS := 1.5
const MEET_RETRY := 10.0
const PARK_BENCHES := ["bench_park_nw", "bench_park_ne", "bench_park_sw", "bench_park_se"]
## Need penalties to mood start above these and reach -20 at 100.
const MOOD_NEEDS := {"hungry": HUNGRY, "tired": 70.0, "lonely": LONELY}
const TIP := 1
const TIP_RANGE := 8.0
const ARGUE_TIME := 6.0

## Current schedule override key, to notice when the effective plan changes.
var _entry_key := ""
## A planned sit-down with someone: {place, with, until}.
var _meet := {}
var _meet_retry := 0.0
var _needs_sleep := false
var _home_place := ""
var _robbing := false
## Blows a CONFRONT lands before it is satisfied; -1 for until the target is gone.
var _hits_left := -1
var _story_t := 0.0


func _life() -> Life:
	return Game.world.economy.life if Game.world and Game.world.economy else null


## The value a trait gives `key`, else `default`. First listed trait wins.
func trait_value(key: String, default: Variant) -> Variant:
	for t in traits:
		if Life.TRAITS[t].has(key):
			return Life.TRAITS[t][key]
	return default


func add_mood(why: String, amount: float, hours: float) -> void:
	mood_rows = mood_rows.filter(func(r): return r["why"] != why and r["until"] > Game.sim_time)
	mood_rows.append({"why": why, "amount": amount, "until": Game.sim_time + hours * World.DAY_SECONDS / 24.0})


## What feeds the mood right now: [{why, amount}], largest effect first.
func mood_reasons() -> Array:
	var out := []
	for r in mood_rows:
		if r["until"] > Game.sim_time:
			out.append({"why": r["why"], "amount": r["amount"]})
	var level := {"hungry": body.hunger, "tired": sleep, "lonely": lonely}
	for need in MOOD_NEEDS:
		if level[need] > MOOD_NEEDS[need]:
			out.append({"why": need, "amount": -20.0 * (level[need] - MOOD_NEEDS[need]) / (100.0 - MOOD_NEEDS[need])})
	out.sort_custom(func(a, b): return absf(a["amount"]) > absf(b["amount"]))
	return out


func mood() -> float:
	var total := 0.0
	for r in mood_reasons():
		total += r["amount"]
	return clampf(total, -100.0, 100.0)


func mourning() -> bool:
	return Game.sim_time < mourning_until


func _home() -> String:
	if _home_place == "":
		for row in schedule:
			if row["do"] == "home":
				_home_place = row["place"]
	return _home_place


## The schedule row in force, bent by needs and grief: tired goes home, a
## mourner stays home instead of working or idling, a lonely one meets a friend.
func _entry() -> Dictionary:
	var entry: Dictionary = schedule[Population.current(schedule, Game.world.hour())]
	if not story.is_empty():
		return {"do": "story", "place": story.get("place", "")}
	if _needs_sleep or mourning() and entry["do"] in ["work", "stroll", "sit"]:
		return {"do": "home", "place": _home()}
	if not _meet.is_empty() and entry["do"] in ["stroll", "sit"]:
		return {"do": "sit", "place": _meet["place"]}
	return entry


func _tick_needs(delta: float) -> void:
	var hours := delta / World.DAY_SECONDS * 24.0
	var asleep := body.inside and _inside_place == _home()
	sleep = clampf(sleep + (-SLEEP_ASLEEP if asleep else SLEEP_AWAKE) * hours, 0.0, 100.0)
	if sleep > TIRED:
		_needs_sleep = true
	elif sleep < RESTED:
		_needs_sleep = false
	lonely = clampf(lonely + LONELY_RISE * hours, 0.0, 100.0)
	if not _meet.is_empty():
		_tick_meet(hours)
	elif lonely > LONELY and not body.inside:
		_meet_retry -= delta
		if _meet_retry <= 0.0:
			_meet_retry = MEET_RETRY
			_plan_meet()


## Asks the closest free friend or relative to sit with this NPC on the park
## bench nearest to them.
func _plan_meet() -> void:
	var life := _life()
	var row: Dictionary = schedule[Population.current(schedule, Game.world.hour())]
	if life == null or not row["do"] in ["stroll", "sit"]:
		return
	for t in life.ties(body.persist_id):
		var other := Game.entity(t["id"]) as Humanoid
		if t["strength"] <= 0.0 or other == null or other.dead or other.inside or other.vehicle:
			continue
		var them: NpcBrain = other.get_node("Brain")
		if them.state != State.ROUTINE or not them._meet.is_empty() or not them.story.is_empty() or them._needs_sleep \
				or not schedule[Population.current(them.schedule, Game.world.hour())]["do"] in ["stroll", "sit"]:
			continue
		var bench := ""
		for b in PARK_BENCHES:
			if bench == "" or other.global_position.distance_to(places[b]["pos"]) < other.global_position.distance_to(places[bench]["pos"]):
				bench = b
		var until := Game.sim_time + MEET_HOURS * World.DAY_SECONDS / 24.0
		_meet = {"place": bench, "with": t["id"], "until": until}
		them._meet = {"place": bench, "with": body.persist_id, "until": until}
		return


func _tick_meet(hours: float) -> void:
	var other := Game.entity(_meet["with"]) as Humanoid
	if other == null or other.dead or Game.sim_time > _meet["until"] or lonely < RESTED * 0.75:
		_meet = {}
		return
	if body.sitting and other.sitting and other.global_position.distance_to(body.global_position) < 1.6:
		lonely = maxf(lonely - COMPANY * hours, 0.0)
		if not _meet.get("bonded", false):
			_meet["bonded"] = true
			_life().nudge(body.persist_id, _meet["with"], 2.0)


func _look_for_killer() -> void:
	var killer := Game.entity(vendetta) as Humanoid
	if killer == null or killer.dead:
		vendetta = ""
		return
	if killer.global_position.distance_to(body.global_position) < SIGHT_RANGE and can_see_actor(killer):
		_threat = killer
		_enter(State.CONFRONT)
		_say("revenge")


## Robs `victim`: run up, hit them, take their cash and run.
func mug(victim: Humanoid) -> void:
	_threat = victim
	_robbing = true
	_enter(State.CONFRONT)
	_hits_left = 1
	_say("mug")


func _tick_confront() -> void:
	var t := _threat as Humanoid
	var limit := VENDETTA_TIME if vendetta != "" else CONFRONT_TIME
	if t == null or not is_instance_valid(t) or t.dead or t.inside or _state_time > limit \
			or t.global_position.distance_to(body.global_position) > CONFRONT_GIVE_UP:
		if t and t.dead and t.persist_id == vendetta:
			vendetta = ""
		_robbing = false
		_enter(State.ROUTINE)
		return
	var to := t.global_position - body.global_position
	to.y = 0.0
	if to.length() > PUNCH_REACH:
		_go_to(t.global_position, Humanoid.Gait.SPRINT)
		return
	body.move_dir = Vector3.ZERO
	body.rotation.y = atan2(-to.x, -to.z)
	if body.swing() != t:
		return
	_hits_left -= 1
	if _hits_left == 0:
		_enter(State.ROUTINE)
	if _robbing:
		_robbing = false
		body.money += t.money
		t.money = 0
		if t.has_node("Brain"):
			t.get_node("Brain").add_mood("was mugged", -30.0, 12.0)
		flee_from(t.global_position)


## A storyteller errand in place of the schedule until it is done or expires.
func _tick_story(delta: float) -> void:
	if Game.sim_time > story["until"]:
		story = {}
		return
	_story_t += delta
	match story["do"]:
		"perform":
			_tick_perform(delta)
		"protest":
			if _go_to(story["pos"], Humanoid.Gait.WALK):
				_face(Storyteller.PARK)
				if _story_t > 8.0:
					_story_t = 0.0
					_story_say("protest")
		"fetch":
			_tick_fetch()
		"argue":
			_tick_argue()


func _story_say(kind: String) -> void:
	var lines: Array = Storyteller.LINES[kind]
	Game.world.speech(body, lines[_rng.randi() % lines.size()])


func _tick_perform(delta: float) -> void:
	var place: Dictionary = places[story["place"]]
	if not body.sitting:
		if not _go_to(place["pos"], Humanoid.Gait.WALK):
			return
		body.sitting = true
		body.global_position = place["seat"]
		if place.has("face"):
			body.rotation.y = atan2(-(place["face"].x - body.global_position.x), -(place["face"].z - body.global_position.z))
	story["played"] = story.get("played", 0.0) + delta
	if _story_t > 6.0:
		_story_t = 0.0
		_story_say("perform")
		for other in get_tree().get_nodes_in_group("npc"):
			if other == body or other.dead or other.inside or other.money < TIP or story.get("tipped", []).has(other.persist_id) \
					or other.global_position.distance_to(body.global_position) > TIP_RANGE:
				continue
			other.money -= TIP
			body.money += TIP
			story["tipped"] = story.get("tipped", []) + [other.persist_id]
			if other.has_node("Brain"):
				other.get_node("Brain").add_mood("enjoyed a street tune", 8.0, 3.0)


## Picks up a found wallet: the greedy pocket it (theft), anyone else hands it
## back, and the owner warms to them.
func _tick_fetch() -> void:
	var wallet: Pickup = story["wallet"]
	if not is_instance_valid(wallet) or wallet.taken:
		story = {}
		return
	var at := wallet.global_position
	at.y = body.global_position.y
	if not _go_to(at, Humanoid.Gait.WALK) and body.global_position.distance_to(at) > SHELF_REACH:
		return
	body.move_dir = Vector3.ZERO
	var owner := Game.entity(story["owner"]) as Humanoid
	if trait_value("keeps_found", false) or owner == null or owner.dead:
		Verbs.perform(body, "steal", wallet)
	else:
		wallet.take(owner)
		_story_say("returned")
		_life().nudge(body.persist_id, owner.persist_id, 20.0)
		if owner.has_node("Brain"):
			owner.get_node("Brain").add_mood("got a lost wallet back", 15.0, 6.0)
	story = {}


func _tick_argue() -> void:
	var other := Game.entity(story["with"]) as Humanoid
	if other == null or other.dead or other.inside:
		story = {}
		return
	if other.global_position.distance_to(body.global_position) > 1.8:
		_go_to(other.global_position, Humanoid.Gait.WALK)
		_story_t = 0.0
		return
	body.move_dir = Vector3.ZERO
	_face(other.global_position)
	if _story_t < ARGUE_TIME or body.persist_id > story["with"]:
		if fmod(_story_t, 2.5) < get_physics_process_delta_time():
			_story_say("argue")
		return
	story = {}
	var them: NpcBrain = other.get_node("Brain")
	them.story = {}
	_life().nudge(body.persist_id, other.persist_id, -15.0)
	add_mood("fought with " + other.display_name, -15.0, 6.0)
	them.add_mood("fought with " + body.display_name, -15.0, 6.0)
	for pair in [[self, other], [them, body]]:
		if pair[0].trait_value("brawls", false):
			pair[0]._threat = pair[1]
			pair[0]._enter(State.CONFRONT)
			pair[0]._hits_left = 1
			break


func save_state() -> Dictionary:
	return {"state": state, "memory": memory.duplicate(true), "opinions": opinions.duplicate(), "inside_place": _inside_place, "routine_i": _routine_i,
		"talks": talks.duplicate(true), "player_name": player_name, "sleep": snappedf(sleep, 0.1), "lonely": snappedf(lonely, 0.1), "mood_rows": mood_rows.duplicate(true),
		"mourning_until": mourning_until if mourning_until > -INF else -1.0, "vendetta": vendetta,
		"following": _following.persist_id if following() else "", "riding": _riding.persist_id if _riding else ""}


func load_state(d: Dictionary) -> void:
	memory = d["memory"].duplicate(true)
	opinions = d.get("opinions", {}).duplicate()
	talks = d.get("talks", []).duplicate(true)
	player_name = d.get("player_name", "")
	_inside_place = d.get("inside_place", "")
	sleep = d.get("sleep", 0.0)
	lonely = d.get("lonely", 0.0)
	mood_rows = d.get("mood_rows", []).duplicate(true)
	mourning_until = d.get("mourning_until", -1.0)
	vendetta = d.get("vendetta", "")
	_routine_i = int(d["routine_i"]) % maxi(routine.size(), 1)
	var s := int(d["state"])
	_enter(State.DEAD if s == State.DEAD else State.ROUTINE)
	_following = Game.entity(d.get("following", "")) as Humanoid
	_riding = Game.entity(d.get("riding", "")) as Car
	if _following and s != State.DEAD:
		_enter(State.FOLLOW)
