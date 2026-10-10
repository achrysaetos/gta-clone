# Candidate A: an entity-component world store with a typed effect IR

Runner A. Structural angle: every thing in the world, novel or authored, is an entity id with component rows in one store. Every change to the world, from a player sentence, an NPC decision, a process tick, a storyteller beat or a legacy verb, is a program in one small typed instruction set. One deterministic interpreter runs every program step by step, checks invariants before each step, and is the only writer of the store. Language models never touch the world. They emit JSON that a per-request schema constrains to the instruction set and to the handles currently in scope. Programs that work are abstracted into parameterized macros, so the second time anyone does a thing, no model runs.

Bodies-have-no-will, Events, data-first rows and persist-by-id all survive. They become properties of the IR instead of conventions each system re-implements.

---

## Problem

The world has 32 verb rows, 18 dialogue actions, 6 job rows and a handful of storyteller events. Each has its own effect code that writes systems directly (grounding §1 "How effects reach other systems", §2 duplicate table, §3 Execution, §4 Duplicates). A love letter, a lemonade stand, a rumor or a debt has nowhere to live. No component can hold the text, no table can hold a promise, and no executor can run "go there, then do this, then wait for that". So "do anything" fails at the data layer before it fails at the language layer. Five constraints make the shape non-obvious. A weak local model (Qwen3.5-4B at a 6.2 s median, dialogue.md:215) must be the compiler. The headless p95 budget of 4 ms is already exceeded under load (life.md:183-187), so new work must be off-frame and must pay for itself with cuts. Tests must stay deterministic (Storyteller sleeps under the runner, backends are taped). Persistent entities are never freed, and plans must hold ids, not node refs (the reason `story` is unsaved, npc_brain.gd:103). And existing verbs, jobs, actions and storyteller events must migrate into the new model and their legacy executors must be deleted.

## Usage (caller's view)

### Player-facing README

> Press **Enter** anywhere to open the intent box. Type what you want to do: "write a love letter to Priya and slip it under her door". Press **T** near someone to talk, and anything you say is both speech and action. The world shows a plan card (steps, the first waypoint, or a one-line reason it cannot happen), then you play it out. Steps that need you somewhere show a waypoint and resume when you arrive. Anything you have done once is instant next time and shows up in the journal under **Known ways**.

### Call sites

Player, from the intent box (src/ui/intent_box.gd):

```gdscript
func _on_submit(text: String) -> void:
	card.show_thinking()
	var out: Outcome = await Intent.interpret(Game.store.self_eid(), text)
	card.show(out)            # out.plan_lines, out.explanation, out.source ("rule"|"macro"|"model")
```

Talk, replacing `Dialogue.validate/execute` (src/sim/dialogue/talk.gd):

```gdscript
func say(line: String) -> void:
	var out: Outcome = await Intent.converse(player_eid, partner_eid, line)
	bubble.show(out.reply_line)   # the NPC's line; its program already submitted
```

NPC brain, replacing `_buy_food`, `_tick_shoplift`, `_tick_fetch`, mugging, tipping (src/actors/npc_brain.gd):

```gdscript
func _consider_agenda() -> void:   # one NPC per frame, round robin
	var pick: MacroCall = Agendas.choose(me, Game.store, Game.sim_time)
	if pick != null:
		run_id = Game.interp.submit(me, Macros.instantiate(pick), &"agenda")

func _tick_run(delta: float) -> void:     # executes only body steps; never decides
	var want: BodyIntent = Game.interp.body_intent(run_id)
	match want.kind:
		BodyIntent.GO: _go_to(want.pos)
		BodyIntent.ACT: if _in_reach(want.target): Game.interp.report_ready(run_id)
		BodyIntent.IDLE: pass
```

Storyteller, replacing `_run_<id>` methods:

```gdscript
func _fire(row: Dictionary, ctx: Dictionary) -> void:
	Game.interp.submit(Store.WORLD, Macros.instantiate(MacroCall.new(row["macro"], ctx)), &"story")
```

Test:

```gdscript
func test_love_letter(h: GameHarness) -> void:
	h.use_model_tape("love_letter")                          # tests/fixtures/programs/love_letter.json
	var out: Outcome = await Intent.interpret(h.self_eid(), "write a love letter to Priya and slip it under her door")
	h.assert_true(out.ok(), out.explanation)
	await h.follow_waypoints(out.run_id)                     # walks the player through GameHarness.walk_to
	var letter := h.store.find_one({"cat": &"paper", "at_in": h.place("priya_home")})
	h.assert_true(letter >= 0, "letter is inside Priya's home")
	await h.until(func(): return h.store.knows(h.eid("priya"), h.store.text_claims(letter)), 900.0)
	h.assert_true(h.store.rel(h.eid("priya"), &"regard", h.self_eid()) != 0.0, "Priya reacted to the letter")
```

The public surface is four calls. `Intent.interpret/converse` for language. `Interp.submit` for anything already a program. `Store` read queries. `Macros.instantiate` for named behaviors. Everything else is behind them.

---

## Shape

### Load-bearing decisions

1. **One store, column storage, int ids** (per foundational-thinking). `Store.cols[component][eid] -> Dictionary`. Ids are ints, never reused, because persistent entities are never freed. Authored nodes get stable ids from an origin key (`node:<persist_id>`) so a rebuild from seed gives the same ids and only diffs are saved.
2. **Components are rows** (`Components.DEFS`), not classes. A love letter is `{kind: object, cat: paper, name, text, tags: {readable, romantic, flat}, at: {in: player, how: held}, owner}`. No new code for novel things, only new values (per model-the-domain).
3. **Tags are verb props.** The `tags` component is exactly what `verb_props` returns today. A `Thing` node manifests any store object with a `visual` component and answers `verb_props` from its tags, so all 32 existing verbs (take, give, put_in, throw, ignite) already work on novel things.
4. **One instruction set, 21 ops**, rows in `Ops.DEFS` with typed args, preconditions, duration, crime hook and effect. Ops are the only way the store changes (per encode-lessons-in-structure: "systems talk through Events" becomes "systems change the world through ops", enforced by `Store.apply` being callable only from `Interp`).
5. **One predicate language** shared by step guards, commitment terms, job steps, storyteller `_done_`, reaction triggers and agenda preconditions. It replaces `Career._check` (career.gd:197-240) and every `_done_` method.
6. **One interpreter, one writer** (per separate-before-serializing-shared-state). The store is genuinely shared canonical state, because conservation is a global invariant. So the sharing is real and is serialized structurally: `Interp` is the single writer, all runs step on one thread in a fixed order, and each step revalidates against live state. Per-actor state (perception cursors, memories, runs) is per actor.
7. **Parse at the boundary, trust inside** (per boundary-discipline and type-system-discipline). Model JSON becomes a `Program` of typed `Step`s in exactly one function, `Program.parse(raw, scope)`, which resolves every handle against the scope the model was shown. After that nothing re-validates shape. Invariant checks are about the world, not the JSON.
8. **Runs are data.** A `Run` is `{program, pc, slots: name -> eid, wait: Pred, state}`. It holds ids only, so it saves and loads. This deletes the unsaved `story`, `_meet`, `_following`, `_pending_crimes` fields (npc_brain.gd:103, 116) by making them runs or commitments.
9. **Steps are idempotent by construction** (per make-operations-idempotent). Every step that mutates carries a `(run_id, pc)` stamp in the delta. `Store.apply` ignores a delta whose stamp it has already applied. A run resumed after load re-executes its current step safely.

### Data structures and their access patterns

