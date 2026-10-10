# Track verbs (pass 3)

## Report

Status: done, with the deviations below. Branch `worktree-agent-a57f724f7a11fef4a`
on top of milestone-1 0727248.

### What landed

- `src/sim/verbs.gd`: 27 verb rows (drive, leave, unlock, wedge, open,
  close, lock, buy, take, steal, search, give, take out, put in, hide, pick
  up, sit, ignite, pour, climb, push, smash, put down, throw, eat, drink,
  use). Effects call the owning systems: inventory, Economy, Law, Door,
  Destructible fire and damage, Humanoid.set_inside.
- `interact_options`/`interact` are deleted from Pickup, Door, Destructible
  and Humanoid; each answers `verb_props(actor)` instead. Steal, set fire,
  heal (Q), doors, the register, search body and buy all run through rows.
  The NPC shoplifter steals through `Verbs.perform`.
- Controls: tap E or G runs the first enabled row bound to that key (every
  old binding is kept: steal and arson stay on G). Hold E for 0.3 s to open
  the picker over every option; X or 1-5 move the highlight; letting go runs
  it. The prompt shows E, G and a "Hold E" chip naming the first picker-only
  verb. Help card rows updated through `HUD.HELP`.
- Props carry verb properties in `Destructible.KINDS` (mass, capacity, hide,
  climb, sit, push, wedge, mesh). New kinds: dumpster, chair. New item:
  gas can. Carried props follow the carrier; thrown props fly an arc to the
  aim point, damage what they hit and pass through what breaks.
- Persistence: prop position, contents (with stolen marks), occupant and
  exit point, soaked fuel; door locked; humanoid stolen list and carried
  prop. A wedge is derived from where the chair rests, so it persists with
  the chair's position.
- Level: the three alley dumpsters are props now (appended, so earlier prop
  ids keep their index), a chair stands inside the shop by the window, a gas
  can lies in the alley.

### Unscripted combinations (tests/test_verbs.gd, all through input actions)

| test | combination |
|---|---|
| test_a_chair_wedged_under_the_door_keeps_the_shopkeeper_out | pick up chair, wedge under the shop door; the shopkeeper pushes on it for 3 s and it never opens; survives save/load |
| test_fuel_poured_on_a_cone_burns_and_spreads | a cone will not light; pour the gas can, light it, fire spreads to the bin by the existing heat rules |
| test_a_bin_thrown_through_the_shop_window | lift a bin, throw it at the window: it breaks, a pedestrian witnesses vandalism by the player |
| test_hiding_in_a_dumpster_shakes_the_guard | wanted, hide in a dumpster: the guard never sees the player, the case goes cold (12.9 s), no arrest; hidden state survives save/load |
| test_climbing_a_dumpster_reaches_a_ledge | the ledge cannot be walked onto; climb the dumpster, walk onto the ledge |
| test_stolen_goods_hidden_in_a_bin_stay_stolen | steal the watch, put it in a bin (picker), carry the bin away, save/load, take it out: still stolen |
| test_giving_food_to_a_hungry_resident | give chips: hunger drops by the chips' nutrition, regard rises |
| test_a_door_locked_from_inside_stays_locked | lock from inside (picker), outside cannot open, survives save/load, E inside unlocks |
| test_sitting_on_a_bench_and_getting_up, test_pushing_a_dumpster_slides_it_until_a_wall | sit and push rows |

Regression checks (measured): with the door's wedge check removed, the wedge
test fails (door opened 1.75 rad); with the hidden-body sight check removed,
the hide test fails (the guard saw the hidden player on 776 frames).

### Measured numbers

- `tools/test.sh`: 168 passed, 0 failed (base was 158).
- `WINDOWED=1 tools/test.sh test_verbs`: 7/7 at the time of the shots run;
  `test_controls` 1/1, `test_menus` 14/14, `test_showcase` 6/6 windowed.
- `test_perf` headless: p95 3.69 ms (load about 7). Windowed: rendered p95
  16.50 ms at load about 11 (idle base 14.47), draw calls 405 (base 398: the
  dumpsters left the batched decor, plus the chair and gas can), video memory
  257 MB (base 256). Needs an idle rerun.

### Shots

`docs/evidence/verbs_07_picker.png` (picker at a bin with the stolen watch),
`verbs_04_broken.png` (bin at the broken shopfront, wanted level 1),
`verbs_08_ledge.png` (player on the ledge beside the dumpster).

### Deviations

- `src/vehicles/car.gd` is outside SCOPE, so Car keeps `interact_options`
  and `interact`; the drive row adapts them (`Verbs.props_of`).
- `src/actors/npc_brain.gd`: two non-dialogue lines. The shoplifter steals
  through `Verbs.perform`; `can_see_actor` is false for a body that is inside
  (hidden). Expect a trivial merge with the dialogue track.
- `src/world/level_micro.gd` (not in the SCOPE list): dumpsters moved from
  decor to props, a chair and a gas can added. Needed for the verbs to exist
  in the world, not only in tests.
- The give effect makes a hungry receiver eat at once and calls
  `NpcBrain._hold_against` with a negative grievance to raise regard. The
  receiver's choice to eat belongs in the brain; it lives in the verb
  because npc_brain is dialogue territory this pass.
- The throw test stages the shop window 0.3 m proud of the wall: the corner
  shop's `WallFrontA` collider spans the window opening (defect below).
