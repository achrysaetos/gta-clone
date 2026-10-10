class_name Items
## Static item definitions. Pickups and inventories refer to items by id.
## Row keys are the item's properties for Verbs: edible, drinkable and medical
## items are consumed (heal restores hp, nutrition lowers hunger); ignites
## lights fires; liquid_fuel is the fuel a prop gains when it is poured on.

const DEFS := {
	"soda": {"name": "Soda", "price": 3, "mesh": "soda_can", "color": Color("c2463a"), "heal": 5, "drinkable": true, "nutrition": 15.0},
	"chips": {"name": "Chips", "price": 4, "mesh": "chips_bag", "color": Color("e8b83a"), "heal": 5, "edible": true, "nutrition": 45.0},
	"medkit": {"name": "Medkit", "price": 25, "mesh": "medkit", "color": Color("eeeeee"), "heal": 50, "medical": true},
	"lighter": {"name": "Lighter", "price": 2, "mesh": "lighter", "color": Color("d4483b"), "ignites": true},
	"gas_can": {"name": "Gas Can", "price": 12, "mesh": "gas_can", "color": Color("c23a2e"), "liquid_fuel": 40.0},
	"watch": {"name": "Gold Watch", "price": 120, "mesh": "watch_box", "color": Color("3f7f86")},
	## Owned cash is the owner's till (Economy); unowned cash is a fixed sum.
	"cash": {"name": "Cash", "price": 0, "mesh": "cash_bundle", "color": Color("6fa85a"), "money": 60, "till": true},
	## Taking a weapon item arms the taker (Humanoid.give_weapon); taking an
	## ammo item adds rounds to that weapon's reserve, owned or not.
	"bat": {"name": "Baseball Bat", "price": 30, "mesh": "bat", "color": Color("b07a45"), "weapon": "bat"},
	"pistol": {"name": "Pistol", "price": 150, "mesh": "pistol", "color": Color("3a3d42"), "weapon": "pistol"},
	"shotgun": {"name": "Shotgun", "price": 400, "mesh": "shotgun", "color": Color("5a4636"), "weapon": "shotgun"},
	"smg": {"name": "SMG", "price": 600, "mesh": "smg", "color": Color("2d3138"), "weapon": "smg"},
	"ammo_pistol": {"name": "Pistol Ammo", "price": 20, "mesh": "ammo_box", "color": Color("c9a23a"), "ammo": "pistol", "rounds": 24},
	"ammo_shotgun": {"name": "Shells", "price": 30, "mesh": "ammo_box", "color": Color("b8432f"), "ammo": "shotgun", "rounds": 12},
	"ammo_smg": {"name": "SMG Ammo", "price": 40, "mesh": "ammo_box", "color": Color("4f7fa8"), "ammo": "smg", "rounds": 60},
	## Job goods. A takeout order is someone else's lunch: not edible to whoever
	## carries it, so a hungry recipient keeps it.
	"takeout": {"name": "Takeout Order", "price": 12, "mesh": "chips_bag", "color": Color("ece8de")},
	"lockpick": {"name": "Lockpick", "price": 30, "mesh": "lighter", "color": Color("9aa3ad"), "picks_locks": true},
	## breaches: the Verbs breach row swings it at the wall or door ahead (Destruction).
	"sledgehammer": {"name": "Sledgehammer", "price": 45, "mesh": "bat", "color": Color("6b7078"), "breaches": true},
	## wear: clothes; look: how a body looks in them (HumanoidRig garment, hat, sleeve and trouser
	## ends, colors). Law describes a suspect by the outfit they had on.
	"hoodie": {"name": "Grey Hoodie", "price": 35, "mesh": "chips_bag", "color": Color("8a8f96"),
		"wear": true, "look": {"garment": "plain", "hat": "", "sleeve": 1.0, "legs": 1.0, "shirt": Color("8a8f96"), "pants": Color("2b2b2b")}},
	"work_jacket": {"name": "Work Jacket", "price": 45, "mesh": "chips_bag", "color": Color("c27a2e"),
		"wear": true, "look": {"garment": "jacket", "hat": "cap", "sleeve": 1.0, "legs": 1.0, "shirt": Color("c27a2e"), "pants": Color("3a4a5c"),
			"hat_color": Color("c27a2e"), "accent": Color("2b2b2b")}},
	"suit": {"name": "Dark Suit", "price": 90, "mesh": "chips_bag", "color": Color("1f2430"),
		"wear": true, "look": {"garment": "jacket", "hat": "", "sleeve": 1.0, "legs": 1.0, "shirt": Color("1f2430"), "pants": Color("1f2430"), "accent": Color("e9e4d8")}},
}

## What a body can hold in its hands, by id. Every row has: name, slot (the
## number key that selects it), kind ("melee" swings at whoever stands within
## reach and arc; "gun" fires `pellets` hitscan rays), damage (per pellet),
## interval (seconds between attacks while fire is held), noise (radius NPCs
## hear it from), knockback (m/s added to a body it hits) and harm (the
## Law.HARM key a hit counts as).
## Guns also have: mag, spare (reserve rounds when first given), reload
## (seconds), range, spread (radians of random error at a standstill) and
## pitch (of the gunshot sound).
const WEAPONS := {
	"fists": {"name": "Fists", "slot": 1, "kind": "melee", "damage": 14.0, "interval": 0.45, "noise": 8.0,
		"knockback": 3.5, "harm": "melee", "reach": 1.4, "arc": 0.45},
	"bat": {"name": "Bat", "slot": 2, "kind": "melee", "damage": 34.0, "interval": 0.7, "noise": 10.0,
		"knockback": 7.0, "harm": "weapon", "reach": 2.1, "arc": 0.3},
	"pistol": {"name": "Pistol", "slot": 3, "kind": "gun", "damage": 34.0, "interval": 0.17, "noise": 38.0,
		"knockback": 0.0, "harm": "weapon", "pellets": 1, "mag": 12, "spare": 36, "reload": 1.15, "range": 45.0,
		"spread": 0.015, "pitch": 1.0},
	"shotgun": {"name": "Shotgun", "slot": 4, "kind": "gun", "damage": 12.0, "interval": 0.9, "noise": 48.0,
		"knockback": 5.0, "harm": "weapon", "pellets": 8, "mag": 6, "spare": 18, "reload": 2.2, "range": 22.0,
		"spread": 0.09, "pitch": 0.7},
	"smg": {"name": "SMG", "slot": 5, "kind": "gun", "damage": 17.0, "interval": 0.075, "noise": 40.0,
		"knockback": 0.0, "harm": "weapon", "pellets": 1, "mag": 30, "spare": 60, "reload": 1.6, "range": 38.0,
		"spread": 0.045, "pitch": 1.25},
}


static func def(id: String) -> Dictionary:
	return DEFS[id]


static func display_name(id: String) -> String:
	return DEFS[id]["name"]


static func weapon(id: String) -> Dictionary:
	return WEAPONS[id]
