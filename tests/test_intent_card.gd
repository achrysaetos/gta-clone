extends RefCounted
## Typing what you do: Enter opens the intent box, the words become a plan on
## a card, and a plan the model read waits for Enter while a lexicon hit runs
## at once. Model answers are scripted; the kernel calls are recorded.

const LETTER := "write a love letter to Priya and slip it under her door"


func _pc(h: GameHarness) -> PlayerController:
	return h.player.get_node("Controller")


## Opens the box with Enter and types the line as real key presses.
func _say(h: GameHarness, text: String) -> void:
	await IntentKit.key(h, KEY_ENTER)
	h.check(_pc(h).intent_box != null, "Enter opened the intent box")
	await IntentKit.type_keys(h, text)


func test_a_model_plan_waits_for_enter(h: GameHarness) -> void:
	var it := IntentKit.stage(IntentKit.scripted())
	await h.seconds(0.5)
	var me := h.player.global_position
	await _say(h, LETTER)
	var pc := _pc(h)
	h.check(await IntentKit.until(h, func(): return pc.plan_card != null), "a plan card came up")
	if pc.plan_card == null:
		return
	var shown := "\n".join(pc.plan_card.lines())
	h.note(shown.replace("\n", " | "))
	h.check(shown.contains("Priya's door") and shown.contains("Enter: do it"), "the card reads the plan and asks for Enter")
	await h.seconds(1.0)
	h.check(it.submitted.is_empty(), "nothing runs before Enter")
	h.check(h.player.global_position.distance_to(me) < 0.3, "typing did not walk the player")
	h.shot("intent_card_waiting")
	await IntentKit.key(h, KEY_ENTER)
	h.check(await IntentKit.until(h, func(): return not it.submitted.is_empty()), "Enter ran it")
	h.check_eq(it.submitted[0]["call"].id if not it.submitted.is_empty() else &"", &"deliver_note", "the plan it showed")
	h.check(pc.plan_card != null and not "\n".join(pc.plan_card.lines()).contains("Enter: do it"), "the card stops asking")
	h.check(pc.plan_card != null and pc.plan_card.lines()[0] == "Doing", "and says it is happening")
	h.check(pc.intent_box == null, "the box closed")


## PROSE answers after `delay` seconds, as the live model does.
class SlowProse extends ScriptedModel:
	var delay := 8.0

	func complete(task: Task) -> Dictionary:
		if task.job == Task.Job.PROSE:
			await (Engine.get_main_loop() as SceneTree).create_timer(delay, true, true).timeout
		return await super(task)


func test_the_card_says_it_is_working_while_the_model_writes(h: GameHarness) -> void:
	var slow := SlowProse.new(IntentKit.scripted().rules)
	var it := IntentKit.stage(slow)
	await h.seconds(0.5)
	await _say(h, LETTER)
	var pc := _pc(h)
	h.check(await IntentKit.until(h, func(): return pc.plan_card != null), "a plan card came up")
	if pc.plan_card == null:
		return
	await IntentKit.key(h, KEY_ENTER)
	await h.step(2)
	h.check(pc.plan_card != null and pc.plan_card.lines()[0] == "Working on it...", "Enter shows the card working at once: %s" % (str(pc.plan_card.lines()) if pc.plan_card else "gone"))
	h.check(pc.plan_card != null and not "\n".join(pc.plan_card.lines()).contains("Enter: do it"), "and stops offering keys")
	h.shot("intent_card_working")
	await h.seconds(PlayerController.CARD_SECONDS + 1.0)
	h.check(pc.plan_card != null, "the card outlasts its timeout while the model writes")
	await IntentKit.key(h, KEY_ESCAPE)
	h.check(pc.plan_card != null, "Esc does not drop a plan the model is writing")
	h.check(not h.tree.paused, "nor open the pause menu")
	h.check(await IntentKit.until(h, func(): return not it.submitted.is_empty(), slow.delay), "the plan runs once the prose is in")
	h.check(pc.plan_card != null and pc.plan_card.lines()[0] == "Doing", "and the card says so")


