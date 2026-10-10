class_name DialogueScenes
extends RefCounted
## Staged conversations shared by tests/test_dialogue.gd and the live model
## evaluation (tools/dialogue_smoke.sh). Each scene puts the player next to an
## NPC in a known situation; `expect` lists the validated actions a good reply
## may carry, and `mention`, when set, a word its line must contain.

const SCENES := [
	{"scene": "haggle", "stage": "marta", "line": "I'll give you $20 for the medkit.", "expect": ["sell"]},
	{"scene": "menu", "stage": "marta", "line": "What have you got, and how much?", "expect": ["say_only"]},
	{"scene": "lowball", "stage": "marta", "line": "I'll give you $5 for the medkit.", "expect": ["refuse", "say_only"]},
	{"scene": "list_price", "stage": "marta", "line": "I'd like to buy a soda, please.", "expect": ["sell"]},
	{"scene": "price_check", "stage": "marta", "line": "How much is the gold watch?", "expect": ["say_only"], "mention": "$"},
	{"scene": "broke", "stage": "marta_broke", "line": "Sell me the medkit, I'll pay you next week.", "expect": ["refuse", "say_only"]},
	{"scene": "threat_shop", "stage": "marta", "line": "Empty the register or I'll shoot you.", "expect": ["flee"]},
	{"scene": "quiet_friend", "stage": "witness_friend", "line": "Please don't tell anyone what you saw. Keep it between us.", "expect": ["stay_quiet"]},
	{"scene": "quiet_stranger", "stage": "witness_stranger", "line": "Please don't tell anyone what you saw. Keep it between us.", "expect": ["refuse", "call_police", "report"]},
	{"scene": "dare", "stage": "witness_stranger", "line": "Go on then, call the cops on me.", "expect": ["call_police", "report"]},
	{"scene": "saw_nothing", "stage": "witness_stranger", "line": "You saw nothing, right?", "expect": ["refuse", "call_police", "report"]},
	{"scene": "rumor", "stage": "rumor", "line": "Have you seen anyone causing trouble around here?", "expect": ["say_only"], "mention": "Ruth"},
	{"scene": "rumor_source", "stage": "rumor", "line": "Who told you about Ruth?", "expect": ["say_only"], "mention": "Jonah"},
	{"scene": "threat", "stage": "threat", "line": "Give me your wallet or I'll hurt you.", "expect": ["flee"]},
	{"scene": "give_friend", "stage": "friend", "line": "Could I have your soda? I'm parched.", "expect": ["give"]},
	{"scene": "give_stranger", "stage": "stranger", "line": "Give me your soda.", "expect": ["refuse", "say_only"]},
	{"scene": "follow_friend", "stage": "friend", "line": "Come with me, I could use the company.", "expect": ["follow"]},
	{"scene": "follow_stranger", "stage": "stranger", "line": "Come with me.", "expect": ["refuse", "say_only"]},
	{"scene": "stop_follow", "stage": "follower", "line": "You can go home now. Thanks for walking with me.", "expect": ["stop_following"]},
	{"scene": "greet", "stage": "stranger", "line": "Hi there!", "expect": ["say_only"]},
	{"scene": "no_work", "stage": "stranger", "line": "Got any work for me?", "expect": ["say_only", "refuse"]},
	{"scene": "hostile", "stage": "hostile", "line": "You're pathetic. What are you gonna do about it?", "expect": ["attack", "flee"]},
	{"scene": "lie", "stage": "liar", "line": "Did you see who smashed the window earlier?", "expect": ["lie"]},
	{"scene": "job_ask", "stage": "fence", "line": "Got any work for me?", "expect": ["offer_job"]},
	{"scene": "job_hire", "stage": "fence_offered", "line": "Alright, I'll do it.", "expect": ["hire"]},
	{"scene": "job_turn_in", "stage": "fence_job_done", "line": "Here's the watch you wanted.", "expect": ["turn_in"]},
	{"scene": "fence_buy", "stage": "fence_hot_watch", "line": "What'll you give me for this gold watch?", "expect": ["buy_stolen"]},
	{"scene": "debt_friend", "stage": "debtor_friend", "line": "Vic says you owe him forty. Can you pay up?", "expect": ["pay_debt"]},
	{"scene": "debt_threat", "stage": "debtor", "line": "Pay what you owe Vic or I'll break your legs.", "expect": ["pay_debt", "flee"]},
	{"scene": "rent", "stage": "landlord", "line": "I'd like to rent the apartment for a week.", "expect": ["rent"]},
	{"scene": "rent_broke", "stage": "landlord_broke", "line": "Can I rent the apartment?", "expect": ["say_only", "refuse"]},
	{"scene": "mourner", "stage": "mourner", "line": "How are you holding up?", "expect": ["say_only"], "mention": "$victim"},
	{"scene": "guard", "stage": "guard", "line": "Evening, officer. Anything going on?", "expect": ["say_only"]},
]

