# Candidate C: a world of Practices (social scripts the model selects and binds, never programs)

Shape in one line. The unit of world content is the **Practice**: a typed, multi-party stage machine ("stall", "correspondence", "employment", "rumor", "hunger-relief") with roles, stages and per-stage **offers**. Players and NPCs both act by picking offers. Utility scoring picks NPC offers. The language model's job is **classification and slot-filling over live, enumerated state**: route text to a practice, bind roles, tag meaning. It never emits effects. Breadth grows by adding Practice rows (shipped, promoted from repeated deeds, or composed by a strong model and rehearsal-checked).

This is neither an effect ISA the model writes (A) nor a fact store with a rules engine (B). There is an effect vocabulary inside (about 25 beats), and there are facts (a thin ledger), but the model-facing surface is a menu, and the unit of caching, reaction, demand and persistence is the Practice.

---

## Problem

The user wants (a) any real-life action to be attemptable with an appropriate world response, (b) any spoken line to become results, and (c) enough to do in the world. Constraints that shape the answer, all from the grounding:

- Today everything is rows plus named-method effects (`Verbs.ROWS` 32 rows, `Dialogue.ACTIONS` 18, `Jobs.ROWS` 6, `Storyteller.EVENTS`). Effects call owners directly and duplicate each other (grounding section 2 table, 12 sites). Commitments are scattered brain fields, and only Career jobs persist.
- The backend is a weak 4B model with a 6.2 s median turn (dialogue.md:215). Anything open-ended to author will fail. What a 4B model does well is pick one of N and fill enumerated slots.
- Headless p95 is already 4.1 to 4.3 ms against a 4.0 ms gate. Perception is unstaggered (npc_brain.gd:204-207) and gossip is O(N^2) (npc_brain.gd:419-456). The design must pay for itself.
- One action per dialogue turn, `validate` as the only parser, tapes for determinism (dialogue.gd:248-284, dialogue_tape.gd). The Practice design reuses that boundary pattern.
- Persistence is by id, rebuilt from seed, nothing persistent freed. Plans that hold node refs cannot be saved (`story.wallet`, npc_brain.gd:103).
- Bodies have no will. NPC will lives in `NpcBrain`, acting through `Verbs.perform` and `_go_to`.

The non-obvious part: "do anything" and "weak model" pull opposite ways. Resolution here is a **floor and a ceiling**. The floor is that every utterance routes to something (a generic Deed practice with tags), so the world always reacts. The ceiling is the Practice library, which gives depth, and which grows with play by promotion and by analogy-authoring.

## Usage (caller's view)

### README

```gdscript
# Player says or types anything. Returns immediately with a Receipt; the world answers when ready.
var receipt: Receipt = Director.say(Game.player_eid, "set up a lemonade stand in the park")
receipt.pending      # true while the Mind is working (lexicon hits are synchronous, so false)
await receipt.settled  # emits Verdict list; each Verdict has .ok, .say (world-terms text), .remedy

# Player presses E or G on something: same path, no model.
for offer in Director.offers_for(Game.player_eid, focus_eid):
    hud.list(offer.label, offer.enabled, offer.why)     # replaces Verbs.options
Director.perform(Game.player_eid, offer)

# An NPC brain, once per decision (round-robin one NPC per frame, event-woken):
var plan: Plan = Deliberation.pick(npc_eid)   # pure utility over offers; no model
# NpcBrain executes plan.steps with _go_to + Verbs-as-offers. It never writes world state.

# Content author or strong model adds a practice. Same row, same parser, same rehearsal.
var parsed := Codex.parse(row, PracticeDef.Trust.LEARNED)
if parsed.errors.is_empty() and Rehearsal.passes(parsed.def): Codex.admit(parsed.def)
```

### The five scenarios, end to end

Notation: `A..F` are option letters shown to the model. Entity handles are short ids from the Lens (`p:priya`, `pl:park`). Model calls are tagged `[MODEL]`. Everything else is deterministic engine.

**1. "write a love letter to Priya and slip it under her door"**

1. `Linker` (deterministic) finds mentions: "Priya" resolves to `p:priya` (known to the player, in the Lens), "her door" resolves to `pl:priya_home_door` through `Priya.home`.
2. `Lexicon` miss. `Retrieval` (BM25 over `PracticeDef.phrases` plus learned phrasings) returns top 6: correspondence, gift, craft_item, courtship_gesture, deed_craft, deed_give.
3. `[MODEL] ROUTE` with options A..F plus G "none of these": `{"pick":"A"}`. Margin check: a second ROUTE with the option order shuffled must agree, else the UI shows a 3-way "Did you mean" and the player's click is the label (and is stored in the Lexicon).
4. `[MODEL] BIND` for `correspondence`. Schema is built from the practice row: `roles.writer` is self (not asked), `roles.recipient` enum `[p:priya, p:maya, ...]` from the Lens (only mention-linked candidates are listed first), `params.via` enum `[hand, under_door, mail, via_friend, leave_at]`, `params.signed` bool. Output: `{"recipient":"p:priya","via":"under_door","signed":true}`.
5. `[MODEL] TAG` on the text the player wrote (or drafted): `{"tags":["romantic","sincere"],"intensity":2}`. Tags come from a closed vocabulary of 24.
6. `Director.start(correspondence, {writer:[player], recipient:[priya], door:[pl:priya_home_door]}, {via:under_door, signed:true, text:...})`. Stage DRAFT runs beat `MAKE(love_letter, from:[paper])`. The player has no paper. Refusal row `NO_INPUT` renders in world terms: "You have nothing to write on. The newsstand on 4th sells notebooks." (remedy from the `serves` index). The stage stays; the Leads board shows the newsstand.
7. After buying paper and re-saying nothing (the staging persists), the player walks. Stage CARRY waits on `near(writer, door, 1.5)`. At the door the offer "Slip it under {door}" appears (offer guard: `has(writer, love_letter)`). Perform: `MOVE(letter -> priya_home)`, `NOISE(2)`, exposure `private`.
8. Witnesses: a neighbour with `can_see` gets a Deed appraisal of "lingered at a stranger's door at night", impression `lurker` +1. No crime (no row triggers).
9. Priya enters home. Her `read` offer (stage READ, role recipient) is scored by Deliberation among `{reply, keep, discard, show_friend, report_stalking}` using `romantic` tag valence, her traits, `relation(priya, player)`, `signed`. Output is mood, impression change, maybe a `reply` staging, maybe a `rumor` seed. No model call.

