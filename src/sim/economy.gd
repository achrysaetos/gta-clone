class_name Economy
extends Node
## Money held by factions and businesses (the shop's till). Individuals carry
## their own cash on their Humanoid; this ledger holds everything else.

var persist_id := "economy"
var accounts := {"shop": 80}


func _ready() -> void:
	Game.register(self)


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


func save_state() -> Dictionary:
	return {"accounts": accounts.duplicate()}


func load_state(d: Dictionary) -> void:
	accounts = d["accounts"].duplicate()
	for k in accounts:
		accounts[k] = int(accounts[k])
