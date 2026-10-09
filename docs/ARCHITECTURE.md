# Architecture

```
autoloads   Game (registry, clock, input map)  Events (signal bus)  SaveSystem  Sfx (synthesized)
World       scenes/main.tscn -> src/world/world.gd
  systems   Factions (standing, ownership)  Law (crime rules, reports, wanted, escape)
  content   WorldBuilder builds LevelMicro.data() under a NavigationRegion3D, then bakes navmesh
  actors    Humanoid (+ HumanoidRig) driven by PlayerController | NpcBrain
            Car (VehicleBody3D, bumper sensor for people and props) driven by PlayerController | TrafficDriver
            LaneGraph (level lanes as polylines; turns filleted from node headings)
  world     Pickup, Door, Destructible, Building (roof/wall cutaway)
  view      IsoCamera (ortho, zoom, 90° rotation, shake), HUD, occluder hiding
```

## The interaction chain is not scripted

```
Pickup.interact(steal) -> Law.commit("theft")        -> Events.crime_committed
NpcBrain._on_crime: can it see the actor? -> remember, Factions.adjust, REPORT state
REPORT finishes -> Events.crime_reported -> Law: wanted = max(stars), dispatch security
guard NpcBrain RESPOND/PURSUE; sees suspect -> Law.suspect_seen; arrest at 1 star, shoots at 2+ (reaction delay, then bursts; ROLES row)
suspect unseen for 9 s + 4 s/star -> wanted 0, guards stand down
Car bumper hits Destructible -> smash -> Events.prop_broken (+ vandalism if owned) and noise
Factions hostile -> shop door locks, vendor refuses, shopkeeper calls trespass, pedestrians flee
Carjack -> driver pulled out first -> car_theft -> the driver witnesses, flees, reports (driver ROLES row)
Gunshot noise near a traffic car -> TrafficDriver panics; wrecked or stuck in danger -> bails out -> NpcBrain.flee_from
```

Gunfire is the same path: `Humanoid.fire_at` emits `noise`, Law turns a gunshot into `discharge`, hits into `assault`, deaths into `murder`.

## Simulation fidelity

Everything in the micro-neighborhood runs at full fidelity. The `OUTER` filler ring is static scenery; only traffic drives through it, on the street lanes, and leaves and re-enters at the street ends. Simulation LOD arrives with streaming (backlog).
