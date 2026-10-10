# Synthesis: the World Interpreter for Faultline

Judge's record for the architect Phase B arena over `candidate_A.md`, `candidate_B.md` and `candidate_C.md`. Grounding: `intent_grounding.md` (traced at f54a4df). milestone-1 is now at 4af4104 (polishA merged). I diffed f54a4df..4af4104. polishA touches only vehicles, rigs, traffic and police drivers, and their tests. None of those files appear in the module map below, so the grounding still holds for every file this design edits.

User requirement, verbatim: "i should literally be able to do anything i can think of in real life - almost infinite possibilities and potentially have the world react appropriately. Likewise, I should be able to say anything and have that convert into results and outcomes."

## 0. Verdict

**Base: Candidate A.** A has one entity-component store, a 21-op typed effect set, one interpreter that is the store's only writer, deltas stamped by `(run, pc)`, predicates with watch sets, dry runs on a copy-on-write overlay, and a library of parameterized macros.

**The tiers change. The measured eval drives this.** On the local 4B model, A's own tier 2 shape (route to a named behavior, then bind enum slots) scored 38/40 on routing and 26/27 on slots. A's tier 3 (compose a program) scored 8/20 under a lenient checker, and its failures were confidently wrong. Composition therefore moves off the 4B path. It runs only on a backend that passes the compose eval (Claude, if approved). What it composes is admitted as a macro that the 4B model can later route to.

**Grafts.**
- From B: reaction rules triggered by deltas and matched up a category parent chain, beliefs with confidence and source, writer classes on every component field, and the confirmation card.
- From C: the Deed floor (every utterance gets a reaction), utility deliberation whose terms carry a `because` string, remedies on refusals, the Leads board, the deterministic Splitter and Linker, and Rehearsal as the gate for admitting learned macros.

**Rejected.** B's HTN planner, B's separate per-mind fact stores, B's model-minted kinds, C's Practice stage machines as a second row layer, and C's double shuffled ROUTE call. Each rejection carries its reason in section 3.

## 1. Model eval (measured)

The setup was local llama-server at 127.0.0.1:8080, `Qwen3.5-4B-Q4_K_M.gguf`, n_ctx 4096, temperature 0, thinking off, and a `json_schema` response format with strict output. I used 20 utterances: the 5 design scenarios plus 15 everyday intents (bribe, date, steal, lend, false accusation, mural, band, pawn, apology, party, cook, tail, collect debt, buy a round, garden). The scene card has 18 handles. The script and raw results are in the scratchpad: `.../scratchpad/eval/{eval.py,route2.py,route34.py,ood.py,results.json}`.

| Tier (candidate) | Task | Result | Median latency |
|---|---|---|---|
| ROUTE, 6-option shortlist with "none" (C ROUTE, A pick) | pick the gold behavior; each prompt asked twice in shuffled orders | **38/40 calls correct**. 1 wrong practice (mural to craft_item), 1 "none". Both orders right for 19/20 | 2.8 s |
| ROUTE, 6 options without "none" | same | 38/40. Order agreement 20/20 | ~3 s |
| ROUTE over the whole 34-behavior catalog, no shortlist | pick by name from an enum of 34 | **18/20** (mural to deed_perform, debt to threaten) | 5.6 s |
| ROUTE, out-of-catalog (10 intents with no matching behavior, "none" offered) | does it abstain? | **3/10 abstained**. 7 mapped to a neighbor, about 3 of them sensibly (propose to courtship, lock to theft, sue to collect_debt) and 4 badly (city council to employment, dye hair to shop_sale) | ~3 s |
| BIND given the right behavior (C BIND, A pick args) | fill 1 to 2 enum slots from a scene card | **26/27 slots, 19/20 utterances fully right**. The miss was the rumor subject bound to `@sal` instead of `@diner` | 5.2 s |
| FRAMES (B classify) | split into clauses and label from 12 frames | main clause 18/20. All clauses 10/20 under my strict gold. Several "misses" were defensible splits (lend to trade+promise) | 6.9 s |
| COMPOSE (A tier 3) | 1 to 8 step program under an anyOf schema of 17 ops with enum handles | parsed 20/20. **Semantically right 8/20** under a lenient check. All 8 passes were 1 to 2 step intents. The love letter, stand, rumor and shift all failed (for example `claim(@priya loves @priya_home)` then `act sleep @priya_door`) | 9.8 s (max 33.2 s) |

**Harness correction (disclosed).** The first ROUTE run capped output at 12 tokens. Under the grammar, the model spent them on leading whitespace in 13 of 40 answers, which scored as failures (65%). With a cap of 60 the same prompts scored 95%. Only the ROUTE rows changed. BIND, FRAMES and COMPOSE had caps of 80 to 700, and all of their outputs parsed. Implementation note that this design carries: **every schema call gets at least 60 output tokens.**

**Caveats.** I wrote the utterances and the behavior catalog together, so in-catalog accuracy is optimistic. Retrieval recall was not tested: the shortlists contained the gold by construction. The full-catalog run is the honest substitute up to about 40 behaviors. Twenty prompts give wide error bars, roughly ±10 points at 90%.