```gdscript
class_name Store
extends Node
## The world's canonical facts. Entities are int ids with component rows.
## Only Interp calls apply(); everyone else reads. Positions of embodied
## entities stay on their nodes and are mirrored into `pos` at perception
## cadence (derived, never saved).

const WORLD := 0            ## the world itself: actor for processes and storyteller programs
var persist_id := "store"

var _next_eid := 1
## component -> {eid: row}. "Who has X" is one dict; "what is e" is N lookups.
var cols: Dictionary = {}                       # Dictionary[StringName, Dictionary[int, Dictionary]]
## container eid -> contained eids. Reverse index of `at`. Answers "what is in Priya's home".
var _contents: Dictionary = {}                  # Dictionary[int, PackedInt64Array]
## kind -> {src: {dst: float}} plus the reverse. Regard, kin, membership, knows, employs.
var _out: Dictionary = {}
var _in: Dictionary = {}
## lowercased alias token -> eids. Answers "who is 'Priya', what is 'the diner'".
var _alias: Dictionary = {}                     # Dictionary[String, PackedInt64Array]
## 8 m grid cell -> eids with a position. Answers "what is near p".
var _grid: Dictionary = {}                      # Dictionary[Vector2i, PackedInt64Array]
## origin key -> eid, for stable ids across rebuilds ("node:sal", "seed:res_7", "made:<run>:<pc>").
var _origin: Dictionary = {}
## Ring buffer of applied deltas with a monotonically increasing seq. Senses read it by cursor.
var journal: DeltaJournal
## Stamps of applied deltas, for idempotent re-application after resume or load.
var _applied: Dictionary = {}                   # Dictionary[int, bool]  key = run_id << 16 | pc

func get_c(e: int, comp: StringName) -> Dictionary: return _ni()
func has_c(e: int, comp: StringName) -> bool: return _ni()
func with_c(comp: StringName) -> Dictionary: return _ni()          ## eid -> row, read-only
func contents(container: int) -> PackedInt64Array: return _ni()
func near(pos: Vector3, radius: float) -> PackedInt64Array: return _ni()
func rel(a: int, kind: StringName, b: int) -> float: return _ni()
func resolve_alias(text: String) -> PackedInt64Array: return _ni()
func qty(e: int, key: StringName) -> int: return _ni()
func knows(mind: int, info: int) -> bool: return _ni()
func eid_of(node: Node) -> int: return _ni()                       ## via _origin "node:<persist_id>"
func node_of(e: int) -> Node: return _ni()                         ## embodied entities only
func find_one(query: Dictionary) -> int: return _ni()

## The single mutation entry point. Interp is the only caller; it applies the
## deltas of one step atomically. Returns false if the stamp was already applied.
func apply(stamp: int, deltas: Array[Delta]) -> bool: return _ni()

func save_state() -> Dictionary: return _ni()   ## minted entities in full, seeded entities as diffs
func load_state(d: Dictionary) -> void: _ni()

func _ni() -> Variant:
	assert(false, "not implemented")
	return null
```

Access patterns traced through the structure.

| Question | Asked by | Structure that answers it | Cost |
|---|---|---|---|
| What is in place P? | Senses on entering a place, slip-under-door, vend | `_contents[P]` | O(items in P) |
| What changed near me since I last looked? | Senses per mind | `journal` seq range filtered by cell | O(new deltas in 9 cells) |
| Who/what does "Priya", "the diner" mean? | Scene card builder | `_alias` | O(1) per token |
| Which commitments might have changed state? | Commitments | dirty set from `Delta.touch` keys matched to each predicate's watch set | O(dirty) |
| Does A regard B? | Reactions, consent, agendas | `_out[regard][A][B]` | O(1) |
| Who sells drinks within 30 m? | Agendas | `with_c("offer")` intersected with `near` | O(offers) |
| How much cash does X have? | transfer, agendas | `qty` component | O(1) |

No access pattern needs an index "added later". Every reverse lookup is maintained by `apply`, the only writer.

### Components (rows)

```gdscript
class_name Components
## Each component is a row: typed fields, which kinds may carry it, and
## whether the interpreter may set it directly. Conserved and derived
## components cannot be written by `set`.

const KINDS := [&"person", &"object", &"place", &"group", &"info", &"commitment", &"process", &"account"]

const DEFS := {
	&"kind":    {"fields": {"is": TYPE_STRING_NAME}, "on": KINDS, "settable": false},
	&"name":    {"fields": {"text": TYPE_STRING, "aliases": TYPE_PACKED_STRING_ARRAY}, "on": KINDS, "settable": true},
	&"cat":     {"fields": {"is": TYPE_STRING_NAME}, "on": [&"object", &"place", &"group"], "settable": false},
	&"at":      {"fields": {"in": TYPE_INT, "how": TYPE_STRING_NAME}, "on": [&"person", &"object"], "settable": false},  # only `move` writes it
	&"pos":     {"fields": {"p": TYPE_VECTOR3}, "on": [&"person", &"object", &"place"], "derived": true},
	&"body":    {"fields": {"node": TYPE_STRING}, "on": [&"person", &"object"], "settable": false},  # embodied: a Godot node owns pos
	&"owner":   {"fields": {"by": TYPE_INT}, "on": [&"object", &"place", &"account"], "settable": false},  # only `own`/`trade` write it
	&"qty":     {"fields": {"cash": TYPE_INT, "units": TYPE_INT}, "on": [&"person", &"object", &"account", &"group"], "conserved": true},
	&"tags":    {"fields": {}, "open": TYPE_BOOL, "on": KINDS, "settable": true, "vocab": "Tags.DEFS"},
	&"text":    {"fields": {"body": TYPE_STRING}, "on": [&"object", &"info"], "settable": true, "max": 600},
	&"claim":   {"fields": {"s": TYPE_INT, "p": TYPE_STRING_NAME, "o": TYPE_NIL, "true": TYPE_BOOL, "origin": TYPE_INT}, "on": [&"info"], "settable": false},
	&"offer":   {"fields": {"what": TYPE_INT, "price": TYPE_INT, "unit": TYPE_STRING_NAME}, "on": [&"object", &"person", &"place"], "settable": true},
	&"place":   {"fields": {"aabb": TYPE_AABB, "public": TYPE_BOOL, "claimed_by": TYPE_INT, "hours": TYPE_VECTOR2, "door": TYPE_INT}, "on": [&"place"], "settable": true},
	&"terms":   {"fields": {"parties": TYPE_PACKED_INT64_ARRAY, "pred": TYPE_DICTIONARY, "window": TYPE_VECTOR2,
				"kept": TYPE_DICTIONARY, "broken": TYPE_DICTIONARY, "state": TYPE_STRING_NAME}, "on": [&"commitment"], "settable": false},
	&"proc":    {"fields": {"row": TYPE_STRING_NAME, "subject": TYPE_INT, "next_at": TYPE_FLOAT, "params": TYPE_DICTIONARY, "on": TYPE_BOOL}, "on": [&"process"], "settable": false},
	&"mind":    {"fields": {"traits": TYPE_PACKED_STRING_ARRAY, "cursor": TYPE_INT, "goal_run": TYPE_INT}, "on": [&"person", &"group"], "settable": false},
	&"needs":   {"fields": {"hunger": TYPE_FLOAT, "sleep": TYPE_FLOAT, "lonely": TYPE_FLOAT, "thirst": TYPE_FLOAT}, "on": [&"person"], "settable": false},
	&"visual":  {"fields": {"mesh": TYPE_STRING_NAME, "label": TYPE_STRING, "icon": TYPE_STRING_NAME, "tint": TYPE_COLOR}, "on": [&"object", &"place"], "derived": true},
}
```

`Categories.DEFS` bounds what can be made. Each row gives size, default tags, cost to make, time, the generic mesh and icon:

```gdscript
const DEFS := {
	&"paper":    {"size": &"flat",   "tags": [&"readable", &"flat", &"flammable"], "inputs": {}, "minutes": 20, "mesh": &"generic_paper", "icon": &"note"},
	&"sign":     {"size": &"medium", "tags": [&"readable"], "inputs": {&"cash": 2}, "minutes": 15, "mesh": &"generic_sign", "icon": &"sign"},
	&"stall":    {"size": &"large",  "tags": [&"surface", &"sittable"], "inputs": {&"cash": 15}, "minutes": 40, "mesh": &"generic_stall", "icon": &"stall"},
	&"drink":    {"size": &"small",  "tags": [&"drinkable"], "inputs": {&"ingredient": 1}, "minutes": 5, "mesh": &"generic_cup", "icon": &"cup", "batch": 10},
	&"food":     {"size": &"small",  "tags": [&"edible"], "inputs": {&"ingredient": 1}, "minutes": 10, "mesh": &"generic_box", "icon": &"food", "batch": 4},
	&"ingredient": {"size": &"small", "tags": [], "inputs": {}, "minutes": 0, "mesh": &"generic_bag", "icon": &"bag", "bought_only": true},
	&"art":      {"size": &"medium", "tags": [&"readable"], "inputs": {&"cash": 5}, "minutes": 60, "mesh": &"generic_frame", "icon": &"art"},
	&"container":{"size": &"medium", "tags": [&"container"], "inputs": {&"cash": 3}, "minutes": 5, "mesh": &"generic_crate", "icon": &"box"},
	&"band":     {"kind": &"group", "tags": [&"performs"], "inputs": {}, "minutes": 0, "icon": &"music"},
	&"business": {"kind": &"group", "tags": [&"employs"], "inputs": {}, "minutes": 0, "icon": &"shop"},
	# about 24 rows total; adding a category is adding a row and optionally a mesh
}
```