**2. "set up a lemonade stand in the park"**

1. Route to `stall` (lexicon miss, `[MODEL] ROUTE`), bind: `venue=pl:park`, `params.goods=lemonade` (enum of known goods kinds plus `new:<label>`), `params.price` default from `Economy.value_of(goods)`.
2. Director.start: stage SUPPLY needs `has(vendor, lemonade, 6)`. Missing. Refusal gives remedy: recipe row `lemonade = {lemon:3, sugar:1, water:1}` from `Recipes` (rows); Lens shows the greengrocer. This is a Lead, not a quest script.
3. Stage SETUP: offer "Set up the stand here" requires `at(vendor, venue)` and passes the venue rule. `pl:park` has rule `vending: tolerated`. In a `vending: forbidden` place the same offer carries `crime: unlicensed_vending` and goes through `Law.commit`. `PLACE(table, look:stand)` and `SHOW(sign, "Lemonade $2")`.
4. Stage OPEN has no scripted customers. It publishes a **live offer** `buy_from_stall` (role: any person). NPCs get it only because it is in their cell's offer index. Their Deliberation scores it: thirst/hunger relief by goods tags, minus price vs money, minus distance, plus social proof (queue count), times `belief(venue ok)`. A buyer's beats: `PAY(buyer -> vendor, price)`, `TRANSFER(goods 1, vendor -> buyer)`, `CONSUME`.
5. Emergent follow-on: the kiosk owner nearby loses sales (his `eat_out` utilities are scored against the stall), his Drive `grievance` rises, and Deliberation offers him `complain_to_vendor` or `call_police(unlicensed)`. Nothing scripted.

**3. "start a rumor the diner is closing"**

1. Route to `rumor`. Bind: `subject=pl:diner`, `params.predicate` from closed vocabulary `[closing, dirty, haunted, robbed, for_sale, cheap, dangerous, hiring, ...]` (24). Unknown predicate: TAG maps to nearest and keeps the free-text `gist`.
2. Stage SEED: beat `CLAIM(c:41, subject=pl:diner, predicate=closing, source=player, conf=0.7)`, then `TELL(c:41, listeners within 6 m)`.
3. Each listener: `BELIEVE(conf = claim.conf * credibility(source) * plausibility_prior)`. Prior uses real world state (is the diner quiet? is Sal selling?).
4. Spread is the standing offer `retell` (serves `social`), chosen by gossip-trait NPCs with a listener in the cell index. It replaces `_maybe_chat`'s O(N^2) scan by per-cell lookups.
5. Effects without special code: any practice that scores a place reads `belief(place, closing)` as a consideration. Diner patronage falls. Sal's Drive gets `want: find_source`; his `investigate` practice walks the claim's provenance chain back (each hop is recorded in `Claim.path`). He reaches the player, impression `rumor_monger` forms, and a `confront` offer appears.

**4. "convince Sal to hire me and then show up for my shift"**

1. `Splitter` (deterministic, on "and then", "then", ",", "and" followed by a verb) yields 2 clauses. Clause 1 routes to `employment` role `seeker`. Clause 2 routes to `resolve` (self-promise) with `after=` clause 1's outcome.
2. Clause 1 opens a conversation staging with Sal (stage PITCH). The player's spoken pitch is TAGged (`skilled, reliable, desperate, cheap`). The decision is utility: `vacancy(diner)`, `regard(sal, player)`, pitch-tag fit against Sal's traits, civic rep and wanted level. Seeded noise. Output is an offer with terms, or a refusal carrying the top negative consideration's `because` string ("Sal eyes your record and says he does not hire trouble").
3. On hire: beat `BIND(bond: employment, parties [sal, player], shifts: appointments with predicate at(player, diner) in window, wage, deadline)`. Clause 2 becomes `Resolve` attached to the first shift.
4. At shift start the Bond wakes (timer). If the player is not there within grace, `BREAK`: Sal's mood row, impression `flaky`, maybe fire. If present: stage SHIFT offers `serve`, `clean` (progress meters), ends with `PAY(till -> player)`.
5. This replaces `Career` job rows: `delivery`, `errand`, `fetch` are the same stage machine with a different giver, steps and reward.

**5. "a hungry resident with no money decides what to do"**

No text, no model.

1. Drive `hunger` crosses threshold, so a Want `food` with urgency is posted on the brain's `Drive`.
2. `Deliberation.pick(npc)` enumerates **standing offers** with `serves: food` (about 8 rows) times candidate bindings from the Lens cell (about 5), so under 40 evaluations: `cook_home` (pantry empty, infeasible), `eat_out` (cost > money, infeasible), `tab_at_shop` (feasible if owner regard >= 0.4), `borrow_from_friend` (feasible if tie strength >= 0.5 and friend has money), `day_labor`, `beg` (pride trait), `pawn_item`, `scavenge`, `steal`.
3. Utility = relief - cost - shame(trait) - risk(Law) - distance - effort, plus seeded noise. Maya the friend wins. Plan: go to Maya, offer `ask_loan` (a mini conversation staging), Maya's own Deliberation accepts or not, `PAY` and `BIND(debt, deadline)`. Later a `repay` Want appears from the debt bond.
4. Player-visible: the Leads board shows "Tom is hungry" if a witness lives in the player's cell. The player can `give` food and get the scored reaction.

### Call sites in their own code

```gdscript
# PlayerController: focus list. The 32 Verbs.ROWS are the "everyday" practice's standing offers.
var opts := Director.offers_for(self.eid, focus_eid)         # was Verbs.options(self, focus)
Director.perform(self.eid, opts[0])                          # was Verbs.perform

# NpcBrain._entry(): the single bend point for the schedule (npc_brain.gd:1327-1335).
func _entry() -> Dictionary:
    var p := Director.plan_for(eid)       # null when nothing outranks the routine
    if p != null: return p.as_entry()
    return _scheduled_row()

# Dialogue context fix: the missing "actions" key (dialogue.md:48) is now offers.
ctx["actions"] = Director.offers_for(player_eid, npc_eid).map(func(o): return o.act)

# Storyteller beat becomes a Fate that opens a practice.
Director.start(&"muggers_in_alley", Fate.bind_from_lens(lens), {}, &"fate")
```

---

## Shape

### Data structures first

Five types carry the whole design. Everything else is a function over them.

