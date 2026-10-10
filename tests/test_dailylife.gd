extends RefCounted
## Money in the bank and on the person, the ATM, the phone, and owning
## property.


func _bank(h: GameHarness) -> int:
	return h.world.economy.balance(Economy.bank_of(h.player))


func _set_bank(h: GameHarness, amount: int) -> void:
	h.world.economy.accounts[Economy.bank_of(h.player)] = amount


func _atm() -> Destructible:
	return JobKit.prop("atm", Vector3(-36.0, 0, -12.65))


func test_atm_deposit_and_withdraw_through_verbs(h: GameHarness) -> void:
	var atm := _atm()
	await JobKit.face(h, atm.global_position, atm.global_position + Vector3(0, 0, 2), 1.1)
	h.check(h.focus() == atm, "the ATM is the focus (got %s)" % str(h.focus()))
	h.check(h.world.hud.prompt_text().contains("Deposit $20"), "the prompt offers the deposit: %s" % h.world.hud.prompt_text())
	await h.tap("interact_alt")
	await h.seconds(0.7)
	h.check_eq(h.player.money, 0, "G deposited every bill")
	h.check_eq(_bank(h), 20, "into the bank")
	await h.tap("interact")
	await h.seconds(0.7)
	h.check_eq(h.player.money, 20, "E withdrew $20")
	h.check_eq(_bank(h), 0, "out of the bank")
	var withdraw: Array = Verbs.options(h.player, atm).filter(func(o): return o["verb"] == "withdraw")
	h.check(not withdraw.is_empty() and not withdraw[0]["enabled"] and withdraw[0]["reason"] == "bank account empty", "an empty account withdraws nothing")
	await h.tap("interact")
	await h.seconds(0.7)
	h.check_eq(h.player.money, 20, "and E did not conjure cash")
	h.shot("dailylife_atm")


func test_mugging_takes_cash_not_the_bank(h: GameHarness) -> void:
	_set_bank(h, 300)
	h.player.money = 45
	var mugger: Humanoid = Life.residents(h.tree)[0]
	mugger.set_inside(false)
	mugger.global_position = h.player.global_position + Vector3(3, 0, 0)
	await h.step(2)
	mugger.get_node("Brain").mug(h.player)
	for i in 600:
		if h.player.money == 0:
			break
		await h.step()
	h.check_eq(h.player.money, 0, "the mugger took the cash")
	h.check(mugger.money >= 45, "and has it (%d)" % mugger.money)
	h.check_eq(_bank(h), 300, "the bank account is untouched")


func test_death_costs_cash_not_the_bank(h: GameHarness) -> void:
	_set_bank(h, 300)
	h.player.money = 40
	h.player.take_damage(1000.0, null, h.player.global_position, Vector3.FORWARD)
	await h.seconds(4.0)
	h.check(not h.player.dead, "respawned")
	h.check(h.player.money < 40, "lost cash on death (%d left)" % h.player.money)
	h.check_eq(_bank(h), 300, "the bank account is untouched")


