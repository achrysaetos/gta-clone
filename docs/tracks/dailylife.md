# Track dailylife (pass 5)

Groundwork for a lawful life: money that lives in a bank, a phone other
systems can text, and property the player can own. The brief also asked for
careers with shifts, cooking, showering and player needs. Mid-run the
coordinator cut those: a world interpreter will produce activities from a
generic effect language, so this track stopped adding hand-coded activity
types and kept only the groundwork (see Deviations).

## Design

### Where it lives

| piece | file | persist_id | owns |
|---|---|---|---|
| bank | `src/sim/economy.gd` | `economy` (existing) | account `bank:<persist id>` in the ledger; `withdraw`, `deposit_cash`, `abs_hour` |
| `Property` | `src/sim/jobs/property.gd` | `property` | owned property and daily payouts |
| `Phone` | `src/sim/phone/phone.gd` | `phone` | the message log; contacts are derived |
| `PhoneUi` | `src/ui/phone_ui.gd` | | the phone view (HUD child) |

`Economy` creates `Property` and `Phone` beside `Career` and `Life`, so every
level has them and they save with every other entity.

### BANK

| thing | rule |
|---|---|
| account | `Economy.accounts["bank:player"]`, saved with the ledger |
| ATM (prop kind `atm`) | verb `withdraw` (E): $20, or what is left (disabled with "bank account empty"); verb `deposit` (G): all cash on hand (disabled with "no cash on you") |
| mugging | `NpcBrain.mug` takes `Humanoid.money`; the bank is untouched |
| death or arrest | the existing respawn rule takes half the cash and the pockets; the bank is untouched |
| property | paid from the bank |

The bank is safe by construction: nothing that robs, searches or respawns a
body reads the ledger.

### PHONE (`Phone.APPS`, Tab)

Any system texts the player with
`Events.phone_message.emit(from_id, name, text, kind)`. Phone keeps the
last 40 as `{from, name, text, kind, at (absolute game hour), read}`.
Contacts are every NPC with a conversation in `NpcBrain.talks`.

| app | shows | Enter |
|---|---|---|
| map | roads and buildings of the current level, fitted to the screen, with markers: you, ATMs, property for sale, owned property, a rented or owned home, contacts | |
| contacts | name and regard word (friend, acquaintance, cold) | |
| messages | newest first; opening it marks them read | |
| bank | balance, cash, property listings | buy the selected listing |

While open the player stands still (the phone keeps `Humanoid.busy` up):
A/D switch apps, W/S move the cursor, Enter acts, Tab closes. The HUD shows
`BANK $N` under the cash and the unread count.

### PROPERTY (`Property.ROWS`)

| id | price | kind | owning does |
|---|---|---|---|
| arbor_apartment | $800 | home | the Arbor Court bed sleeps you without rent (`Property.has_home`) |
| corner_shop | $1500 | business | at 23:00 each day 40% of the shop till account moves to your bank and Marta texts the amount; she stays on and the rest stays in the till |

Payouts key on a day index (`floor((abs_hour - payout) / 24)`), so a frame,
a clock jump or a load pays each day at most once.

### Props and verbs appended

- `Destructible.KINDS["atm"]`, with a `parts` list of colored boxes since the
  art kit has no ATM. `Destructible._load_visual` builds `parts` when no GLB
  of the kind's name exists.
- `Verbs.ROWS`: `withdraw`, `deposit`.
- `LevelMicro` props: one ATM on the Arbor Court forecourt, by the north
  bench. A first spot against the corner shop's front wall blocked the shop
  window and its floor, and broke test_audio and test_verbs (measured); the
  forecourt touches no existing test.
- `Game.ACTIONS`: `phone` (Tab), `phone_select` (Enter).
- `Events.phone_message`.

## Report

Status: partial by design. Bank, ATM, phone shell, property and their
persistence are done and tested; careers, home activities and needs were cut
by the coordinator before they were committed.

### What landed

- Bank accounts in the Economy ledger; ATM verbs; a mugging and a death leave
  the bank alone.
- Phone system with an Events entry point, contacts from conversations, four
  apps, input through actions, HUD bank and unread line.
- Property: buy from the phone with bank money, an owned home is a bed, an
  owned shop pays 40% of its till nightly with a text.
- Persistence for all of it (`economy`, `property`, `phone` entities).

### Tests (`tests/test_dailylife.gd`, 7 tests, all through input actions where the player acts)

| test | proves |
|---|---|
| test_atm_deposit_and_withdraw_through_verbs | G deposits all cash, E withdraws $20, an empty account withdraws nothing |
| test_mugging_takes_cash_not_the_bank | a resident's mug takes $45 cash, the $300 bank balance stays |
| test_death_costs_cash_not_the_bank | WASTED costs cash, bank stays |
| test_phone_apps_through_input | Tab opens; map markers; the player cannot walk while holding it; contacts list Sal after a chat; a text posted through Events shows and is marked read; Enter buys the shop and refuses the apartment with the reason; Tab closes and walking works again |
| test_owned_shop_pays_a_daily_share | nothing before 23:00, 40% at 23:00, once per day, 40% of the remainder the next night |
| test_owned_apartment_is_a_bed | sleep is disabled without rent, enabled after buying the apartment |
| test_bank_phone_and_property_persist | bank, cash, deed and texts survive a save and load, and the loaded deed still pays |

Mutation checks (measured): with payouts allowed every frame (`>=` for `>`)
three tests fail; with the phone not holding the player still the
stand-still check fails. Both were restored.

### Shots

`docs/evidence/dailylife_atm.png` (the ATM on the Arbor Court forecourt
and its prompt), `dailylife_phone_map.png`, `dailylife_phone_messages.png`,
`dailylife_phone_bank.png`.

### Hand-coded activities (for the interpreter to replace)

Built and committed:

- ATM verbs `withdraw` and `deposit` (`Verbs.ROWS`, `Verbs._withdraw`,
  `Verbs._deposit`, `Economy.withdraw`, `Economy.deposit_cash`).
- Buying property from the phone's bank app (`PhoneUi._act`,
  `Property.buy`).
- The owned shop's nightly payout (`Property._pay_out`).

Designed but deleted before commit at the scope change: careers with shifts,
lateness, firing and promotion; cooking at a stove; showering; player
hunger, grime and fatigue; meet-up and job-offer texts; a phone booth.

### Deviations

- Scope cut by the coordinator (above). The ACCEPTANCE items for shifts,
  the job board, home cooking and needs are not met.
- Card payments: not built. Nothing outside property spends bank money yet.
- NYC: no ATM is placed on the NYC level (nycsys owns its data). Bank,
  phone and property exist there because Economy creates them.
- Touched outside the listed SCOPE: `src/core/events.gd` (one appended
  signal, per the coordinator's "post to through Events"), `src/ui/hud.gd`
  (in src/ui/*).

### Follow-up backlog

| item | acceptance |
|---|---|
| NYC: ATM prop rows in the NYC data (nycsys) | an ATM within 50 m of the NYC spawn; the ATM test passes on `nyc` |
| Dialogue context: `player.bank`, `player.owns` (dialogue2) | an NPC can mention that the player owns the shop |
| Card payment at vendors once the interpreter defines buying | a purchase with no cash draws from the bank |
| Interpreter equivalents for withdraw, deposit and buying property | the three hand-coded rows above deleted |
