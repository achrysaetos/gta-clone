class_name Ops
## The effect language: 21 ops, the only way the world store changes. This
## module owns op semantics: `check` says whether a step may happen in a view,
## `effect` lists the deltas it would apply. See docs/design/interpreter.md
## section 5.
##
## An arg spec is [ArgType, opts]. opts keys: "opt" (may be omitted), "list"
## (an array of the type), "kind" and "tags" (Ent constraints), "lo"/"hi"
## (Int bounds), "max" (Text length), "of" (Enum vocabulary), "cash" (a list
## item may be an Int amount of cash).
##
## crime_if maps a fault code to a Law.CRIMES key: an actor who proceeds
## despite that fault commits the crime instead of being refused.

const ARG_TYPES := [&"Ent", &"Place", &"Cat", &"Tag", &"QtyKey", &"Int", &"Text", &"Pred", &"Call", &"Enum", &"Value"]

## Vocabularies an Enum arg may name.
const ENUMS := [&"Ontology.CLAIMS", &"Ontology.EDGES", &"Ontology.COMPONENTS", &"Ops.HOWS", &"Verbs.ROWS", &"Processes.ROWS"]

## How a moved thing sits in its container.
const HOWS := [&"held", &"placed", &"inside", &"under_door", &"worn", &"walked", &"driven"]

const QTY_KEYS := [&"cash", &"units"]