- Row `duration` holds the actor still after the effect, not before it.

### Follow-up backlog rows

| id | phase | item | status |
|---|---|---|---|
| verbs-1 | asset | Split the corner shop `WallFrontA` collider around the window opening (`tools/blender/assets/buildings.py`); today bullets and thrown props stop at the wall and the breakable pane is unreachable, so remove the staging in `test_a_bin_thrown_through_the_shop_window` after the fix | todo |
| verbs-2 | vehicles | Car answers `verb_props` (drivable, carjack, steal) and `Verbs.props_of` loses its car adapter | todo |
| verbs-3 | dialogue | Talk becomes a verb row on `person` targets; the give row's eat decision moves into NpcBrain | todo |
| verbs-4 | art | Meshes for gas_can (fallback box today) and a chair (the stool mesh stands in) | todo |
| verbs-5 | ai | NPCs use verbs beyond shoplifting: a guard un-wedges a door, residents sit on benches through the sit row | todo |
| verbs-6 | ux | Picker-only props (lamp posts, hydrants) show a "Hold E" chip whenever the player walks past; consider hiding it unless the player is standing still | todo |

## Design: properties and verbs as data

Every interaction is one row in `Verbs.ROWS` (`src/sim/verbs.gd`) applied to
a target, optionally with something held. Nothing outside that table decides
what an actor may do with an object.

### Properties

A thing's properties are a flat Dictionary. Static properties are row keys in
the existing tables; live properties come from state.

- Items (`Items.DEFS`): `edible`, `drinkable`, `medical`, `nutrition`,
  `heal`, `ignites`, `liquid_fuel`, `weapon`, `ammo`, `money`/`till`.
- Props (`Destructible.KINDS`): `hp` (breakable), `fuel` (flammable),
  `mass` (liftable, throwable), `capacity` (container), `hide` (hideable),
  `climb` (climbable), `sit` (sittable), `push` (pushable), `wedge`
  (blocks a door when it rests against one), `mesh` (visual override).
- Doors: `door`, `open`, `lockable`, `locked`, `unlocked` (for this actor),
  `unwedged`, `key_side` (the actor stands on the side that holds the lock).
- People: `person` (alive), `searchable` (dead and carrying something).
- Pickups: `item`, `owned`, `for_sale`, `affordable`, `price`.
- The actor itself: `self`, `carrying`, `hidden`.

Each target class answers `verb_props(actor) -> Dictionary`: its row data
merged with live state, from that actor's point of view. A thing held in
hands or pockets answers through `Verbs.held_props`.

### Verb rows

```
{id, key, label, target: {prop: want}, held: {prop: want} | absent,
 actor: {prop: want}, require: {prop: reason}, crime, noise, duration, effect}
```

- `target`, `held`, `actor`: every listed property must be truthy (want
  true) or falsy (want false). `actor` defaults to `{"hidden": false}`.
- `require`: properties that must hold for the option to be enabled; when
  one fails the option is still listed, greyed, with the reason ("Buy Soda
  (not enough cash)", "Open door (locked)").
- `key`: `interact` (E) or `interact_alt` (G) take the first enabled row
  with that key; every row is reachable from the hold-E picker.
- `crime`: a `Law.CRIMES` key committed through `Law.commit`, so witnesses
  perceive it through the existing Events path.
- `noise`: radius of an `Events.noise` the act makes.
- `duration`: seconds the actor is committed to the act and cannot move.
- `effect`: the `Verbs` function that calls the existing system (inventory,
  `Destructible.ignite/smash/soak`, `Door.set_open`, `Law`, `Economy`).

"Use X on Y" is the class of rows with a `held` clause: ignite, pour, wedge,
put in, give.

| verb | target | held | crime | effect |
|---|---|---|---|---|
| drive | drivable car | | car decides | `Car.interact` (vehicles scope) |
| unlock / lock | lockable door, key side | | | `Door.locked` |
| wedge | closed door | carried prop with `wedge` | | prop set down against the door |
| open / close | door | | | `Door.set_open` |
| buy | item for sale | | | pay the till, take |
| take | unowned item | | | inventory |
| steal | owned item (and the till) | | theft | inventory, marked stolen |
| take out | container with contents | | | inventory, stolen mark kept |
| put in | container | item | | contents, stolen mark kept |
| pick up | liftable prop | | | carried in hands |
| put down / throw | self | carried prop | | set down / ballistic flight |
| hide / climb out | hideable prop | | | `Humanoid.set_inside` |
| climb | climbable prop | | | stand on top |
| sit | sittable prop | | | `Humanoid.sitting` |
| push | pushable prop | | | slide one step if clear |
| break | breakable prop | | (vandalism via prop_broken) | melee damage |
| ignite | flammable prop | `ignites` | arson | `Destructible.ignite` |
| pour | soakable prop | `liquid_fuel` | | adds fuel; prop becomes flammable |
| search | dead body with stuff | | looting | inventory |
| give | person | item | | their inventory; hungry receiver eats; regard rises |
| eat / drink / use | self | food, drink, medical | | heal, hunger |

### Derived state

A wedged door is not a flag: a door is blocked while a prop with `wedge`
rests within reach of it, uncarried and unbroken. Saving the prop's
position saves the wedge. Stolen goods carry a `stolen` mark (`Humanoid.stolen`,
container contents entries), so the evidence moves with the goods.
