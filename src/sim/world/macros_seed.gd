extends RefCounted
## Seed and migrated macros: named, parameterized programs. Read through Macros.
##
## Row: {params: {name: [ArgType, opts]}, goal: Pred, steps: [Step],
##       triggers: [skeleton], source: &"seed" | &"migrated"}
## Step: {op, as?: name, <arg>: value}. A value refers to a param as "?name",
## an earlier step's result as "#name", and the actor as "$self".

const ROWS := {
	&"deliver_note": {
		"params": {
			"recipient": [&"Ent", {"kind": &"person"}],
			"door": [&"Ent", {"tags": [&"door"]}],
			"home": [&"Place", {}],
			"tone": [&"Tag", {}],
			"feeling": [&"Enum", {"of": &"Ontology.CLAIMS"}],
			"body": [&"Text", {"max": 600}],
		},
		"goal": {"at": ["#letter", "?home"]},
		"steps": [
			{"op": &"make", "as": &"letter", "cat": &"paper", "name": "Letter", "text": "?body", "tags": ["?tone"]},
			{"op": &"claim", "as": &"feeling", "s": "$self", "p": "?feeling", "o": "?recipient"},
			{"op": &"set", "e": "#letter", "comp": &"text", "field": "carries", "value": "#feeling"},
			{"op": &"go", "to": "?door"},
			{"op": &"move", "e": "#letter", "to": "?home", "how": &"under_door"},
		],
		"triggers": ["write a {tone} letter to {recipient} and slip it under {door}", "leave {recipient} a note"],
		"source": &"seed",
	},
	&"spread_claim": {
		"params": {
			"subject": [&"Ent", {}],
			"predicate": [&"Enum", {"of": &"Ontology.CLAIMS"}],
			"listener": [&"Ent", {"kind": &"person"}],
		},
		"goal": {"knows": ["?listener", "#rumor"]},
		"steps": [
			{"op": &"claim", "as": &"rumor", "s": "?subject", "p": "?predicate"},
			{"op": &"go", "to": "?listener"},
			{"op": &"inform", "who": "?listener", "info": "#rumor"},
		],
		"triggers": ["start a rumor that {subject} is {predicate}", "tell {listener} that {subject} is {predicate}"],
		"source": &"seed",
	},
}
