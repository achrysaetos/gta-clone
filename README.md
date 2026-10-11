# Faultline

Faultline is a small open-world sandbox in Godot 4.7 that you can talk to. You walk a neighborhood seen through an angled orthographic camera, press Enter, and type what you want to do. A language model on your own machine reads the words and the game turns them into a plan, a rumor, a letter, or a deed that people react to. Under the talking sits a simulation with no scripted missions. A crime raises your wanted level only when someone sees it and reports it, the police come in patrol cars, cars burn and explode, and walls come down. A second level rebuilds Manhattan's Flatiron district from NYC open data.

![Faultline highlights: a plan card, a police chase, a car explosion, rain at night, and the Met Life elevator](docs/media/faultline_demo.gif)

**Watch the full demo:** [docs/media/faultline_demo.mp4](docs/media/faultline_demo.mp4) (3 min 28 s, 1280x720, with sound). The demo plays the real game from the title screen against the local model. When the model is thinking, a counter shows the wait in real seconds. The edit cuts the middle of the long waits, so the counter jumps.

| Time | Segment |
|---|---|
| 0:00 | Title screen and New game |
| 0:08 | The neighborhood by day |
| 0:20 | Typed intent: the love letter, from plan card to delivery |
| 0:51 | A rumor spreads ("tell Jonah that the diner is closing") |
| 1:13 | A free-form deed ("juggle three oranges") |
| 1:22 | A conversation with Marta, streamed from the model |
| 1:32 | The phone |
| 1:42 | A sledgehammer breach inside an apartment building |
| 1:50 | Gunfire, witnesses, two stars, and a police chase |
| 2:15 | A car fire and explosion (part in slow motion, labeled) |
| 2:31 | Rain and night |
| 2:40 | Manhattan: the Flatiron, Fifth Avenue on foot and by car |
| 3:12 | The Met Life tower elevator to floor 40 |

## Screenshots

