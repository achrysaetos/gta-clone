# Track: goals (pass 4)

Reasons to play: NPCs offer jobs in conversation, the shop and the fence sell
things worth having, a heist strings verbs together, and reputation changes
who offers what and how people talk to you.

## Design

### One owner: `Career`

`Career` (`src/sim/jobs/career.gd`, persist id `career`) holds everything the
player has earned or owes: reputation, job instances, worn outfits, rent and
collected debts. The world's `Economy` creates it, so it exists on every
level and saves with every other entity. All rules are rows in `Jobs`
(`src/sim/jobs/jobs.gd`) and `Goods` (`src/sim/jobs/goods.gd`); Career only
evaluates them against world state.

```
Career
  rep:        {street: float, civic: float}            -100..100
  jobs:       {job_id: {state: offered|active|done|failed, step: int,
                        giver: npc id, since: sim time, collected: int}}
  outfits:    {actor id: outfit item id}               absent = own clothes
  rent_until: sim time the apartment is paid up to
```

A job's state changes only through dialogue (`offer_job`, `hire`, `turn_in`)
or through Career's per-frame check of its step and failure predicates.

### Jobs as rows (`Jobs.ROWS`)

```
{id, title, giver: npc id, pitch, needs: {street_min, street_max, civic_min, opinion_min},
 start: {give: [item], follow: bool},             effects when hired
 steps: [{text, check, ...args}],                 sequential, each latches
 turn_in: {take: item | "collected", pay: int},   effects at the giver
 reward: {money, street, civic}, fail: [{check, ...args}], limit: game hours,
 crime: what the job asks the player to do that Law treats as a crime}
```

| id | giver | needs | steps (predicate on world state) | turn in | reward | fails when | crime |
|---|---|---|---|---|---|---|---|
| delivery | Sal (cook) | civic >= -10 | `npc_has` Priya holds the takeout (verb give) | at Sal | $20, civic +8 | Priya dead; takeout given to someone else; 6 h | none |
| errand | Officer Diaz | civic >= 0, street < 30 | `in_container` gas can in the alley dumpster (verbs take, put in) | at Diaz | $15, civic +10 | 6 h | none |
| fetch | Vic (fence) | street >= 0 | `stolen_from` the laundromat watch taken and held as stolen (verb steal) | at Vic, hands over the watch | $60, street +10 | busted (inventory lost); 12 h | theft |
| debt | Vic | street >= 5 | `collected` Jonah paid (dialogue `pay_debt`: asked as a friend, or threatened) | at Vic, hands over the cash | 25% cut, street +8 (civic -5 if threatened) | Jonah dead; 12 h | assault when threatened |
| getaway | Nico (crew) | street >= 5 | `npc_near` Nico within 8 m of the east end of Main St after riding with you | at Nico | $40, street +8 | Nico dead or arrested; 3 h | none by itself |
| heist | Vic | street >= 20 | `inside` case the diner while open; `unlocked_closed` pick the diner lock after hours (verb pick lock); `secured` lock or wedge the door from inside (verbs lock, wedge); `taken` the till (verb steal); `away` 40 m from the diner and not wanted | at Vic | $50, street +20 | busted; 24 h | trespass, theft |

Turning in is the dialogue action `turn_in`; it holds only when every step
has latched. Busted (Events.player_busted) fails every active job whose row
has a crime.

### Reputation

| axis | rises | falls | unlocks |
|---|---|---|---|
| street | crime jobs (fetch, debt, getaway, heist) | civic jobs (errand: -5) | debt and getaway at 5, heist at 20; the fence pays 40% of list plus 1% per 4 street (max 60%) |
| civic | delivery, errand | every crime of the player's that is reported (-3 per star); threatening a debtor (-5) | errand at 0 (Diaz refuses at street >= 30); civilians' and vendors' regard gets civic / 2 (follow, give, haggle and keep-quiet thresholds) |