const DEFS := {
	&"make": {"family": &"matter", "body": false, "minutes": 0.0,
		"args": {"cat": [&"Cat", {}], "name": [&"Text", {"max": 60}], "text": [&"Text", {"opt": true, "max": 600}],
			"tags": [&"Tag", {"opt": true, "list": true}], "qty": [&"Int", {"opt": true, "lo": 1, "hi": 100}],
			"at": [&"Ent", {"opt": true}], "from": [&"Ent", {"opt": true}]},
		"crime_if": {}, "faults": [&"missing_input", &"bad_tag", &"out_of_reach"]},
	&"set": {"family": &"matter", "body": false, "minutes": 0.0,
		"args": {"e": [&"Ent", {}], "comp": [&"Enum", {"of": &"Ontology.COMPONENTS"}], "field": [&"Text", {"max": 24}], "value": [&"Value", {}]},
		"crime_if": {}, "faults": [&"wrong_writer", &"not_yours", &"wrong_type"]},
	&"tag": {"family": &"matter", "body": false, "minutes": 0.0,
		"args": {"e": [&"Ent", {}], "tag": [&"Tag", {}], "on": [&"Int", {"lo": 0, "hi": 1}]},
		"crime_if": {&"not_yours": "vandalism"}, "faults": [&"not_yours", &"bad_tag"]},
	&"move": {"family": &"matter", "body": false, "minutes": 0.0,
		"args": {"e": [&"Ent", {}], "to": [&"Ent", {}], "how": [&"Enum", {"of": &"Ops.HOWS"}]},
		"crime_if": {&"no_access": "trespass"}, "faults": [&"out_of_reach", &"too_big", &"container_full", &"no_access", &"would_contain_itself"]},
	&"own": {"family": &"matter", "body": false, "minutes": 0.0,
		"args": {"e": [&"Ent", {}], "to": [&"Ent", {}]},
		"crime_if": {&"no_consent": "theft"}, "faults": [&"no_consent", &"out_of_reach"]},
	&"consume": {"family": &"matter", "body": false, "minutes": 2.0,
		"args": {"e": [&"Ent", {}], "n": [&"Int", {"lo": 1, "hi": 100}]},
		"crime_if": {&"not_yours": "theft"}, "faults": [&"not_consumable", &"not_yours", &"cannot_afford"]},
	&"transfer": {"family": &"value", "body": false, "minutes": 0.0,
		"args": {"key": [&"QtyKey", {}], "n": [&"Int", {"lo": 1, "hi": 100000}], "from": [&"Ent", {}], "to": [&"Ent", {}]},
		"crime_if": {&"no_consent": "theft"}, "faults": [&"cannot_afford", &"no_consent"]},
	&"trade": {"family": &"value", "body": false, "minutes": 1.0,
		"args": {"give": [&"Ent", {"list": true, "cash": true}], "get": [&"Ent", {"list": true, "cash": true}], "with": [&"Ent", {"kind": &"person"}]},
		"crime_if": {}, "faults": [&"no_consent", &"cannot_afford", &"out_of_reach"]},
	&"relate": {"family": &"social", "body": false, "minutes": 0.0,
		"args": {"a": [&"Ent", {}], "kind": [&"Enum", {"of": &"Ontology.EDGES"}], "b": [&"Ent", {}], "delta": [&"Int", {"lo": -100, "hi": 100}]},
		"crime_if": {}, "faults": [&"not_your_mind"]},
	&"claim": {"family": &"social", "body": false, "minutes": 0.0,
		"args": {"s": [&"Ent", {}], "p": [&"Enum", {"of": &"Ontology.CLAIMS"}], "o": [&"Ent", {"opt": true}]},
		"crime_if": {}, "faults": []},
	&"inform": {"family": &"social", "body": false, "minutes": 1.0,
		"args": {"who": [&"Ent", {"kind": &"person"}], "info": [&"Ent", {"kind": &"info"}], "via": [&"Ent", {"opt": true, "tags": [&"readable"]}]},
		"crime_if": {}, "faults": [&"out_of_reach", &"unknown_info"]},
	&"ask": {"family": &"social", "body": false, "minutes": 1.0,
		"args": {"who": [&"Ent", {"kind": &"person"}], "what": [&"Call", {}]},
		"crime_if": {}, "faults": [&"out_of_reach", &"no_consent"]},
	&"say": {"family": &"social", "body": false, "minutes": 0.0,
		"args": {"line": [&"Text", {"max": 200}]},
		"crime_if": {}, "faults": []},
	&"commit": {"family": &"time", "body": false, "minutes": 0.0,
		"args": {"parties": [&"Ent", {"list": true}], "pred": [&"Pred", {}], "window": [&"Int", {"list": true, "lo": 0, "hi": 10080}],
			"kept": [&"Call", {}], "broken": [&"Call", {}], "open": [&"Int", {"opt": true, "lo": 0, "hi": 1}], "reward": [&"Text", {"opt": true, "max": 80}]},
		"crime_if": {}, "faults": [&"no_consent", &"unbounded_watch"]},
	&"goal": {"family": &"time", "body": false, "minutes": 0.0,
		"args": {"who": [&"Ent", {"kind": &"person"}], "call": [&"Call", {}], "until": [&"Pred", {}]},
		"crime_if": {}, "faults": [&"no_consent"]},
	&"start": {"family": &"time", "body": false, "minutes": 0.0,
		"args": {"proc": [&"Enum", {"of": &"Processes.ROWS"}], "subject": [&"Ent", {}], "params": [&"Value", {"opt": true}]},
		"crime_if": {}, "faults": [&"guard_failed", &"already_running"]},
	&"stop": {"family": &"time", "body": false, "minutes": 0.0,
		"args": {"proc_ent": [&"Ent", {"kind": &"process"}]},
		"crime_if": {}, "faults": [&"not_yours"]},
	&"wait": {"family": &"time", "body": false, "minutes": 0.0,
		"args": {"until": [&"Pred", {}], "max_minutes": [&"Int", {"lo": 1, "hi": 10080}]},
		"crime_if": {}, "faults": [&"waited_out"]},
	&"go": {"family": &"body", "body": true, "minutes": 0.0,
		"args": {"to": [&"Ent", {}]},
		"crime_if": {&"no_access": "trespass"}, "faults": [&"no_route", &"no_access"]},
	&"act": {"family": &"body", "body": true, "minutes": 0.0,
		"args": {"verb": [&"Enum", {"of": &"Verbs.ROWS"}], "target": [&"Ent", {}], "held": [&"Ent", {"opt": true}]},
		"crime_if": {}, "faults": [&"out_of_reach", &"verb_unavailable"]},
	&"require": {"family": &"control", "body": false, "minutes": 0.0,
		"args": {"pred": [&"Pred", {}], "else": [&"Text", {"opt": true, "max": 120}]},
		"crime_if": {}, "faults": [&"unmet"]},
}

## Steps in one program: model-composed and authored.
const MAX_COMPOSED := 8
const MAX_AUTHORED := 24


## Whether `step` may happen now in `view`, including writer-class checks. null = ok.
static func check(_step: IR.Step, _actor: int, _slots: Dictionary, _view: Store) -> IR.Fault:
	assert(false, "not implemented")
	return null


## The deltas `step` would apply, each carrying `stamp`.
static func effect(_step: IR.Step, _actor: int, _slots: Dictionary, _view: Store, _stamp: int) -> Array[IR.Delta]:
	assert(false, "not implemented")
	return []
