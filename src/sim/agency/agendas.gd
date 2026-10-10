class_name Agendas
## What minds want, as scored options per need. One mind per frame, plus a wake
## when a need crosses a threshold. No search.
##
## Option := {id, macro, serves: need, pre: Pred, terms: [[term, arg?, weight]]}
## score  := sum(weight * term(mind, binding)) + noise(hash(eid, game_hour))
## A mind whose top need has no feasible option posts an open commitment (Leads).

## Each term with the template that explains a choice or a refusal.
const TERMS := {
	&"relief": "it would ease {need}",
	&"cost": "it costs ${price}",
	&"risk": "{who} might be seen",
	&"shame": "{who} is too proud",
	&"distance": "it's {meters} m away",
	&"effort": "it takes {minutes} minutes",
	&"relation": "{who} trusts {other}",
	&"belief": "{who} heard {claim}",
	&"obligation": "{who} promised",
	&"time_fit": "it's {hour}",
	&"social_proof": "{count} others are doing it",
}

## need -> [Option]. Phase 2 scores options; choosing among them (W3) comes
## with Consent.
const OPTIONS := {
	&"hunger": [
		{"id": &"eat_out", "macro": &"eat_at", "serves": &"hunger", "pre": {},
			"terms": [[&"relief", "", 1.0], [&"distance", "?venue", 1.0], [&"belief", "?venue", 1.0]]},
	],
}


static func option(need: StringName, id: StringName) -> Dictionary:
	for o in OPTIONS.get(need, []):
		if o["id"] == id:
			return o
	return {}


## Sum of weight x term for this mind with `binding` (param name -> eid).
static func score(mind: int, opt: Dictionary, binding: Dictionary, view: Store) -> float:
	var s := 0.0
	for t in opt["terms"]:
		var arg: int = binding.get(String(t[1]).trim_prefix("?"), -1)
		s += float(t[2]) * term(t[0], mind, arg, view)
	return s


## One scoring term, roughly -1..1.
static func term(name: StringName, mind: int, arg: int, view: Store) -> float:
	match name:
		&"relief":
			var body := view.node_of(mind) as Humanoid
			return body.hunger / 100.0 if body else 0.0
		&"distance":
			return -minf(view.distance(mind, arg) / 200.0, 1.0)
		&"belief":
			var b := 0.0
			for info in view.edges(mind, &"knows"):
				var c := view.get_c(info, &"claim")
				if c.get("s", -1) == arg:
					b += Reactions.CLAIM_VALENCE.get(c.get("p", &""), 0.0) * float(view.edges(mind, &"knows")[info])
			return b
	return 0.0



static func choose(_mind: int, _view: Store, _now: float) -> IR.MacroCall:
	assert(false, "not implemented")
	return null
