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

## need -> [Option]
const OPTIONS := {}


static func choose(_mind: int, _view: Store, _now: float) -> IR.MacroCall:
	assert(false, "not implemented")
	return null