1. **Thing** (ledger row). Thin and open. A `kind` is a free label (`love_letter`, `band`, `debt`), the `facet` is a closed enum (BODY, ITEM, STUFF, PLACE, CLAIM, BOND, GROUP) so the engine knows conservation, containment and visibility rules. Existing nodes (Humanoid, Pickup, Destructible, Door) are *bound* to Things by `persist_id`; the ledger holds only what has no node (letters, claims, bonds, groups, stall tables).
2. **PracticeDef** (row, immutable). Roles, params, stages, standing offers. Parsed once from a Dictionary at the boundary into typed objects, with `Trust` SEED or LEARNED.
3. **Staging** (running practice instance). `practice, stage, bind: role -> [eid], params, wake_at, deadline, seq`. This is the persistent state of "something in progress".
4. **Offer** (a thing someone could do now). Either standing (from a PracticeDef) or live (from a Staging stage). Has guards, refusals, considerations (utility terms), beats, goto.
5. **Drive** (per actor that wants: person, faction, world-fate). Needs vector, explicit Wants, traits. Deliberation scores offers against a Drive.

Dominant access patterns traced through these:

- *"What can this actor do right now?"* `OfferIndex.for_actor(eid)`: union of (a) live offers of stagings that name the actor in a role or sit in the actor's 16 m cell, (b) standing offers whose `serves` intersects the actor's top-3 Wants, (c) ambient everyday offers for the focus entity. Indexed by cell and by need at build time. No group scans per call.
- *"Who wakes when X happens?"* `WakeIndex`: key -> `[staging_id]`, with keys like `t:<minute>`, `arrive:<eid>`, `told:<claim>`, `inside:<eid>`, `pred:<hash>`. A staging only costs CPU when one of its keys fires. This replaces `Career._physics_process` per-frame scans.
- *"What does the model see?"* `Lens.view(actor, text) -> View`: at most 12 entities (mentioned first, then nearest, then known), each as `{h: "p3", name, kind, tags}`, plus at most 6 practice candidates. Built from the cell index.
- *"Who reacts to a deed?"* `Deed` ring buffer, processed by `Reaction` against the K nearest witnesses (K=6, gated by existing `can_see`).

### The three languages (and their sizes)

**Model-facing (what a 4B model sees).** Four schemas, each under 40 output tokens, each generated from live state so every enum value is valid by construction:

| Task | Input | Output schema | Size |
|---|---|---|---|
| ROUTE | text, 6 options + none | `{pick: enum[A..G]}` | 1 enum |
| BIND | text, practice, candidate lists | `{role: enum(handles) \| params: enum/num/bool}` | per-practice, 2 to 5 fields |
| TAG | text | `{tags: [enum x24] max 3, intensity: 0..3}` | 2 fields |
| AUTHOR (strong backend only) | text, base practice, diff form | `PracticeDiff` | about 12 productions |

Total model-facing grammar: about 45 productions across all four, all closed. No free ids, no free numbers beyond small ranges, no effect names.

**Engine-facing (what a Practice row contains).** About 25 **beats** (typed effect vocabulary), about 20 **predicates**, about 12 **considerations** (utility terms), and 9 stage constructs (`enter`, `wake`, `offers`, `timeout`, `goto`, `guard`, `refuse`, `exposure`, `crime`). The model never writes these except through AUTHOR, which is gated by `Trust.LEARNED` (no `native` beats, no `mint`) and `Rehearsal`.

Beats: `SAY GO MAKE CONSUME MOVE PAY TRANSFER PLACE REMOVE TELL BELIEVE CLAIM RELATE MOOD IMPRESS BIND FULFIL BREAK OPEN CLOSE WANT LAW NOISE SHOW SCHEDULE SKILL` plus `NATIVE(name)` (SEED only) for legacy physics effects such as `ignite`, `ride_up`.

Considerations: `relief(need) cost(money) risk(law) shame(trait) distance effort social_proof relation(who) belief(claim) obligation(bond) time_fit novelty`. Each carries a `because` string template so refusals and rejections explain themselves.

**Player-facing.** Free text, plus E/G offers.

### Floor and ceiling

- **Floor (always something).** 12 generic *Deed practices* (`deed_perform deed_craft deed_give deed_take deed_hurt deed_help deed_ask deed_tell deed_move deed_destroy deed_use deed_wait`) each with generic handlers: audience appraisal from TAGs, small conserved effects, an entry in the **Chronicle**. "juggle in the square" routes to `deed_perform` with tags `[funny, skillful]`; passers-by with `amused` mood may tip a conserved $1. "build a sandcastle" routes to `deed_craft` and creates a Thing `sandcastle` with a `look` category and the label, consuming nothing but time. Fidelity is tag-level, never "nothing happens".
- **Ceiling (depth).** The Codex of full Practices. About 40 seeded (listed below). Growth paths: (1) **Promotion**: a Deed route repeated 3 times, or accepted by the player, becomes a LEARNED practice by **analogy**: base = the deed handler, diff = label, phrases, tags, goods kind, up to 3 param overrides. (2) **Authoring** by a strong backend: AUTHOR with base practice plus diff, rehearsal-checked. (3) Shipped content.

Seed library (the "things to do" supply): subsistence (`cook_home eat_out tab_at_shop borrow ask_loan beg pawn scavenge steal_food`), commerce (`shop_sale haggle stall deliver rent_room`), work (`employment shift errand heist day_labor`), social (`conversation correspondence gift invite apology rumor retell confront threaten console courtship_gesture`), performance (`busk speech protest party`), craft (`make repair sign_paint`), conflict (`brawl mug arrest`), civic (`complain permit report_crime`), plus `everyday` (the 32 Verbs rows).

### Interpreter loop

```
text
  -> Splitter (clauses, deterministic)
  -> per clause: Linker (mentions -> eids, deterministic)
  -> Lexicon.lookup(skeleton)           hit: Intent, no model
  -> Retrieval.top_k(clause, 6)         margin > 0.35: skip ROUTE
  -> [MODEL] ROUTE (x2, shuffled)       disagree: ask the player (3-way), store label
  -> [MODEL] BIND (schema from row)     numbers/ids coerced like Dialogue.validate
  -> [MODEL] TAG (cached by text hash)
  -> Validate (pure): roles resolved, offer guards of stage 0 hold, reach/time, ownership
        fail: Refusal(code, args) -> world-terms text + remedy; one repair retry feeds the refusal back; then degrade to Deed
  -> Director.start / perform           transaction (journal; all-or-nothing)
  -> Lexicon.learn(skeleton -> Intent)  only after a verdict.ok
```

