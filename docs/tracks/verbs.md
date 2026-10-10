# Track verbs (pass 3)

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