A "lemonade" is a `drink` named "lemonade". A "band" is a `group` with `performs`. A "debt" is a `commitment`. A "rumor" is an `info`. The ontology grows by values, and grows by rows only when a new physical shape needs a mesh.

### The effect language

21 ops in 6 families. Arg types are a closed set of 9.

```
ArgType := Ent(kind?, tags?)      a handle in scope: "@priya", "#letter", "$self", "?recipient"
         | Place                   Ent(kind=place)
         | Cat                     enum Categories.DEFS
         | Tag                     enum Tags.DEFS
         | QtyKey                  enum {cash, units}
         | Int(min,max)
         | Text(max)
         | Pred                    predicate AST (below)
         | Call                    {macro: enum Macros, args: {name: ArgValue}}   (no inline nested programs)

Program := {goal: Pred, steps: [Step], max 8 for model-composed, 24 for authored macros}
Step    := {op, as?: Name, ...typed args}
```

| Family | Op | Args | Engine-enforced invariants |
|---|---|---|---|
| Matter | `make` | cat, name, text?, tags?, qty?, at?, from?: Ent | inputs consumed from `from` or actor; tags subset of category-allowed plus `Tags` vocab; id minted from `made:<run>:<pc>` |
| | `set` | e, comp, field, value | component `settable`; actor owns e or e is self; value type matches field |
| | `tag` | e, tag, on | as `set` |
| | `move` | e, to, how | reach (actor within 2 m of e or holds it); destination capacity and access (closed door only admits `flat`; locked container rejects); containment acyclic |
| | `own` | e, to | consent of current owner, or emits a crime row (theft) through `Law.commit` |
| | `consume` | e, n | e is edible/drinkable/usable by tags; units decrease; at zero the entity retires (state, never freed) |
| Value | `transfer` | key, n, from, to | conservation: total of each QtyKey unchanged; `from` is actor or consented; n > 0 |
| | `trade` | give: [Ent or cash], get: [Ent or cash], with | atomic two-sided; consent of `with` via its mind |
| Social | `relate` | a, kind, b, delta | only the mind of `a` may change `a`'s edges (an NPC's regard is its own) |
| | `claim` | s, p, o | mints an `info` with `true` computed by the engine against the store, never by the model |
| | `inform` | who, info, via? | talk range 4 m, or via a `readable` carrier the listener reads; records provenance |
| | `ask` | who, what: Call | suspends; the listener's mind decides through Consent and resumes with bool |
| | `say` | line: Text(200) | speech bubble and a `said` journal delta others can hear in 8 m |
| Time | `commit` | parties, pred, window, kept: Call, broken: Call | every party consented in this run; pred watch set is finite |
| | `goal` | who, call: Call, until | `who` is self, or `who` consented via `ask`, or actor is WORLD (agenda/storyteller) |
| | `start` | proc: enum Processes, subject, params | process row's guard holds; one live process per (row, subject) |
| | `stop` | proc_ent | actor owns it |
| | `wait` | until: Pred, max_minutes | bounded; timeout fails the run with `waited_out` |
| Body | `go` | to: Ent or Place | reach by travel: becomes a BodyIntent; run resumes on arrival |
| | `act` | verb: enum Verbs.ROWS ids, target, held? | delegates to `Verbs.options/run`; the verb's `crime`, `noise`, `duration` apply unchanged |
| Control | `require` | pred, else: Text? | fails the run with the given world-terms reason |

There are no loops and no branches inside a program. Repetition is a process. Choice is a separate program chosen by a mind. That keeps programs straight-line, which a 4B model can emit reliably and the dry-run can fully check.

Predicates (shared everywhere):

```
Pred := {"has": [Ent, Ent]}                 holds or contains, transitively
      | {"at": [Ent, Place]}
      | {"near": [Ent, Ent, meters]}
      | {"qty": [Ent, QtyKey, cmp, Int]}
      | {"rel": [Ent, kind, Ent, cmp, float]}
      | {"knows": [Ent, Ent(info)]}
      | {"is": [Ent, comp.field, cmp, value]}
      | {"tagged": [Ent, Tag]}
      | {"clock": [cmp, hour]} | {"after": minutes}
      | {"state": [Ent, StringName]}        alive, dead, detained, retired, kept, broken
      | {"all": [Pred]} | {"any": [Pred]} | {"not": Pred}
```

Every predicate compiles to a `watch` set of `(eid, component)` keys plus an optional clock. That is how commitments and waits re-evaluate only when something they read has changed.

### Core runtime types

```gdscript
class_name Step
extends RefCounted
## One parsed instruction. Args are resolved: Ent args hold an ArgRef whose
## eid is bound at parse time (handles in scope) or at run time (slots, params).
var op: StringName          # key in Ops.DEFS
var args: Dictionary        # name -> int eid | ArgRef | int | String | StringName | Pred | MacroCall
var as_name: StringName     # slot later steps read as "#name"; &"" when unused


class_name ArgRef
extends RefCounted
enum Kind { EID, SLOT, PARAM, SELF }
var kind: Kind
var eid := -1
var name: StringName


class_name Program
extends RefCounted
var goal: Pred
var steps: Array[Step]
var params: Dictionary      # macros only: name -> ParamSpec

## The only parser of program JSON from any source (model, tape, macro file).
## Unknown op, unknown handle, wrong type, too many steps: a Fault, never a partial Program.
static func parse(raw: Variant, scope: Scope) -> Variant:   # Program | Fault
	return _ni()


class_name Pred
extends RefCounted
var ast: Dictionary
var watch: PackedInt64Array        # (eid << 8 | comp_index), derived once at parse
var clock := false
func eval(view: StoreView, slots: Dictionary) -> bool: return _ni()


class_name Run
extends RefCounted
enum State { READY, BODY, WAITING, ASKING, DONE, FAILED }
var id: int
var actor: int
var origin: StringName      # &"player", &"agenda", &"reaction", &"story", &"process", &"commitment"
var program: Program
var pc := 0
var slots: Dictionary       # Dictionary[StringName, int]
var state: State = State.READY
var wait: Pred              # WAITING, or arrival predicate for BODY
var deadline := 0.0
var fault: Fault
func save() -> Dictionary: return _ni()            # program as JSON, slots as ids
static func restore(d: Dictionary) -> Run: return _ni()


class_name Fault
extends RefCounted
## Why a step cannot happen, in world terms. Codes are rows in Faults.DEFS
## with an explanation template; detail holds ids the template names.
var code: StringName        # &"out_of_reach", &"not_yours", &"no_consent", &"cannot_afford", &"door_closed_too_big", ...
var step := -1
var detail: Dictionary
func explain(view: StoreView) -> String: return _ni()   # "Priya's door is shut and a crate won't fit under it."


class_name Delta
extends RefCounted
enum Kind { MINT, SET, MOVE, OWN, QTY, EDGE, RETIRE, SAID, KNOW }
var kind: Kind
var e: int
var comp: StringName
var before: Variant
var after: Variant
var cell: Vector2i          # where it happened, for Senses
var by: int                 # actor
var touch: int              # (eid << 8 | comp_index) for predicate dirty tracking
```

`StoreView` is the read interface. `Store` implements it, and so does `Overlay`, a copy-on-write layer used for dry runs. Rules and predicates take a `StoreView`, so validation is a pure function of a view (per boundary-discipline).

