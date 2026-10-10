class_name Property
extends Node
## What the player owns. A home is a bed of your own (sleep without rent); a
## business pays a share of its till account into the bank once a day.
## Bought with bank money.

signal changed

## kind home: sleeping there needs no rent. kind business: `share` of the
## `account` balance moves to the owner's bank at hour `payout` each day, and
## `staff` texts the amount.
const ROWS := {
	"arbor_apartment": {"title": "Arbor Court apartment", "price": 800, "kind": "home", "at": Vector3(-41.9, 0, -15.05),
		"blurb": "The ground-floor room at Arbor Court. No more rent."},
	"corner_shop": {"title": "Corner shop", "price": 1500, "kind": "business", "account": "shop", "share": 0.4, "payout": 23.0,
		"staff": "npc_shopkeeper", "at": Vector3(-10.5, 0, -13.5), "blurb": "Marta stays on. 40% of the till is yours every night."},
}

var persist_id := "property"
## property id -> {paid_day: the last day a business paid out}
var owned := {}


func _ready() -> void:
	Game.register(self)


func owns(id: String) -> bool:
	return owned.has(id)


## A bed the player may sleep in: rented, or a home they own.
func has_home() -> bool:
	return Game.world.economy.career.rented() or owned.keys().any(func(id): return ROWS[id]["kind"] == "home")


## Why the player cannot buy it now, or "".
func cannot_buy(id: String) -> String:
	if owned.has(id):
		return "already yours"
	if Game.world.economy.balance(Economy.bank_of(Game.player)) < ROWS[id]["price"]:
		return "not enough in the bank"
	return ""


func buy(id: String) -> bool:
	if cannot_buy(id) != "":
		return false
	var row: Dictionary = ROWS[id]
	Game.world.economy.deposit(Economy.bank_of(Game.player), -row["price"])
	owned[id] = {"paid_day": _day(row)}
	Events.toast.emit("You own the %s" % row["title"].to_lower())
	Events.phone_message.emit("", "Realty", "The %s is yours. $%d paid from your account." % [row["title"].to_lower(), row["price"]], "bank")
	changed.emit()
	return true


static func _day(row: Dictionary) -> int:
	return floori((Economy.abs_hour() - row.get("payout", 0.0)) / 24.0)


func _physics_process(_delta: float) -> void:
	if Game.player == null:
		return
	for id in owned:
		var row: Dictionary = ROWS[id]
		if row["kind"] == "business" and _day(row) > owned[id]["paid_day"]:
			owned[id]["paid_day"] = _day(row)
			_pay_out(row)


func _pay_out(row: Dictionary) -> void:
	var economy: Economy = Game.world.economy
	var amount := floori(economy.balance(row["account"]) * row["share"])
	economy.deposit(row["account"], -amount)
	economy.deposit(Economy.bank_of(Game.player), amount)
	var staff := Game.entity(row["staff"]) as Humanoid
	Events.phone_message.emit(row["staff"], staff.display_name if staff else row["title"], "Closed up. Your share of today's till: $%d, in your account." % amount, "bank")
	changed.emit()


func save_state() -> Dictionary:
	return {"owned": owned.duplicate(true)}


func load_state(d: Dictionary) -> void:
	owned = d["owned"].duplicate(true)
	for id in owned:
		owned[id]["paid_day"] = int(owned[id]["paid_day"])
	changed.emit()