The model never sees ids it could invent. It sees letters and short handles from enumerated lists.

### Validation and invariants

Hard-to-misuse types before runtime checks before prose:

- `Parsed` result from `Codex.parse`: a `PracticeDef` is unconstructable except through `parse`, and LEARNED defs cannot contain `NATIVE` or `MINT`. The type system (private constructor by convention plus a `Trust` field checked in `Director.start`) keeps this.
- **Conservation**: `Ledger.transfer/pay/make/consume` are the only mutators of STUFF/ITEM. `MAKE` must `CONSUME` inputs unless the kind is tagged `renewable` (water). Money enters only via `MINT`, which is SEED-only (wages draw from a business till; fates may subsidize). Property test: sum of money plus stuff value is invariant over any Rehearsal run, modulo declared mints.
- **Reach and travel time**: guards use `near(a,b,d)`. When far, the offer is a `GO` step with arrival time from nav distance over gait speed. The player walks for real. NPCs walk through `_go_to`.
- **Capability**: guards `has(who, kind)`, `skill(who, name) >= n`, `awake`, `not busy`.
- **Ownership and law**: ownership comes from `Factions.owners` and `Thing.owner`. A beat that moves an owned thing without consent calls `LAW(theft)` automatically (the beat validator inserts it, not the row author). `exposure: public|private` decides witness checks via existing `can_see`.
- **Idempotence**: each Staging has `seq`; a wake carries `(staging, seq)`, so a duplicated wake is a no-op. Stage entry runs as a journaled transaction.
- **Refusal in world terms**: `Refusal` rows `{code, template, remedy_from}`. The template interpolates role labels. `remedy_from` queries the offer index (`serves` of the missing thing) to name where to get it.

### Reaction model

All reaction runs through three pure steps, no model:

1. Every beat with `exposure != hidden` appends a `Deed {actor, act, objects, tags, pos, loudness, t}` to a ring buffer and emits `Events.deed` (new signal, additive).
2. `Reaction.appraise(npc, deed, relation, traits) -> Appraisal {valence, arousal, tags_seen}` for the K nearest witnesses that pass `can_see` (or hearing for loud deeds).
3. Appraisal updates (a) `mood_rows`, (b) `Impressions[npc][actor][tag]` (a small per-pair table, capped), (c) pushes Wants (`retaliate`, `thank`, `tell_friend`, `avoid`, `call_police`). Wants feed Deliberation, which picks among offers. Deed tags are the shared language between the model's TAG, the NPC traits (`Life.TRAITS` gain tag affinities), and Law (crime rows may be triggered by a tag combination plus a rule on the place).

Untagged deeds (e.g., from a hand-authored row with no tags) get a TAG call only when a witness exists, cached by label.

### Demand: Drives at three scales, one machinery

- **Person**: needs (hunger, sleep, social, money, safety, purpose) already exist in pieces on `Humanoid`/`NpcBrain`/`Life`. `Drive` gathers them and posts Wants. Deliberation resolves Wants through standing offers.
- **Faction**: `Faction.appetite` vector (money, respect, territory) plus `Turf` rows (place ids it holds, rivals). Hourly, a faction Deliberation scores faction-level standing offers (`collect_protection`, `tag_walls`, `raid_rival`, `extend_turf`) and assigns Wants to members. This is the seam in grounding section 8(4), with `Factions.save_state` extended.
- **World (storyteller)**: `tension` is the world Drive's single need. Fates are standing offers with `serves: tension` and the old `EVENTS` fields (`min_tension, cooldown, weight`) as considerations. A Fate opens a Practice with open role slots. Slots with `open_to: player` appear on the **Leads board** (journal list) with who/where/reward. Because the Chronicle records Deeds, Fate considerations include `echo(deed_tag)`: the storyteller prefers fates that call back to something the player did (the sibling of the letter's recipient arrives).

Open role slots in running stagings are also the core "things to do" supply: any NPC Want that fails internal resolution can post an open slot ("needs someone to deliver this").

### Persistence

- `Director` is a Node under Economy with `persist_id: "director"` (children of Economy get built on every level with no world-builder edits).
- `save_state()`: stagings (ids only, no refs), ledger Things with no node, Chronicle (capped 200), Impressions, Lexicon, learned PracticeDefs (as rows with Trust), Wants. `load_state` rebuilds seed practices from `Codex`, then applies. Wake index is rebuilt from stagings.
- A staging that referenced a freed or missing eid gets `BROKEN(reason=gone)` at load, and the Director logs it. Nothing persistent is freed: gone Things keep `state: GONE`.
- In-flight Mind calls are not saved. The utterance is lost, which is acceptable.

### Visual representation

`Look {category: enum[16], tint: Color, label: String, icon: StringName}`. Category enum: `sheet, box, bottle, bag, stand, sign, instrument, food, tool, crowd_marker, coin, door_note, flag, flower, device, misc`. Resolved by a `kind -> category` keyword table first, TAG-style model call only for unknown kinds (enum, cached per kind). Rendering is a single `LookNode` that builds a primitive mesh (existing asset kit when a match exists via `AssetMeta`) plus a Label3D. Stall = `stand` category with the sign label.

### Integration and migration (migrate, then delete)

| Legacy | Becomes | Delete when |
|---|---|---|
| `Verbs.ROWS` (32) | standing offers of `everyday`; `NATIVE` beats for the physical ones | wave 1 |
| `Verbs.options/perform/run` | `Director.offers_for/perform` (thin shim then deleted) | wave 1 |
| `Dialogue.ACTIONS` (18) | offers of `conversation` stagings; `context["actions"]` is `offers_for` | wave 3 |
| `HttpBackend`/`ScriptedBackend`/`DialogueTape` | `Mind` adapters (TAG/ROUTE for talk; Voice for lines). Tape stays | wave 3 |
| `Jobs.ROWS` + `Career._check` | practices `errand fetch delivery getaway heist employment`; `_check` predicates become the shared predicate table | wave 2 |
| `Storyteller.EVENTS` + `_pre/_run/_done` | Fates, `_done_` becomes the staging's end predicate | wave 4 |
| `NpcBrain` story/_meet/_following/_errand fields | plans from `Director.plan_for` (saved as stagings) | wave 4 |
| `NpcBrain._buy_food`, `_tick_fetch`, mug, busker tips, close_up, etc. (12 duplicate sites) | offers in `subsistence`, `commerce`, `conflict`, `performance` practices | wave 4 |
| `_maybe_chat` gossip | `retell` standing offer | wave 4 |