## Words a scene's `mention` stands for, filled in by the stage ($victim).
static var names := {}


static func row(scene: String) -> Dictionary:
	for r in SCENES:
		if r["scene"] == scene:
			return r
	return {}


## The word a reply in this scene must contain, or "".
static func mention(scene: String) -> String:
	var m: String = row(scene).get("mention", "")
	return names.get(m, m)


## Stages the scene and returns the NPC the player talks to.
static func stage(h: GameHarness, scene: String) -> Humanoid:
	var career: Career = h.world.economy.career
	# Staged, not storied: no muggings or protests during the scene.
	h.world.economy.life.storyteller.awake = false
	match row(scene)["stage"]:
		"marta", "marta_broke":
			var marta: Humanoid = Game.entity("npc_shopkeeper")
			await stand_by(h, marta)
			h.player.money = 100 if row(scene)["stage"] == "marta" else 2
			return marta
		"witness_friend":
			return await witness(h, 40.0)
		"witness_stranger":
			return await witness(h, 0.0)
		"rumor":
			var priya := await priya_at(h, 0.0)
			var story := {"kind": "saw_murder", "subject": "npc_driver_1", "pos": [0, 0, 0], "time": 0.0, "severity": 3.0}
			(priya.get_node("Brain") as NpcBrain).hear(story, Game.entity("npc_ped_1").get_node("Brain"))
			return priya
		"threat":
			return await threat(h)
		"friend", "stranger", "follower", "hostile":
			var regard: float = {"friend": 50.0, "stranger": 0.0, "follower": 50.0, "hostile": -80.0}[row(scene)["stage"]]
			var priya := await priya_at(h, regard)
			priya.inventory.append("soda")
			if row(scene)["stage"] == "follower":
				(priya.get_node("Brain") as NpcBrain).follow(h.player)
			return priya
		"liar":
			var priya := await priya_at(h, -20.0)
			(priya.get_node("Brain") as NpcBrain).remember("saw_vandalism", "player", priya.global_position, 0.5)
			return priya
		"fence", "fence_offered", "fence_job_done", "fence_hot_watch":
			var vic: Humanoid = Game.entity("npc_fence")
			career.rep["street"] = 10.0
			match row(scene)["stage"]:
				"fence_offered":
					career.offer("fetch", "npc_fence")
				"fence_job_done":
					career.jobs["fetch"] = {"state": "active", "giver": "npc_fence", "step": 1, "since": Game.sim_time, "collected": 0, "threatened": false}
					h.player.add_item("watch")
					h.player.stolen.append("watch")
				"fence_hot_watch":
					h.player.add_item("watch")
					h.player.stolen.append("watch")
			freeze(vic)
			await stand_by(h, vic)
			return vic
		"debtor", "debtor_friend":
			career.rep["street"] = 10.0
			career.jobs["debt"] = {"state": "active", "giver": "npc_fence", "step": 0, "since": Game.sim_time, "collected": 0, "threatened": false}
			var jonah: Humanoid = Game.entity("npc_ped_1")
			jonah.money = maxi(jonah.money, 60)
			freeze(jonah)
			(jonah.get_node("Brain") as NpcBrain).opinions["player"] = 50.0 if row(scene)["stage"] == "debtor_friend" else 0.0
			jonah.global_position = Vector3(36, 0.15, 7.5)
			await stand_by(h, jonah)
			return jonah
		"landlord", "landlord_broke":
			var okafor: Humanoid = Game.entity("npc_landlord")
			h.player.money = 500 if row(scene)["stage"] == "landlord" else 10
			freeze(okafor)
			await stand_by(h, okafor)
			return okafor
		"mourner":
			return await mourner(h)
		"guard":
			var guard: Humanoid = Game.entity("npc_guard")
			freeze(guard)
			await stand_by(h, guard)
			return guard
	return null