The dialogue context carries `player.reputation`, `jobs` (what this NPC can
offer now) and `my_jobs` (this NPC's jobs with the player and their state).

### Goods (`Goods`, `Items.DEFS`)

| good | where | how | effect |
|---|---|---|---|
| Hoodie ($35), Work jacket ($45), Suit ($90) | rack pickups in the corner shop | verb buy, then verb wear | `Career.outfits[player]` changes and the rig's shirt, trousers and hat colors change. Law writes the outfit into every crime; a case keeps the outfit its first report described; security only recognizes a suspect wearing that outfit (or one it has kept in sight) |
| Lockpick ($30) | Vic | dialogue sell, or given with the heist | verb pick lock: unlocks a locked door from outside, 2.5 s, trespass |
| Pistol ($150), pistol ammo ($20) | Vic | dialogue sell | existing weapon rows |
| Apartment (Arbor Court) $60 / week | Mrs. Okafor (landlord) | dialogue `rent` | verb sleep on the bed (rented only): saves to the quick slot, passes time to 08:00, heals. Verbs put in / take out on the stash shelf |
| Stolen goods | Vic | dialogue `buy_stolen` | Vic pays the fence rate from his own account (Economy `fence`) |

### Dialogue actions added

| name | args | precondition | effect |
|---|---|---|---|
| offer_job | {job} | the job's giver is this NPC, its needs hold, it is not active or done | Career marks it offered by this NPC |
| hire | {job} | this NPC offered the job | Career starts it (start items, follow) |
| turn_in | {job} | job active, this NPC is the giver, every step latched | turn-in take, reward, rep, regard +15 |
| buy_stolen | {item, price: int} | NPC is a fence; the player holds `item` as stolen; price within the fence rate | item to the fence, cash from Economy `fence` |
| pay_debt | {threatened: bool} | an active debt job names this NPC and is not yet collected; unthreatened needs regard >= FRIENDLY | debtor's cash (up to the debt) to the player; threatened commits assault through Law |
| rent | {} | NPC is the landlord; the player can pay a week | rent_until += 7 days; Economy `landlord` += rent |

### After hours

`Economy.HOURS` rows give a business its open hours and door. A vendor whose
business is closed locks that door and goes home (inside, hidden); it comes
back and unlocks at opening. The diner closes 22:00 to 07:00; the corner shop
keeps no hours.

### Passengers

An NPC following the player boards the player's car when it is within 4 m
of it, rides hidden, and steps out on the passenger side when the player
gets out.

## Report

Status: done against the brief's acceptance list, with the deviations below.
Branch `worktree-agent-acc4a9615159e6c50`, based on milestone-1 at 6c7f527.

### What landed

- `src/sim/jobs/`: `Jobs` (6 rows), `Goods` (dealers, fence rate, apartment,
  `dress`), `Career` (rep, job instances, outfits, rent; per-frame step and
  failure checks; save/load). Economy creates Career and keeps business hours.
- Dialogue: six actions (`offer_job`, `hire`, `turn_in`, `buy_stolen`,
  `pay_debt`, `rent`) validated at the existing boundary; context gains
  `player.reputation`, `player.wearing`, `jobs`, `my_jobs`, `owes`,
  `buys_stolen`, `rent`. The fence sells lockpicks and a pistol from Goods.DEALERS
  through the existing `sell`. Scripted intents for each; the HTTP prompt and
  schema (job enum) cover them. Regard gains civic / 2 (street / 2 with the
  fence and crew).
- NPCs (appended level rows): Vic the fence (alley), Nico (crew, Main St north
  sidewalk), Mrs. Okafor (landlord, Arbor Court). Role rows fence, crew,
  landlord. A follower boards the player's car and rides hidden.
- After hours: the diner closes 22:00 to 07:00. Sal locks `door_diner` and
  goes AWAY (new NpcBrain state); nothing at the diner is for sale meanwhile.
- Clothes: hoodie $35, work jacket $45, suit $90 on a rack in the corner shop
  (verb buy, then verb wear from the picker). Law writes the outfit into each
  crime; a case keeps the reported outfit; security only re-acquires a suspect
  in that outfit, or one it has kept in sight.
- Apartment: rent from Mrs. Okafor ($60 / 7 days); bed (verb sleep: saves to
  the quick slot, passes time to 08:00, heals; greyed "not your bed" unless
  rented); shelf stash (verbs put in / take out).
- Journal: J toggles the page (jobs with `[x] [>] [ ]` steps, reputation,
  apartment); a tracker under the clock names each active job's next step.

### Tests (tests/test_jobs.gd 10, tests/test_heist.gd 2)

| test | proves |
|---|---|
| delivery_from_the_cook_to_priya | Sal offers and hires through chat; no pay early; E gives Priya the takeout; the step latches from her pockets; $20, civic +8 |
| errand_for_the_guard_through_verbs | Diaz's errand: take the gas can, picker put-in to the dumpster; $15, civic +10 |
| fetch_for_the_fence_and_fencing_stolen_goods | G steals the laundromat watch; turned in to Vic ($60, street +10); fencing a second stolen watch: $100 refused, $51 (40% + street) paid from Vic's account; Marta cannot buy stolen goods |
| debt_paid_to_a_friend_who_asks | Jonah refuses a stranger, pays a friend $40, no crime; Vic keeps $30 |
| debt_collected_by_threat_is_an_assault | a threat collects, records assault, a bystander saw it, civic falls |
| getaway_drives_nico_east | Nico follows, boards, rides hidden, gets out at the east end; $40 |
| clothes_change_who_security_recognizes | wanted in own clothes; buy and wear the hoodie in the shop; 16 s in front of the officer: no chase, case goes cold |
| renting_sleeping_and_the_stash | bed greyed before renting; rent; stash a soda; sleep to 08:00, healed, saved; load keeps stash and rent; take it back out |
| reputation_changes_offers_and_regard | Vic's offers grow with street rep (fetch, then debt and heist); Diaz offers nothing at street 30; civic 60 makes Priya follow and Marta greet you as a helper |
| jobs_fail_from_world_state | recipient death fails the delivery; busted fails the fetch; validation rejects turning in a failed job and hiring for an unoffered one |
| the_diner_heist_step_by_step | Vic offers it at street 20 with a lockpick; journal lists the 5 steps; case it while open; at 23:00 Sal locks up; E will not open; G picks the lock; close and lock from inside; no buy option on the till; G steals the takings; unlock, walk 44 m away unseen; Vic pays $50, street +20 |
| a_break_in_seen_by_security_brings_pursuit | an officer watching the diner door sees the lock picked: wanted 1, pursuit |

Regression checks (measured): with the recognition gate removed from
`NpcBrain._look_for_suspects`, the clothes test fails (1 chase, case never
went cold); with the heist lock check reduced to closed hours, the heist test
fails ("closing up does not count as a picked lock": step 2 instead of 1).

### Measured numbers

- `tools/test.sh` (pre-commit hook run): 200 passed, 0 failed (base 188).
  test_perf headless driving p95 3.82 ms, p50 2.48 ms (load about 7).
- Earlier runs at load 6: p95 6.39 and 5.68 ms (failed the 4.0 gate). A/B
  against a base checkout, alternating, 4 pairs at load 6.4: base p95 5.38,
  4.41, 3.51, 3.54; this branch 4.89, 3.94, 4.64, 4.34. Inferred: the three
  added NPCs cost a few tenths of a millisecond; the spread under load is
  larger than the difference. Needs the idle rerun.
- Windowed: test_heist 2/2, test_jobs clothes and getaway 2/2, test_controls
  1/1, test_showcase 6/6. Windowed rendered perf not measured.

### Shots

- `docs/evidence/goals_heist_journal.png`: journal page with the heist plan,
  tracker under the clock.
- `docs/evidence/goals_heist_till.png`: inside the closed diner at 23:07 with
  the till taken (+$60), tracker on "Get 40 m clear".
- `docs/evidence/goals_hoodie.png`: the player in the grey hoodie in the shop,
  wanted 1, the rack's next item prompted.
- `docs/evidence/goals_getaway.png`: Nico out of the car at the east end.

### Deviations

- Outside SCOPE, appended rows only: `src/sim/verbs.gd` (pick_lock, wear,
  sleep rows and two effects), `src/world/destructible.gd` (bed and stash
  kinds; `sleepable` and `rented` verb properties). The brief makes every
  heist step and the apartment a verb, and no in-scope file can add one.
- `src/sim/law.gd` beyond D1/withdraw: crimes carry the outfit, cases keep it,
  `recognizes`, and `suspect_seen` takes the seen body. Needed for "Law reads
  the outfit".
- `src/actors/npc_brain.gd` beyond job parts: AWAY state and closing time for
  vendors, passenger riding, the recognition gate for security.
- `Economy` starts the diner till at $60 and the fence's purse at $400.
- No D1 threat crime row and no Law.withdraw: no job needed them (a threat is
  the existing assault row).
- PoliceDriver (vehicles scope) still calls `suspect_seen` without a body and
  does not check outfits, so patrol cars at 2+ stars ignore clothes.

### Follow-up backlog rows

| id | phase | item | status |
|---|---|---|---|
| goals-1 | vehicles | PoliceDriver re-acquires suspects through `Law.recognizes` and passes the seen body to `suspect_seen` | todo |
| goals-2 | world | E on an owned till while its vendor is in ROUTINE offers "Buy Cash $0" and pays out the till legally (Pickup.verb_props `for_sale` should exclude `till` items) | todo |
| goals-3 | ai | Civilian witnesses remember the outfit they saw and describe it in dialogue ("someone in a grey hoodie"); `hostile_to` recognition by outfit | todo |
| goals-4 | art | Meshes for the clothes, takeout and lockpick (chips bag and lighter stand in); a clothing rack prop | todo |
| goals-5 | design | Rent lapse consequences (locked out, stash held) and job rows for NYC levels | todo |
| goals-6 | dialogue | Run tools/dialogue_smoke.sh scenes for offer, hire, turn in, fence and rent against the live model and record a fixture | todo |
