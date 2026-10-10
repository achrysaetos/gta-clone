class_name Jobs
## Work NPCs offer the player, as rows. Career evaluates each step's check
## against world state; dialogue offers, hires and turns jobs in. See
## docs/tracks/goals.md for the table.

## needs: reputation bounds (street_min, street_max, civic_min) and the
## giver's regard (opinion_min). start: what hiring hands over. steps: checks
## that latch in order. turn_in: what the giver takes back ("collected" is the
## debt money). limit: game hours before it fails. crime: true when the job
## asks for crimes; being busted fails it.
const ROWS := {
	"delivery": {"title": "Lunch run", "giver": "npc_cook", "pitch": "Take this order to Priya, she's out on the street somewhere.",
		"needs": {"civic_min": -10.0}, "start": {"give": ["takeout"]},
		"steps": [{"text": "Give the takeout to Priya", "check": "npc_has", "npc": "npc_ped_2", "item": "takeout"}],
		"turn_in": {}, "reward": {"money": 20, "civic": 8.0},
		"fail": [{"check": "dead", "npc": "npc_ped_2"}, {"check": "given_elsewhere", "npc": "npc_ped_2", "item": "takeout"}], "limit": 6.0},
	"errand": {"title": "Clean up the alley", "giver": "npc_guard", "pitch": "Somebody left a gas can in the alley behind the shop. Put it in the dumpster before some kid lights it.",
		"needs": {"civic_min": 0.0, "street_max": 30.0}, "start": {},
		"steps": [{"text": "Put the gas can in the alley dumpster", "check": "in_container", "item": "gas_can", "kind": "dumpster", "at": Vector3(-9.6, 0, -20.85)}],
		"turn_in": {}, "reward": {"money": 15, "civic": 10.0, "street": -5.0}, "fail": [], "limit": 6.0},
	"fetch": {"title": "The laundromat watch", "giver": "npc_fence", "pitch": "There's a gold watch sitting in the laundromat. Bring it to me.",
		"needs": {"street_min": 0.0}, "start": {}, "crime": true,
		"steps": [{"text": "Steal the gold watch from the Suds laundromat", "check": "stolen_from", "pickup": "pickup_laundry_watch", "item": "watch"}],
		"turn_in": {"take": "watch"}, "reward": {"money": 60, "street": 10.0}, "fail": [], "limit": 12.0},
	"debt": {"title": "Jonah's debt", "giver": "npc_fence", "pitch": "Jonah owes me forty. Ask nicely or don't, I just want my money.",
		"needs": {"street_min": 5.0}, "start": {}, "crime": true, "debtor": "npc_ped_1", "debt": 40,
		"steps": [{"text": "Collect from Jonah (talk, or threaten)", "check": "collected"}],
		"turn_in": {"take": "collected", "cut": 0.25}, "reward": {"money": 0, "street": 8.0},
		"fail": [{"check": "dead", "npc": "npc_ped_1"}], "limit": 12.0},
	"getaway": {"title": "Ride for Nico", "giver": "npc_crew", "pitch": "I need a ride to the east end of Main, no questions. You drive.",
		"needs": {"street_min": 5.0}, "start": {"follow": true}, "crime": true,
		"steps": [{"text": "Drive Nico to the east end of Main St", "check": "npc_near", "npc": "npc_crew", "at": Vector3(46, 0, 2), "radius": 8.0}],
		"turn_in": {}, "reward": {"money": 40, "street": 8.0},
		"fail": [{"check": "dead", "npc": "npc_crew"}, {"check": "detained", "npc": "npc_crew"}], "limit": 3.0},
	"heist": {"title": "Sal's till", "giver": "npc_fence", "pitch": "Sal keeps the day's take in the till overnight. Look the place over while it's open, then come back after ten. Take this pick.",
		"needs": {"street_min": 20.0}, "start": {"give": ["lockpick"]}, "crime": true,
		"steps": [
			{"text": "Case the diner while it's open", "check": "inside", "place": "diner", "open": true},
			{"text": "After closing, pick the diner's lock", "check": "unlocked_closed", "door": "door_diner", "business": "diner"},
			{"text": "Lock or wedge the door behind you", "check": "secured", "door": "door_diner", "place": "diner"},
			{"text": "Empty the till", "check": "taken", "pickup": "pickup_diner_till"},
			{"text": "Get 40 m clear, with nobody after you", "check": "away", "place": "diner", "radius": 40.0},
		],
		"turn_in": {}, "reward": {"money": 50, "street": 20.0}, "fail": [], "limit": 24.0},
	# NYC levels (NycLevel.GIVERS).
	"nyc_delivery": {"title": "Across the park", "giver": "npc_nyc_cook", "pitch": "Theo's lunch is up. He's on the 5th Avenue side of the park, take it across.",
		"needs": {"civic_min": -10.0}, "start": {"give": ["takeout"]},
		"steps": [{"text": "Give the takeout to Theo across the park", "check": "npc_has", "npc": "npc_nyc_customer", "item": "takeout"}],
		"turn_in": {}, "reward": {"money": 20, "civic": 8.0},
		"fail": [{"check": "dead", "npc": "npc_nyc_customer"}, {"check": "given_elsewhere", "npc": "npc_nyc_customer", "item": "takeout"}], "limit": 6.0},
	"nyc_fetch": {"title": "The newsstand watch", "giver": "npc_nyc_fence", "pitch": "The newsstand guy keeps a gold watch on his shelf. Bring it to me.",
		"needs": {"street_min": 0.0}, "start": {}, "crime": true,
		"steps": [{"text": "Steal the gold watch from the newsstand", "check": "stolen_from", "pickup": "pickup_nyc_watch", "item": "watch"}],
		"turn_in": {"take": "watch"}, "reward": {"money": 60, "street": 10.0}, "fail": [], "limit": 12.0},
	"nyc_getaway": {"title": "Down Fifth", "giver": "npc_nyc_crew", "pitch": "I need a ride down Fifth to 22nd, quick and quiet. You drive.",
		"needs": {"street_min": 5.0}, "start": {"follow": true}, "crime": true,
		"steps": [{"text": "Drive Dee down 5th Ave past 22nd St", "check": "npc_near", "npc": "npc_nyc_crew", "at": Vector3(-82, 0, 235), "radius": 8.0}],
		"turn_in": {}, "reward": {"money": 40, "street": 8.0},
		"fail": [{"check": "dead", "npc": "npc_nyc_crew"}, {"check": "detained", "npc": "npc_nyc_crew"}], "limit": 3.0},
}


static func row(id: String) -> Dictionary:
	return ROWS[id]


static func offered_by(npc_id: String) -> Array:
	return ROWS.keys().filter(func(id): return ROWS[id]["giver"] == npc_id)