```gdscript
class_name Rules
## Pure invariant checks, one per op row. No side effects; takes a view.
static func check(step: Step, actor: int, slots: Dictionary, view: StoreView) -> Fault: return _ni()   # null = ok
## The deltas a step would produce. Interp applies them; Overlay records them.
static func effect(step: Step, actor: int, slots: Dictionary, view: StoreView, stamp: int) -> Array[Delta]: return _ni()
```

### The interpreter loop

```gdscript
class_name Interp
extends Node
## Runs every program in the world. The only caller of Store.apply.
## Deterministic: runs advance in id order, one step at a time, inside a
## per-frame microsecond budget. Nothing here awaits a model.

const BUDGET_USEC := 250
var persist_id := "interp"
var _runs: Dictionary = {}          # Dictionary[int, Run]
var _ready_queue: PackedInt64Array   # run ids with state READY, sorted

func submit(actor: int, program: Program, origin: StringName) -> int: return _ni()
## Dry-run on an Overlay: returns null when every step passes and the goal
## holds at the end, else the first Fault. Used by the compiler's repair loop.
func dry_run(actor: int, program: Program) -> Fault: return _ni()
func body_intent(run_id: int) -> BodyIntent: return _ni()   # brains and the player HUD read this
func report_ready(run_id: int) -> void: _ni()               # the body is in reach; advance the BODY step
func cancel(run_id: int, why: StringName) -> void: _ni()
func runs_of(actor: int) -> Array[Run]: return _ni()

func _physics_process(_dt: float) -> void:
	# TODO: t0 = usec; while ready and usec - t0 < BUDGET_USEC:
	#   run = pop lowest id; step = run.program.steps[run.pc]
	#   fault = Rules.check(step, ...)  -> revalidate against LIVE store, world may have moved on
	#   if fault: run.state = FAILED; Events.run_ended.emit(run.id, false, fault.code); continue
	#   if Ops.DEFS[step.op].body: run.state = BODY (brain/player executes go/act, then report_ready)
	#   elif op in [wait, ask]: run.state = WAITING/ASKING; register pred watch / consent request
	#   else: Store.apply(stamp(run.id, run.pc), Rules.effect(...)); bind slot; pc += 1
	#   if pc == steps.size(): check goal; DONE; Events.run_ended
	# Then wake WAITING runs whose watch keys were dirtied this frame.
	_ni()
```

Before each step the interpreter rechecks the step against the live store, because the world moves between compile and execution (grounding §8.3 "plans must be revalidated at execution time"). A second run that targets the same object fails with a precise `Fault` instead of corrupting state.

### Language to program: the compiler

```gdscript
class_name Intent
extends Node   # autoload, replaces Talk's backend selection
## Turns words into submitted runs. Tries the cheapest tier that succeeds.

func interpret(actor: int, text: String) -> Outcome: return _ni()                 # coroutine
func converse(speaker: int, listener: int, line: String) -> Outcome: return _ni() # coroutine


class_name Outcome
extends RefCounted
var run_id := -1
var fault: Fault
var explanation: String
var plan_lines: PackedStringArray
var reply_line: String           # converse only
var source: StringName           # &"rule", &"macro", &"model", &"none"
func ok() -> bool: return run_id >= 0
```

The tiers, cheapest first. A 4B model only ever does one of three narrow jobs, never open-ended generation of world state.

