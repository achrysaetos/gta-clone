# Candidate B: the Ledger (fact store, rules, planner, model as game master)

## Problem

The player wants to do and say anything and have the world answer. Today every outcome is a hand-written branch. There are 32 verb rows with method-name effects (src/sim/verbs.gd:8-42), 18 dialogue ACTIONS (dialogue.gd:20-42), 6 job rows with a 13-case `_check` match (career.gd:197-240), and storyteller `_pre_/_run_/_done_` triples (storyteller.gd:118-157). The same state lives in five places. Money is on Humanoid and Economy. Regard is split between `opinions`, faction `standing` and `Career.regard_bonus`. Promises live in private brain fields, and most of those are unsaved: `story`, `_meet`, `_following`, `_pending_crimes` (npc_brain.gd:103, 116). A new thing such as a love letter has no place to live, so nothing can react to it.

The constraints that shape the design are these. Headless p95 must stay under 4 ms, and it is already at 4.1 to 4.3 ms (life.md:183-187). The model is Qwen 4B at a 6 s median (dialogue.md:215). It is weak at open-ended compilation, so it cannot sit on a frame path. Tests must be deterministic through a backend and tapes (dialogue_tape.gd). Persistence works by id, and persistent things are never freed (save_system.gd:4-5). Bodies have no will (humanoid.gd:3-4).

This candidate makes one bet. **The world is a database of facts, and every consequence is a rule over facts.** The model never writes programs. It names a goal and describes new things. A planner over operator rows turns goals into actions. Generic rules turn facts into perception, law, economy, needs and social reactions. A new thing gets behavior from the first moment, because its kind inherits rules from a base category. Breadth grows when the model's descriptions become new facts, and those facts trigger rules that already exist.

## Usage (caller's view)

### Quickstart

```gdscript
# Read the world. Patterns are triples. "?x" is a variable. A 4th element scopes the clause to a mind.
var hungry := Ledger.ask([["?p", "hunger", "?h"], ["?h", ">", 60.0], ["?p", "cash", "?c"], ["?c", "<", 1]])
# -> [{"?p": &"res_07", "?h": 75.0, "?c": 0}]

Ledger.value(&"npc_ped_2", &"home")                 # -> &"apt_3"
Ledger.has(&"diner", &"status", &"closing", &"npc_ped_1")   # does Jonah believe it?

# Change the world. Only through operators (embodied, checked) or proposals (validated ops).
var r := Ledger.propose(&"player", [Op.describe(&"lemonade", &"isa", &"drink")], &"intent_41")
# r.ok, r.refusal ("You have no paper."), r.ops_applied

# Watch facts from a node view (doors, pickups, labels). Called after the delta is committed.
Ledger.watch(&"door_apt3", &"locked", _on_locked_changed)

# Explain any fact by walking its cause chain in the log.
Ledger.explain(&"npc_ped_2", &"regard", &"player")
# -> ["Priya read an unsigned love letter in her apartment (09:10)", "She guessed it was you: you were seen at her door (08:55)"]
```

### Call site 1: the player types or says something (src/ui/intent_bar.gd, src/sim/gm/talk.gd)

```gdscript
func _on_submit(text: String) -> void:
	var interp: Interpretation = await Interpreter.interpret(Game.player, text, Interpreter.Mode.DO, null)
	_card.show(interp.summary, interp.refusal)   # "Write a love letter (romantic, unsigned) -> slip it under Priya's door"
	if interp.ok and await _card.confirmed():
		Interpreter.enact(interp)                # goals land on the player's Agenda; the body walks and acts
```

Speech uses the same entry point with `Mode.SAY` and a listener. The listener's reply line is generated after the engine decides what the listener does, so the line matches the outcome.

### Call site 2: a brain picks its next step (src/actors/npc_brain.gd)

```gdscript
func _physics_process(delta: float) -> void:
	# ... existing DEAD / riding / inside / knocked guards ...
	if _agenda.tick(delta, body):       # executing a plan step: steer, wait, or Verbs-equivalent Ledger.act
		return
	match state:                        # reflex states stay (FLEE, COWER, PURSUE, CONFRONT...)
		...

# Agenda replans only when its goal set or a watched precondition changes, never per frame.
```

### Call site 3: a rule row (src/sim/ledger/rules/needs.gd)

```gdscript
const RULES := [
	{"id": "hunger_wants_food",
	 "when": [["?p", "hunger", "?h"], ["?h", ">", 60.0]],
	 "unless": [["?p", "wants", "fed"]],
	 "then": [["want", "?p", "fed", {"pri": "?h / 100"}]]},
]
```

## Shape

### 1. Data structures first

**Entity.** An entity is only an id (StringName). Everything about it is facts. Existing persist_ids are entity ids (`npc_ped_2`, `door_diner`, `career`). New entities get deterministic ids, `hash(cause_id, index)`, so replay never duplicates them (per make-operations-idempotent).

**Fact.** One row in one store.

```gdscript
class_name Fact extends RefCounted
var seq: int            ## monotonic, assigned on commit; total order for determinism
var s: StringName       ## subject entity
var p: StringName       ## predicate, must be a PREDICATES row
var o: Variant          ## entity id (StringName), or literal: float / String / bool / Array (pattern literal)
var since: float        ## Game.sim_time at assert
var until: float        ## INF unless transient (mood rows, rumors decay); scheduler retracts at until
var conf: float         ## 1.0 in the world store; belief confidence in a Mind
var src: StringName     ## who told me (Mind only) or &"" in the world store
var cause: int          ## log index of the op that produced it
```

**Predicate table.** `src/sim/ledger/predicates.gd` declares every predicate. The table is what makes facts safe. It is the single source of truth for cardinality, who may write, conservation, salience and the explanation template.

```gdscript
## writer: who may change it.
##   &"describe" - anyone, including the model directly (content, sentiment, name, tags, isa of a NEW kind)
##   &"operator" - only an operator post-condition (embodied, reach and capability checked)
##   &"rule"     - only a derive rule (regard, mood, crime, status changes)
##   &"sensor"   - only a physical adapter (in-place membership, injured, dead)
const PREDICATES := {
	&"isa":          {"card": ONE,  "writer": &"describe", "type": TYPE_STRING_NAME},
	&"in":           {"card": ONE,  "writer": &"sensor",   "salience": 0.1, "explain": "{s} is in {o}"},
	&"held_by":      {"card": ONE,  "writer": &"operator", "salience": 0.4, "explain": "{o} has {s}"},
	&"cash":         {"card": ONE,  "writer": &"operator", "conserved": true, "type": TYPE_FLOAT},
	&"stock":        {"card": ONE,  "writer": &"operator", "conserved": true, "type": TYPE_FLOAT},
	&"owner":        {"card": ONE,  "writer": &"operator", "salience": 0.3},
	&"locked":       {"card": ONE,  "writer": &"operator", "type": TYPE_BOOL, "explain": "{s} is locked"},
	&"hunger":       {"card": ONE,  "writer": &"rule",     "type": TYPE_FLOAT},
	&"regard":       {"card": KEYED, "writer": &"rule",    "type": TYPE_FLOAT},   ## (a, regard, b) keyed by o
	&"relation":     {"card": KEYED, "writer": &"rule"},
	&"status":       {"card": ONE,  "writer": &"rule", "values": [&"open", &"closing", &"closed", &"hiring", &"sold_out"], "salience": 0.8},
	&"content":      {"card": ONE,  "writer": &"describe", "type": TYPE_STRING},
	&"sentiment":    {"card": ONE,  "writer": &"describe", "values": [&"romantic", &"grateful", &"hostile", &"apologetic", &"threatening", &"neutral"]},
	&"addressed_to": {"card": ONE,  "writer": &"describe"},
	&"wants":        {"card": MANY, "writer": &"rule"},       ## goal facts, o is a goal id
	&"commitment":   {"card": MANY, "writer": &"rule"},
	# ~70 rows total (listed in section 9)
}
```

