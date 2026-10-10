extends RefCounted
## Seed and migrated macros: named, parameterized programs. Read through Macros.
##
## Row: {params: {name: [ArgType, opts]}, goal: Pred, steps: [Step],
##       triggers: [skeleton], source: &"seed" | &"migrated", defaults?: {param: value}}
## Step: {op, as?: name, <arg>: value}. A value refers to a param as "?name",
## an earlier step's result as "#name", and the actor as "$self".

## Deeds (G5) are what anything the catalog has no behavior for becomes: one
## `act` with a deed verb whose tags reactions read.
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
	## The remedy for missing_input (Faults.DEFS): walk to the seller and buy.
	&"buy_offer": {
		"params": {
			"seller": [&"Ent", {"kind": &"person"}],
			"item": [&"Ent", {}],
			"price": [&"Int", {"lo": 0, "hi": 100000, "offer_of": "item"}],
		},
		"goal": {"has": ["$self", "?item"]},
		"steps": [
			{"op": &"go", "to": "?seller"},
			{"op": &"trade", "give": ["?price"], "get": ["?item"], "with": "?seller"},
		],
		"triggers": ["buy {item} from {seller}"],
		"source": &"seed",
	},
	&"deed_perform": {
		"params": {"where": [&"Ent", {"opt": true}], "tags": [&"Tag", {"opt": true, "list": true}], "what": [&"Text", {"opt": true, "max": 200}]},
		"defaults": {"where": "$self"},
		"steps": [{"op": &"act", "verb": &"perform", "target": "?where", "tags": "?tags", "text": "?what"}],
		"goal": {"not": {"state": ["$self", "retired"]}},
		"triggers": ["perform {what}", "juggle", "sing", "dance"],
		"source": &"seed",
	},
	&"deed_craft": {
		"params": {"where": [&"Ent", {"opt": true}], "tags": [&"Tag", {"opt": true, "list": true}], "what": [&"Text", {"opt": true, "max": 200}], "cat": [&"Cat", {"opt": true}]},
		"defaults": {"where": "$self", "cat": &"misc", "what": "something"},
		"steps": [
			{"op": &"make", "as": &"made", "cat": "?cat", "name": "?what", "tags": "?tags"},
			{"op": &"act", "verb": &"craft", "target": "#made", "tags": "?tags", "text": "?what"},
		],
		"goal": {"not": {"state": ["$self", "retired"]}},
		"triggers": ["make {what}", "build {what}", "paint {what}"],
		"source": &"seed",
	},
	&"deed_give": {
		"params": {"where": [&"Ent", {"opt": true}], "tags": [&"Tag", {"opt": true, "list": true}], "what": [&"Text", {"opt": true, "max": 200}]},
		"defaults": {"where": "$self"},
		"steps": [{"op": &"act", "verb": &"give", "target": "?where", "tags": "?tags", "text": "?what"}],
		"goal": {"not": {"state": ["$self", "retired"]}},
		"triggers": ["give {where} {what}"],
		"source": &"seed",
	},
	&"deed_take": {
		"params": {"where": [&"Ent", {"opt": true}], "tags": [&"Tag", {"opt": true, "list": true}], "what": [&"Text", {"opt": true, "max": 200}]},
		"defaults": {"where": "$self"},
		"steps": [{"op": &"act", "verb": &"take", "target": "?where", "tags": "?tags", "text": "?what"}],
		"goal": {"not": {"state": ["$self", "retired"]}},
		"triggers": ["take {what}"],
		"source": &"seed",
	},
	&"deed_hurt": {
		"params": {"where": [&"Ent", {"opt": true}], "tags": [&"Tag", {"opt": true, "list": true}], "what": [&"Text", {"opt": true, "max": 200}]},
		"defaults": {"where": "$self"},
		"steps": [{"op": &"act", "verb": &"hurt", "target": "?where", "tags": "?tags", "text": "?what"}],
		"goal": {"not": {"state": ["$self", "retired"]}},
		"triggers": ["insult {where}", "hurt {where}"],
		"source": &"seed",
	},
	&"deed_help": {
		"params": {"where": [&"Ent", {"opt": true}], "tags": [&"Tag", {"opt": true, "list": true}], "what": [&"Text", {"opt": true, "max": 200}]},
		"defaults": {"where": "$self"},
		"steps": [{"op": &"act", "verb": &"help", "target": "?where", "tags": "?tags", "text": "?what"}],
		"goal": {"not": {"state": ["$self", "retired"]}},
		"triggers": ["help {where}"],
		"source": &"seed",
	},
	&"deed_ask": {
		"params": {"where": [&"Ent", {"opt": true}], "tags": [&"Tag", {"opt": true, "list": true}], "what": [&"Text", {"opt": true, "max": 200}]},
		"defaults": {"where": "$self"},
		"steps": [{"op": &"act", "verb": &"ask", "target": "?where", "tags": "?tags", "text": "?what"}],
		"goal": {"not": {"state": ["$self", "retired"]}},
		"triggers": ["ask {where} {what}"],
		"source": &"seed",
	},
	&"deed_tell": {
		"params": {"where": [&"Ent", {"opt": true}], "tags": [&"Tag", {"opt": true, "list": true}], "what": [&"Text", {"opt": true, "max": 200}]},
		"defaults": {"where": "$self"},
		"steps": [{"op": &"act", "verb": &"tell", "target": "?where", "tags": "?tags", "text": "?what"}],
		"goal": {"not": {"state": ["$self", "retired"]}},
		"triggers": ["tell {where} {what}"],
		"source": &"seed",
	},
	&"deed_move": {
		"params": {"where": [&"Ent", {"opt": true}], "tags": [&"Tag", {"opt": true, "list": true}], "what": [&"Text", {"opt": true, "max": 200}]},
		"defaults": {"where": "$self"},
		"steps": [{"op": &"act", "verb": &"move", "target": "?where", "tags": "?tags", "text": "?what"}],
		"goal": {"not": {"state": ["$self", "retired"]}},
		"triggers": ["rearrange {where}"],
		"source": &"seed",
	},
	&"deed_destroy": {
		"params": {"where": [&"Ent", {"opt": true}], "tags": [&"Tag", {"opt": true, "list": true}], "what": [&"Text", {"opt": true, "max": 200}]},
		"defaults": {"where": "$self"},
		"steps": [{"op": &"act", "verb": &"destroy", "target": "?where", "tags": "?tags", "text": "?what"}],
		"goal": {"not": {"state": ["$self", "retired"]}},
		"triggers": ["wreck {where}"],
		"source": &"seed",
	},
	&"deed_use": {
		"params": {"where": [&"Ent", {"opt": true}], "tags": [&"Tag", {"opt": true, "list": true}], "what": [&"Text", {"opt": true, "max": 200}]},
		"defaults": {"where": "$self"},
		"steps": [{"op": &"act", "verb": &"use", "target": "?where", "tags": "?tags", "text": "?what"}],
		"goal": {"not": {"state": ["$self", "retired"]}},
		"triggers": ["use {where}"],
		"source": &"seed",
	},
	&"deed_wait": {
		"params": {"where": [&"Ent", {"opt": true}], "tags": [&"Tag", {"opt": true, "list": true}], "what": [&"Text", {"opt": true, "max": 200}]},
		"defaults": {"where": "$self"},
		"steps": [{"op": &"act", "verb": &"wait", "target": "?where", "tags": "?tags", "text": "?what"}],
		"goal": {"not": {"state": ["$self", "retired"]}},
		"triggers": ["wait", "rest", "dye my hair"],
		"source": &"seed",
	},
}