1. **Rule tier (no model).** `Lexicon` matches the text against macro trigger templates ("give {item} to {person}", "buy {thing}", plus every learned macro's template) with names resolved through `Store._alias`. A hit binds params and dry-runs. Most repeated intents end here.
2. **Pick tier (model, classification).** The scene card plus the top 8 macros by trigger-token overlap. The schema is `{macro: enum[those 8 + "none"], args: {per-param enum of in-scope handles of the right type}}`. This is a constrained multiple choice. It is the job a 4B model does well.
3. **Compose tier (model, generation under grammar).** Only on `none`. The schema is a `Program` whose `steps.items` is a `oneOf` over op objects, each op's Ent args an `enum` of the scene card's handles, Cat and Tag args enums, max 8 steps, and a required `goal` Pred. The two nearest macros go in as worked examples. The goal is stated first in the schema's property order, so the model commits to what success means before the steps.
4. **Repair loop.** `Program.parse` and then `Interp.dry_run`. On a Fault, the compiler sends back the failing step index and `fault.explain()` in plain words, with the same schema. Up to 2 repairs. A program whose dry run ends with the goal false is rejected even if every step passed. That catches the "valid but pointless" program weak models produce.
5. **Prose sub-call.** `Text` args (the letter's body, a sign's wording, the NPC's spoken line) come from a separate short call with a `maxLength` schema, or a template when offline. Prose never decides effects.
6. **Explain.** If nothing passes, `Outcome.explanation` is the last Fault explained in world terms ("You don't have $15 for the stall. You have $6."), and `source = none`.
7. **Learn.** On a run that reaches DONE with its goal true, `Abstraction.generalize(program, text, scope)` anti-unifies it into a `Macro`: concrete handles become params typed by the narrowest constraint the program's checks relied on (kind, category, tags), literal text becomes a prose param, and the input sentence becomes a trigger template with those params as slots. The macro is stored in the library with `source = model`, `uses = 1`. Next time tier 1 or 2 catches it.

```gdscript
class_name SceneCard
## The model's whole view of the world: at most 24 entities with short
## handles, chosen by relevance, as sentences plus a handle table. Pure:
## (store view, actor, text) -> card. Handles are scoped to this one request.
static func build(view: StoreView, actor: int, text: String, partner := -1) -> SceneCard: return _ni()
var handles: Dictionary      # "@priya" -> eid
var lines: PackedStringArray # "@priya: person, your neighbor (regard 40), lives at @priya_home"
# Relevance: named by alias in text (weight 10), partner, own inventory, places in the actor's
# schedule or memory, within 30 m, holders of offers, info the actor knows. Top 24 by weight.


class_name Schema
## Per-request JSON schemas generated from Ops.DEFS, Categories, Tags, Macros and a SceneCard.
## A new op, category, tag or macro row automatically constrains the model (as reply_schema does today).
static func pick(card: SceneCard, shortlist: Array[Macro]) -> Dictionary: return _ni()
static func compose(card: SceneCard, ops: PackedStringArray) -> Dictionary: return _ni()
static func prose(max_len: int) -> Dictionary: return _ni()
static func react(card: SceneCard, shortlist: Array[Macro]) -> Dictionary: return _ni()


class_name ModelBackend
extends RefCounted
## One interface for every model. Returns the parsed JSON object or {} on any failure;
## callers treat {} as "no answer" and fall to the next tier or explanation.
func complete(task: ModelTask) -> Dictionary: return _ni()   # coroutine


class_name ModelTask
extends RefCounted
enum Job { PICK, COMPOSE, REPAIR, PROSE, REACT }
var job: Job
var system: String
var user: String
var schema: Dictionary
var max_tokens: int
# Implementations: LlamaBackend (llama-server json_schema -> GBNF), ClaudeBackend (tool-use with the
# same schema, if approved), ScriptedModel (rules over the card, deterministic), ModelTape (record/replay).
```

### Macros

```gdscript
class_name Macro
extends RefCounted
var id: StringName
var params: Dictionary          # name -> ParamSpec {type: ArgType, kind?, cat?, tags?}
var program: Program            # steps reference params as "?name"
var triggers: PackedStringArray # "write a {tone} letter to {recipient} and slip it under {door}"
var source: StringName          # &"seed", &"migrated", &"model"
var uses := 0
var schema_rev: int             # Ops/Components revision it was learned against; stale ones re-dry-run before use


class_name MacroCall
extends RefCounted
var id: StringName
var args: Dictionary


class_name Macros
## The library. Seed and migrated macros are const rows in macros_seed.gd;
## learned macros persist to user://macros.json across saves (breadth grows with play)
## and to the save file (so a save is reproducible on another machine).
static func instantiate(call: MacroCall) -> Program: return _ni()
static func shortlist(text: String, card: SceneCard, k: int) -> Array[Macro]: return _ni()
static func learn(m: Macro) -> void: _ni()
```

### Reaction model

Every applied `Delta` lands in `Store.journal` with a seq and a cell. Perception becomes generic.

```gdscript
class_name Senses
extends Node
## Per-mind cursors into the journal (per-actor state, no shared writes).
## Each frame, a slice of minds look: one 1/12 of minds per frame, phase
## from hash(eid), which also fixes today's unstaggered 5 Hz spike.
func look(mind: int) -> Array[Stimulus]: return _ni()
# TODO: deltas in the 9 cells around the mind since cursor; filter by visibility:
#   inside a closed place only occupants see; outside needs can_see (one ray, only for
#   candidates that pass salience); a SAID delta is heard in 8 m.
# On entering a place: diff _contents[place] against the mind's remembered contents hash.
#   That is how Priya finds the letter that arrived while she was out.


class_name Stimulus
extends RefCounted
var kind: StringName        # &"new_thing_here", &"received", &"learned", &"saw_act", &"offered", &"asked", &"commitment_due"
var subject: int            # the thing, info or actor
var other: int              # who did it, if anyone
var salience: float         # pure function of the mind's needs, traits, relations and goal watch set


class_name Reactions
## Rows: stimulus pattern -> macro, with a weight function over the mind.
## The first enabled row by weight wins; ties break by row order (determinism).
const ROWS := [
	{"on": &"new_thing_here", "if": {"tagged": ["?subject", &"readable"]}, "macro": &"read_it", "w": 1.0},
	{"on": &"learned", "if": {"all": [{"is": ["?info", "claim.p", "==", &"loves"]}, {"is": ["?info", "claim.o", "==", "$self"]}]},
	 "macro": &"respond_to_affection", "w": 2.0},
	{"on": &"learned", "if": {"all": [{"is": ["?info", "claim.p", "==", &"closing"]}, {"rel": ["$self", &"frequents", "?info.s", ">", 0.3]}]},
	 "macro": &"last_visit", "w": 1.2},
	{"on": &"learned", "if": {"all": [{"is": ["?info", "claim.true", "==", false]}, {"rel": ["$self", &"owns", "?info.s", ">", 0]}]},
	 "macro": &"deny_and_trace", "w": 2.5},
	{"on": &"offered", "if": {"all": [{"is": ["$self", "needs.thirst", ">", 40]}, {"qty": ["$self", &"cash", ">=", "?price"]}]},
	 "macro": &"buy_offer", "w": 1.0},
	# migrated: every branch of _on_crime (report, confront, flee, cower) becomes a row here
]
## Stimulus with salience above NOVEL_AT and no matching row: queued (one in flight,
## highest salience first) for a REACT model task over the mind's scene card. The answer
## is a macro choice; it is cached as a new row keyed by the stimulus signature
## (kind, subject category and tags, claim predicate), so the next resident who meets
## the same kind of novelty reacts without a model.
static func choose(mind: int, s: Stimulus, view: StoreView) -> MacroCall: return _ni()


class_name Consent
## How an NPC answers `ask`, `trade` and `own` requests. Pure: regard, needs,
## traits, the request's value to them and a persuasion grade -> accept or refuse.
## The persuasion grade (0-3) is the only judgment a model makes in a conversation,
## and it is an enum in the schema. Thresholds stay in data.
static func decide(mind: int, request: MacroCall, grade: int, view: StoreView) -> bool: return _ni()
```

The NPC side of a conversation runs the same pipeline as the player's intent box. `Intent.converse` builds the listener's scene card. Tier 2 picks the listener's response macro from `Reactions`-eligible and conversational macros (sell, refuse, hire, give, follow, inform back), with a persuasion grade and a prose line. The player's own line also compiles to `claim` and `inform` steps, so a lie ("I'm a cop") becomes an `info` with `true = false` that the listener now holds, and the engine, not the model, knows it was a lie.

### Demand generation

```gdscript
class_name Agendas
## What NPCs, factions and the storyteller want, as rows over predicates.
## Evaluated for one mind per frame (round robin) and immediately when a
## need crosses a threshold (event-triggered), never per brain per frame.

const NEEDS := {
	&"hunger": [
		{"macro": &"eat_owned", "pre": {"has": ["$self", {"tagged": &"edible"}]}, "base": 1.0},
		{"macro": &"buy_food", "pre": {"qty": ["$self", &"cash", ">=", 6]}, "base": 0.9},
		{"macro": &"ask_friend_for_food", "pre": {"rel": ["$self", &"close", "?any", ">=", 0.5]}, "base": 0.7},
		{"macro": &"ask_for_work", "pre": {"any_offer": &"job"}, "base": 0.5, "trait": {&"diligent": 1.5}},
		{"macro": &"ask_player_for_help", "pre": {"near": ["$self", "$player", 30]}, "base": 0.4},
		{"macro": &"steal_food", "pre": {}, "base": 0.2, "trait": {&"greedy": 3.0, &"honest": 0.0}, "risk": &"witnesses"},
		{"macro": &"go_hungry", "pre": {}, "base": 0.05},
	],
	# &"cash", &"lonely", &"sleep", &"thirst", &"grief", &"revenge" ...
}
## Faction agendas: rows keyed by faction, preconditions over territory (place.claimed_by),
## standing and members; their macros commit members to goals (collect protection, guard turf,
## expand into a vacant lot). Storyteller.EVENTS keep their tension/weight/cooldown but
## `_pre_/_run_/_done_` become {pre: Pred, macro, done: Pred}.
## Score = base * need * trait multipliers * (1 - risk), deterministic rng seeded hash(eid, hour) for ties.
static func choose(mind: int, view: StoreView, now: float) -> MacroCall: return _ni()
```

The player sees demand through `commitment` entities with an open party. When an agenda macro needs someone else (`ask_player_for_help`, a business short-staffed, a faction recruiting), it mints an open commitment the journal lists under **Asks** with a waypoint. Taking it is an `ask` the giver answers. Jobs.ROWS become seed macros that mint exactly these.

### Visual representation

`Manifest` (src/world/manifest.gd) watches MINT, MOVE and RETIRE deltas. An object with a `visual` component whose `at` resolves to a place or a surface gets a pooled `Thing` node: the category's generic mesh, a `Label3D` with the name ("Lemonade stand", "Love letter"), an icon sprite on the minimap, and an `interactable` collider that answers `verb_props` from `tags`. Held objects show in the inventory UI by icon. Groups, info and commitments have no mesh. They show in the journal by icon. `visual` is derived from `cat`, `name` and `tags`, so it is never saved.

### Persistence

- `Store` saves minted entities in full and seeded entities as component diffs against their seeded rows. Seeded entities rebuild with the same ids from their origin keys, so nothing is saved twice (grounding §7.2).
- `Interp` saves every live `Run` as `{program JSON, pc, slots, state, wait}`. Runs hold ids only. A run in BODY state reloads as READY at the same pc and re-issues its BodyIntent. The `(run, pc)` stamp makes re-applying a step a no-op.
- Commitments and processes are store entities, so they save with the store.
- `Macros` saves learned macros to the slot and to `user://macros.json`.
- Embodied positions stay on their nodes and keep their existing `save_state`. `pos` is derived and never saved. Money moves into `qty` as the single source of truth. `Humanoid.money` becomes a read of the store, and `Economy.accounts` becomes `account` entities.

### What the system deliberately does not do

- No inline control flow in programs. Choice belongs to minds and repetition to processes.
- No model output reaches the store without `Program.parse` and a dry run. No model decides truth (`claim.true` is computed), consent thresholds, prices or invariants.
- No free-form components or op kinds at runtime. Novelty lives in values (names, texts, tag sets, claim predicates, categories), and growth lives in macros. New ops, categories, tags and processes are code-reviewed rows.
- No physics through the store. Throwing, pushing, igniting and driving stay Godot physics, reached through the `act` op and the existing Verbs effects.

### Interface depth

Public surface is `Intent.interpret/converse`, `Interp.submit/body_intent/report_ready`, `Store` reads, `Macros.instantiate`. Behind it sit the tiers, scene-card retrieval, schema generation, repair, abstraction, invariant checks, the predicate dirty-tracker, consent, reactions and agendas. A caller never sees a model, a schema or a Delta. Brains see only BodyIntent. That is a deep module by the red-flags test: one call completes the operation, and learning the call does not require learning the stages.

---

## The five scenarios end to end

Handles in programs are what the scene card showed. `#x` names a step's result.

### 1. "Write a love letter to Priya and slip it under her door"

1. Intent box. Tier 1 misses on first play. Tier 2's shortlist has no fitting macro, so the model answers `none`.
2. Tier 3. The scene card includes `@priya` (person, neighbor, regard 40), `@priya_home` (place, door `@priya_door`, closed and locked), `$self` (holding nothing, $22). The model emits:

```json
{"goal": {"all": [{"at": ["#letter", "@priya_home"]}]},
 "steps": [
  {"op": "make", "as": "letter", "cat": "paper", "name": "Love letter to Priya", "text": "?prose", "tags": ["romantic"]},
  {"op": "claim", "as": "feeling", "s": "$self", "p": "loves", "o": "@priya"},
  {"op": "set", "e": "#letter", "comp": "text", "field": "carries", "value": "#feeling"},
  {"op": "go", "to": "@priya_door"},
  {"op": "move", "e": "#letter", "to": "@priya_home", "how": "under_door"}]}
```

3. Prose sub-call fills the body (≤ 600 chars). Dry run passes. `make` costs 20 game minutes of `busy`. `move ... under_door` passes because `paper` is `flat` and a closed door admits flat things. A crate would fail with `door_closed_too_big`, explained as "Priya's door is shut and that won't fit under it."
4. The plan card shows 5 lines. The player walks to the waypoint. The run resumes on arrival. The letter is minted in the home's `_contents`.
5. 18:00. Priya's schedule takes her home. Senses on entering a place diffs contents and emits `new_thing_here(letter)`. Reaction row `read_it` runs `inform(self, letter.carries)`, so she now knows `info(player loves Priya, true)`. That emits `learned`. Row `respond_to_affection` runs. Its macro branches by predicate-gated sub-macros chosen by `Reactions.choose` on regard and traits. Regard ≥ 30 and not `partnered` raises regard and mints an open commitment "meet at the bench tomorrow 19:00" addressed to the player. Partnered means awkward: regard falls a little and she tells her partner, which is an `inform` the partner's reactions pick up.
6. Learn. The run finished with the goal true. Abstraction yields `deliver_note(recipient: person, door: Ent(tags: door), tone: Tag, text: prose)` with trigger "write a {tone} letter to {recipient} and slip it under {door}". Next time "write an angry letter to Sal and slip it under his door" binds at tier 1 or 2.

### 2. "Set up a lemonade stand in the park"

1. Tier 3 (first time). Scene card: `@park` (place, public, claimed by `@city`), `@corner_shop` (offers ingredient at $1 per unit), `$self` with $40.

```json
{"goal": {"all": [{"at": ["#stand", "@park"]}, {"is": ["#stand", "offer.what", "==", "#lemonade"]}]},
 "steps": [
  {"op": "go", "to": "@corner_shop"},
  {"op": "trade", "as": "supplies", "with": "@corner_shop", "give": [{"cash": 10}], "get": [{"cat": "ingredient", "name": "lemons and sugar", "units": 10}]},
  {"op": "go", "to": "@park"},
  {"op": "make", "as": "stand", "cat": "stall", "name": "Lemonade stand", "at": "@park"},
  {"op": "make", "as": "lemonade", "cat": "drink", "name": "Lemonade", "from": "#supplies", "at": "#stand"},
  {"op": "set", "e": "#stand", "comp": "offer", "field": "what", "value": "#lemonade"},
  {"op": "set", "e": "#stand", "comp": "offer", "field": "price", "value": 2},
  {"op": "start", "proc": "tend", "subject": "#stand"}]}
```

2. Invariants. `trade` conserves cash ($10 to the shop's account). `make stall` consumes $15. `make drink` consumes the 10 ingredient units and mints 10 units of lemonade. `start tend` requires the owner within 3 m (the `Processes.ROWS["tend"]` guard).
3. The world. `Manifest` spawns a generic stall with a "Lemonade stand $2" label. `tend` is a process row: each game minute while its guard holds, it emits an `offered` delta in its cell. Passers-by's Senses produce `offered` stimuli. Thirst (a need that rises with the `Weather` heat) and cash gate the `buy_offer` row. A buyer's run is `go`, `trade`, `consume`. The player's cash rises by conserved transfers.
4. Pressure. `@park.place.claimed_by = @city`. A faction agenda row for `city` ("vending in a claimed public place without a `permit` tag") commits a guard to `go` to the stand and `ask` the owner to pay a $20 fine or pack up. Refusal is a crime row (`unlicensed_vending`, 0 stars, severity 1). This is demand the player did not script.
5. Learn. `run_stand(product: Text, place: Place(public), supplier: Ent(offer ingredient), price: Int)`.

### 3. "Start a rumor the diner is closing"

1. Tier 2 hits the seed macro `spread_claim(subject, predicate, listener)`. Scene card: `@diner`, and `@marta` (person, trait `gossip`, 6 m away). The model binds `subject=@diner, predicate=closing, listener=@marta` as enums. The predicate comes from the `Claims` lexicon enum (`closing`, `loves`, `hates`, `owes`, `stole`, `is_police`, `sick`, `cheating`, `dead`, `pregnant`, `hiring` and about 40 more). An unknown predicate maps to `said` with the raw text, which minds remember but reactions match only generically.
2. Program: `claim(@diner, closing, true) -> #rumor`, `go @marta`, `inform(@marta, #rumor)`. The engine computes `true = false` because `Economy.HOURS` and the owner's agenda say otherwise.
3. Propagation replaces `_maybe_chat`'s O(N²) scan. Knowing an `info` is a `knows` edge with strength and `from`. A process `gossip`, one per mind with the `gossip` trait or high `lonely`, re-informs one idle neighbor found through `_grid` per game hour at strength × `RUMOR_DECAY`.
4. Reactions. Regulars (the `frequents` edge is seeded from schedules) run `last_visit`, which adds a goal to eat at the diner today. The diner gets busier, which is visible. The owner hears and runs `deny_and_trace`: an `inform` of the counter-claim, plus a `relate(self, regard, origin, -20)` walking the `from` chain back as far as she can (her own provenance knowledge). If the chain reaches the player, Sal confronts them next time they talk.
5. No model ran after the pick. The pick result is cached as a trigger binding ("start a rumor {subject} is {predicate}").

### 4. "Convince Sal to hire me and then show up for my shift"

1. Talk with Sal. `Intent.converse(player, sal, line)`. Sal's scene card shows his business group `@diner_co` with an open agenda: `short_staffed` (from the `business` agenda row, because a cook's schedule had a gap). Tier 2 shortlist for Sal: `hire`, `refuse`, `say_only`, `ask_question`. The model returns `{macro: "hire", args: {who: "$speaker", role: "line_cook", shift: "evening"}, persuasion: 2, line: "..."}`.
2. `Consent.decide(sal, hire, grade=2)`: regard 10 + need (short-staffed +30) + grade × 10 ≥ 45 accepts. The decision is in data, not in the model.
3. `hire` macro (migrated from Dialogue.ACTIONS `hire` and Jobs rows):

```
relate(@sal, employs, $speaker, 1)
commit(parties: [@sal, $speaker],
       pred: {"present": ["$speaker", "@diner_kitchen", 0.8]},     # present ≥80% of the window
       window: [tomorrow 18:00, 22:00],
       kept: {macro: "pay_shift", args: {from: "@diner_co", to: "$speaker", cash: 40}},
       broken: {macro: "no_show", args: {boss: "@sal", worker: "$speaker"}})
say("Tomorrow, six sharp. Don't make me regret it.")
```

`present` is a predicate over an accumulator the commitment keeps (seconds inside the place's AABB during the window), sampled at commitment cadence. That is a small stateful predicate and the one exception to "predicates are stateless", named in Tradeoffs.
4. Player intent "show up for my shift" the next evening. Tier 1 matches the commitment the player is party to ("show up for {commitment}") and submits `go @diner_kitchen`. While the player is there, the `shift` process offers work verbs (the `act` op on `serve` tags at the counter) for tips. That gives the shift something to do besides standing.
5. At 22:00 the commitment settles. Kept runs `pay_shift` (conserved transfer from the business account) and raises regard. Broken runs `no_show` (regard −20, `relate(employs, 0)`, a `said` delta in the diner). `Events.commitment_settled` fires. Career reputation listens. The next shift is a fresh commitment minted by the employment's `shift_roster` process, so it is a job, not a one-off.

### 5. A hungry resident with no money decides what to do

1. Hunger crosses 60 on resident `@ray`. `needs` changes are deltas, and `Agendas` reacts to the threshold-crossing event instead of polling.
2. `Agendas.choose(@ray)` evaluates `NEEDS.hunger` preconditions on the store. `eat_owned` is false (no edible in `_contents` of him or his home). `buy_food` is false ($0). `ask_friend_for_food` is true (Life seeded `@ray close @tess 0.7`). `steal_food` is open, but his traits have `honest`, so its weight is 0. `ask_player_for_help` is true if the player is within 30 m. Deterministic scoring picks `ask_friend_for_food`.
3. Macro: `go @tess`, `ask(@tess, give_food or lend {cash: 6, due: +2 days})`. Tess's `Consent` gives food if she has any (`trade` with nothing back, which is `own` with consent), else lends cash, which mints a `commitment` debt with a deadline and `broken: relate(regard -15)`. Ray's next agenda tick finds `buy_food` now true.
4. If the debt is broken, Tess's grievance can later surface as a storyteller beat (`argue` row now a macro). If no friend accepts and Ray is `greedy`, `steal_food` runs `act steal` at the shop, through `Law.commit`, so witnesses perceive it unchanged.
5. No model call happens anywhere in this scenario. That is the target for NPC life: every NPC decision is a macro choice over rows, and the model is reserved for player language and genuinely novel stimuli.

---

## Validation summary (where each guarantee lives)

| Guarantee | Where | Form |
|---|---|---|
| Model output is well-formed and names only things in scope | `Schema` (grammar) and `Program.parse` | Constrained decoding plus the single parser |
| Step is legal now | `Rules.check` per op row, on the live store before each step | Pure function, typed Fault |
| Program achieves what it claims | `Interp.dry_run` checks `goal` at the end | Post-condition |
| Cash and units conserved | `Delta.QTY` pairs in `Rules.effect`. Property test sums every QtyKey after every step | Structural plus test |
| Containment acyclic, one location per entity | `at` is a single field written only by `move`. `Rules.check(move)` walks up from `to` | Structural |
| Reach and travel | `move`, `own`, `inform` need distance ≤ 2-4 m, and `go` is the only way to get there | Op preconditions |
| Ownership and law | `own` without consent emits a `Law.CRIMES` row through `Law.commit`. Witness logic is unchanged | Op row `crime_if` |
| A mind's feelings are its own | `relate` only by `a`'s own runs (reactions, agendas). The player cannot set Priya's regard | Op precondition on `actor` |
| Truth | `claim.true` computed from the store | Engine-only field |
| Effects are idempotent | `(run, pc)` stamp | `Store.apply` |

## Test strategy

- **Property tests (tests/test_ir_properties.gd).** A generator builds random well-typed programs from `Ops.DEFS` over a small fixed world and runs them through `Interp` for 500 seeds. After every step it asserts that the sum of each QtyKey is constant, every `at` points to a live entity, containment is acyclic, every `_contents`, `_alias`, `_grid` and edge reverse-index agrees with a recomputation from the columns, and `save_state -> rebuild -> load_state` yields equal columns. Each property is shown to fail by injecting a bug (one-sided QTY delta, skipped reverse index update) per the regression rule in CLAUDE.md.
- **Idempotence test.** Apply every step twice and assert the store is unchanged by the second apply. Kill a run mid-step via save and load and assert convergence.
- **Scenario tests (tests/test_scenarios_{letter,stand,rumor,shift,hunger}.gd).** Each scenario above, driven through `GameHarness` input and `walk_to`, with `ModelTape` fixtures in `tests/fixtures/programs/*.json` recorded once from the real llama-server. Assertions are on outcomes (letter in home's contents, Priya's regard moved, cash conserved and moved, the guard arrived, the debt commitment exists and settles) and on absences (no model call in scenario 5: `ModelTape` asserts zero requests).
- **Compiler tests (tests/test_compiler.gd).** Tier routing on canned cards (a learned macro catches the second phrasing, an out-of-scope handle is rejected by `parse`, a repair turn fixes `cannot_afford` from a taped second answer, a goal-false program is rejected).
- **Model eval (tools/eval_intents.sh, not in the gameplay suite).** 120 intents × the 4B model, scoring parse rate, dry-run pass rate, goal-true rate and tier distribution. This is the lever that decides whether the 4B model is good enough per tier, measured instead of argued.
- **Perf (tests/test_perf.gd extended).** The existing 240-frame drive plus a "busy world" fixture with 30 live runs, 10 processes, 20 commitments and 30 minds perceiving. Assert p95 < 4.0 ms headless.
- Storyteller, agendas and the gossip process sleep under the test runner unless woken, as today.

## Perf plan

The design adds work: the interpreter, senses, agendas and predicates. It must also cut existing cost. Numbers below are guesses until measured by the busy-world fixture.

Cuts to existing cost:
1. **Stagger perception.** Phase each brain's `_perceive_t` by `hash(eid) % 12`. Today every brain perceives on the same frame (grounding §2, inferred spike shape). p95 is spike-driven, so this is the biggest expected win for the least code. Guess: 0.3-0.6 ms off p95.
2. **Delete O(N²) gossip.** `_maybe_chat` scans group `npc` per perceiving resident. It becomes the `gossip` process with a grid lookup, one mind per game hour slot.
3. **Career and commitments off the frame.** `Career._physics_process` checks steps every frame with group scans. Commitments re-evaluate only predicates whose watch set intersects this frame's dirty keys, plus clock predicates once per game minute.
4. **Brain LOD.** ROUTINE brains more than 40 m from the player tick their state machine at 10 Hz instead of 60 Hz. Pursuit, flee and confront stay at 60 Hz.
5. **Group scans become store queries.** `interactable`, `nav_source` and `flammable` scans in brains and the Storyteller become `with_c(...)` plus `near(...)`.

New cost, budgeted:
- `Interp` steps inside 250 µs per frame. A step is a dictionary lookup, a pure check and a few dict writes. Guess: 5-20 µs, so 10+ steps per frame.
- `Senses` 1/12 of minds per frame, journal reads bounded by 9 cells.
- `Agendas` one mind per frame plus threshold events.
- `Store.apply` batches the frame's deltas into one `Events.world_changed(deltas)` emit.
- Models never run on the frame. Requests are `HTTPRequest` awaited. The NPC REACT queue holds one in flight at a time and drops stale items after 60 s.

## Migration plan (migrate callers, then delete legacy, per wave)

| Legacy | Becomes | Deleted in the same wave |
|---|---|---|
| `Verbs.ROWS` effects | Stay as the physical-affordance table behind the `act` op. `give`, `take`, `buy`, `sell` effects become `move`/`own`/`trade` deltas inside their effect functions | The `_give` regard and eat decision (verbs.gd:219-226) moves to a Reactions row `received` |
| `Dialogue.ACTIONS` (18 rows, `check`/`run` methods) | Seed macros (`sell`=`trade`, `give`=`move`+`own`, `follow`=`goal`+`commit`, `stay_quiet`=`commit(not reported X)`, `pay_debt`=`transfer`+settle, `hire`, `rent`, `call_police`=`act`) | `Dialogue.validate/execute`, every `_run`/`_can` method, `HttpBackend.reply_schema` |
| `Jobs.ROWS` + `Career._check` match | Seed macros minting commitments. The step predicates move into the Pred language | `Career._check`, `Career._physics_process` |
| `Storyteller.EVENTS` `_pre_/_run_/_done_` | Rows `{pre: Pred, macro, done: Pred}` | All three method families, `brain.story` errands |
| NpcBrain duplicates (grounding §2 table: `_buy_food`, mugging, tipping, close-up, sitting, entering) | Agenda and story macros executed by `_tick_run` | Each hand-written branch and the unsaved fields `story`, `_meet`, `_following`, `_pending_crimes` |
| `Life.relations`, brain `opinions`, `Factions.standing` | Store edges (`regard`, `close`, `kin`, `rival`, `member`, `standing`) | The three separate maps and the private `_hold_against` calls (life.gd:174, verbs.gd:226, career.gd:126) |
| `Humanoid.money`, `Economy.accounts` | `qty.cash` on person and account entities | The duplicate fields |

## Build plan: phases and tracks

**Phase 0, scaffold (one runner, sequential, about 1 day).** Commit every file in the module map with signatures, row tables and `not implemented` bodies. Add `Events.world_changed`, `run_ended`, `commitment_settled`. Implement `Store` columns, `apply`, reverse indices and `Program.parse` for real, because every track builds on them. `tools/check.sh` and `tools/test.sh` stay green. The frozen contract is `Ops.DEFS`, `Components.DEFS`, `Pred` AST, `Step/Program/Run/Fault/Delta`, `StoreView` and `ModelBackend`.

Then three parallel tracks with exclusive file ownership:

| Track | Owns (exclusive) | Phase 1 units | Phase 2 units |
|---|---|---|---|
| **A: core IR** | `src/sim/world/{store,components,categories,tags,ops,rules,pred,program,interp,overlay,faults,macros,macros_seed}.gd`, `src/core/events.gd`, `src/sim/economy.gd`, `src/sim/verbs.gd`, `src/sim/law.gd`, `tests/test_ir_*.gd` | Rules for all 21 ops; Interp with budget, waits, BODY; dry_run on Overlay; property and idempotence tests; persistence of runs | Money migration (Humanoid, Economy); Verbs `act` bridge and moving give/take/buy into deltas; seed macros for ACTIONS, Jobs and story rows |
| **B: compiler** | `src/sim/mind/{intent,scene_card,schema,lexicon,abstraction,model_backend,llama_backend,scripted_model,model_tape,consent}.gd`, `src/sim/dialogue/*`, `src/ui/intent_box.gd`, `tests/test_compiler.gd`, `tests/fixtures/programs/`, `tools/eval_intents.sh` | Tiers 1-4 against ScriptedModel; schema generation; repair loop; intent box and plan card UI; `tools/eval_intents.sh` against llama-server | `converse` replaces Talk's pipeline; delete `Dialogue.validate/execute` and `HttpBackend`; abstraction to learned macros and their persistence; record tapes for scenarios 1-4 |
| **C: living world** | `src/sim/mind/{senses,reactions,agendas,processes}.gd`, `src/actors/npc_brain.gd`, `src/world/{manifest,thing}.gd`, `src/sim/jobs/*`, `src/sim/life/*`, `src/sim/factions.gd`, `tests/test_scenarios_*.gd`, `tests/test_agendas.gd`, `tests/test_perf.gd` | Perf cuts 1, 2 and 4 first (measured before and after); Manifest and Thing; Senses with journal cursors; `_tick_run` executor in NpcBrain | Reactions rows (migrating `_on_crime`); Agendas NEEDS and faction territory; Jobs and Storyteller migration and deletion; scenario tests 1-5 end to end |

Track B uses `Interp.dry_run` from Phase 0's stubbed Overlay until A lands it, so A's first unit is `dry_run`. Track C's scenario tests depend on B's tapes, so they land last in Phase 2. Phase 3 (after both tracks) adds the REACT model path for novel stimuli, a ClaudeBackend behind `ModelBackend` if the user approves, and learned-macro sharing across saves.

---

## Synthesis decision

To be filled in by arena.

## Tradeoffs accepted

- We accept a fixed 21-op instruction set and a fixed category list in exchange for every program being checkable, dry-runnable and explainable. "Anything" means any composition of these, not any new physics.
- We accept straight-line programs (no branches, no loops) in exchange for weak-model reliability and full dry-run coverage. Choice is pushed into minds and repetition into processes, which costs more rows.
- We accept a single writer for the store in exchange for conservation and idempotence being structural. The cost is that two runs on the same object serialize by id order, and the later one fails with a Fault instead of merging.
- We accept a stateful `present` predicate (accumulator inside the commitment) as the one exception to pure predicates, because shifts and appointments need duration and polling position every frame costs more.
- We accept two sources for position (node for embodied things, `pos` mirrored at perception cadence) in exchange for not rewriting physics bodies. `pos` is derived and never saved, and predicates on embodied position read the node directly.
- We accept learned macros that persist across saves in `user://`, which makes play on one machine differ from another, in exchange for breadth growing with play. Saves also carry their macros so a save stays reproducible.
- We accept that free-text claim predicates outside the `Claims` lexicon get only generic reactions, in exchange for reactions staying data. The lexicon grows by rows.

## Alternatives considered

- **Keep nodes as the source of truth, add an IR that calls node methods.** It exposes every node class's API to the IR and spreads invariants across node scripts. Conservation and idempotence stay conventions, and novel things still need a node script. Lost on depth and on "novel things without code".
- **Open-ended code generation (the model writes GDScript or a Lisp with loops).** It hides more in the model and less in the engine. A 4B model cannot do it reliably, a dry run cannot cover loops, and impossibility cannot be explained in world terms. Lost on the weak-model constraint.
- **A planner over STRIPS-style operators (engine searches for the plan, model only states the goal).** It is attractive for weak models, because the model emits one Pred. It lost because search over open-ended categories and claims explodes, and because the player's phrasing ("slip it under her door") carries the how, not only the goal. It survives inside this design as the goal check in `dry_run`, and it is the obvious Phase 3 fallback when compose fails: search depth 3 over macros to reach the stated goal.

## Implementation reconciliation

None yet.

## Open questions and risks

- Does the user accept an intent box (Enter, type) as the primary "do anything" input alongside the existing E/G verbs, or should typed intent live only inside Talk?
- Is a 4B model good enough at tier 3 compose with an 8-step `oneOf` grammar? `tools/eval_intents.sh` decides this. If the goal-true rate is under about 60%, should compose route to the Claude API when it is approved, and stay local for pick and prose?
- Should learned macros be shared across saves by default (breadth grows forever) or stay per save (each playthrough discovers its own)?
- Should the `Claims` lexicon, `Categories` and `Processes` be extensible by the model at runtime behind review in a dev build, or only by authored rows?
- Risk: GBNF from a deep `oneOf` schema may be slow to compile per request in llama-server. Caching schemas by scene-card shape (handle count and types) would mitigate it. Measure first.
- Risk: migrating money into the store touches the HUD, Economy, Career and every money test in one wave. It is the largest single cutover in the plan.

## Next implementation step

Phase 0's `Store` with column storage, reverse indices, `apply` with stamps, and the conservation and reverse-index property test, because every other unit reads or writes through it.

---

## Module map

```
src/sim/world/        Track A
  store.gd            Store (persist "store"): columns, indices, journal, apply, save/load
  components.gd       Components.DEFS, KINDS
  categories.gd       Categories.DEFS (what can be made)
  tags.gd             Tags.DEFS (closed vocabulary, superset of today's verb_props keys)
  claims.gd           Claims lexicon (predicates and synonyms)
  ops.gd              Ops.DEFS (21 rows: args, body?, duration, crime_if)
  rules.gd            Rules.check / Rules.effect (pure, per op)
  pred.gd             Pred parse, eval, watch sets
  program.gd          Step, ArgRef, Program.parse
  interp.gd           Interp (persist "interp"): runs, budget, waits, body intents
  overlay.gd          Overlay: copy-on-write StoreView for dry runs
  faults.gd           Faults.DEFS: code -> explanation template
  macros.gd           Macro, MacroCall, Macros library
  macros_seed.gd      Seed and migrated macros as const rows
src/sim/mind/         Track B (intent..consent), Track C (senses..agendas)
  intent.gd           Intent autoload: interpret, converse, tiers, learning
  scene_card.gd, schema.gd, lexicon.gd, abstraction.gd
  model_backend.gd, llama_backend.gd, scripted_model.gd, model_tape.gd
  consent.gd
  senses.gd, reactions.gd, agendas.gd
  processes.gd        Processes.ROWS {every, guard: Pred, body: MacroCall} (tend, shift, gossip, roster, debt_interest, grow, rent, patrol)
src/world/            Track C
  manifest.gd, thing.gd
src/ui/intent_box.gd  Track B
```
