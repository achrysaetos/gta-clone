class_name Economy
extends Node
## Money held by factions and businesses (the shop's till). Individuals carry
## their own cash on their Humanoid; this ledger holds everything else,
## including bank accounts ("bank:<persist id>"), which nothing can steal. It
## also keeps business hours and hosts the player's Career, Property and Phone.

## business -> open hours [from, to) and its street door. A business missing
## here never closes. Its vendors lock the door and go home while closed.
const HOURS := {"diner": {"open": 7.0, "close": 22.0, "door": "door_diner"}}
## The most an ATM hands out per withdrawal.
const ATM_NOTE := 20

var persist_id := "economy"
var accounts := {"shop": 80, "diner": 60, "fence": 400}

var career: Career
var life: Life
var property: Property
var phone: Phone
var interp: Interp


func _ready() -> void:
	Game.register(self)
	career = Career.new()
	career.name = "Career"
	add_child(career)
	life = Life.new()
	life.name = "Life"
	add_child(life)
	property = Property.new()
	property.name = "Property"
	add_child(property)
	phone = Phone.new()
	phone.name = "Phone"
	add_child(phone)
	interp = Interp.new()
	interp.name = "Interp"
	add_child(interp)


func balance(owner_id: String) -> int:
	return accounts.get(owner_id, 0)


func deposit(owner_id: String, amount: int) -> void:
	if owner_id != "":
		accounts[owner_id] = balance(owner_id) + amount


## Removes and returns everything in the account.
func take_all(owner_id: String) -> int:
	var amount := balance(owner_id)
	accounts[owner_id] = 0
	return amount


## Game hours since the start of day 0 (the day the game begins on).
static func abs_hour() -> float:
	return World.START_HOUR + Game.sim_time / World.DAY_SECONDS * 24.0


static func bank_of(actor: Node) -> String:
	return "bank:" + actor.persist_id


## ATM: up to ATM_NOTE from the bank into the hand. Returns the amount.
func withdraw(actor: Humanoid) -> int:
	var amount := mini(ATM_NOTE, balance(bank_of(actor)))
	deposit(bank_of(actor), -amount)
	actor.money += amount
	return amount


## ATM: every bill on hand into the bank. Returns the amount.
func deposit_cash(actor: Humanoid) -> int:
	var amount := actor.money
	actor.money = 0
	deposit(bank_of(actor), amount)
	return amount


func is_open(business: String) -> bool:
	if not HOURS.has(business):
		return true
	var h: float = Game.world.hour()
	return h >= HOURS[business]["open"] and h < HOURS[business]["close"]


## Closed, and every vendor of the business has gone home.
func closed_up(business: String) -> bool:
	if is_open(business):
		return false
	for v in get_tree().get_nodes_in_group("vendor"):
		if v.faction == business and not v.dead and not v.inside:
			return false
	return true


func save_state() -> Dictionary:
	return {"accounts": accounts.duplicate()}


func load_state(d: Dictionary) -> void:
	accounts = d["accounts"].duplicate()
	for k in accounts:
		accounts[k] = int(accounts[k])