`NpcBrain` keeps the reactive state machine for combat, flee, report (bodies, perception, moment-to-moment). It loses ROUTINE-level decision logic. This is stated so a reader does not think the brain is deleted.

### Interface depth

Public surface: `Director.say / offers_for / perform / plan_for / start`, `Codex.parse / admit`, `Mind.ask`. Hidden behind it: parsing, retrieval, linking, schema generation, validation, journaled transactions, wake scheduling, conservation, law routing, reaction, persistence. A caller who wants the player to do something novel writes one call. A content author writes a Dictionary row. Per `boundary-discipline`, only `Codex.parse`, `Interpreter` (model output), and `Mind` handle untrusted data; everything inside trusts types. Per `model-the-domain`, the practice is the structure that replaces scattered per-feature branches.

### Perf plan

Targets, not measurements. None of this is measured yet.

1. **Cut existing cost first (subtract-before-you-add).** (a) Stagger `_perceive_t` initial offsets by `hash(id) % interval`, removing the unstaggered 5 Hz spike. (b) Replace `_maybe_chat` O(N^2) with `retell` using the cell index. (c) Move `Career` per-frame checks to wake keys. Expected recovery: guess 0.3 to 0.5 ms p95; to be measured in wave 2 with `test_perf.gd` before any Director cost lands.
2. **Director frame budget 0.3 ms.** Processes at most `N=8` wakes per frame from a min-heap and the key index, spilling the rest. The budget is a constant tested in `test_perf`.
3. **Deliberation amortized**: one NPC per frame round-robin (30 NPCs: each re-evaluates at most every 0.5 s), plus event wakes (a Want posted, a plan ended) queued. At most about 40 scored candidates per pick (arithmetic over 12 terms), estimated well under 0.1 ms (guess).
4. **Offer index** rebuilt incrementally on staging stage-change and entity cell-change only. Cell = 16 m grid hashed by `Vector2i`.
5. **Mind runs off-frame**: `HTTPRequest` is async. Retrieval (BM25) is precomputed at load and costs microseconds per query. Apply results at a tick boundary.
6. **Reaction**: capped at K=6 witnesses per deed, deeds capped at 4 per frame, rest coalesced.
7. **Gate**: `test_perf` runs with 40 live stagings and 30 deliberating NPCs and must stay under the 4.0 ms gate with the Director enabled. The gate fails the merge of each track.

### Test strategy