| | |
|---|---|
| ![The neighborhood at midday](docs/media/screens/01_day.jpg) The neighborhood at midday | ![The same streets at night with lit windows](docs/media/screens/02_night.jpg) Night: lit windows and street lamps |
| ![Rain at night](docs/media/screens/03_rain.jpg) Rain at night (F7) | ![The plan card for the love letter](docs/media/screens/04_plan_card.jpg) The plan card: paper first, then the letter |
| ![The letter at Ana's building](docs/media/screens/05_letter.jpg) The letter at Ana's building, camera turned with Z | ![A group passing on a rumor](docs/media/screens/06_rumor.jpg) A rumor passing through a group |
| ![Marta's reply streaming in the chat box](docs/media/screens/07_talk.jpg) Marta's reply streaming in, inside the cut-away shop | ![The phone map](docs/media/screens/08_phone.jpg) The phone (Tab) |
| ![A patrol car chasing the player's car](docs/media/screens/09_chase.jpg) A patrol car chasing the player at two stars | ![A burning car exploding at dusk](docs/media/screens/10_explosion.jpg) The tank goes (frame from the video) |
| ![A broken interior wall in a cut-away building](docs/media/screens/11_breach.jpg) A sledgehammer breach in a cut-away walk-up | ![The Flatiron from above](docs/media/screens/12_flatiron.jpg) The Flatiron at Broadway and Fifth Avenue |
| ![Storefronts on Fifth Avenue](docs/media/screens/13_fifth_avenue.jpg) Fifth Avenue at street level | ![An office floor of the Met Life tower](docs/media/screens/14_metlife_floor_40.jpg) Floor 40 of the Met Life tower |

## What you can do

**Say what you do.** Press Enter and type an intent in plain English.

- The game knows three real plans: deliver a note, spread a claim, and buy something. "write a love letter to Ana and slip it under her door" becomes a plan card. The card says you need paper first, so you go to the corner shop, pay $2 for a notebook, and the model writes the letter while the card says "Working on it...". You then leave the letter at the front of Ana's building.
- Known phrasings, such as "tell Jonah that the diner is closing", run at once with no model call. People pass the rumor on. In the demo the number of believers went from 2 to 5.
- Anything else becomes a deed with a tone. "juggle three oranges" is done as a plain action tagged skillful and impressive, and people nearby think better of you.

**Talk.** Press T next to someone and type a line. The reply streams word by word into a speech bubble and the chat box.

**Crime and the law.** Theft, gunfire, assault, arson, and vandalism count against you only when a witness sees or hears them and reports them. Witnesses run first, then report, and each report raises your wanted level. At one star the street guard comes on foot. At two stars a patrol car comes with lights and siren and chases your car. Lose them for long enough and the wanted level clears.

**Fire and destruction.** Shoot a car until it is wrecked and it catches fire. A few seconds later the tank explodes, throws and hurts people nearby, damages cars close by, and can set a trash bin alight. With a sledgehammer you can break interior drywall. People then walk through the hole.

**A living neighborhood.** About 24 residents keep schedules: home, work, the shop, a bench. They get hungry, buy food, and remember what you did to them. Traffic drives a lane graph, and walkers cross at crosswalks. There is a day and night clock, rain (F7), lit windows at night, and buildings with generated interiors that cut away around you.

**Manhattan.** `scenes/nyc.tscn` loads the Flatiron district around Madison Square Park, built from NYC building footprints, street centerlines, sidewalks, tax-lot floor counts, and the street tree census. Every tower is enterable, with its real floor count. The Met Life tower has 51 floors and an elevator.

**Also.** A phone (Tab) with a map, contacts, messages, and a bank. Five weapons (fists, bat, pistol, shotgun, SMG). Quicksave and quickload (F5, F9).

## Quick start

You need Godot 4.7 (the `godot` command). For the talking parts you also need llama.cpp's `llama-server` and the Qwen3.5-4B model file.

1. Start the model server and leave it running:

   ```sh
   llama-server -m ~/models/Qwen3.5-4B-Q4_K_M.gguf --host 127.0.0.1 --port 8080 -c 4096 -ngl 99 --jinja --reasoning-budget 0
   ```

2. Start the game from the repository folder and choose **New game**:

   ```sh
   godot --path .
   ```

3. To play in Manhattan, open the NYC scene:

   ```sh
   godot --path . scenes/nyc.tscn
   ```

If no model server answers, the game still runs. Typed intents and conversations then fall back to a small built-in script that knows far fewer phrasings. [docs/PLAY.md](docs/PLAY.md) has the controls, a list of things to try, and the known gaps.

To run the tests:

```sh
git config core.hooksPath tools/hooks   # once per clone
tools/check.sh                          # parse every script
tools/test.sh                           # gameplay suite, headless
```

## How it works

**Bodies and brains.** A `Humanoid` or a `Car` has no will of its own. It exposes intents, and either `PlayerController` or `NpcBrain` sets them. Roles, crimes, items, and prop kinds are rows in data tables (`NpcBrain.ROLES`, `Law.CRIMES`, `Items.DEFS`, `Destructible.KINDS`).

**Systems talk through events.** A gunshot emits a `noise` event. `Law` turns it into a `discharge` crime. Each NPC decides for itself whether it saw the crime and whether to report it. A report raises the wanted level and dispatches security. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) traces the full chain.

**The World Interpreter.** Typed intents go through one pipeline. A deterministic splitter and linker read the text first, and a lexicon of known phrasings runs without the model. Otherwise the model makes small, schema-constrained calls: ROUTE picks a behavior, BIND fills its slots from the people and places in the scene, TAG gives a deed its tone, and PROSE writes text such as the letter. The model never decides effects. The interpreter dry-runs the plan, explains what is missing, and offers a remedy on the card. Tests use a scripted backend, so the suite never needs a model. [docs/design/interpreter.md](docs/design/interpreter.md) has the design and the model evaluation behind it.

**Assets.** Blender Python scripts generate the buildings, props, and vehicles in `assets/generated/`, and `tools/blender/pipeline.sh` validates and imports them ([docs/ASSETS.md](docs/ASSETS.md)). Characters, textures, fonts, and audio are third-party CC0 or OFL assets. A stdlib Python importer in `tools/import_nyc/` builds the Manhattan level from NYC Open Data.

**Persistence.** Each entity with a `persist_id` saves and loads its own state. A loaded game rebuilds the world from its seed, then applies the saved state.

## Limits

- The model is slow. It is a 4-billion-parameter model on the same machine. Over 11 intents in the release tour, a card that needed the model took 7.5 to 23 seconds to show, median 11 seconds. In the demo recording the two cards took 6.5 and 4.0 seconds. Writing a letter adds 4 to 6 seconds. A conversation reply took 5 seconds in the demo and up to 17 seconds in the tour.
- Most intents become a deed. The game knows three real plans. Everything else is a tagged action: the world reacts to its tone, but nothing new is built or bought. The tone comes from the model and is sometimes wrong. "sing a song for Jonah" once read as threatening.
- The local model cannot compose new multi-step plans. In the design evaluation it got 8 of 20 right, so the game never asks it to.
- Apartment buildings show no door, so a delivered letter lies on the sidewalk at the building's front.
- Speech bubbles of people talking at once overlap.
- In Manhattan, towers between the camera and the player fade out around the player. On narrow streets the view is mostly faded tower. Typed intents in Manhattan are untested.
- The NYC Open Data portal's terms of use govern the imported data. Check them before you ship anything built on it.

## Credits and licenses

Third-party assets live under `assets/third_party/`. Each folder has a `SOURCE.txt` with the URLs, licenses, and download dates.

| Asset | Author | License |
|---|---|---|
| Universal Animation Library and Universal Base Characters (characters, animations) | Quaternius | CC0 1.0 |
| PBR textures: Asphalt025C, Concrete034, Ground085, PavingStones128, Grass004, Bricks085, Plaster001, AsphaltDamageSet001, ManholeCover009 | ambientCG | CC0 1.0 |
| Barlow Condensed Bold and SemiBold | The Barlow Project Authors | SIL Open Font License 1.1 |
| Kenney Future (title wordmark) | Kenney | CC0 |
| Impact Sounds, Interface Sounds, RPG Audio | Kenney | CC0 |
| Gunshots | kurt (OpenGameArt) | CC0 |
| Crash Collision | qubodup (OpenGameArt) | CC0 |
| Sirens and Alarm Noise | aquinn (OpenGameArt) | CC0 |
| Racing car engine sound loops | domasx2 (OpenGameArt) | CC0 |
| SuperTuxKart Sound Effects | Scribe (OpenGameArt) | CC0 |
| Man hurt sounds | Aharabada (OpenGameArt) | CC0 |
| Female high pitched scream SFX | WuxiaScrub (OpenGameArt) | CC0 |
| Background voices | pauliuw (OpenGameArt) | CC0 |
| Purchasing sound effect | Spring Spring (OpenGameArt) | CC0 |
| High traffic road sounds | IgnasD (OpenGameArt) | CC0 |
| Park ambiences | Thimras (OpenGameArt) | CC0 |
| Crickets ambient noise loopable | Wolfgang_ (OpenGameArt) | CC0 |
| Rain (loopable) | Ylmir (OpenGameArt) | CC0 |
| Busy but Calm Street (day music) | SkyleTheFrench (OpenGameArt) | CC0 |
| Contemplation (night music) | Joth (OpenGameArt) | CC0 |
| Chase! (chase music) | Wolfgang_ (OpenGameArt) | CC0 |

The Manhattan level comes from NYC Open Data, published by the City of New York: building footprints (`5zhs-2jue`), street centerline CSCL (`inkn-q76z`), planimetric sidewalks (`52n9-sdep`), PLUTO tax lots (`64uk-42ks`), and the 2015 Street Tree Census (`uvpi-gqnh`). The datasets name no license, so the portal's [terms of use](https://opendata.cityofnewyork.us/overview/#termsofuse) govern. [tools/import_nyc/SOURCES.md](tools/import_nyc/SOURCES.md) lists what the importer uses and why.

The assets in `assets/generated/` are original work generated by the scripts in `tools/blender/`, released as CC0. The language model, Qwen3.5-4B (Apache-2.0, unsloth Q4_K_M quantization), is not in the repository. The repository has no license file for its code yet.

## Tech stack

- Godot 4.7.2, GDScript, Forward+ renderer, Jolt Physics.
- llama.cpp `llama-server` with Qwen3.5-4B Q4_K_M for intents and conversation, over a local HTTP API with JSON-schema output.
- Blender 5.2 in background mode for the generated asset kit.
- Python 3 standard library for the NYC importer and the demo edit.
- A headless gameplay test harness (`tests/harness.gd`) that drives the game through the same input actions a player uses. The suite has 329 tests in 50 files.
- ffmpeg and Godot's Movie Maker mode for the demo (`tools/tour/record.sh`, then `tools/tour/edit.py`).
