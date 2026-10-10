class_name Faults
## Why a step cannot happen, in world terms. `template` names Fault.detail keys
## in braces. `remedy` is {} or a one-level repair: {"offers": <detail key>,
## "macro": <macro id>} means "find the nearest holder of an offer whose thing
## matches detail[offers], then run macro(seller, item) first". It never searches
## deeper than one step.

const DEFS := {
	&"out_of_reach":         {"template": "{who} can't reach {what} from here.", "remedy": {}},
	&"not_yours":            {"template": "{what} isn't yours.", "remedy": {}},
	&"no_consent":           {"template": "{who} won't agree to that.", "remedy": {}},
	&"cannot_afford":        {"template": "That costs ${need} and {who} has ${have}.", "remedy": {}},
	&"missing_input":        {"template": "Making {what} needs {input}, and there's none to hand.", "remedy": {"offers": "input", "macro": &"buy_offer"}},
	&"bad_tag":              {"template": "A {cat} can't be {tag}.", "remedy": {}},
	&"wrong_writer":         {"template": "{field} of {what} isn't something you can just change.", "remedy": {}},
	&"wrong_type":           {"template": "{field} of {what} can't be {value}.", "remedy": {}},
	&"too_big":              {"template": "{what} won't fit {how} {to}.", "remedy": {}},
	&"container_full":       {"template": "{to} is full.", "remedy": {}},
	&"no_access":            {"template": "{to} is closed to {who}.", "remedy": {}},
	&"would_contain_itself": {"template": "{what} can't go inside itself.", "remedy": {}},
	&"not_consumable":       {"template": "{what} can't be used up like that.", "remedy": {}},
	&"not_your_mind":        {"template": "Only {who} decides how {who} feels.", "remedy": {}},
	&"unknown_info":         {"template": "{who} doesn't know that.", "remedy": {}},
	&"unbounded_watch":      {"template": "That promise has no way to tell when it's kept.", "remedy": {}},
	&"guard_failed":         {"template": "{proc} can't start: {why}.", "remedy": {}},
	&"already_running":      {"template": "{proc} is already going for {subject}.", "remedy": {}},
	&"waited_out":           {"template": "Waited {minutes} minutes and it never happened.", "remedy": {}},
	&"no_route":             {"template": "There's no way to get to {to}.", "remedy": {}},
	&"verb_unavailable":     {"template": "You can't {verb} {target} right now.", "remedy": {}},
	&"unmet":                {"template": "{why}", "remedy": {}},
	&"bad_program":          {"template": "That plan doesn't hold together: {why}.", "remedy": {}},
	&"cancelled":            {"template": "Called off: {why}.", "remedy": {}},
	&"goal_unmet":           {"template": "Every step went through, but {goal} still isn't true.", "remedy": {}},
}
