# Faultline

A 3D open-world sandbox in Godot 4.7 (GDScript, Forward+, Jolt), seen through an angled orthographic camera. Systems interact through events so that crime, witnesses, pursuit and world damage emerge rather than being scripted.

## Resume work

1. `git log --oneline -15` and `docs/BACKLOG.md`. Phases are dependencies: finish a phase's `todo` items before the next phase's. Within a phase, take the first `todo` row. Skip rows marked `deferred`.
2. `tools/test.sh` must be green before you change anything. If it is not, that is the first task. A fresh worktree has no import cache; `tools/test.sh` builds it on first run (a few seconds).
3. Append decisions to `docs/decisions.tsv` (one row per fork, unit finished, or revert). Start your run with a `start` row. Take `ts` from `date -u +%Y-%m-%dT%H:%MZ`; never estimate it.

## Commands

- `git config core.hooksPath tools/hooks` once per clone: the pre-commit hook refuses commits that touch code while `tools/test.sh` is red. Never bypass it with `--no-verify`.

- `tools/check.sh` parses every script through a headless import. Run it after every edit.
- `tools/test.sh [filter]` runs the gameplay suite headless (about 3 s). It exits nonzero on failure and writes `tests/results/latest.json`.
- `WINDOWED=1 tools/test.sh [filter] --shots evidence/shots` renders the same tests and saves screenshots. Read the PNGs: a passing test is not proof that it looks right.
- `tools/blender/pipeline.sh [asset ...]` regenerates, validates, imports and renders the art kit. See `docs/ASSETS.md`.
- `WARNING: N ObjectDB instances were leaked at exit` after a test run is expected noise from tearing worlds down; ignore it unless it is accompanied by errors.
- The Godot editor may be open with the godot-ai MCP. Only one agent drives it at a time. `project_run` screenshots go stale when the game window is in the background, so prefer the windowed harness for captures.

## Verification loop (every feature)

Define acceptance criteria as a test in `tests/test_*.gd` that drives the game through input actions (`GameHarness.press/steer/walk_to/drive_route/aim_at`) and asserts runtime state. Implement. `tools/check.sh`. `tools/test.sh`. Then a windowed run with shots, and look at them. Fix, rerun, commit.

Before keeping a regression test, show that it fails without the fix: copy the fixed file to the scratchpad, revert only the fix in place, run the one test, then copy the fixed file back. Assert the property that breaks (for example "never gets closer"), not an end state the bug can also reach.

Staging scenarios: set positions directly (`h.player.global_position = ...`), use `h.make_wanted(stars)` for a reported crime, `h.world.factions.adjust(faction, "player", -100)` for hostility, and `h.player.take_damage(...)` for injury. `tests/test_review_regressions.gd` has short examples of each.

Windowed-only checks: headless Godot delivers no mouse events and renders nothing. Tests that need either guard with `h.windowed()` and leave a note; run `WINDOWED=1 tools/test.sh test_controls` and the showcase tests before committing input or visual changes.

Evidence: windowed shots go to the gitignored `evidence/`. When a milestone or a visual change lands, copy the few shots that prove it into `docs/evidence/` and commit them.

## Conventions

- Data first. Level content is data (`src/world/level_micro.gd`), roles are rows (`NpcBrain.ROLES`), crimes are rows (`Law.CRIMES`), prop kinds are rows (`Destructible.KINDS`), items are rows (`Items.DEFS`). Add a row before adding a branch.
- Bodies have no will. `Humanoid` and `Car` expose intents; `PlayerController` or `NpcBrain` set them.
- Systems talk through `Events`. Law turns events into crimes. NPCs decide for themselves whether they saw a crime and whether they report it.
- Persistence: an entity with a non-empty `persist_id` registers with `Game` and implements `save_state()`/`load_state()`. Persistent entities are never freed during play; they change state instead. The world rebuilds from its seed, then applies saved state by id.
- Forward is -Z for every body and asset. Exception: Godot's `VehicleBody3D` pushes along +Z, so `Car` negates engine force.
- Numbers from assets (joints, wheel hubs, light positions) come from `AssetMeta`, never copied.
- Physics layers live in `src/core/layers.gd`.