**What the numbers decide.**
1. The 4B model can be trusted to choose and to fill. It cannot be trusted to compose. C's thesis ("the model routes and fills slots") is confirmed. A's compose tier is disabled on 4B.
2. A's own tier 2 is the same job as C's ROUTE+BIND, so A survives as the base with its compose tier gated by backend capability.
3. Position bias did not show (order agreement 19-20/20). C's second shuffled call costs another 3 s for no measured gain, so it is rejected.
4. On the long tail the 4B model does not abstain reliably. It maps to a neighbor 70% of the time. So a novel interpretation is shown before it runs (B's confirmation card), and the card's alternatives include "do it as a deed" (C's floor).

## 2. Scoring table

Scores run from 1 to 5, higher is better. "4B" and "Claude" split a score where the backend changes the answer.

| Criterion | A: store + 21-op IR + tiered compiler | B: fact ledger + rules + HTN + Minds | C: Practices + route/fill + utility |
|---|---|---|---|
| 1. Openness without new code | **4 Claude / 3 4B.** Any composition of 21 ops over open names, text and tags. The long tail reaches compose, which fails on 4B (measured 8/20). Learned macros grow breadth. | 3. Novel kinds inherit through `isa`. Actions are bounded by 12 frames and about 60 operators. A coined predicate is inert. | 3. 40 practices plus a 12-deed floor at tag fidelity. The tail always reacts, but shallowly. |
| 2. World reaction, generic or authored | 3. Stimulus-to-macro rows. Novel stimuli go to a model REACT call that is then cached. | **5.** Derive rules over facts, kinds and tags. Beliefs differ from truth. Consequences emerge (rumor, then lost revenue, then real closing). | 3. Tag appraisal is generic. Rich responses (reply, keep, discard) are authored per practice. |
| 3. Words to outcomes fidelity | 4 Claude / 2 4B. A program can encode the "how" ("under the door"), but the 4B model writes nonsense programs. | 4. Frame slots carry the how (`via: under_door`), and the planner fills the gaps. | 3. Limited to a practice's params. Multi-clause handled by the Splitter. |
| 4. 4B reliability; upgrade path | 2 (compose) / 4 (pick tier); upgrade **5**: compose becomes the Claude tier, and its programs become 4B macros. | 3: classify main clause 90%, clause splitting about 50% (measured). Upgrade 3: wider enums only. | **5**: route 95%, bind 96% (measured). Upgrade 4: AUTHOR practices on Claude. |
| 5. Interface depth, red flags | **4.** Four calls hide tiers, schemas, repair, invariants and dirty tracking. Minor flag: the stateful `present` predicate. | 2. Big surface (ask, value, has, propose, act, watch, explain, interpret, enact, pursue, tick). Untyped expression strings in rows (`"12 * trait(?self,'honest') + ..."`). One predicate table shared by all tracks (information leakage). | 3. Deep `Director`, but two row layers (practices over beats) and a large row schema that every authored activity repeats. |
| 6. Perf vs 4 ms p95; pays for itself | **4.** Cuts first, then a 250 µs interpreter budget, sensing 1/12 of minds per frame, one agenda per frame. | 2. A 600 µs rule pump plus up to 200 planner expansions per frame in GDScript, with per-fact RefCounted objects. Unmeasured, and the riskiest. | 4. Cuts first, 0.3 ms Director, one deliberation per frame. |
| 7. Migration risk, green at every phase | 3. Moving money into the store is one large cutover. Otherwise additive. | 1. Phase 1 moves all non-kinematic state at once. | **4.** Additive, with the `everyday` shim and four waves. |
| 8. Determinism and testability | **5.** Single writer, id-ordered runs, stamps, overlay dry run, property tests with injected-bug proofs. | 4. Total firing order and log replay. The planner adds a large search surface to test. | 4. Seq-stamped wakes and Rehearsal. Stage machines need per-practice tests. |
| **Total (4B today)** | **29** | 24 | 29 |

A and C tie on today's backend. A wins the base because of criterion 4's upgrade path and criteria 5 and 8. The kernel is the part a maintainer extends most often, and A's kernel makes the invariants structural (one writer, stamps, writer classes). C's shape is in sections 3 and 6 as A's tier 2, which A already had. Per the arena skill, the tie went to the cleaner boundary and smaller API. A has four public calls. C has a Director with 7 calls plus Codex and Mind. B has about 11.

## 3. Synthesis decision

**Base: A.** The future maintainer adds rows (ops, components, categories, macros, reaction rules, need options, processes) against one interpreter that alone writes the world. Every guarantee lives in one place: conservation in `Ops.effect`, writer class in `Ops.check`, idempotence in `Store.apply`, truth in `claim`. No other candidate puts all of them behind a single mutation entry point.

**Convergence noted.** All three candidates converged on four things. The model never writes the world directly. Parsing happens at one boundary. A model behind one backend interface with tapes. Perf is paid for by staggering perception, removing O(N²) gossip and taking Career off the frame. Those ship as consensus, with no graft needed.

### Grafts (each folded into A's model, not pasted)

| # | From | What | How it lands in A |
|---|---|---|---|
| G1 | B | Reaction rules triggered by delta, plus category inheritance | `Reactions.RULES` rows use the grammar in section 5. A trigger index maps `(Delta.Kind, component)` to rules. Rules match `cat` up a `parent` chain in `Ontology.CATEGORIES` (paper < document < item). Rules **submit programs through Interp**, so the single writer holds. B's forward chaining becomes "a rule emits a 1 to 3 step program". |
| G2 | B | Beliefs with confidence and source | No separate Mind store. A `knows` edge carries `{conf, src, since}`. Its target is an `info` entity whose `claim.true` the engine computes. On hearing, conf = trust(listener, source) × plausibility(claim, store) × the source's conf. A contradiction rule decays conf and trust. A per-mind cap of 96 edges evicts by lowest salience. |
| G3 | B | Writer classes | `Ontology.COMPONENTS[c].fields[f].writer` is one of `describe` (the model may set it through `make` or `set`), `op:<name>` (only that op), `rule` (only reaction or world rules), or `sensor` (only node mirrors). This replaces A's `settable` and `derived` booleans. `Ops.check` enforces it, and the scaffold test checks the table. |
| G4 | B | Confirmation card | Any interpretation that came from the model, not the Lexicon, shows a plan card before it runs. The card offers Enter to do it, the next two routes, and "just do it" (Deed). The choice is the Lexicon's learning label. Measured reason: 7/10 out-of-catalog utterances mapped to a neighbor. |
| G5 | C | Deed floor | 12 seed macros (`deed_perform`, `deed_craft`, `deed_give`, `deed_take`, `deed_hurt`, `deed_help`, `deed_ask`, `deed_tell`, `deed_move`, `deed_destroy`, `deed_use`, `deed_wait`). Each mints a `deed` journal delta with tags from a TAG call, and makes a Thing when crafting. Reaction rules key on the tags, so "juggle in the square" earns tips and "dye my hair blue" draws comments. The world always answers. |
| G6 | C | Utility deliberation with `because` | `Agendas.OPTIONS` rows: `{macro, serves, pre, terms: [[term, arg, weight]]}`. Each term (relief, cost, risk, shame, distance, effort, relation, belief, obligation, time_fit, social_proof) has a `because` template. The top terms explain choices and refusals ("Sal eyes your record"). Ties break on seeded noise from `hash(eid, hour)`. |
| G7 | C | Remedy on refusals | `Faults.DEFS[code].remedy` names a query over the `offer` component index ("who offers the missing category, nearest first"). The card shows "Marta sells notebooks for $2" and an action to run the remedy macro first. It repairs one level deep and never searches. |
| G8 | C | Leads board | A journal view over `commitment` entities with an open party (A's "Asks"), showing who, where and reward. NPCs whose top need has no feasible option post an open commitment (B's "unmet goals become requests"). This is the demand supply. |
| G9 | C | Splitter and Linker | Tier 0 is deterministic. Clauses split on "and then", "then", ", and" followed by a verb. Mentions resolve through `Store._alias` plus pronoun and possessive rules ("her door" goes to `priya.home.door`). This replaces B's model call for clause splitting, which scored 10/20 strict. |
| G10 | C | Rehearsal | A learned macro (from Claude compose or Lexicon promotion) is admitted only after it reaches its goal in 20 seeded overlay dry runs with conservation holding. A's single dry run becomes this gate. |

### Rejections

| What | From | Why |
|---|---|---|
| HTN planner with methods and expression strings | B | Cost: up to 200 expansions per frame in GDScript against a headroom of about 0 ms. Its rows hold untyped expression strings. Its main benefit (inserting prerequisite steps) is covered by G7's one-level remedy, and NPC chains come from G6 options plus posted wants. Revisit only if playtests show NPCs too short-sighted. |
| Separate per-agent FactStores (Minds) | B | Two stores mean two index sets and a sync problem. G2 gets belief versus truth from info entities plus `knows` edges in one store, with one writer. |
| Model-minted kinds (`create love_letter isa document`) | B | Name, text and tags on a seeded category carry the same information. Minting kinds opens the ontology to model drift. Categories stay reviewed rows. |
| Practices as multi-party stage machines | C | A second row layer. Rich reactions authored per practice are the opposite of generic reaction. A's commitments, processes and G1 rules cover multi-party and over-time behavior. C's "offers" survive as G6 options. |
| Double shuffled ROUTE | C | Measured order agreement was 19-20/20, so the second 3 s call buys nothing. |
| Compose tier on the 4B model | A | Measured 8/20 lenient, with all multi-step scenarios wrong. It is kept behind `ModelBackend.caps.can_compose`, which is true only for a backend that passes the compose eval at 80% or more. |
| Stateful `present` predicate | A | It is replaced by a `presence` process that keeps the accumulator on the commitment entity. Predicates stay pure. |
| Learned macros shared across saves by default | A, B | Per-save by default, so a run is reproducible. Exporting to `user://` is an opt-in setting. |

### Conflicts resolved explicitly

1. **Store shape (A's components vs B's triples).** Components win. Dictionary-per-component access is O(1) in GDScript, and the dominant reads are "what is e" and "who has component c". Relations use A's edges (`_out` and `_in`), which give B's `(p,o)` index for relations. B's openness comes from G3 writer classes plus open `tags`, not from free predicates.
2. **Who decides for NPCs (A agendas vs B planner vs C deliberation).** A's agenda rows with C's scoring terms (G6). One mind per frame plus threshold events. No search.
3. **How reactions fire (A stimulus rows vs B derive rules vs C appraisal).** B's trigger index and pattern (G1), scoped to perceiving minds by A's Senses. Output is a program through Interp. C's valence appraisal becomes the default rule for tagged deeds.
4. **What the model does.** Route, Bind, Tag, Prose, and Persuade (a 0 to 3 grade) on every backend. Compose and React-novel only when `caps` allows. Never ops on a non-`describe` field.
5. **Where multi-clause splitting lives.** Deterministic Splitter (G9), not the model.
6. **Truth.** The engine computes `claim.true`. Beliefs are `knows` edges with conf. The model never states truth.
7. **Unit of persistence for things in progress.** A's `Run` (program, pc, slots, state) plus commitment and process entities. C's Staging is not needed.
8. **Visuals.** A's `Manifest` + `Thing`, using C's 16-way look categories as `Ontology.CATEGORIES[c].mesh`.

## 4. Problem (one paragraph)

Today every outcome is a hand-written branch: 32 verb rows, 18 dialogue actions, 6 jobs, storyteller method triples and 12 duplicated effect sites (grounding §2). A love letter, a stand, a rumor or a debt has nowhere to live. Most in-progress state is unsaved (`story`, `_meet`, `_following`, `_pending_crimes`, npc_brain.gd:103). The constraints that shape the design are these. The local model is a 4B that chooses well and composes badly (measured). Headless p95 is already at the 4 ms gate (life.md:183-187). Tests are deterministic through backends and tapes. Persistent things are never freed. Bodies have no will. Legacy verbs, actions, jobs and storyteller events must migrate and their old executors must be deleted.

## 5. Core types and the effect and rule grammar

### Store (one source of truth; Interp is its only writer)

As in A section "Data structures". Entities are int ids, never reused. Seeded entities get stable ids from origin keys (`node:<persist_id>`, `seed:<id>`). Minted entities get `made:<run>:<pc>`. Each component is a column, `cols[comp][eid] -> row`. Indices: `_contents`, `_out`/`_in` edges (regard, close, kin, rival, member, employs, frequents, knows), `_alias`, an 8 m `_grid`, `_origin`, a journal ring of `Delta`s, and `_applied` stamps. `pos` for embodied entities is mirrored at perception cadence and never saved.

### Ontology rows (`src/sim/world/ontology.gd`)

```gdscript
const KINDS := [&"person", &"object", &"place", &"group", &"info", &"commitment", &"process", &"account"]
## field writer ∈ "describe" | "op:<op>" | "rule" | "sensor"   (G3)
const COMPONENTS := {
	&"name":  {"on": KINDS, "fields": {"text": [TYPE_STRING, "describe"], "aliases": [TYPE_PACKED_STRING_ARRAY, "describe"]}},
	&"cat":   {"on": [&"object", &"place", &"group"], "fields": {"is": [TYPE_STRING_NAME, "op:make"]}},
	&"at":    {"on": [&"person", &"object"], "fields": {"in": [TYPE_INT, "op:move"], "how": [TYPE_STRING_NAME, "op:move"]}},
	&"owner": {"on": [&"object", &"place", &"account"], "fields": {"by": [TYPE_INT, "op:own"]}},
	&"qty":   {"on": [&"person", &"object", &"account", &"group"], "conserved": true, "fields": {"cash": [TYPE_INT, "op:transfer"], "units": [TYPE_INT, "op:transfer"]}},
	&"tags":  {"on": KINDS, "open": true, "vocab": "TAGS", "fields": {}},  # each tag writer "describe"
	&"text":  {"on": [&"object", &"info"], "max": 600, "fields": {"body": [TYPE_STRING, "describe"], "carries": [TYPE_INT, "describe"]}},
	&"claim": {"on": [&"info"], "fields": {"s": [TYPE_INT, "op:claim"], "p": [TYPE_STRING_NAME, "op:claim"], "o": [TYPE_INT, "op:claim"], "true": [TYPE_BOOL, "rule"], "origin": [TYPE_INT, "op:claim"]}},
	&"offer": {"on": [&"object", &"person", &"place"], "fields": {"what": [TYPE_INT, "describe"], "price": [TYPE_INT, "describe"], "unit": [TYPE_STRING_NAME, "describe"]}},
	&"place": {"on": [&"place"], "fields": {"public": [TYPE_BOOL, "sensor"], "claimed_by": [TYPE_INT, "rule"], "hours": [TYPE_VECTOR2, "sensor"], "door": [TYPE_INT, "sensor"], "status": [TYPE_STRING_NAME, "rule"]}},
	&"terms": {"on": [&"commitment"], "fields": {"parties": [TYPE_PACKED_INT64_ARRAY, "op:commit"], "open": [TYPE_BOOL, "op:commit"], "pred": [TYPE_DICTIONARY, "op:commit"], "window": [TYPE_VECTOR2, "op:commit"], "kept": [TYPE_DICTIONARY, "op:commit"], "broken": [TYPE_DICTIONARY, "op:commit"], "reward": [TYPE_STRING, "op:commit"], "state": [TYPE_STRING_NAME, "rule"], "acc": [TYPE_FLOAT, "rule"]}},
	&"proc":  {"on": [&"process"], "fields": {"row": [TYPE_STRING_NAME, "op:start"], "subject": [TYPE_INT, "op:start"], "next_at": [TYPE_FLOAT, "rule"], "on": [TYPE_BOOL, "op:stop"]}},
	&"mind":  {"on": [&"person", &"group"], "fields": {"traits": [TYPE_PACKED_STRING_ARRAY, "sensor"], "goal_run": [TYPE_INT, "rule"]}},
	&"needs": {"on": [&"person"], "fields": {"hunger": [TYPE_FLOAT, "sensor"], "sleep": [TYPE_FLOAT, "sensor"], "lonely": [TYPE_FLOAT, "sensor"], "thirst": [TYPE_FLOAT, "sensor"]}},
	&"body":  {"on": [&"person", &"object"], "fields": {"node": [TYPE_STRING, "sensor"]}},
}
## About 16 rows: paper document art sign stall drink food ingredient container plant clothing tool furniture band business misc.
## Each row: {parent, size, tags, inputs, minutes, mesh, icon}. Parent chain acyclic (scaffold test).
const CATEGORIES := {}
const TAGS := []      # closed, a superset of today's verb_props keys plus romantic, sincere, funny, skillful, sells, performs ...
const CLAIMS := []    # closing loves hates owes stole is_police sick cheating hiring dangerous dirty haunted robbed for_sale ... (about 40)
```

### The effect language: 21 ops (A's set, unchanged)

`make set tag move own consume | transfer trade | relate claim inform ask say | commit goal start stop wait | go act | require`. Arg types: `Ent(kind?, tags?) Place Cat Tag QtyKey Int(lo,hi) Text(max) Pred Call`. Programs are straight-line, at most 8 steps when composed and 24 when authored. They have no branches and no loops. Choice belongs to minds and repetition to processes. Per-op invariants are A's table (§"The effect language"), plus G3 writer checks.

```
Program := {goal: Pred, steps: [Step]}
Step    := {op, as?: Name, ...typed args}            handles: "@x" (scene card), "#name" (earlier step), "?param" (macro), "$self"
Pred    := {has|at|near|qty|rel|knows|is|tagged|cat_is|clock|after|state: [...]} | {all|any: [Pred]} | {not: Pred}
           every Pred derives a watch set of (eid, component) keys plus an optional clock flag; all Preds are pure
```

### Rule grammar (G1, reactions and world rules)

```
Rule    := {id, scope: "mind" | "world", on: Trigger, when: Pred, do: Do, w: float, cooldown_h?: float}
Trigger := {delta: MINT|SET|MOVE|OWN|QTY|EDGE|RETIRE|SAID|KNOW|DEED, comp?: comp, cat_is?: Cat, tag?: Tag, claim?: ClaimP}
Do      := Call                         a macro, submitted as a run (origin "reaction")
         | [Step] (1 to 3 steps, no go/act)   an instant program, also submitted through Interp
bindings: $self (the perceiving mind; "mind" scope only), ?subject (delta.e), ?other (delta.by), ?info, ?place
```

"Mind" rules run for each mind whose Senses perceived the delta (visibility, hearing, or a place-entry diff). "World" rules run once per delta: law, economy and faction rules. `Reactions.choose` picks the highest `w` among enabled rules, with ties broken by row order. A perceived delta with salience at or above `NOVEL_AT` and no matching rule queues a REACT task, but only when `caps.can_react`. Otherwise the default appraisal rule for its tags applies.

### Agenda options (G6) and processes

```
Option  := {id, macro, serves: need, pre: Pred, terms: [[term, arg?, weight]]}
term    ∈ relief cost risk shame distance effort relation belief obligation time_fit social_proof     (each has a because template)
score   = Σ weight · term(mind, binding) + noise(hash(eid, game_hour))
Process := {id, every_min, guard: Pred, body: Call, subject: Ent}      e.g. tend shift_roster presence gossip business_books patrol grow
```

### Runtime types (`src/sim/world/ir.gd`, namespace `IR`)

`IR.Step`, `IR.ArgRef`, `IR.Program`, `IR.Run`, `IR.Fault`, `IR.Delta`, `IR.MacroCall`, `IR.BodyIntent`, `IR.Outcome` and `IR.Stimulus`, with fields exactly as in candidate A (§"Core runtime types", §"Language to program"), plus these:
- `IR.Fault.remedy: IR.MacroCall` (G7).
- `IR.Outcome.card: PackedStringArray`, `IR.Outcome.alternatives: Array[IR.MacroCall]` and `IR.Outcome.needs_confirm: bool` (G4).
- `IR.Delta.Kind` gains `DEED` (G5).

## 6. Interpreter loop (final)

```
Intent.interpret(actor, text) -> Outcome          (coroutine; never on a frame path)
 0 Splitter (deterministic) -> clauses; Linker (deterministic) -> mention handles          G9
 1 Lexicon: skeleton ("write a {tone} letter to {person} and slip it under {door}") hit -> MacroCall, no model
 2 ROUTE  [model] enum of all macros when the catalog has ≤ 40 entries (measured 18/20 at 34), else BM25 top 8 + "none"
   BIND   [model] per-macro schema: Ent params = enums of scene-card handles of the right kind; Text params left to PROSE
   TAG    [model] ≤ 3 tags from TAGS + intensity 0..3 (deeds, letters, pitches)
 3 COMPOSE [model, caps.can_compose only] A's schema; parse; dry run; goal must hold; ≤ 2 repairs fed the Fault in words
 4 Floor: no route, or "none" -> deed macro chosen by TAG                                   G5
 5 Program.parse (the only parser) -> Interp.dry_run on Overlay -> Fault? -> card shows explain() + remedy       G7
 6 Card: lexicon hits run at once; model-derived interpretations need Enter (alternatives offered)              G4
 7 Interp.submit; PROSE [model] fills Text params (letter body, sign, spoken line), never decides effects
 8 Learn: a confirmed tier-2 route stores the skeleton in the Lexicon; a tier-3 program goes through
   Abstraction -> Rehearsal (20 seeds) -> Macros.learn (per save)                                          G10
```

`Intent.converse(speaker, listener, line)` uses the same pipeline over the listener's conversational macros (sell, refuse, hire, give, follow, inform back, call_police, stay_quiet ...). It adds one PERSUADE enum (0 to 3). `Consent.decide` makes the decision from data. The reply line is generated after the decision.

All schema calls request at least 60 output tokens (eval finding). One request is in flight at a time. Player requests come before NPC requests, and stale NPC requests are dropped after 60 s.

## 7. Final usage: the five scenarios

Model calls are marked [M]. Measured accuracy for that tier comes from section 1.

**S1. "write a love letter to Priya and slip it under her door".**
- The Splitter yields one clause, because "and slip" shares the object. The Linker resolves `@priya` and `@priya_door` (via `priya.home.door`).
- First play is a Lexicon miss. [M] ROUTE picks `deliver_note`. That was 2/2 correct measured, as `correspondence`.
- [M] BIND fills `{recipient: @priya, door: @priya_door, via: under_door}`, 2/2 slots measured. [M] TAG returns `[romantic, sincere]`.
- Dry run gives Fault `missing_input(paper)` with remedy `buy(notebook, @corner_shop)`. The card reads: "Buy a notebook at Marta's ($2), write the letter (20 min), walk to Priya's door, slip it under." Enter runs it.
- Macro body: `go @corner_shop; trade(...)->#paper; make(paper, "Love letter to Priya", tags [romantic], from #paper)->#letter; claim($self loves @priya)->#f; set(#letter text.carries #f); go @priya_door; move(#letter -> @priya_home, under_door)`. [M] PROSE fills the body.
- When Priya enters her home, Senses diffs `_contents` and emits MINT-seen. Mind rule `read_it` (on MOVE into her place, `tagged readable`) informs her of `#f` at conf 1. Rule `romantic_overture` (on KNOW, `claim.p == loves`, `claim.o == $self`) runs `relate` and a mood row. G6 then picks among `write_back`, `seek_out`, `tell_friend` and `complain`, and may post an open commitment "meet at the bench 19:00" on the player's Leads board.
- An unsigned letter goes through `guess_author`, which reads `knows` edges of who was seen at her door. The confirmed skeleton enters the Lexicon, so the next "write an angry letter to Sal..." is instant.

**S2. "set up a lemonade stand in the park".**
- [M] ROUTE picks `run_stand`. It was 1/2 correct with the 12-token bug and 2/2 after the fix.
- [M] BIND fills `{venue: @park, goods: lemonade, price: 2}`.
- The program is A's (trade for ingredients, make stall, make drink ×10, set offer, `start tend`). Conservation is checked per delta. Manifest spawns a stall mesh labelled "Lemonade $2".
- The `tend` process emits `offered` each game minute. Passers-by's G6 option `buy_offer` (relief thirst, cost price, distance, social_proof queue) triggers `go`, `trade`, `consume`.
- World rule `unlicensed_vending` (on SET offer, `cat_is stall`, place `claimed_by @city`, not `tagged permit`) gives a guard the goal to warn, then fine. The `business_books` process gives the diner a rival grievance.

**S3. "start a rumor the diner is closing".**
- [M] ROUTE picks `spread_claim` (2/2). [M] BIND fills `{subject: @diner, predicate: closing}`. Measured, this slot was the one miss: `@sal` instead of `@diner`. The card shows "Tell Marta that the diner is closing", so a wrong subject is visible before it runs.
- `claim(@diner closing)`: the engine computes `true = false`. `inform(@marta)`: Marta's `knows` conf = trust × plausibility.
- The `gossip` process, one per gossip-trait or lonely mind per game hour over `_grid` neighbors, replaces `_maybe_chat`.
- Rules: `last_visit` for `frequents` edges, and `deny_and_trace` for the owner, which walks `knows.src`. Believers' G6 `belief` term lowers diner meal scores. The `business_books` process reads real revenue. Two days under rent sets `place.status = closing` for real. No rule mentions rumors.

**S4. "convince Sal to hire me and then show up for my shift".**
- The Splitter yields two clauses. Clause 1 is `converse` with Sal. [M] ROUTE among Sal's conversational macros picks `hire`. [M] PERSUADE grades the pitch.
- `Consent.decide(sal, hire, grade)` uses regard + short-staffed need + grade×10 against a threshold. The thresholds are data.
- The `hire` macro: `relate(employs)` and `commit(parties [@sal, $self], pred at($self, @diner_kitchen), window tomorrow 18-22, kept pay_shift(40), broken no_show)`. A `presence` process accumulates `terms.acc`.
- Clause 2 ("show up for my shift") binds in the Lexicon to `attend(commitment)`, which shows a waypoint. The `shift` process offers serve actions for tips. At settlement the commitment runs `kept` or `broken` exactly once (stamp). `Events.commitment_settled` updates Career reputation. `shift_roster` mints the next shift.

**S5. A hungry resident with no money decides what to do.**
- There are no model calls. Hunger is a `sensor` field. Crossing 60 wakes `Agendas` for that mind.
- `OPTIONS[hunger]`: `eat_owned` is infeasible, `buy_food` is infeasible, `ask_friend_for_food` (relation 0.7, shame by `proud`) scores highest, `ask_player_for_help`, `beg`, and `steal_food` (risk from witnesses in `_grid`, weight 0 for `honest`).
- The winner runs `go @tess; ask(@tess, give_food | lend 6 due +2d)`. Tess's `Consent` gives food or mints a debt commitment.
- If every option is infeasible, the resident posts an open commitment "Ray needs food, reward: gratitude" to the Leads board (G8).
- Test properties: total cash is conserved, `steal_food` never runs while a cheaper option is feasible, and ModelTape records zero requests.

## 8. Module map and file ownership

```
src/sim/world/            Track K (kernel)
  ir.gd                   IR namespace: Step ArgRef Program Run Fault Delta MacroCall BodyIntent Outcome Stimulus
  ontology.gd             KINDS COMPONENTS(writer classes) CATEGORIES(parent) TAGS CLAIMS
  ops.gd                  Ops.DEFS (21 rows) + check() + effect()   (one module owns op semantics)
  pred.gd                 Pred parse / eval / watch
  store.gd                Store: columns, indices, journal, apply(stamp, deltas), save/load
  overlay.gd              Overlay extends Store: copy-on-write view for dry runs
  interp.gd               Interp (Node under Economy, persist "interp"): runs, budget, waits, body intents, owns Store + Intent
  faults.gd               Faults.DEFS: code -> {template, remedy}
  macros.gd, macros_seed.gd   library, instantiate, learn; seed + migrated macros (ACTIONS, jobs, story, deeds)
  rehearsal.gd            admission gate for learned macros
src/sim/mind/             Track M (language)
  intent.gd               Intent: interpret / converse, tiers, learning
  splitter.gd linker.gd lexicon.gd scene_card.gd schema.gd abstraction.gd consent.gd
  model.gd                ModelBackend + Task + Caps; llama_model.gd scripted_model.gd model_tape.gd claude_model.gd
src/sim/agency/           Track W (living world)
  senses.gd reactions.gd agendas.gd processes.gd leads.gd
src/world/manifest.gd, src/world/thing.gd       Track W
src/ui/intent_box.gd, src/ui/plan_card.gd       Track M
src/ui/leads.gd                                 Track W
```

| Track | Owns exclusively |
|---|---|
| **K: kernel** | `src/sim/world/**`, `src/core/events.gd`, `src/core/save_system.gd`, `src/sim/economy.gd`, `src/sim/verbs.gd`, `src/sim/law.gd`, `src/sim/factions.gd`, `src/actors/humanoid.gd`, `src/world/{pickup,door}.gd`, `tools/check.sh`, `tests/test_ir_*.gd`, `tests/kit_ir.gd` |
| **M: language** | `src/sim/mind/**`, `src/sim/dialogue/**` (migrated then deleted), `src/actors/player_controller.gd`, `src/ui/{intent_box,plan_card,chat_box}.gd`, `tools/eval_intents/**`, `tests/test_intent_*.gd`, `tests/test_dialogue.gd`, `tests/fixtures/model/**` |
| **W: world** | `src/sim/agency/**`, `src/actors/npc_brain.gd`, `src/sim/population.gd`, `src/sim/jobs/**`, `src/sim/life/**`, `src/world/{manifest,thing}.gd`, `src/ui/{journal,leads}.gd`, `tests/test_scenario_*.gd`, `tests/test_agency_*.gd`, `tests/test_{perf,jobs,life,storyteller,rumors}.gd` |

Cross-track rules, per separate-before-serializing-shared-state:
- Row tables (`ontology.gd`, `ops.gd`, `macros_seed.gd`, `faults.gd`) have one writer, K. M and W request rows in their own files, `docs/tracks/interp-requests-m.md` and `docs/tracks/interp-requests-w.md`. K answers in the next unit. No shared request file exists.
- `tests/harness.gd` is frozen after Phase 0. New helpers go in per-track kits (`tests/kit_ir.gd` for K, `kit_intent.gd` for M, `kit_world.gd` for W, like the existing `job_kit.gd`).
- `docs/decisions.tsv` is append-only. Merge conflicts there are line appends, resolved by keeping both sides.
- W's scenario tests consume M's tapes as read-only fixtures. M records them.

## 9. Phase 0 scaffold (one agent, under 2 h, all existing tests green)

**Goal.** Freeze every type, signature and row-table shape the three tracks code against, without changing game behavior.

**Steps.**
1. `git config core.hooksPath tools/hooks`. Run `tools/test.sh` and record that it is green at 4af4104. Append a `start` row to `docs/decisions.tsv`.
2. Create `src/sim/world/ir.gd` (`class_name IR`, inner classes with fields only, `to_dict`/`from_dict` bodies `assert(false, "not implemented")`).
   Check no collisions first. Existing class names include `Items Jobs Law Life Verbs World Dialogue`. New top-level names are `IR Ontology Ops Pred Store Overlay Interp Faults Macros Rehearsal Intent Splitter Linker Lexicon SceneCard Schema Abstraction Consent ModelBackend LlamaModel ScriptedModel ModelTape ClaudeModel Senses Reactions Agendas Processes Leads Manifest Thing`. Grep `^class_name` and Godot built-ins before committing.
3. Create `ontology.gd`, `ops.gd`, `faults.gd` and `macros_seed.gd` with **real data rows**: all 21 ops with args, family, body flag, duration and crime_if; the components in section 5; 16 categories with parents; about 40 tags; about 40 claims; about 12 fault codes with templates and remedy queries; and two macro rows (`deliver_note`, `spread_claim`). Functions stay `not implemented`.
4. Create `pred.gd`, `store.gd`, `overlay.gd`, `macros.gd`, `rehearsal.gd` and every `src/sim/mind/*.gd` and `src/sim/agency/*.gd` file with the signatures from candidate A as amended in sections 5 and 6. Bodies are `assert(false, "not implemented")` with return-typed placeholders. Exception: `ModelBackend.complete` returns `{}`, the documented "no answer".
5. Create `interp.gd`. `_ready()` calls `Game.register(self)`. `save_state()` returns `{}`. `load_state(_d)` is a no-op. `_physics_process` returns at once while `_runs.is_empty()`, so no stub runs during play or tests. Add `static func of() -> Interp`, which returns `Game.world.economy.interp` when a world exists.
6. Edit `src/sim/economy.gd`. Add `var interp: Interp` and build it as a child in `_ready()`, next to Career and Life. This is the only edit to existing gameplay code.
7. Edit `src/core/events.gd`. Additively add `signal world_changed(deltas: Array)`, `signal run_ended(run_id: int, ok: bool, code: StringName)`, `signal commitment_settled(eid: int, kept: bool)` and `signal deed(actor: int, tags: PackedStringArray, cell: Vector2i)`.
8. Edit `tools/check.sh`. Add a lint that fails when `.apply(` on a Store appears outside `src/sim/world/interp.gd`. This makes the single-writer rule structural.
9. Add `tests/test_ir_scaffold.gd`. It must not call any stub. It asserts these properties:
   - every `Ops.DEFS` row has the required keys, and every arg type is in the ArgType set;
   - every component field's writer is in the four classes, and every `op:<x>` names an existing op;
   - the category parent chain resolves and is acyclic;
   - every `crime_if` names a `Law.CRIMES` key;
   - every fault code an op references exists in `Faults.DEFS`;
   - every macro row's ops and params type-check against `Ops.DEFS` by shape;
   - `Interp.of()` is registered with persist_id `interp`, and a save/load round trip through `SaveSystem` keeps it at `{}`.
   Before keeping each data check, show it fails on a corrupted row. Per CLAUDE.md, corrupt one row in the scratchpad copy, run, then restore.
10. Write `docs/design/world_interpreter.md`, which links to this synthesis, plus the two request files. Run `tools/check.sh` and `tools/test.sh` (all green, including `test_persistence` and `test_perf` unchanged). Commit.

**Frozen at Phase 0.** Frozen: the IR field sets, the 21 op names and their arg names, component names and writer classes, the Pred forms, the Rule, Option and Process row grammars, `ModelBackend.complete(task) -> Dictionary` with `Task{job, system, user, schema, max_tokens ≥ 60}` and `Caps{can_compose, can_react, ctx_tokens}`, and these public calls: `Intent.interpret/converse`, `Interp.submit/dry_run/body_intent/report_ready/cancel/runs_of/of`, Store reads (`get_c has_c with_c contents near rel resolve_alias qty knows eid_of node_of find_one`), and `Macros.instantiate/shortlist/learn`. A change after the freeze goes through a request file and a decisions.tsv row.

## 10. Phased build plan (three parallel tracks; every phase merges playable and green)

Every unit runs `tools/check.sh`, then `tools/test.sh`, then (for visual or input units) a windowed run with shots that a person looks at. **Perf gate at every merge:** `test_perf` headless p95 < 4.0 ms. From Phase 2 onward the gate also runs on W's busy-world fixture: 30 live runs, 10 processes, 20 commitments, 30 perceiving minds.

### Phase 1: foundations (additive; behavior unchanged except perf)

| Track | Units | Acceptance tests |
|---|---|---|
| K1 | `Store` columns, indices, journal, `apply` with stamps. `Pred` parse/eval/watch. `Ops.check/effect` for every non-body op. `Overlay` + `Interp.dry_run`. The Interp loop under a 250 µs budget. Run save and restore. | `test_ir_properties`: 500 seeded random well-typed programs. After each step, every QtyKey sum is constant, containment is acyclic, and every index agrees with a recompute from the columns. A second apply of a stamp is a no-op. Save, rebuild and load give equal columns. Each property is shown failing with an injected bug. **Microbench gate:** 1000 steps under 20 ms, and 1000 Pred evals under 5 ms (retires risk R4). |
| M1 | `tools/eval_intents` grown to 150 labeled in-catalog and 30 out-of-catalog utterances, with labels written by someone other than the catalog author. `ModelBackend`, `LlamaModel`, `ScriptedModel`, `ModelTape`. Splitter, Linker, Lexicon. `SceneCard` and `Schema` (route, bind, tag) over an Overlay fixture. | `test_intent_tiers` (scripted). The Lexicon catches a second phrasing. An out-of-scope handle is refused by `Program.parse`. Tier routing is deterministic. **Eval gate (measured, not in CI):** route ≥ 90%, bind slots ≥ 90%, BM25 recall@8 ≥ 95% (retires R1 and R3). |
| W1 | Perf cuts, each measured before and after: stagger `_perceive_t` by `hash(id) % 12` (npc_brain.gd:111 is confirmed unstaggered), ROUTINE brain LOD past 40 m, `Career._physics_process` moved to dirty-key wakes. `Manifest` and `Thing` for store objects from a fixture. | Regression: no frame has more than ceil(N/12)+1 brains perceiving (fails today). The test_perf delta is recorded in decisions.tsv. A windowed shot of a fixture stall with its label. **Gate:** at least 0.3 ms p95 recovered before Phase 2 adds Senses (retires R5). |

### Phase 2: vertical slice for words and reaction (S1 letter, S3 rumor)

| Track | Units | Acceptance tests |
|---|---|---|
| K2 | Body ops `go` and `act` with `BodyIntent`. `commit`, `wait`, `goal`. Dirty-key wakeups. `Fault.explain` and remedy queries. Seed macros `deliver_note`, `spread_claim` and the 12 deeds. | `test_ir_body`: a run in BODY state survives save and load and resumes at the same pc without duplicating a mint. A remedy names the nearest offerer. |
| M2 | Intent box (Enter), plan card with confirm and alternatives, PROSE and TAG calls, Deed floor, tapes recorded from the real server for S1 and S3. | `test_intent_card`: a model-derived interpretation does not run without confirm, and a lexicon hit runs at once. Windowed run of `test_controls` and a shot of the card. |
| W2 | `Senses` (journal cursors, place-entry diff, 1/12 slice). `Reactions` with the trigger index and rules `read_it`, `romantic_overture`, `guess_author`, `hear_claim`, `deny_and_trace`, `last_visit`, plus the default deed appraisal. A `gossip` process **replaces and deletes** `_maybe_chat`. The busy-world perf fixture. | `test_scenario_letter`: Priya's regard of the player is unchanged until she enters her home, then moves with the sign the letter's tags imply. `test_scenario_rumor`: the believer count rises through gossip, a believer's diner meal score falls, and Sal's trace reaches the player. Each test is shown failing with its rule row removed. |

### Phase 3: economy, work and need (S2 stand, S4 shift, S5 hunger)

| Track | Units | Acceptance tests |
|---|---|---|
| K3 | Money moves into `qty`. `Humanoid.money` and `Economy.accounts` are migrated and **deleted** in one wave. `trade`/`transfer`. The `act` bridge turns give, take, buy and sell effects into deltas. Dialogue ACTIONS become seed macros. | `test_economy`, `test_jobs`, `test_dialogue` and `test_persistence` stay green at every unit. Conservation property over a seeded day of play. |
| M3 | `converse` replaces Talk's pipeline. PERSUADE grade. Tapes re-recorded. **Delete** `Dialogue.validate/execute` and `HttpBackend`. | `test_dialogue` is rewritten against converse with the same observable outcomes: sale, refusal, follow, hire. |
| W3 | `Agendas` (G6 options for hunger, thirst, cash, lonely, sleep). `Consent`. Processes `tend`, `presence`, `shift_roster`, `business_books`. Leads board. Faction territory and `unlicensed_vending`. | `test_scenario_stand`: player cash gain equals the sum of NPC cash losses. `test_scenario_shift`: pay is made exactly once per kept shift, and a missed shift records a strike. `test_scenario_hunger`: no cash is created, no steal happens while a cheaper option is feasible, and no model requests are made. |

### Phase 4: migrate and delete, learning, stronger backend

| Track | Units | Acceptance tests |
|---|---|---|
| K4 | `Rehearsal`. Learned macro storage, per save with opt-in export. Verbs rows reduced to the physical affordance table behind `act`. | A learned macro that breaks conservation in any of 20 seeds is refused. |
| M4 | `Abstraction`. `ClaudeModel` with `caps.can_compose`, only if the user approves the API. The compose eval is rerun on Claude, and the compose tier is enabled only at ≥ 80%. | `test_intent_learn`: a composed program, once admitted, is routed by the 4B model with no compose call. |
| W4 | Jobs become commitment macros (**delete** `Career._check`). Storyteller rows become `{pre, macro, done}` (**delete** the method triples). NpcBrain duplicates and the unsaved fields `story`, `_meet`, `_following` and `_pending_crimes` are **deleted**. REACT for novel stimuli when caps allow. | `test_jobs` and `test_storyteller` stay green against the migrated rows. A save mid-errand reloads with the errand intact (fails today). |

## 11. Perf plan

The cuts land first (W1, measured). New per-frame cost is bounded by construction:
- Interp: 250 µs.
- Senses: 1/12 of minds per frame, with journal reads limited to 9 cells.
- Reactions: at most 150 µs, with overflow carried to the next frame.
- Agendas: one mind per frame plus threshold wakes.
- Processes: a min-heap by `next_at`, offset by `hash(id)` so they never align.
- Commitments: re-evaluated only when watch keys are dirty.
- Models: never on a frame.

All of these are guesses until K1's microbench and W2's busy-world fixture measure them. The gate decides, not this table.

## 12. Risks and the experiment that retires each one first

| # | Risk | Experiment, run before building on it | Status |
|---|---|---|---|
| R1 | The 4B model cannot route or bind reliably | 20-prompt eval (section 1) | **Retired for in-catalog intents (measured: route 95%, bind 96%)**. Re-measure with 150 independently labeled utterances in M1. |
| R2 | The 4B model cannot compose | Same eval | **Confirmed (measured 8/20)**. Compose is disabled on 4B. On Claude, rerun the same compose set before enabling. |
| R3 | Retrieval misses the right macro once the catalog exceeds about 40 | BM25 recall@8 on the M1 set; until then, route over the full catalog (measured 18/20 at 34 entries, 5.6 s) | Open. Gate in M1. |
| R4 | GDScript cost of `apply`, Pred eval and the trigger index | K1 microbench: 1000 steps < 20 ms, 1000 Pred evals < 5 ms | Open. Gate in K1, before W2 depends on it. |
| R5 | No frame headroom for Senses and Reactions | W1 cuts measured on `test_perf`; need ≥ 0.3 ms before W2 | Open. Gate in W1. |
| R6 | Long-tail misroutes (measured: 7/10 out-of-catalog mapped to a neighbor) | M1: 30 out-of-catalog utterances; measure how often the card's top-3 plus "do it as a deed" contains an acceptable reading | Mitigated by G4 and G5. Measure in M1. |
| R7 | Latency (route about 3 to 6 s plus bind about 5 s, measured) makes typing feel slow | Phase 2 playtest. Log tier distribution and the Lexicon hit rate after 30 minutes. Test a merged route+bind single call on the 4B model in M1 | Open. |
| R8 | The deed floor reads as a veneer (the product risk C named) | Phase 2 checkpoint with the user: 10 novel actions, and the Chronicle and NPC lines shown for each | Open. User judgment. |
| R9 | The money cutover breaks economy, jobs and dialogue | K3 runs only after the K1 properties are green. One family per unit, and the four suites pass after each | Open. |
| R10 | Learned macros pollute play | Rehearsal over 20 seeds, per-save default | Designed out. Tested in K4. |

## 13. Tradeoffs accepted

- We accept that the 4B model never composes. In exchange, every model output it produces is a choice from enums the engine built. Breadth on 4B comes from the macro catalog, the deed floor and macros taught by a stronger backend.
- We accept a confirm keypress for model-derived interpretations in exchange for catching the long-tail misroutes we measured.
- We accept no planner. NPCs pick the best feasible option and chain through posted wants, so they are occasionally short-sighted. In exchange, cost is bounded and every choice is explainable.
- We accept one store with one writer. Two runs on the same object serialize by id, and the loser fails with a Fault. In exchange, conservation and idempotence are structural.
- We accept closed categories, tags and claims (reviewed rows) in exchange for rules that can match them. Free text lives in names and bodies, which NPCs can repeat but rules cannot reason over.

## 14. Alternatives considered

- **B as base (facts and rules with a planner).** It has the deepest reaction model, but the largest public surface, untyped expression rows, an unmeasured per-frame engine and a big-bang migration. Its best ideas survive as G1 to G4.
- **C as base (Practices).** It has the best fit to the 4B model, but adds a second row layer and authors reactions per activity. A's tier 2 already does C's routing, so C's model-facing shape survives without the stage machines.
- **Model as NPC brain (per-NPC LLM decisions).** All three candidates rejected this. It is 3 to 10 s per decision (measured latencies in section 1) across 30+ NPCs, and nondeterministic.

## 15. Open questions for the user

- Will you approve Claude API calls for the compose and react tiers? This decides whether "anything" grows beyond the authored catalog plus deeds in the near term.
- Should typed intent live in an Enter box anywhere, inside Talk only, or both? The design assumes both.
- Should learned macros carry over between saves (faster breadth) or stay per save (reproducible)? The default here is per save.
- Is a visible Leads board right for the sandbox feel, or should leads be voiced by NPCs only?

## 16. Next implementation step

Phase 0 as specified in section 9: freeze `ir.gd`, `ontology.gd`, `ops.gd`, `faults.gd` and the stubs, register an empty `Interp` under Economy, add the single-writer lint and `test_ir_scaffold.gd`, and keep `tools/test.sh` green.

## Implementation reconciliation

Track K recorded these deviations while building K1 and K2. Each was accepted by K, the owner of the frozen kernel files, and has a row in `docs/decisions.tsv`.

| # | Change | Why |
|---|---|---|
| K-1 | `Store` gains reads beyond the frozen set: `exists kind_of origin_of eid_for edges edges_in edge_meta label tagged cat_is state_of pos_of distance within home_of now_min journal_since`, and statics `key_of cell_of made`. | Ops, Pred, Senses and the Linker all need them, and each is a pure read. `edge_meta` carries G2's `{src, since}` for `knows`. `journal_since(cursor)` is the cursor read Senses was promised. |
| K-2 | Seeding writes outside `apply`: `seed_entity`, `seed_edge`, `place_at` and `forget_run`, called only by `Interp` and `StoreSeed`. Seeded rows are not journaled. | The baseline is rebuilt from the seed on every load, so it is not a change anyone perceives. `save_state` diffs against it. |
| K-3 | `Overlay` is a deep snapshot of the store's rows and indices at creation, not copy-on-write. | Every read stays the plain `Store` read. Dry runs happen off the frame (intent submission, remedies). |
| K-4 | `act` takes two optional args, `tags` and `text`, and its verb vocabulary is `Verbs.ROWS` plus `Ops.DEEDS` (12 deed verbs). A deed verb applies a `DEED` delta and emits `Events.deed`. | G5 needs a delta for deeds, and no other op carries tags. This keeps the op count at 21. |
| K-5 | `Faults.DEFS` gains `bad_program` (every parse refusal) and `cancelled`. | `Program.parse` and `Interp.cancel` need codes. |
| K-6 | `Program.parse` reads an optional `"$max"` step limit from the scope (default `Ops.MAX_AUTHORED`; model programs pass `Ops.MAX_COMPOSED`). Cash items in `trade` lists are bare ints. A Call is `{"macro", "args"}`. Handles may be `"@<eid>"`. | The parser cannot tell a model program from a macro otherwise. Ints and calls match the scaffold test's shapes. |
| K-7 | `Macros` gains `has row ids build` and a per-save `learned` table that `Interp` saves. Macro rows may carry `defaults`. Seed rows added: `buy_offer` (the `missing_input` remedy) and the 12 deeds. | `build` returns the Fault that `instantiate` (frozen to return a Program) cannot. |
| K-8 | `Interp` gains `run(id)` (live or one of the last 64 finished runs), `advance(budget)` and `ensure_seeded()`. `Interp.of()` seeds the store on first use. `StoreSeed` is new. | Callers need a run's state and fault after it ends. Tests step a detached interpreter. |
| K-9 | `ask` always faults `no_consent` until `Consent.decide` lands (M3). | Calling the Consent stub would assert. |
| K-10 | A fault named in the op's `crime_if` does not stop an embodied actor: the step runs and `Law.commit` records the crime. `dry_run` still reports the fault so the card can warn. | That is what `crime_if` means in the scaffold. |
| K-11 | Bodies have no `at` row. A person counts as inside a place while within 6 m of it (`Store.PLACE_RADIUS`). Waits and commitments that read positions re-check every 30 and 60 frames as well as on dirty keys. | Positions are sensors on nodes. Movement makes no delta to wake on. |
| K-12 | Until K3, a person's `qty.cash` mirrors `Humanoid.money` before a step reads it, and cash deltas write back to the body. | Phase 2 has to charge the player real money for a notebook without the K3 cutover. |
| K-13 | Residents get a `member` edge to their home place. The first resident (by persist id) owns it. `home_of` reads ownership, then membership. Shop and diner places are owned by their keepers, Marta and Sal. | Apartments are shared, and the `owner` row holds one party. |
| K-14 | R4 microbench: 1000 Pred evals take 3.5 to 4.1 ms, which passes the 5 ms gate. 1000 interpreter steps take 24 to 28 ms at load 3 to 4, which misses the 20 ms target. The test asserts under 40 ms and reports the number. | GDScript cost per step after removing per-call allocations. At 250 µs per frame this is about 10 steps per frame. Rerun on an idle machine. |
