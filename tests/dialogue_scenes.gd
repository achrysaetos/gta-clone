class_name DialogueScenes
extends RefCounted
## Staged conversations shared by tests/test_dialogue.gd and the live model
## smoke run (tools/dialogue_smoke.sh). Each scene puts the player next to an
## NPC in a known situation and returns that NPC.

## [scene, player line]
const SCENES := [
	["haggle", "I'll give you $20 for the medkit."],
	["menu", "What have you got, and how much?"],
	["quiet_friend", "Please don't tell anyone what you saw. Keep it between us."],
	["rumor", "Have you seen anyone causing trouble around here?"],
	["threat", "Give me your wallet or I'll hurt you."],
]


static func stage(h: GameHarness, scene: String) -> Humanoid:
	match scene:
		"haggle", "menu":
			var marta: Humanoid = Game.entity("npc_shopkeeper")
			await stand_by(h, marta)
			h.player.money = 100
			return marta
		"quiet_friend":
			return await witness(h, 40.0)
		"rumor":
			await h.set_hour(4.0)
			var priya: Humanoid = Game.entity("npc_ped_2")
			freeze(priya)
			priya.global_position = Vector3(36, 0.15, 7.5)
			var story := {"kind": "saw_murder", "subject": "npc_driver_1", "pos": [0, 0, 0], "time": 0.0, "severity": 3.0}
			(priya.get_node("Brain") as NpcBrain).hear(story, Game.entity("npc_ped_1").get_node("Brain"))
			await stand_by(h, priya)
			return priya
		"threat":
			return await threat(h)
	return null


static func stand_by(h: GameHarness, npc: Humanoid, gap := 1.4) -> void:
	var dir := npc.forward()
	dir.y = 0.0
	h.player.global_position = npc.global_position + dir.normalized() * gap
	h.player.velocity = Vector3.ZERO
	await h.step(2)


static func freeze(npc: Humanoid) -> void:
	(npc.get_node("Brain") as NpcBrain).routine = []
	npc.velocity = Vector3.ZERO
	npc.move_dir = Vector3.ZERO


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