**Kinds.** Kinds are entities too. `(lemonade, isa, drink)` is a fact. `src/sim/ledger/kinds.gd` seeds about 45 base categories with default properties, mesh category and icon. A base kind's properties are facts on the kind entity, and lookup walks `isa`. So a new kind inherits every rule and operator that matches its ancestors.

```gdscript
const BASE := {
	&"thing":     {"isa": &"", "mesh": &"crate", "props": {}},
	&"item":      {"isa": &"thing", "props": {"liftable": true}},
	&"document":  {"isa": &"item", "mesh": &"paper", "props": {"flat": true, "readable": true, "made_from": {&"paper": 1}, "tool": &"writes"}},
	&"drink":     {"isa": &"item", "mesh": &"cup", "props": {"drinkable": true, "nutrition": 10.0, "price": 2.0}},
	&"stall":     {"isa": &"thing", "mesh": &"stall", "props": {"sells": true, "needs_surface": true, "commercial": true}},
	&"claim":     {"isa": &"information", "props": {}},
	&"group":     {"isa": &"thing", "mesh": &"", "props": {"has_members": true}},
	&"place":     {"isa": &"thing", "props": {}},
	# ... person, food, container, furniture, tool, garment, sign, money, building, institution, debt ...
}
```

Existing tables become kind rows at seed. `Items.DEFS` rows become kinds under item, food and drink. `Destructible.KINDS` rows become kinds under furniture. Their property keys become facts on the kind entity.

**Stores.** There are two kinds of store.
- The world `FactStore`. It holds the truth for everything except kinematics. One writer, `Ledger.commit`, runs on the main thread. Indexes cover the dominant access patterns: `(s,p) -> facts`, `(p,o) -> facts`, `p -> facts`, and `kind -> entities` via the isa closure.
- One `Mind` per agent. It is a small FactStore of beliefs with `conf` and `src`, capped at 96 facts with LRU by salience. Minds are per-actor state. Nothing writes another actor's mind except through the `inform` op that Ledger commits (per separate-before-serializing-shared-state). A rumor is a belief with no matching world fact.

**Log.** Every committed op appends `{seq, t, op, args, cause: rule_id | intent_id | operator_id}`. The log is a ring of 4096 for `explain`. Per-intent histories are kept compact on the intent fact. The log is not the save format.

**Goal.** A goal is a fact `(agent, wants, g17)` plus facts on g17: `(g17, pattern, [[...]])`, `(g17, pri, 0.75)`, `(g17, due, t)`, `(g17, from, intent_41 | rule_id)`. Goals persist because they are facts. That fixes "story and _meet are unsaved" for free.

**Commitment.** A commitment is an entity of kind `commitment` with facts `debtor`, `creditor`, `terms` (a pattern literal), `window` ([from, to] or a recurrence), `on_kept` and `on_broken` (op lists), and `state` (pending, kept or broken, monotonic). Jobs, shifts, debts, appointments, `stay_quiet`, `follow` and story errands all become rows of this one shape.

### 2. The effect language (ops)

There are eleven ops, and each is an Array whose first element is the op name. Rules emit them, operators emit them, and the model may propose only the `describe`-class ones directly.

```
op       := ["assert", s, p, o, attrs?]        writer check by PREDICATES
          | ["retract", s, p, o?]
          | ["adjust", s, p, delta, clamp?]   numeric; conserved preds refuse adjust
          | ["transfer", pred, from, to, amount]   conserved; refuses if from < amount
          | ["create", kind, id_hint, facts]  deterministic id; kind must resolve via isa
          | ["inform", speaker, listener, fact_pattern, truthful]  writes listener's Mind via hear rules
          | ["want", agent, goal_pattern, attrs]          creates goal entity + wants fact
          | ["commit", template_id | terms_dict, parties] creates commitment + watcher
          | ["crime", type, actor, victim_faction]        -> Law.commit (keeps witnesses)
          | ["after", seconds, [op...]]                   timer entity (persisted as facts)
          | ["emit", signal_name, args]                   Events bridge for nodes/HUD
attrs/o may be expressions: "?h / 100", "min(?c, 30)". A tiny evaluator, no calls.
```