- **Backends for determinism**: `Mind` implementations `LexicalMind` (no model, BM25 pick plus linker), `ScriptedMind` (maps `(task, hash)` to canned JSON), `TapeMind` (record/replay, same pattern as `DialogueTape`), `LlamaMind`, `ClaudeMind`. The suite never contacts a server.
- **Scenario tests**: five tests, one per scenario, driving `GameHarness` with `Director.say` plus scripted tapes and asserting runtime state (letter in Priya's home, claim believed count, stall sales, bond state, loan transferred). The hungry-resident test uses no tape.
- **Property tests** (fuzz, seeded): conservation across random bindings of every seed practice; liveness (every Staging terminates by deadline); idempotence (replaying a wake changes nothing); save/load roundtrip equality; LEARNED defs cannot contain `NATIVE/MINT`.
- **Rehearsal**: the same engine runs a practice in a sandbox ledger with random offer choosers for 50 seeds. `Rehearsal.passes` is the admission gate for LEARNED rows and also a CI test over every SEED row.
- **Mind eval** (`tools/mind_eval.sh`): 200 labeled utterances (route, bind, tag gold), reports accuracy per backend and per stage; used to tune K, margin and few-shot count with the 4B model, and to decide whether to buy API calls later.
- Before keeping a regression test, show it fails without the fix, per CLAUDE.md.

### Alternatives considered (inside this shape)

- **Deliberation by model for NPCs.** Lost: latency (6 s median), 30 NPCs, nondeterministic. Kept as the "stuck" fallback only.
- **Practices as one flat ISA program (A).** Wins on uniformity. Loses because it exposes beats to the model and forces every multi-party situation to be unrolled into a single actor's program; reaction and demand then need a second mechanism.
- **Facts plus rules (B).** Wins on emergent inference. Loses on the 4B model: asserting facts and goals is open generation, and rule firing cost under a 0 ms headroom budget is unbounded without a Rete-like index.
- **Narrative-only state (storylets).** Wins on authoring. Loses on conservation and reach: money and objects need a ledger anyway. The Chronicle and `echo` considerations keep its best piece.

## Synthesis decision

Filled in by arena.

## Tradeoffs accepted

- We accept that novel verbs with no near practice resolve at **tag fidelity** (appraisal plus small conserved effects) in exchange for a model that only ever classifies. Depth for a new thing arrives by promotion, analogy, or content.
- We accept that **local 4B cannot author** whole new practices in exchange for reliability. AUTHOR is gated to a strong backend; the 4B route does analogy diffs only.
- We accept a **second layer of rows** (practices) over the existing rows, and a migration of about 80 rows, in exchange for deleting 12 duplicated effect sites and 6 persistence gaps.
- We accept `NATIVE` beats for the physical legacy verbs (`ignite`, `ride_up`). They look like an escape hatch. They are SEED-only and excluded from authoring and from the model.
- We accept that **NPCs score offers rather than plan** multi-step chains. Chains arise from Wants posted by stage completion (borrow -> debt -> repay), not from search. Cheap and deterministic; deliberate; occasionally short-sighted.
- We accept a second ROUTE call (shuffled) on cache misses in exchange for catching 4B position bias. It doubles first-use latency for novel text.
- We accept that Director cost is paid before it is measured; the gate is the test.

## Implementation reconciliation

Empty until implementation records accepted deviations.

## Open questions and risks

- Is tag-level fidelity for unmatched deeds acceptable to the user as "the world reacts appropriately", or does it feel like a veneer? This is the central product risk. Shall the first milestone ship a visible "the world noticed" explanation (a Chronicle line) so players see the reaction?
- Does the 4B model reach acceptable ROUTE accuracy at K=6? Unknown until `mind_eval` runs. Should the plan include a fallback of 2-stage ROUTE (family, then member) if it falls under 85 percent?
- Who owns `NpcBrain._entry()` ordering between schedule, reactive states and plans? The sketch gives plans priority over the routine and below REPORT/FLEE/PURSUE. Confirm.
- Rows in the Practice schema duplicate some `Verbs` clause semantics (`target/held/actor` prop booleans). Do we keep that clause shape for the 32 migrated rows to minimize churn, or normalize to predicates? Sketch picks predicates with a mechanical converter.
- Will the user pay for Claude calls for AUTHOR? It changes whether "anything" extends beyond the shipped Codex in the first months.
- Money creation for wages: is a business till model acceptable, or should wages be a mint?
- Is a visible `Leads` board consistent with the sandbox feel, or should leads be NPC-voiced only?

## Next implementation step

Phase 0 scaffold: commit the types in this document (`PracticeDef`, `Staging`, `Offer`, `Beat`, `Verdict`, `Mind`, `Task`) with `not implemented` bodies, a `Director` autoload stub under Economy, and one red test that routes "slip a note under Priya's door" through a ScriptedMind to a staging.

---

# Appendix A. Type and signature sketch

All bodies are `not implemented`. Paths are proposed. `StringName` ids carry a prefix by kind: `p:` person, `i:` item, `pl:` place, `c:` claim, `b:` bond, `g:` group, `st:` staging.

```gdscript
# src/practice/ledger.gd -- the thin world model. Owned by Kernel track.
class_name Ledger extends RefCounted

enum Facet { BODY, ITEM, STUFF, PLACE, CLAIM, BOND, GROUP }
enum ThingState { LIVE, GONE }

class Thing extends RefCounted:
	var id: StringName
	var facet: Facet
	var kind: StringName          # open vocabulary: &"love_letter", &"band", &"debt"
	var label: String
	var tags: PackedStringArray   # closed Tag vocabulary (Tags.ALL)
	var nums: Dictionary          # StringName -> float; keys closed per facet by FACET_NUMS
	var where: StringName         # container/holder/place eid
	var owner: StringName         # eid or &"" (feeds Law theft)
	var text: String              # letter body, claim gist
	var look: Look
	var node_id: StringName       # persist_id of the bound Godot node, or &""
	var state: ThingState

func get_thing(id: StringName) -> Thing: push_error("not implemented"); return null
func create(facet: Facet, kind: StringName, label: String, where: StringName, by: StringName) -> Thing: push_error("not implemented"); return null
## Conserved moves. The only mutators of ITEM and STUFF. Return false and leave state untouched on failure.
func transfer(stuff: StringName, n: int, from: StringName, to: StringName) -> bool: push_error("not implemented"); return false
func move(thing: StringName, to: StringName) -> bool: push_error("not implemented"); return false
func consume(who: StringName, kind: StringName, n: int) -> bool: push_error("not implemented"); return false
## Journal: begin() returns a token; rollback(token) undoes everything since.
func begin() -> int: push_error("not implemented"); return 0
func rollback(token: int) -> void: push_error("not implemented")
func total_value() -> float: push_error("not implemented"); return 0.0   # for conservation property tests
```

```gdscript
# src/practice/practice_def.gd -- immutable rows, parsed at the boundary.
class_name PracticeDef extends RefCounted

enum Trust { SEED, LEARNED }

var id: StringName
var label: String
var phrases: PackedStringArray     # retrieval keys, lower case
var serves: PackedStringArray      # need tags relieved by standing offers
var roles: Dictionary              # StringName -> RoleDef
var params: Dictionary             # StringName -> ParamDef
var stages: Dictionary             # StringName -> StageDef
var first: StringName
var standing: Array[OfferDef]
var trust: Trust

class RoleDef extends RefCounted:
	var name: StringName
	var facet: Ledger.Facet
	var source: int                # SELF, ASK, NEAREST, NEW, OPEN_SLOT
	var filter: Array[Pred]
	var open_to_player: bool

class ParamDef extends RefCounted:
	var name: StringName
	var kind: int                  # ENUM, RANGE, FLAG, TEXT
	var options: PackedStringArray
	var lo: float
	var hi: float
	var default: Variant

class StageDef extends RefCounted:
	var id: StringName
	var enter: Array[Beat]
	var wake: Array[Wake]
	var offers: Array[OfferDef]
	var timeout_h: float
	var timeout_goto: StringName

class OfferDef extends RefCounted:
	var id: StringName
	var label: String              # "Slip it under {door}"
	var who: StringName            # role allowed to perform it
	var on: Dictionary             # role refs the offer targets
	var guard: Array[Pred]         # all must hold for the offer to exist
	var refuse: Array[Refuse]      # [{pred, code}] offer listed but disabled with a reason
	var cost: Array[Consideration] # utility terms used by NPC Deliberation
	var beats: Array[Beat]
	var goto: StringName
	var duration: float
	var noise: float
	var crime: StringName
	var exposure: int              # PUBLIC, PRIVATE, HIDDEN
	var key: StringName            # input hint for the player's UI (interact, interact_alt, "")

class Parsed extends RefCounted:
	var def: PracticeDef
	var errors: PackedStringArray

## The only constructor. Validates slots against BEAT_SPECS / PRED_SPECS / CONSIDERATIONS,
## rejects NATIVE and MINT when trust is LEARNED, resolves every role/param reference.
static func parse(row: Dictionary, trust: Trust) -> Parsed: push_error("not implemented"); return null
```

```gdscript
# src/practice/beats.gd -- the engine-side effect vocabulary. Closed, typed, small.
class_name Beats

enum Op { SAY, GO, MAKE, CONSUME, MOVE, PAY, TRANSFER, PLACE, REMOVE, TELL, BELIEVE, CLAIM,
	RELATE, MOOD, IMPRESS, BIND, FULFIL, BREAK, OPEN, CLOSE, WANT, LAW, NOISE, SHOW,
	SCHEDULE, SKILL, NATIVE, MINT }

## op -> {slots: {name: SlotType}, learnable: bool, conserves: bool}
const SPECS := {}   # not implemented: one row per op

class Ctx extends RefCounted:
	var ledger: Ledger
	var st: Staging
	var actor: StringName
	var now: float
	var rng: RandomNumberGenerator   # seeded world_seed ^ hash(st.id) ^ st.seq

## Pure planning step: validates and returns the world edits, no side effects.
static func plan(beat: Beat, ctx: Ctx) -> Outcome: push_error("not implemented"); return null
## Applies a validated plan inside a ledger journal; routes LAW/NOISE/deeds to Events.
static func apply(o: Outcome, ctx: Ctx) -> Verdict: push_error("not implemented"); return null
```

```gdscript
# src/practice/preds.gd -- lifted from Career._check (career.gd:197-240) plus new ones.
class_name Preds
enum Op { AT, NEAR, HAS, MONEY_GE, TIME_BETWEEN, KNOWS, BELIEVES, BOND_STATE, STAGE_IS, ALIVE, AWAKE,
	INSIDE, OWNS, TAGGED, RELATION_GE, COUNT_IN, VACANCY, ALLOWED_HERE, SKILL_GE, BUSY }
const SPECS := {}   # op -> {args, watch_keys}
static func eval(p: Pred, ctx: Beats.Ctx) -> bool: push_error("not implemented"); return false
## Wake keys that could change this predicate's value; feeds WakeIndex.
static func watch(p: Pred) -> PackedStringArray: push_error("not implemented"); return []
```

```gdscript
# src/practice/staging.gd -- a running practice. Saved by id, never by node ref.
class_name Staging extends RefCounted
enum State { LIVE, DONE, BROKEN, EXPIRED }
var id: StringName
var practice: StringName
var stage: StringName
var bind: Dictionary        # role -> Array[StringName] (eids)
var params: Dictionary
var state: State
var seq: int                # monotonic; wakes carry (id, seq) so duplicates are no-ops
var wake_at: float
var deadline: float
var born: float
var log: Array[String]      # capped at 16
func save_state() -> Dictionary: push_error("not implemented"); return {}
static func from_state(d: Dictionary) -> Staging: push_error("not implemented"); return null
```

```gdscript
# src/practice/director.gd -- the one public engine surface. Node under Economy, persist_id "director".
class_name Director extends Node

signal staged(st: Staging)
signal ended(st: Staging, outcome: StringName)
signal deed(d: Deed)

class Verdict extends RefCounted:
	var ok: bool
	var say: String             # world-terms text, never a code
	var code: StringName        # Refusal code for tests
	var remedy: String          # "The newsstand on 4th sells notebooks."

class Receipt extends RefCounted:
	signal settled(verdicts: Array)
	var pending: bool
	var verdicts: Array[Verdict]

## Free text from a controller. Returns at once; settles when the Interpreter finishes.
func say(actor: StringName, text: String) -> Receipt: push_error("not implemented"); return null
## Start a practice with bound roles. Journaled; all or nothing.
func start(practice: StringName, bind: Dictionary, params: Dictionary, by: StringName) -> Verdict: push_error("not implemented"); return null
## Everything the actor may do now, for the focus entity (or ambient when &"").
func offers_for(actor: StringName, focus: StringName) -> Array[Offer]: push_error("not implemented"); return []
func perform(actor: StringName, offer: Offer) -> Verdict: push_error("not implemented"); return null
## NPC seam: the plan Deliberation chose for this actor, or null.
func plan_for(actor: StringName) -> Plan: push_error("not implemented"); return null
func save_state() -> Dictionary: push_error("not implemented"); return {}
func load_state(d: Dictionary) -> void: push_error("not implemented")
```

```gdscript
# src/practice/wake_index.gd
class_name WakeIndex extends RefCounted
func subscribe(st_id: StringName, keys: PackedStringArray) -> void: push_error("not implemented")
func unsubscribe(st_id: StringName) -> void: push_error("not implemented")
func fire(key: StringName) -> void: push_error("not implemented")           # enqueues (st_id, seq)
func drain(budget: int, now: float) -> Array: push_error("not implemented"); return []   # <= budget wakes, timers via min-heap
```

```gdscript
# src/practice/deliberation.gd -- pure utility. No Node, no model, no global reads.
class_name Deliberation extends RefCounted

class Drive extends RefCounted:
	var needs: Dictionary       # hunger, sleep, social, money, safety, purpose -> 0..1
	var wants: Array[Want]
	var traits: PackedStringArray
	var funds: float
	var rng_seed: int

class Scored extends RefCounted:
	var offer: Offer
	var utility: float
	var because: Array[String]   # top terms, used for refusals and Journal text

static func score(offer: Offer, drive: Drive, view: Lens.View) -> Scored: push_error("not implemented"); return null
static func pick(drive: Drive, offers: Array[Offer], view: Lens.View) -> Plan: push_error("not implemented"); return null
```

```gdscript
# src/practice/reaction.gd -- appraisal of deeds. Pure.
class_name Reaction extends RefCounted
class Appraisal extends RefCounted:
	var valence: float           # -1..1
	var arousal: float
	var tags_seen: PackedStringArray
	var wants: Array[Want]
static func appraise(npc: Lens.Person, d: Deed) -> Appraisal: push_error("not implemented"); return null
```

```gdscript
# src/mind/mind.gd -- the one model boundary. Replaces DialogueBackend for interpretation.
class_name Mind extends RefCounted

enum Kind { ROUTE, BIND, TAG, AUTHOR, VOICE }

class Task extends RefCounted:
	var kind: Kind
	var prompt: String
	var schema: Dictionary       # JSON schema / GBNF source with enums from live state
	var key: String              # stable hash for tapes and caches
	var temperature: float = 0.0

class Caps extends RefCounted:
	var can_author: bool
	var ctx_tokens: int

var caps: Caps
## May be a coroutine. Returns {} on failure; callers treat {} as "no answer", never as an effect.
func ask(task: Task) -> Dictionary: push_error("not implemented"); return {}
# Implementations: LexicalMind, ScriptedMind, TapeMind, LlamaMind, ClaudeMind.
```

```gdscript
# src/mind/interpreter.gd
class_name Interpreter extends Node

class Intent extends RefCounted:
	enum Source { LEXICON, MODEL, DEED }
	var practice: StringName
	var bind: Dictionary
	var params: Dictionary
	var tags: PackedStringArray
	var intensity: int
	var after: StringName        # staging id whose outcome gates this clause, or &""
	var source: Source
	var confidence: float

## One coroutine per utterance. Never touches the world; returns proposals only.
func interpret(actor: StringName, text: String) -> Array[Intent]: push_error("not implemented"); return []

# src/mind/lens.gd -- the compact world view for model and utility.
class_name Lens extends RefCounted
class View extends RefCounted:
	var entities: Array[Handle]       # <= 12
	var practices: Array[StringName]  # <= 6
	func resolve(handle: String) -> StringName: push_error("not implemented"); return &""
static func view(actor: StringName, text: String) -> View: push_error("not implemented"); return null

# src/mind/retrieval.gd, linker.gd, lexicon.gd
class_name Retrieval
static func top_k(clause: String, k: int) -> Array[ScoredPractice]: push_error("not implemented"); return []
class_name Linker
static func mentions(clause: String, view: Lens.View) -> Array[Mention]: push_error("not implemented"); return []
class_name Lexicon     # persisted by Director
func lookup(skeleton: String) -> Interpreter.Intent: push_error("not implemented"); return null
func learn(skeleton: String, intent: Interpreter.Intent) -> void: push_error("not implemented")
```

```gdscript
# src/practice/rehearsal.gd
class_name Rehearsal extends RefCounted
## Runs def in a sandbox ledger with random offer choosers over `seeds` seeds.
## Fails on: conservation break, undeclared mint, deadlock without timeout, nonterminating, ill-typed beat.
static func passes(def: PracticeDef, seeds: int = 50) -> bool: push_error("not implemented"); return false
```

```gdscript
# Seed row sample (src/practice/rows/correspondence.gd) -- data, Dictionary, parsed by Codex.parse
const CORRESPONDENCE := {
	"id": "correspondence", "label": "Write to someone",
	"phrases": ["write a letter", "love letter", "note", "slip under door", "send a letter"],
	"roles": {"writer": {"facet": "BODY", "source": "SELF"},
		"recipient": {"facet": "BODY", "source": "ASK", "filter": [["alive"]]},
		"door": {"facet": "PLACE", "source": "NEAREST", "of": ["recipient", "home_door"]}},
	"params": {"via": {"kind": "ENUM", "options": ["hand", "under_door", "mail", "via_friend", "leave_at"], "default": "hand"},
		"signed": {"kind": "FLAG", "default": true}, "text": {"kind": "TEXT"}},
	"first": "draft",
	"stages": {
		"draft": {"enter": [], "offers": [{"id": "write", "who": "writer",
			"guard": [["has", "writer", "writable", 1]], "refuse": [],
			"beats": [["MAKE", "letter", {"from": ["writable"]}]], "goto": "carry"}]},
		"carry": {"wake": [["ARRIVE", "writer", "door", 1.5]], "offers": [{"id": "slip", "label": "Slip it under {door}",
			"who": "writer", "guard": [["near", "writer", "door", 1.5], ["has", "writer", "letter", 1]],
			"beats": [["MOVE", "letter", "home_of:recipient"], ["NOISE", 2]], "exposure": "PRIVATE", "goto": "read"}]},
		"read": {"wake": [["INSIDE", "recipient", "home"]], "offers": [
			{"id": "reply", "who": "recipient", "cost": [["relief", "social", 0.4], ["relation", "writer", 0.5], ["shame", "wary", -0.6]], "beats": [["OPEN", "correspondence", {"writer": "recipient", "recipient": "writer"}]], "goto": "done"},
			{"id": "keep", "who": "recipient", "cost": [["relation", "writer", 0.2]], "beats": [["IMPRESS", "recipient", "writer", "$text_tags", 1]], "goto": "done"},
			{"id": "discard", "who": "recipient", "cost": [["shame", "wary", 0.5]], "beats": [["MOOD", "recipient", "unsettled", -0.3]], "goto": "done"},
			{"id": "show_friend", "who": "recipient", "cost": [["relation", "friend", 0.3]], "beats": [["CLAIM", "c:new", "writer", "romantic_interest", 0.6]], "goto": "done"}]},
		"done": {"enter": [["CLOSE"]]}},
}
```

---

# Appendix B. Build plan and track split

Phase 0 (one worker, one commit): scaffold. Types and signatures above with `not implemented`, `Director` stub registered under Economy, `Mind` interface, `tests/test_practice_scaffold.gd` red. Freezes the contracts the three tracks code against.

Phase 1 (three parallel tracks, exclusive file ownership):

| Track | Owns (exclusive) | Delivers |
|---|---|---|
| **K: Kernel** | `src/practice/{ledger,practice_def,beats,preds,staging,director,wake_index,rehearsal,refusal,persist}.gd`, `tests/test_kernel_*.gd` | Parser, ledger with journal, beat executor, wake index, offer index, Director API, Rehearsal, property tests (conservation, liveness, idempotence, save/load). First rows needed for tests: `everyday` (from `Verbs.ROWS`), `correspondence`, `rumor`, `stall`, `employment` skeletons are authored by track W but loaded here. |
| **M: Mind** | `src/mind/**`, `src/sim/dialogue/**`, `tools/mind_eval.sh`, `tests/test_mind_*.gd`, `tests/fixtures/tapes/**` | Interpreter, Linker, Retrieval, Lexicon, Lens, `LexicalMind`, `ScriptedMind`, `TapeMind`, `LlamaMind` (schema and GBNF generation), `ClaudeMind` stub, Dialogue migrated to offers (`context["actions"]`), 200-utterance eval set. |
| **W: World** | `src/practice/rows/**`, `src/practice/{deliberation,reaction,impressions,drive,fates,turf}.gd`, `src/actors/npc_brain.gd`, `src/sim/{verbs,factions,law,economy,population}.gd`, `src/sim/jobs/**`, `src/sim/life/**`, `src/world/look/**`, `src/ui/{say_box,leads}.gd`, `tests/test_scenario_*.gd` | Seed Practice rows (about 40), Deliberation/Reaction, Look, NpcBrain `_entry()` hook, perf cuts (stagger, gossip, career wakes), then wave migrations (verbs, jobs, storyteller, brain duplicates), scenario tests 1 to 5. |

Cross-track rules: track K and M interact only through the Phase 0 types. Nobody edits another track's files. Row additions by W that need a new Beat or Pred go through a request file `docs/tracks/practice-requests.md` that K answers. `tests/test_perf.gd` is a shared gate, owned by W, run by all.

Phase 2 (integration, sequential): five scenario tests green on tapes. Migration waves 1 to 4, each deleting its legacy in the same commit (migrate callers then delete). Perf gate green with Director enabled.

Phase 3: `LlamaMind` against the live server with `mind_eval`, tune K/margin/few-shot, promotion of Deeds, factions/turf, Leads board polish, optional `ClaudeMind` AUTHOR.

Verification order each unit: `tools/check.sh`, `tools/test.sh`, windowed shots of stall, letter, queue at stall, Leads board.