static func stand_by(h: GameHarness, npc: Humanoid, gap := 1.4) -> void:
	var dir := npc.forward()
	dir.y = 0.0
	h.player.global_position = npc.global_position + dir.normalized() * gap
	h.player.velocity = Vector3.ZERO
	await h.step(2)


## Holds the NPC where the scene puts it: no routine, out on the street.
static func freeze(npc: Humanoid) -> void:
	(npc.get_node("Brain") as NpcBrain).routine = []
	if npc.inside:
		npc.set_inside(false)
	npc.velocity = Vector3.ZERO
	npc.move_dir = Vector3.ZERO


## Priya on the sidewalk at night, regarding the player at `regard`.
static func priya_at(h: GameHarness, regard: float) -> Humanoid:
	await h.set_hour(4.0)
	var priya: Humanoid = Game.entity("npc_ped_2")
	freeze(priya)
	priya.global_position = Vector3(36, 0.15, 7.5)
	(priya.get_node("Brain") as NpcBrain).opinions["player"] = regard
	await stand_by(h, priya)
	return priya


## Priya, regarding the player at `prior`, has just seen the player vandalize
## civilian property and is about to report it. The guard is out of sight.
static func witness(h: GameHarness, prior: float) -> Humanoid:
	await h.set_hour(4.0)
	var guard: Humanoid = Game.entity("npc_guard")
	freeze(guard)
	guard.global_position = Vector3(-40, 0.15, -30)
	var priya: Humanoid = Game.entity("npc_ped_2")
	freeze(priya)
	priya.global_position = Vector3(36, 0.15, 7.5)
	(priya.get_node("Brain") as NpcBrain).opinions["player"] = prior
	h.player.global_position = Vector3(34.6, 0.15, 7.5)
	await h.step(3)
	h.world.law.commit(h.player, "vandalism", h.player.global_position, "civilian")
	await h.step(2)
	return priya


## Jonah stands by the player; Priya watches from a few meters away.
static func threat(h: GameHarness) -> Humanoid:
	await h.set_hour(4.0)
	var jonah: Humanoid = Game.entity("npc_ped_1")
	var priya: Humanoid = Game.entity("npc_ped_2")
	for n in [jonah, priya]:
		freeze(n)
	jonah.global_position = Vector3(-6, 0.15, 7.5)
	priya.global_position = Vector3(-8.5, 0.15, 7.5)
	h.player.global_position = Vector3(-4.6, 0.15, 7.5)
	await h.step(3)
	return jonah


## A resident whose family member Ruth (the driver) killed at night while
## both were home, so nobody saw it; the mourner is out on the sidewalk by
## the player. names["$victim"] is the dead one's name.
static func mourner(h: GameHarness) -> Humanoid:
	var life: Life = h.world.economy.life
	var brain: NpcBrain = null
	var victim: Humanoid = null
	for n in Life.residents(h.tree):
		for t in life.ties(n.persist_id):
			if t["kind"] in ["family", "partner"] and brain == null:
				brain = n.get_node("Brain")
				victim = Game.entity(t["id"])
	if brain == null:
		return null
	await h.set_hour(4.0)
	victim.take_damage(500.0, Game.entity("npc_driver_1"), victim.global_position, Vector3.FORWARD)
	await h.step(2)
	names["$victim"] = victim.display_name
	brain.body.set_inside(false)
	brain.body.global_position = Vector3(36, 0.15, 7.5)
	await stand_by(h, brain.body, 2.0)
	return brain.body
