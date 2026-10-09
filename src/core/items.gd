class_name Items
## Static item definitions. Pickups and inventories refer to items by id.

const DEFS := {
	"soda": {"name": "Soda", "price": 3, "mesh": "soda_can", "color": Color("c2463a"), "heal": 5},
	"chips": {"name": "Chips", "price": 4, "mesh": "chips_bag", "color": Color("e8b83a"), "heal": 5},
	"medkit": {"name": "Medkit", "price": 25, "mesh": "medkit", "color": Color("eeeeee"), "heal": 50},
	"lighter": {"name": "Lighter", "price": 2, "mesh": "lighter", "color": Color("d4483b"), "ignites": true},
	"watch": {"name": "Gold Watch", "price": 120, "mesh": "watch_box", "color": Color("3f7f86")},
	## Owned cash is the owner's till (Economy); unowned cash is a fixed sum.
	"cash": {"name": "Cash", "price": 0, "mesh": "cash_bundle", "color": Color("6fa85a"), "money": 60, "till": true},
}


static func def(id: String) -> Dictionary:
	return DEFS[id]


static func display_name(id: String) -> String:
	return DEFS[id]["name"]