func test_phone_apps_through_input(h: GameHarness) -> void:
	var ui: PhoneUi = h.world.hud.phone
	var sal: Humanoid = Game.entity("npc_cook")
	await JobKit.ask(h, sal, "Hi there.")
	await JobKit.close(h)
	Events.phone_message.emit("npc_cook", "Sal", "Come by the diner sometime.", "note")
	h.player.global_position = Vector3(-2.0, LevelMicro.CURB, -7.0)
	await h.step(2)
	h.check_eq(h.world.economy.phone.unread(), 1, "the text arrived unread")
	await h.tap("phone")
	h.check(ui.is_open(), "Tab opened the phone")
	h.check_eq(ui.app_id(), "map", "on the map")
	var kinds: Array = ui.markers().map(func(m): return m["kind"])
	for k in ["you", "atm", "for_sale", "contact"]:
		h.check(k in kinds, "the map marks %s (%s)" % [k, str(kinds)])
	var start := h.player.global_position
	await h.hold("move_back", 0.5)
	h.check(h.player.global_position.distance_to(start) < 0.2, "holding the phone, the player stands still")
	h.shot("dailylife_phone_map")
	await h.tap("move_right")
	h.check_eq(ui.app_id(), "contacts", "D moved to contacts")
	h.check(ui.lines().any(func(l): return l.contains("Sal")), "Sal is a contact after talking: %s" % str(ui.lines()))
	await h.tap("move_right")
	h.check_eq(ui.app_id(), "messages", "then messages")
	h.check(ui.lines().any(func(l): return l.contains("Come by the diner")), "the text is listed: %s" % str(ui.lines()))
	h.check_eq(h.world.economy.phone.unread(), 0, "and now read")
	h.shot("dailylife_phone_messages")
	await h.tap("move_right")
	h.check_eq(ui.app_id(), "bank", "then the bank")
	_set_bank(h, 2000)
	await h.tap("move_back")
	await h.tap("phone_select")
	h.check(h.world.economy.property.owns("corner_shop"), "Enter bought the corner shop")
	h.check_eq(_bank(h), 500, "paid from the bank")
	await h.tap("move_forward")
	await h.tap("phone_select")
	h.check(not h.world.economy.property.owns("arbor_apartment"), "the apartment costs more than is left")
	h.check(ui.lines().any(func(l): return l.contains("not enough in the bank")), "and the phone says why")
	h.shot("dailylife_phone_bank")
	await h.tap("phone")
	h.check(not ui.is_open(), "Tab put it away")
	await h.hold("move_back", 0.5)
	h.check(h.player.global_position.distance_to(start) > 1.0, "and the player walks again")


func test_owned_shop_pays_a_daily_share(h: GameHarness) -> void:
	var economy: Economy = h.world.economy
	_set_bank(h, 1500)
	h.check(economy.property.buy("corner_shop"), "bought the shop")
	h.check_eq(_bank(h), 0, "for $1500")
	economy.accounts["shop"] = 200
	await h.set_hour(22.5)
	h.check_eq(_bank(h), 0, "no payout before closing")
	await h.set_hour(23.1)
	h.check_eq(_bank(h), 80, "40% of the $200 till at 23:00")
	h.check_eq(economy.balance("shop"), 120, "the rest stays in the till")
	h.check(economy.phone.messages.any(func(m): return m["from"] == "npc_shopkeeper" and m["text"].contains("$80")), "Marta texts the share")
	await h.seconds(1.0)
	h.check_eq(_bank(h), 80, "once a day, not every frame")
	await h.set_hour(23.5)
	await h.set_hour(23.2)
	h.check_eq(_bank(h), 128, "the next night pays 40% of what is left")


func test_owned_apartment_is_a_bed(h: GameHarness) -> void:
	var bed := JobKit.prop("bed", Vector3(-44.3, 0, -19.5))
	var sleep: Array = Verbs.options(h.player, bed).filter(func(o): return o["verb"] == "sleep")
	h.check(not sleep.is_empty() and not sleep[0]["enabled"], "no rent, no home: the bed is not yours")
	_set_bank(h, 800)
	h.check(h.world.economy.property.buy("arbor_apartment"), "bought the apartment")
	sleep = Verbs.options(h.player, bed).filter(func(o): return o["verb"] == "sleep")
	h.check(not sleep.is_empty() and sleep[0]["enabled"], "the bed is yours to sleep in")


func test_bank_phone_and_property_persist(h: GameHarness) -> void:
	var economy: Economy = h.world.economy
	_set_bank(h, 1700)
	economy.property.buy("corner_shop")
	Events.phone_message.emit("", "Test", "kept across a load", "note")
	h.player.money = 12
	await h.step(2)
	SaveSystem.save("dailylife_test")
	_set_bank(h, 0)
	economy.property.owned.clear()
	economy.phone.messages.clear()
	await SaveSystem.load_slot("dailylife_test")
	economy = h.world.economy
	h.check_eq(_bank(h), 200, "the bank balance came back")
	h.check_eq(h.player.money, 12, "and the cash")
	h.check(economy.property.owns("corner_shop"), "and the shop deed")
	h.check(economy.phone.messages.any(func(m): return m["text"] == "kept across a load"), "and the texts")
	economy.accounts["shop"] = 100
	await h.set_hour(23.1)
	h.check_eq(_bank(h), 240, "the loaded deed still pays out")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveSystem.path_for("dailylife_test")))