func test_talking_clears_a_card_that_waits_on_nothing(h: GameHarness) -> void:
	var it := IntentKit.stage(IntentKit.scripted())
	var marta: Humanoid = Game.entity("npc_shopkeeper")
	DialogueScenes.freeze(marta)
	await DialogueScenes.stand_by(h, marta)
	await _say(h, "tell Marta that the diner is closing")
	var pc := _pc(h)
	h.check(await IntentKit.until(h, func(): return not it.submitted.is_empty()), "the rumor ran")
	h.check(pc.plan_card != null, "its card is up")
	await DialogueScenes.stand_by(h, marta)
	await h.tap("talk")
	await h.step(2)
	h.check(Talk.box != null, "T opened a conversation")
	h.check(pc.plan_card == null, "and the card left the chat box's place (%s)" % (str([pc.plan_card.outcome.needs_confirm, pc.plan_card.busy, pc.plan_card.lines()]) if pc.plan_card else ""))
	if Talk.box:
		Talk.close()


func test_a_lexicon_hit_runs_at_once(h: GameHarness) -> void:
	var it := IntentKit.stage(IntentKit.scripted())
	await h.seconds(0.5)
	await _say(h, "tell Marta that the diner is closing")
	var pc := _pc(h)
	h.check(await IntentKit.until(h, func(): return not it.submitted.is_empty()), "it ran without a confirm")
	h.check(pc.plan_card != null and not pc.plan_card.outcome.needs_confirm, "the card shows what is happening")
	if pc.plan_card != null:
		h.note(" | ".join(pc.plan_card.lines()))
	h.shot("intent_card_lexicon")
	await h.seconds(PlayerController.CARD_SECONDS + 0.5)
	h.check(pc.plan_card == null, "the card goes away by itself")


func test_esc_drops_a_plan_and_a_number_picks_another(h: GameHarness) -> void:
	var it := IntentKit.stage(IntentKit.scripted())
	await h.seconds(0.5)
	var pc := _pc(h)
	await _say(h, LETTER)
	await IntentKit.until(h, func(): return pc.plan_card != null)
	await IntentKit.key(h, KEY_ESCAPE)
	h.check(pc.plan_card == null and it.submitted.is_empty(), "Esc dropped the plan unrun")
	h.check(not h.tree.paused, "Esc did not also pause the game")
	await _say(h, "juggle oranges in the park")
	await IntentKit.until(h, func(): return pc.plan_card != null)
	if not h.check(pc.plan_card != null, "the deed has a card"):
		return
	var labels := pc.plan_card.alt_labels
	h.note(" | ".join(pc.plan_card.lines()))
	h.check(labels.size() >= 1, "the card offers other readings (%s)" % ", ".join(labels))
	var held: Variant = h.player.weapon
	await IntentKit.key(h, KEY_1)
	h.check(await IntentKit.until(h, func(): return not it.submitted.is_empty()), "1 ran the first alternative")
	h.check(not it.submitted.is_empty() and it.submitted[0]["call"].id == pc.plan_card.outcome.alternatives[0].id, "the one it named")
	h.check_eq(h.player.weapon, held, "the number did not also switch weapons")


func test_typing_does_not_press_game_keys(h: GameHarness) -> void:
	IntentKit.stage(IntentKit.scripted())
	await h.seconds(0.5)
	var priya: Humanoid = Game.entity("npc_ped_2")
	await DialogueScenes.stand_by(h, priya, 1.6)
	await IntentKit.key(h, KEY_ENTER)
	var pc := _pc(h)
	for ch in "tell taylor ":
		await IntentKit.type_keys(h, ch, false)
	h.check(Talk.box == null, "typing t did not open a chat")
	h.check(pc.intent_box != null and pc.intent_box.input.text == "tell taylor ", "the letters went into the box")
	await IntentKit.key(h, KEY_ESCAPE)
	h.check(pc.intent_box == null, "Esc closed the box")
	await IntentKit.key(h, KEY_T)
	h.check(Talk.box != null, "the T key talks again once the box is closed")
	Talk.close()


func test_a_run_that_sends_the_player_somewhere_advances_on_arrival(h: GameHarness) -> void:
	var it := IntentKit.stage(IntentKit.scripted())
	await h.seconds(0.5)
	await _say(h, "tell Marta that the diner is closing")
	if not h.check(await IntentKit.until(h, func(): return not it.submitted.is_empty()), "the plan ran"):
		return
	var run_id: int = it.runs.keys()[0]
	var go := IR.BodyIntent.new()
	go.kind = IR.BodyIntent.Kind.GO
	go.pos = h.player.global_position + Vector3(4, 0, 0)
	it.bodies[run_id] = go
	await h.seconds(0.5)
	h.check(it.readied.is_empty(), "not ready while the player is 4 m away")
	await h.walk_to(go.pos, 6.0, 0.4)
	await h.step(2)
	h.check(run_id in it.readied, "ready once the player is there")