Invariants live in `Ledger.commit`, not in callers.
- Conservation. `transfer` is the only way to change a `conserved` predicate, apart from declared sources and sinks (wages from a business account, the world's "outside" account for imports). A property test sums each conserved predicate before and after every commit.
- Writer class. A model proposal containing an op on an `operator`, `rule` or `sensor` predicate is refused at the boundary (per boundary-discipline).
- Referential integrity. Every entity id in an op must exist or be created earlier in the same batch.
- Cardinality. A ONE assert replaces the old value in the same commit, so there is no window with two values.

### 3. Rules (derive, operators, methods) as one row family

All three rule kinds share the pattern matcher and the op evaluator.

**Derive rules** are forward and instantaneous, or timed with `every` or `after`. They are indexed by the predicates in their `when` clauses (a Rete-lite trigger table: `pred -> [rule]`). A committed delta re-evaluates only the rules triggered by that delta's predicate. The delta fact is bound first (semi-naive join), so a rule never scans the store.

```gdscript
## src/sim/ledger/rules/perception.gd
{"id": "notice_addressed_item",
 "when": [["?me", "in", "?room"], ["?x", "in", "?room"], ["?x", "addressed_to", "?me"]],
 "unless": [["?x", "seen", true, "?me"]],
 "then": [["inform", "?room", "?me", ["?x", "*", "*"], true]]},   # copy all describe-facts of ?x into her mind

## src/sim/ledger/rules/social.gd
{"id": "romantic_overture",
 "when": [["?l", "sentiment", "romantic", "?me"], ["?l", "author", "?a", "?me"], ["?me", "regard", "?a", "?r"]],
 "then": [["adjust", "?me", "regard", "?a", "romance_delta(?me, ?r)"],
          ["assert", "?me", "mood", "flattered", {"until": "+6h", "n": 8}],
          ["want", "?me", ["respond_to", "?a", "?l"], {"pri": 0.4}]]},

## src/sim/ledger/rules/law.gd: replaces trespass timer, mugging special case, etc.
{"id": "theft",
 "when": [["?x", "held_by", "?a"], ["?x", "owner", "?o"]], "delta": ["?x", "held_by", "?a"],
 "unless": [["?o", "consents", ["give", "?x", "?a"]], ["?a", "is", "?o"]],
 "then": [["crime", "theft", "?a", "faction_of(?o)"]]},
```

**Operators** are embodied actions. They are the migrated `Verbs.ROWS`, extended to roughly 60. An operator row has typed parameters, preconditions as patterns, a reach requirement, a duration, a body animation key, a crime and post ops. Missing reach is satisfied by the planner inserting `go`. Nodes animate the result by watching facts. `Verbs.perform` becomes `Ledger.act`, which re-checks preconditions at execution time.

```gdscript
## src/sim/agency/operators.gd
{"id": "write", "params": {"doc": &"document", "to": &"person"},
 "pre": [["?paper", "held_by", "?self"], ["?paper", "isa*", "paper"], ["?pen", "held_by", "?self"], ["?pen", "writes", true]],
 "reach": null, "duration": 6.0, "anim": &"write",
 "post": [["retract", "?paper", "held_by", "?self"], ["create", "?doc.kind", "?doc", {"held_by": "?self", "author": "?self", "addressed_to": "?to"}]]},
{"id": "slip_under", "params": {"x": &"item", "door": &"door"},
 "pre": [["?x", "held_by", "?self"], ["?x", "flat", true], ["?door", "open", false]],
 "reach": "?door", "duration": 1.2, "anim": &"crouch_place", "noise": 1.0,
 "post": [["assert", "?x", "in", "inner_room(?door)"], ["retract", "?x", "held_by", "?self"]]},
{"id": "buy", "params": {"x": &"item", "from": &"thing"},
 "pre": [["?x", "for_sale", true], ["?x", "price", "?pr"], ["?self", "cash", "?c"], ["?c", ">=", "?pr"]],
 "reach": "?from", "duration": 1.0,
 "post": [["transfer", "cash", "?self", "owner_of(?x)", "?pr"], ["assert", "?x", "held_by", "?self"], ["assert", "?x", "owner", "?self"]]},
{"id": "ask", "params": {"who": &"person", "req": &"pattern"},   # speech-as-action for NPCs; resolved by ?who's decide rules
 "pre": [["?who", "awake", true]], "reach": "?who", "duration": 3.0, "anim": &"talk",
 "post": [["inform", "?self", "?who", ["?self", "requests", "?req"], true]]},
```

**Methods** decompose goals, HTN style. A method row is `{goal, when, steps: [subgoal | operator], cost}`. About 40 base methods ship. Learned methods (section 5) are rows of the same shape, with `src: learned`.

```gdscript
## src/sim/agency/methods.gd
{"id": "fed_by_buying", "goal": ["?self", "fed"], "cost": "price_of_cheapest_food(?self) / 5",
 "steps": [["has_food", "?self"], ["op", "eat", "?food"]]},
{"id": "food_by_buying", "goal": ["has_food", "?self"],
 "when": [["?self", "cash", "?c"], ["?f", "isa*", "food"], ["?f", "for_sale", true], ["?f", "price", "?p"], ["?c", ">=", "?p"]],
 "steps": [["op", "buy", "?f", "seller_of(?f)"]], "cost": 2.0},
{"id": "food_by_asking_friend", "goal": ["has_food", "?self"],
 "when": [["?self", "relation", "?fr"], ["?fr", "close", true]],
 "steps": [["op", "ask", "?fr", ["give", "food", "?self"]], ["wait_for", ["?any", "held_by", "?self"], "10m"]],
 "cost": "3 + trait(?self, 'proud') * 4"},
{"id": "food_by_stealing", "goal": ["has_food", "?self"],
 "when": [["?f", "isa*", "food"], ["?f", "owner", "?o"]],
 "steps": [["op", "take", "?f"]], "cost": "12 * trait(?self, 'honest') + law_risk(?self, ?f) - hunger_urgency(?self)"},
```

### 4. Interpreter loop (player intent to world)

The model fills frames. It never writes ops for embodied or rule predicates, and it never writes rules.

```gdscript
## src/sim/gm/frames.gd: twelve frames; each slot is an enum built from retrieval at call time.
const FRAMES := {
	&"make":    {"slots": {"name": TEXT_SHORT, "base": KIND_ENUM, "tags": TAG_SET, "content": TEXT_LONG?, "for": ENTITY?}},
	&"deliver": {"slots": {"what": ENTITY_OR_REF, "to": ENTITY, "via": [&"hand", &"under_door", &"mailbox", &"leave_at"]}},
	&"set_up":  {"slots": {"name": TEXT_SHORT, "base": KIND_ENUM, "sells": NEW_OR_KIND?, "price": NUM?, "at": PLACE}},
	&"go":      {"slots": {"to": PLACE_OR_ENTITY}},
	&"get":     {"slots": {"what": KIND_OR_ENTITY, "how": [&"any", &"buy", &"take", &"steal", &"ask"]}},
	&"use":     {"slots": {"operator": OPERATOR_ENUM, "args": ENTITY_LIST}},
	&"inform":  {"slots": {"subject": ENTITY, "pred": PRED_ENUM_FOR(subject), "value": VALUE_ENUM_FOR(pred), "to": ENTITY}},
	&"ask":     {"slots": {"what": REQUEST_ENUM, "of": ENTITY, "argument": TEXT_LONG?}},
	&"promise": {"slots": {"terms": TERMS_TEMPLATE_ENUM, "args": ENTITY_LIST, "by": TIME?}},
	&"trade":   {"slots": {"give": ENTITY_LIST, "get": ENTITY_LIST, "with": ENTITY}},
	&"attack":  {"slots": {"target": ENTITY, "how": [&"punch", &"weapon", &"shove"]}},
	&"social":  {"slots": {"act": [&"compliment", &"insult", &"apologize", &"flirt", &"threaten", &"joke", &"comfort"], "to": ENTITY}},
}
```

The pipeline has five stages, and each stage is one small constrained call or none.

1. **Normalize and cache lookup (no model).** Lowercase the text. Replace known entity names and pronouns with typed placeholders: `write a love letter to <person:0> and slip it under <poss:0> door`. On a hit in `FrameCache` (user:// plus an in-save copy), skip to step 4 with the slots rebound.
2. **Split and classify.** One call with schema `{"clauses": [{"text": str, "frame": enum(12)}], maxItems: 3}`. The output is about 40 tokens.
3. **Slot fill per clause.** One call per clause. The schema is generated from the frame and from `Retrieval.scope(actor)`. ENTITY enums are the 20 nearest or known entities by name, PLACE is the known places, KIND_ENUM is the 45 base kinds, and PRED_ENUM_FOR(subject) is the predicates a subject's kind declares as talkable. Free text is limited to `name`, `content` and `argument`, and that text only becomes `describe` facts.
4. **Ground (engine, no model).** Each frame maps to goal patterns and describe-facts through a per-frame compiler: a pure function from a FilledFrame to `{goals, describe_ops}`. `make` becomes `create`-class describe ops plus the goal `[?new, exists_held_by, actor]`. `deliver` becomes the goal `[?x, in|held_by, target_container]` with a method hint from `via`.
5. **Plan (engine).** `Planner.plan` runs against a copy-on-write view. It either returns a plan (a list of operator steps with bound args, durations and the estimated finish time), or a refusal tree whose leaves are unmet facts rendered by predicate `explain` templates, with the cheapest fix suggested: "You need paper. Marta sells a notepad for $2."

A confirmation card shows the plan summary. Enter runs it. The card is also the learning signal for the cache. Enacting puts the goals on the actor's `Agenda`. The PlayerController executes the agenda as an autopilot that any movement input cancels. The body walks, crouches and places.

**Speech** uses the same pipeline with `Mode.SAY`. The listener resolves the frame through its own decide rules: `hear_claim`, `consider_request`, `consider_hire`, `take_offense`. Then a separate free-text call writes the listener's line from `{listener persona, the decision just made, the speaker's line}`. That call's output is shown and never parsed into effects. Dialogue ACTIONS disappear. `sell` becomes a `trade` frame resolved by a decide rule, and `follow` becomes a commitment.

**Novel kinds.** `make` and `set_up` may introduce a name the cache has never seen. The model picks `base` from the KIND_ENUM and `tags` from a closed tag set (flat, edible, drinkable, readable, wearable, sells, plays_music, sentimental, valuable, fragile, ...). The engine asserts `(lemonade, isa, drink)` and the tags. That is the whole extension mechanism. A lemonade is drinkable, priced and sellable because drink and stall rules already exist.

### 5. Learned methods (breadth grows with play)

When a frame grounds to a goal that no method satisfies, but the model's clause list implies an ordering (for example "go to shop, buy lemons, go to park, set up stand"), the engine records a learned method. The goal pattern is generalized by replacing ids with typed vars of their nearest base kind. The steps are subgoals that the planner already solved. A learned method is admitted only after the planner reaches the goal with it in a dry run. It carries `uses` and `fails`, and is demoted when `fails > uses`. Later players, and NPCs, use the method with no model call. An NPC whose goal has a learned method can pursue it. Novel player behavior therefore teaches the world.

### 6. Validation and repair

The boundary sits in exactly one place, `Interpreter.parse(raw, schema) -> FilledFrame | ParseError`, which is the successor to `Dialogue.validate` (dialogue.gd:248-273). Everything inside trusts typed frames.

- A schema failure, an unknown id or an out-of-enum value triggers one repair call. That call gets the error in world terms ("there is no one called Pria nearby; did you mean Priya or Jonah?") and a narrowed enum.
- If the repair call fails too, the ScriptedOracle keyword rows run. They are the existing `INTENTS` lifted onto frames.
- If that fails, the reply is "I don't know how to do that" plus the two nearest frames as clickable suggestions.
- Plan refusals are not errors. They are world explanations, and the card shows them.
- `Ledger.act` revalidates every operator's preconditions when it executes. A plan made at seq N that meets a different world at execution fails that step, and the Agenda replans once before reporting.

### 7. Reaction model

NPCs react to anything through three generic mechanisms. None of them is specific to an entity.

1. **Perception is a rule family, not code.** Each committed op has a location: the place of its subject, or of its actor. A salient op (predicate salience times attrs) notifies the agents whose `in` fact equals that place, read from the `(p,o)` index on `in`. A sight check runs lazily, only when salience times distance demands it. Each notified agent's Mind receives the op's describe-level facts through the `inform` path, with conf 1 and src `seen`. Crimes keep the existing `Law.commit -> Events.crime_committed -> _on_crime` path for pursuit, but the witness decision (report, flee or confront) moves to rules in `rules/law.gd` that read the Mind.
2. **Appraisal through kinds and tags.** Belief rules match on `isa*` and tags (`romantic_overture`, `gift_received`, `threat_received`, `business_threatened`). Every new thing with a known base and tags is appraised by these rules at once.
3. **Model appraisal for free text, off the frame, optional.** When a significant NPC reads text content (a letter or a sign), Oracle may run a 4-field enum appraisal: `{tone, sincerity 1-5, request enum, mentions entity enum}`. The result arrives as describe-facts on the document in that NPC's Mind. The rules then refine the reaction. Without the model, the tags from the author's own frame stand in. The cache key is a content hash.

NPC decisions are goals plus planning. Need rules, decide rules and storyteller rules assert `wants`. `Agenda` picks the top goal by `pri` with hysteresis, asks the Planner, and executes steps through the same `Ledger.act` the player uses. That closes verbs-5. It also deletes the special cases in grounding §2: `_buy_food`, mugging, busker tips, vendor locking, `strike`, and the decision inside `_give`. Reflex states (FLEE, COWER, PURSUE, CONFRONT, SURRENDER) stay as the brain's fast layer, because they are kinematic and per frame.

### 8. Demand generation (things to do)

Demand comes from the same rules, so it has no separate content pipeline.

- **Needs** (hunger, sleep, lonely, cash below rent) create goals per agent.
- **Unmet goals become requests.** A planner failure whose cheapest unmet leaf is something another agent could supply asserts `(npc, requests, pattern, {reward})`. Talking to that NPC surfaces it ("I haven't eaten all day"), and a request board lists the ones the player has heard about. Delivery, debt and fetch jobs fall out of this as cases, not as rows.
- **Factions.** Territory is facts: `(park, territory_of, city)` and `(block_2, territory_of, crew)`. Faction agenda rules run on the hourly beat. Examples: "if a rival's stall is in my territory, want it gone", "if my business revenue is below rent for 2 days, status closing", and "if the crew is short of cash, plan a score". They assert goals on members.
- **Storyteller** becomes rules with `every: 1h` over the existing tension fact. Each `EVENTS` row's `_pre_` becomes a `when`, `_run_` becomes `then` (mostly `want` and `commit`), and `_done_` becomes the commitment's terms. Errands now persist and explain themselves.
- **Economy processes.** A business's revenue, staff need (`status hiring` when staff are under the needed count) and stock are rules. That is how "Sal is hiring" becomes true without being authored.

### 9. Model size

| piece | count at ship | notes |
|---|---|---|
| predicates | ~70 | spatial 6, possession 6, conserved 3, body/need 8, social 10, business 8, describe 12, goal/commitment 9, law 4, time 4 |
| base kinds | ~45 | plus every Items/Destructible row folded in (~40) |
| derive rules | ~120 | perception 12, law 18, economy 20, needs 10, social 30, commitments 10, storyteller 12, faction 8 |
| operators | ~60 | 32 migrated verbs + talk/ask/inform/write/slip_under/serve/work_shift/place/set_up/eat_meal/pay/tip/rob/attack/enter/wait_for/go |
| methods | ~40 base | plus learned |
| frames | 12 | closed |
| facts at runtime | ~5k (micro), ~8k (NYC) | 40 agents x ~40, ~400 props x ~6, ~60 places, kinds ~85 x ~5 |
| mind size | <= 96 beliefs per agent | LRU by salience |

### 10. Persistence

`Ledger` is a registered entity (persist_id `ledger`, a child of Economy like Life and Career, so every level gets one). The world rebuilds from its seed first, and seed facts are regenerated, not saved (per life.gd:108-112). `save_state` writes the diff against the seed: asserted facts whose cause is not `seed`, retracted seed facts, the Minds, pending timers as facts, and learned methods and kinds in the save. Ops are idempotent under replay because created ids are deterministic and ONE-cardinality asserts converge. `load_state` applies the diff in seq order, then rebuilds indexes and watchers. Node views read their facts in `after_load`.

Novel embodied entities (a stand, a letter) have no scene node until `Manifest` spawns one. Manifest watches `(?e, in | held_by, *)` for entities without nodes and builds a category mesh, a Label3D with the name and price, and an icon from the kind's `mesh`. Manifest nodes are views, so they need no persist_id, and the persistence rule holds. Consumed entities get `(e, state, gone)` and are hidden, never freed.

Learned methods also go to `user://learned_methods.json`, shared across saves. Tests run with an empty learned store unless a fixture loads one.

### 11. Ownership of state: the Ledger is the source of truth

Kinematics stay on nodes: position, velocity, hp and animation. All other state moves into facts, in one wave per family (per migrate-callers-then-delete-legacy-apis).

- `Humanoid.money` and `Economy.accounts` become `cash`.
- `inventory`, `carrying` and `stolen` become `held_by`, `carried` and `owner`.
- `Door.locked/open` and `Pickup.taken/owned` become facts that the nodes watch.
- `opinions`, faction `standing` and `regard_bonus` become `regard`, with faction regard as `(faction, regard, a)` and a derived `effective_regard` function in one place.
- `Life.relations`, `mood_rows`, `traits` and `sleep/lonely` become facts. `Career.jobs` becomes commitments. `Storyteller.tension` becomes a fact.

The sensor adapters are `Sensor` (src/sim/ledger/sensor.gd). Each place and interior AABB gets an Area3D. Enter and exit become `in` facts, so membership is event-driven, not polled. `Events.damaged/died/noise/prop_broken` become facts (`injured`, `dead`, `heard`, `broken`). `near(a, b)` is a computed predicate, evaluated on demand from positions and never stored. This is the one place facts and physics meet.

### 12. Interface depth

The public surface is five calls: `Ledger.ask/value/has`, `Ledger.propose/act`, `Ledger.watch`, `Ledger.explain`, plus `Interpreter.interpret/enact` and `Agenda.pursue/tick`. They hide the indexes, delta joins, writer classes, conservation, cardinality, timers, the isa closure, mind scoping, perception fan-out, planning, retrieval, schema generation, repair, caching and learning. No caller sees a Fact object's indexes, a model response or a JSON schema. `Oracle` returns only `FilledFrame`, `Appraisal` or `String` (per boundary-discipline, so no wire types leak).

## Type and signature sketch

### Module map

```
src/sim/ledger/
  ledger.gd          # persist entity: FactStore + Minds + commit + watchers + log + explain
  fact_store.gd      # indexes, ask/value/has, copy-on-write view for planning
  pattern.gd         # Pattern parse/compile, Binding, guard + expression evaluator (pure)
  engine.gd          # trigger table, delta agenda, derive rule firing (pure over a store)
  scheduler.gd       # timers, `every` beats, `until` expiry; min-heap by sim_time
  predicates.gd      # PREDICATES table
  kinds.gd           # BASE kinds + seed from Items.DEFS / Destructible.KINDS
  sensor.gd          # Area3D membership, Events -> facts, near()
  seed.gd            # world -> seed facts (places, people, homes, owners, ties)
  rules/{perception,law,economy,needs,social,commitments,storyteller,faction}.gd
src/sim/agency/
  operators.gd       # OPERATORS rows (Verbs.ROWS migrated)
  methods.gd         # METHODS rows
  planner.gd         # HTN over a view; returns Plan | Refusal
  agenda.gd          # per-actor goal arbitration + step execution (player and NPC)
  mind.gd            # belief store wrapper, hear/decay
src/sim/gm/
  oracle.gd          # backend interface; scripted_oracle.gd, http_oracle.gd, tape_oracle.gd
  frames.gd          # FRAMES + per-frame compilers (pure)
  retrieval.gd       # scope(actor) -> Scope (enums for schemas)
  interpreter.gd     # interpret/enact; normalize, cache, classify, fill, ground, plan
  frame_cache.gd     # normalized text -> frames; learned methods store
  talk.gd            # autoload, replaces src/sim/dialogue/talk.gd
src/world/manifest.gd   # category meshes for novel entities
src/ui/intent_bar.gd    # typed actions + confirmation card + commitments HUD
```

### Core types

```gdscript
## src/sim/ledger/pattern.gd
class_name Pattern extends RefCounted
## Compiled conjunctive query. Clause kinds: triple [s,p,o], scoped triple [s,p,o,mind],
## guard [a, op, b] with op in < <= > >= == !=, and isa* closure. Variables are "?name".
## Invariant: compiled once at rule load; matching never allocates a new Pattern.
var clauses: Array
var vars: PackedStringArray
static func compile(raw: Array) -> Pattern: assert(false, "not implemented"); return null
## Match with some variables pre-bound (the delta fact). Deterministic order: by fact seq.
func match_in(store: FactStore, minds: Dictionary, seed: Binding) -> Array[Binding]: assert(false, "not implemented"); return []

class_name Binding extends RefCounted
var vals: Dictionary   ## "?x" -> Variant
func get_(v: String) -> Variant: assert(false, "not implemented"); return null

## src/sim/ledger/fact_store.gd
class_name FactStore extends RefCounted
var _facts: Dictionary          ## seq -> Fact
var _sp: Dictionary             ## StringName(s|p) -> PackedInt64Array of seq
var _po: Dictionary             ## StringName(p|o) -> PackedInt64Array
var _p: Dictionary              ## p -> PackedInt64Array
var _parent: FactStore          ## non-null for a copy-on-write planning view
var _shadow: Dictionary         ## view-local asserts/retracts
func value(s: StringName, p: StringName, default: Variant = null) -> Variant: assert(false, "not implemented"); return null
func all(s: StringName, p: StringName) -> Array[Fact]: assert(false, "not implemented"); return []
func subjects(p: StringName, o: Variant) -> Array[StringName]: assert(false, "not implemented"); return []
func view() -> FactStore: assert(false, "not implemented"); return null   ## O(1) fork for planner dry runs
func isa(e: StringName, kind: StringName) -> bool: assert(false, "not implemented"); return false  ## cached closure

## src/sim/ledger/ledger.gd   (registered as Game.world.ledger; a static facade `Ledger` forwards)
class_name LedgerNode extends Node
var persist_id := "ledger"
var world: FactStore
var minds: Dictionary            ## agent id -> Mind
var _queue: Array[OpBatch]       ## pending batches; single writer drains in pump()
var _log: Array                  ## ring, 4096
var _watchers: Dictionary        ## StringName(s|p) -> Array[Callable]

func ask(raw: Array, budget: int = 64) -> Array[Binding]: assert(false, "not implemented"); return []
func value(s: StringName, p: StringName, default: Variant = null) -> Variant: return world.value(s, p, default)
func has(s: StringName, p: StringName, o: Variant, mind: StringName = &"") -> bool: assert(false, "not implemented"); return false
## Validated application of describe-class ops from outside (model proposals, seed). Writer class
## and referential checks happen here. Applied at once if the queue is empty, else queued.
func propose(actor: StringName, ops: Array, cause: StringName) -> CommitResult: assert(false, "not implemented"); return null
## Embodied action: re-check operator pre against the live world, then commit post ops + crime + noise.
func act(actor: StringName, operator_id: StringName, args: Dictionary) -> CommitResult: assert(false, "not implemented"); return null
func watch(s: StringName, p: StringName, cb: Callable) -> void: assert(false, "not implemented")
func explain(s: StringName, p: StringName, o: Variant = null) -> PackedStringArray: assert(false, "not implemented"); return []
## Called from _physics_process. Drains queued deltas and fires triggered rules until budget_us is spent.
## Deterministic: agenda ordered by (due_time, rule priority, rule index, delta seq).
func pump(budget_us: int) -> void: assert(false, "not implemented")
func save_state() -> Dictionary: assert(false, "not implemented"); return {}
func load_state(d: Dictionary) -> void: assert(false, "not implemented")

class_name CommitResult extends RefCounted
var ok: bool
var refusal: String        ## world terms, from predicates' explain templates
var applied: Array[int]    ## log seqs

## src/sim/agency/planner.gd
class_name Planner extends RefCounted
const MAX_EXPANSIONS := 200
## Pure over a view. Methods tried cheapest-first; operators' reach inserts `go` with travel time from nav distance.
static func plan(actor: StringName, goals: Array[Pattern], view: FactStore, methods: Array, operators: Dictionary) -> PlanOrRefusal:
	assert(false, "not implemented"); return null

class_name PlanOrRefusal extends RefCounted
var steps: Array[Step]       ## empty when refused
var eta: float               ## sim seconds
var refusal: Refusal         ## null when ok
var learned_candidate: Dictionary   ## method row to admit if this plan used model-ordered subgoals

class_name Step extends RefCounted
var operator_id: StringName
var args: Dictionary         ## param -> entity id (never node refs; persistable)
var reach: StringName        ## entity to approach first, or &""

class_name Refusal extends RefCounted
var unmet: Array             ## [s,p,o] leaves
var text: String             ## "You need paper."
var fix: String              ## "Marta sells a notepad for $2."

## src/sim/agency/agenda.gd
class_name Agenda extends RefCounted
var owner_id: StringName
var _plan: Array[Step]
var _goal: StringName        ## goal entity id; the goal itself lives in the Ledger (persisted)
func pursue(goal_id: StringName) -> void: assert(false, "not implemented")
## Returns true while it owns the body this frame. Replans when the top goal changes or a step's act() fails.
## Respects body.busy. Steers via the brain's _go_to; acts via Ledger.act.
func tick(delta: float, body: Humanoid) -> bool: assert(false, "not implemented"); return false

## src/sim/gm/oracle.gd
class_name Oracle extends RefCounted
## All model traffic. Returns parsed domain types only. May be a coroutine.
func classify(text: String, scope: Scope) -> Array[Clause]: assert(false, "not implemented"); return []
func fill(clause: Clause, frame: StringName, scope: Scope) -> FilledFrame: assert(false, "not implemented"); return null
func appraise(text: String, reader: StringName, scope: Scope) -> Appraisal: assert(false, "not implemented"); return null
func line(persona: Dictionary, decision: Dictionary, heard: String) -> String: assert(false, "not implemented"); return ""

class_name FilledFrame extends RefCounted
var frame: StringName
var slots: Dictionary     ## slot -> entity id | kind id | enum value | short text; validated against Scope

## src/sim/gm/interpreter.gd
class_name Interpreter extends Node   ## autoload replacing Talk's dialogue path
enum Mode { DO, SAY }
func interpret(actor: Humanoid, text: String, mode: Mode, listener: Humanoid) -> Interpretation: assert(false, "not implemented"); return null
func enact(i: Interpretation) -> void: assert(false, "not implemented")

class_name Interpretation extends RefCounted
var ok: bool
var frames: Array[FilledFrame]
var describe_ops: Array      ## new kinds, content, sentiment
var goals: Array[Pattern]
var plan: PlanOrRefusal
var summary: String
var refusal: String
var grounded_at: int         ## world seq; enact re-plans if the world moved
```

## Scenarios end to end

Each scenario shows what the model does, what the engine does, and which rules carry the consequences.

### S1. "write a love letter to Priya and slip it under her door"

1. Normalize: `write a love letter to <person:npc_ped_2> and slip it under <poss:npc_ped_2> door`. The cache misses the first time.
2. Classify gives `[make, deliver]`. Fill gives `make{name:"love letter", base:document, tags:[sentimental], sentiment:romantic, content:"<model text, 400 chars>", for:npc_ped_2, signed:false}` and `deliver{what:<ref clause 0>, to:npc_ped_2, via:under_door}`.
3. Ground: the describe ops are `create love_letter isa document` (a new kind, cached), plus `L1` with content, sentiment and addressed_to. Retrieval resolves "her door" as `(npc_ped_2, home, apt_3)` and `(door_apt3, door_of, apt_3)`. The goals are `[L1 held_by player]` and then `[L1 in apt_3]`.
4. Plan: `write` needs paper and a pen. If the player has neither, the methods `get paper by buying` and `get pen by buying` go to Marta's shop. Then `go door_apt3` and `slip_under(L1, door_apt3)`. The card reads "Buy notepad ($2) and pen ($1) at Marta's, write the letter, walk to Priya's door, slip it under (about 3 game min)." With no cash the refusal says "You need paper and a pen; you have $0. Ask someone, or take a job." The player watches their character do the steps.
5. Consequences:
   - `slip_under` commits `(L1 in apt_3)` with noise 1.0. If a neighbour is co-present on the landing, perception gives them `(player at door_apt3)` as a belief with a time.
   - When Priya next enters apt_3, the Area3D asserts `(npc_ped_2 in apt_3)`. `notice_addressed_item` fires and copies L1's describe facts into her Mind.
   - The author is unknown because the letter is unsigned. `guess_author` checks her beliefs for who was seen at her door recently and asserts `(L1 author player 0.6 conf)` if the neighbour told her (gossip) or she saw it herself.
   - `romantic_overture` fires: regard changes by a trait- and regard-dependent delta, a mood row is added, and a `respond_to` goal is asserted.
   - Her methods for `respond_to` are: write back if she is literate and the regard is high, seek out and talk if extroverted, tell a friend (inform), or, at low regard, `complain` (inform the landlord, which is a social cost).
   - If the content proposes a meeting ("meet me at the park at 8"), the optional appraisal returns `request: meet{park, 20:00}`. `consider_meeting` may `commit` her to be at the park in that window. The commitment watcher creates her goal at 19:40, and she walks there.
6. With the model off, the scripted oracle maps this sentence through its keyword rows, and the tags from the author's frame stand in for appraisal. The test asserts that Priya's regard changed and that she walked to the park, not the text.

### S2. "set up a lemonade stand in the park"

1. Classify gives `[set_up]`. Fill gives `{name:"lemonade stand", base:stall, sells:{new:"lemonade", base:drink}, price:2, at:park}`.
2. Ground: create the kinds `lemonade isa drink` and `lemonade_stand isa stall`. The goals are `[S1 in park]`, `[S1 status open]` and `[?x isa lemonade, ?x stock>0, ?x held_by S1]`.
3. Plan:
   - The stall's `needs_surface` precondition needs a liftable surface in reach. The plan uses a crate from the alley (`lift`, `go park`, `place`), or `buy folding_table` at Marta's.
   - Drink kinds inherit `made_from: {ingredient: 1 per 8}`, and Marta stocks `lemons` (a new Items row, data). So the plan includes `buy lemons` and `make(lemonade x8)` at a surface.
   - The `set_up` operator commits `create S1 isa lemonade_stand`, plus `in park`, `owner player`, `status open` and `for_sale` facts on the stock.
4. Manifest spawns a stall mesh with a "Lemonade $2" label and cups on it.
5. Consequences come from generic rules only.
   - `stall_trade` runs `every: 20m` while `(S1 status open)` and the owner is within 6 m. For each co-present agent with thirst or hunger over 35 and cash at or above the price, it asserts `want(?n, has drink)` with a priority from the price and their regard for the owner.
   - Their planners find `food_by_buying` against S1's `for_sale` stock. They walk over and `buy`. Cash moves NPC to player, which is conserved, and stock drops.
   - When stock reaches 0, `sold_out` is asserted and demand stops.
   - Law: `(park territory_of city)` plus `commercial` plus no `permit` triggers `unlicensed_vending`, an infraction row with 0 stars. A guard who perceives it gets a `want(guard, warn, player)` goal. A second warning fines the player, which is a `transfer` to `city`.
   - Faction: Sal's diner is a drink seller within 60 m, so `business_rival` lowers the diner's regard of the player by a little each day the stall trades.
6. The stall persists as facts. After a load, Manifest rebuilds it where it was, with its stock.

### S3. "start a rumor the diner is closing" (said to Jonah)

1. In SAY mode with Jonah as the listener, classify gives `[inform]`. Fill gives `{subject:diner, pred:status, value:closing}`. The value enum comes from `PREDICATES.status.values`.
2. The engine commits `["inform", player, npc_ped_1, [diner, status, closing], truthful=false]`. Truthfulness is computed by comparing against the world and the player's own Mind. Logging it as a lie is a fact, `(player, lied, claim_9)`, kept for later exposure.
3. Jonah's `hear_claim` rule computes conf = trust(Jonah to player) times the predicate's plausibility prior times his source count. At or above 0.4 he adopts the belief `(diner status closing)` with conf and src player. His reply line is generated from the decision ("Really? Sal's? That's a shame.").
4. Spread: `gossip` runs `every: 10m` per place, over co-present idle acquaintance pairs from the `(p,o)` index on `in`. It informs the most salient belief at conf times 0.8. This replaces `_maybe_chat` and its O(N²) scan.
5. Consequences:
   - Anyone who believes the diner is closing pays a cost of +6 for `meal_at(diner)` methods, so meals shift to other food. Diner revenue is computed by `economy_revenue` from real buys, so it falls.
   - Regulars, `(x regular_of diner)` from the schedule, get a sad mood row.
   - When Sal hears it, `deny_claim` gives him a goal to inform `[diner status open]` to everyone co-present for the next 2 h. If his provenance chain reaches the player, his regard of the player drops and `confront` becomes eligible.
   - Anyone who believes it and then sees the diner open and serving decays the belief through `contradicted`, and their trust in the source drops.
   - Self-fulfilment: if revenue stays under the rent commitment for two days, `business_failing` sets `status closing` for real, and the rumor becomes true. No rule mentions rumors or the diner.

### S4. "convince Sal to hire me and then show up for my shift"

1. In SAY mode to Sal, the player says "I worked a grill for two years, I'm reliable, give me a shot." Classify gives `[ask]`. Fill gives `{what: employment, of: npc_cook, argument: "<text>"}`. A second enum call scores the argument against Sal's listed motives: `{relevance 0-3, credibility 0-3}`.
2. `consider_hire` (in rules/economy.gd) needs `(diner status hiring)`, which is derived from the staff need. Its score is regard plus 4 × relevance plus 3 × credibility plus civic rep minus suspicion, where suspicion comes from crime beliefs in Sal's Mind. If the diner is not hiring, Sal says so and the decision includes when to come back.
3. On accept: `commit` with template `shift_job`, parties `[diner, player]`, terms `[[player, in, diner]]` with a coverage of at least 0.8 of the window, a daily window of 09:00 to 13:00, `on_kept: transfer cash diner to player 30` plus a regard increase, and `on_broken: strikes +1` plus a regard decrease. `(player works_at diner)` is asserted. Sal's line is written after the decision.
4. The commitments HUD shows "Shift at Sal's 09:00-13:00 (tomorrow)". At 08:30 the `remind` rule fires a toast if the player is not inside.
5. During the shift, `in` facts accumulate coverage on the commitment. `diner_orders` runs `every: 5m` while the diner is open. It asserts `(customer requests meal)` facts, which `serve` (an operator open to anyone who `works_at` the place) fulfils. Performance accumulates on the commitment.
6. At 13:00 the watcher settles the commitment, monotonic and once. Kept means wages are transferred and regard rises. Broken twice means `fired` retracts `works_at`. All job rows (delivery, errand, fetch, debt, getaway, heist) become commitment templates with terms patterns. `Career._check`'s 13 cases become patterns over facts plus three computed predicates (`near`, `inside_aabb`, `wanted`).

### S5. A hungry resident with no money decides what to do

No model call is involved.
1. `hunger_wants_food` fires when the body's hunger sensor fact crosses 60, asserting `want(res_07, fed, pri 0.75)`.
2. The Agenda takes the goal, and the Planner evaluates methods cheapest-first on a view:
   - `fed_by_eating_held` fails because nothing edible is held.
   - `food_by_buying` fails because cash is 0. The refusal leaf is `cash ≥ 3`.
   - `food_by_home_pantry` fails because `(home_res_07 pantry 0)`.
   - `food_by_asking_friend` costs 3 + proud(0) × 4 = 3. The friend from Life ties is `res_12`.
   - `food_by_begging` costs 6. `food_by_stealing` costs 12 × honest(1) + risk 4 − urgency(0.75 × 8) = 10.
3. The resident walks to res_12 (at work, from res_12's `in` fact) and runs `ask(res_12, give food)`. res_12's `consider_request` rule weighs regard, its own cash and food, and the `kind` trait (this closes life-4). If it accepts, res_12 gets the goal `give(food, res_07)`, plans `buy chips` and `give`, and the hunger goal resolves. If it refuses, `ask` fails and the resident gets a mood row "refused by res_12", which is a regard change. The Agenda replans with that method marked failed for 2 h.
4. Next is begging. Co-present agents run `consider_request` with lower regard, and the player is one of them. The player sees "Spare a couple bucks?", and the request fact `(res_07 requests [cash 3])` is now in the player's Mind. Giving cash is a `transfer`, which raises regard and lets the resident buy.
5. If urgency keeps rising (hunger over 90), stealing becomes cheapest. Then `take` on an owned item fires `theft`, then `Law.commit`, and Marta's witness rules run as before.
6. The test asserts the property "a hungry resident with $0 eventually changes its hunger without free money appearing": the conservation sum holds and the chosen method is in the allowed set. It also asserts "never steals while a cheaper method succeeds".

## Making a weak 4B model reliable

- **Small asks.** The model never plans, never chains and never writes ops. It classifies into 12 frames and fills enum slots. Planning, preconditions and consequences are deterministic engine work.
- **Constrained decoding everywhere.** Each call sends a JSON schema to llama-server, built per call from `Retrieval.scope`. The enums are entity ids with display names (at most 20), places, kinds (45), predicates valid for the subject's kind, and value enums. That is the `item`/`job` enum technique from http_backend.gd:101-112, generalized.
- **Decomposition.** Classify is one call, about 40 output tokens. Fill is one call per clause. Free text (letter content, NPC lines) is a separate call, and it is never parsed into effects. Appraisal is a 4-field enum call that only refines numbers. Each call is shorter than today's dialogue call.
- **Grounding through retrieval.** Scope comes from the actor's Mind and the place index: who is here, what I hold, what I know about, my commitments, and the active requests I have heard. The model never sees the whole world.
- **Repair loop.** One repair call per failure, with a world-terms error and a narrowed enum. Then scripted keywords. Then suggestions.
- **The player confirms the interpretation** before it runs. Confirmed interpretations feed `FrameCache`, so the second time a phrase appears it costs nothing.
- **Learned methods** move multi-step know-how out of the model for good.
- **Model-agnostic.** Claude, if adopted, uses the same Oracle interface and gets wider enums and longer clause lists. Nothing else changes.

## Perf plan

The design must make room before it spends any.

1. **Cuts to existing cost**, landed in P0 and measured with tests/test_perf.gd:
   - Stagger brain perception with phase `hash(persist_id) % 12`, so no 5 Hz spike (npc_brain.gd:111, 204-207).
   - Replace `_maybe_chat`'s O(N²) group scan with the place-index gossip rule.
   - Replace `Career._physics_process` per-frame checks with commitment watchers triggered by deltas (career.gd:167-189).
   - Replace Storyteller group scans with index queries.
   - Brain decisions move off the frame. `_perceive` keeps only the reflex checks (hostile player near, suspects for guards).
   - Expected net: −0.4 to −0.7 ms p95. That is a guess, to be verified by the P0 measurement.
2. **The Ledger runs time-boxed.** `Ledger.pump(600 µs)` runs once per physics frame and carries overflow to the next frame. Rule firing is incremental, a delta bound through the trigger index, so cost is proportional to change, not to store size. Timers and `every` beats are spread by `hash(rule_id, place)` offsets so beats never align.
3. **Planner is amortized.** At most one `plan()` per frame, globally, through a FIFO of agendas needing replans, with at most 200 expansions. A plan that runs out of expansions resumes next frame. Plans are cached per (goal pattern, method id, world seq bucket).
4. **Minds are bounded** at 96 beliefs per agent. Perception fan-out is bounded by place occupancy, with sight rays only for salience ≥ 0.5 and at most 4 per frame.
5. **The model is never on a frame.** Oracle calls are coroutines with one in flight. The queue priority is player first, then appraisals, which coalesce and are dropped if stale (over 60 s). An NPC with a pending appraisal behaves on its tag-based reaction meanwhile.
6. **Gates.** test_perf drives the car with 40 agents, about 5k facts, a lemonade stand trading and a rumor spreading, and asserts p95 < 4.0 ms. A new micro-benchmark, test_ledger_perf, asserts that 1000 random deltas fire their rules in under 15 ms total.

## Test strategy

- **Determinism.** Oracle backends are `ScriptedOracle` (keyword rows lifted from scripted_backend.gd INTENTS onto frames) and `TapeOracle` (recorded `classify/fill/appraise/line` results keyed by normalized text). The HTTP backend is never contacted by the suite. Rule firing order is total: (due, priority, rule index, seq). Rule rngs are seeded `hash(world_seed, rule_id, delta seq)`. The Ledger's `every` beats sleep under tests/run.gd, as the Storyteller does, unless a test wakes them.
- **Property tests** in test_ledger_props.gd run random op batches from a seeded generator against the live seed world. They check four invariants:
  - Conservation: the sum of each conserved predicate is unchanged except through declared source and sink accounts.
  - Writer class: a model proposal never changes an operator, rule or sensor predicate.
  - Referential integrity.
  - Save and load round trip: snapshot, rebuild from seed, load, and get an identical fact multiset and identical pending timers.
- **Replay property.** Applying the log from the seed reproduces the store. This tests idempotent ops.
- **Scenario tests** (tests/test_world_*.gd), one per scenario. Each drives input through `GameHarness` (typing into the intent bar or `Talk`) with a tape and asserts the property that matters:
  - S1: Priya's regard of the player changed sign-consistently with the letter, and she was at the park in the window.
  - S2: player cash rose by exactly the sum of NPC cash decreases.
  - S3: the diner's customer count fell after the rumor and recovered after Sal's denial.
  - S4: wages were paid once per kept shift, and a strike was recorded on a missed one.
  - S5: no money created, hunger fell, and no theft while a cheaper method succeeds.
  - Each scenario test is shown failing with its rule row removed, per CLAUDE.md.
- **Recorded programs as fixtures.** A confirmed Interpretation serializes as `{text, frames, describe_ops}` to tests/fixtures/interpretations/*.json. Replaying a fixture must give the same plan against the seed world. That catches planner drift.
- **Windowed shots** of the stall (Manifest), the letter on the floor of apt_3, and the confirmation card.

## Migration plan (migrate, then delete legacy)

| legacy | becomes | deleted in |
|---|---|---|
| `Verbs.ROWS` + effect methods | `OPERATORS` rows + node watchers | P1 (verbs.gd deleted; PlayerController lists `Agency.options(actor, target)` from operators) |
| `Humanoid.money/inventory/stolen`, `Economy.accounts`, `Pickup.taken/owned`, `Door.locked/open` | facts + views | P1 |
| `Dialogue.ACTIONS`, `validate`, `execute`, `context` | frames + decide rules + Interpreter.parse + Retrieval | P2 (dialogue.gd deleted; tapes re-recorded) |
| `NpcBrain` `_buy_food`, `_tick_shoplift`, `_tick_fetch`, `_tick_story`, `_meet`, mugging, busker, vendor lock, `_maybe_chat`, `_on_crime` decisions | methods + Agenda + rules | P2-P3 |
| `Law` crime derivation from the bus (law.gd:79-97) | rules/law.gd; `Law` keeps cases, dispatch and arrest (kinematic pursuit) | P2 |
| `Factions.standing/owners` | `regard` / `owner` facts + territory facts | P2 |
| `Life.relations`, mood rows, traits, needs | facts + rules/social.gd, rules/needs.gd | P2 |
| `Jobs.ROWS`, `Career` | commitment templates + rules/commitments.gd | P3 |
| `Storyteller.EVENTS` + `_pre/_run/_done` | rules/storyteller.gd with `every` | P3 |

Each family moves in one wave with its callers. No mirror between node fields and facts survives past its phase (per migrate-callers-then-delete-legacy-apis).

## Build plan: three tracks with exclusive files

**Shared contract (P0, track L alone, 1 unit).** ledger.gd, fact_store.gd, pattern.gd, engine.gd, scheduler.gd and predicates.gd ship with tests. The public API in this sketch is frozen when P0 lands. Tracks A and G stub against it until then.

| phase | Track L: ledger and systems | Track A: agency and bodies | Track G: game master and surface |
|---|---|---|---|
| P0 | Ledger core + property tests; perf cuts (perception stagger, gossip removal) | Planner over an in-memory FactStore fixture; operators.gd from Verbs.ROWS (data only) | Oracle interface; Scripted/Tape oracles; frames.gd; Retrieval against the stub |
| P1 | seed.gd, kinds.gd, sensor.gd; money/items/doors/ownership into facts; node views watch | Agenda; PlayerController autopilot; NPC executor replacing shoplift/fetch; delete verbs.gd | Interpreter DO mode; intent bar + card; FrameCache; S1 test (letter) |
| P2 | rules: law, economy, needs, faction territory; Factions/Life state into facts | Minds, perception rules, hear/gossip, methods base set; S5 test | SAY mode; decide rules wiring; line generation; delete dialogue.gd; S3 test |
| P3 | commitments + Career/Jobs migration; storyteller rules; delete career/jobs/storyteller code | social reaction rules, requests (demand), learned-method admission | Manifest visuals; appraisal; learned methods store; S2, S4 tests |

File ownership is exclusive.
- **Track L** owns `src/sim/ledger/**` (rules/law, economy, needs, faction, commitments, storyteller), `src/sim/{law,economy,factions}.gd`, `src/sim/life/**`, `src/sim/jobs/**`, `src/core/{events,save_system}.gd`, `src/world/{door,pickup,destructible}.gd` view watchers, and `tests/test_ledger_*.gd` plus `tests/test_perf.gd`.
- **Track A** owns `src/sim/agency/**`, `src/sim/ledger/rules/{perception,social}.gd`, `src/actors/{npc_brain,player_controller,humanoid}.gd`, `src/sim/verbs.gd` (delete), `src/sim/population.gd`, and `tests/test_agency_*.gd` plus `tests/test_world_hungry.gd`.
- **Track G** owns `src/sim/gm/**`, `src/sim/dialogue/**` (delete), `src/ui/intent_bar.gd`, `src/world/manifest.gd`, `tests/test_gm_*.gd`, `tests/test_world_{letter,stand,rumor,shift}.gd`, and `tests/fixtures/**`.

Track A needs a predicate that L owns, and the reverse also happens. A new predicate row is a request to the owner, batched per phase. predicates.gd stays single-writer.

## Synthesis decision

*(Filled in by arena.)*

## Tradeoffs accepted

- We accept a full migration of non-kinematic state into the Ledger, a big P1, in exchange for one source of truth. The rules can see everything, and "the world reacts to anything" depends on exactly that.
- We accept that the model cannot invent new mechanics (rules or operators) in exchange for safety and reliability with a 4B model. Novelty comes from new kinds, tags, content, goals and commitments meeting general rules, and from learned methods that compose existing operators. A truly new physics ("I build a hang glider") is refused with the nearest frame, or becomes a describe-only object.
- We accept a closed predicate vocabulary (about 70) with a per-subject talkable subset. A coined predicate is inert. The model must map "closing down" to `status closing`, and an unmappable claim is stored as describe-only content that NPCs can repeat but not act on.
- We accept the confirmation card as one extra keypress in exchange for correction, trust and a free learning signal. It can be turned off for cached interpretations.
- We accept 600 µs per frame of rule work with carry-over, so consequences may lag a few frames, in exchange for a hard p95 bound.
- We accept that reactions to free text default to the author's own tags until the optional appraisal returns. NPCs react immediately and then refine.
- We accept a Rete-lite with delta-bound joins over a full Rete in exchange for GDScript simplicity. Rules with three or more unbound clauses over large predicates are linted at load (`engine.gd` refuses a rule whose join plan has no indexed clause).

## Alternatives considered

- **Model compiles programs in an effect DSL (scripts with loops and conditions).** It lost on reliability. A 4B model writes wrong programs, and validating arbitrary programs means building a type checker and sandbox the model still fails. It exposes the most to the model and hides the least. Here the planner owns the composition.
- **Per-NPC LLM agents (each NPC prompts the model to decide).** It lost on latency (6 s per decision, 40 NPCs), on determinism, and on cost. The model is reserved for interpreting player language and appraising text.
- **Pure forward-chaining datalog with no planner.** It is reactive only. It cannot pursue "get fed" through alternative routes, and it cannot explain why an intent is impossible. The goal-to-method layer is what gives the world "things to do" and lets refusals name the fix.
- **Keep node fields as truth and mirror them into a read-only fact cache.** It is the cheapest migration, but two sources of truth drift. The rules could see state they cannot change, and "who may write money" stays scattered. Rejected per separate-before-serializing-shared-state. Use one writer.

## Implementation reconciliation

*(Empty until implementation.)*

## Open questions and risks

- Is a confirmation card acceptable for typed actions, or must interpretations run immediately? The design works without the card, but the cache then learns from unconfirmed guesses.
- Should learned methods and kinds be shared across saves (user://) or stay per save? Shared means faster breadth growth, but one bad admission spreads.
- Is a closed tag and predicate vocabulary the right line for "anything I can think of"? A Claude backend could propose new predicates with a writer class of `describe` only. Should P3 allow that?
- Risk: GDScript pattern matching cost. The 600 µs budget assumes delta-bound joins average under 15 µs per firing. A P0 micro-benchmark must establish this before P1 commits to moving all state.
- Risk: P1 touches Humanoid, Pickup, Door, Economy and the PlayerController at once. The verbs and dialogue test suites are the safety net, and they must be green after each family moves.
- Should the player's own Mind exist, so that the player can be wrong, and so that clue and HUD knowledge is gated by what the player perceived? The sketch assumes yes, for rumor truthfulness.

## Next implementation step

Write `pattern.gd` and `fact_store.gd` with the property test (random asserts, retracts and transfers keep the conserved sums and indexes consistent) and the 1000-delta micro-benchmark. That proves the engine fits the frame budget before any state moves.
