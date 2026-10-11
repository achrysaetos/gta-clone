# Quality gates

Measured on the target machine (Apple M1, 16 GB, 1600x900, Forward+). Re-measure with `WINDOWED=1 tools/test.sh test_perf` on an idle machine and update this file when a number moves.

Last measured 2026-10-10 at milestone-1 bcc28bb, MVP pass. Load average 2.7 to 3.1 during every run: no other agents ran, but the machine's own floor (a remote-desktop client, the Godot editor and an idle llama-server) keeps it near 3. Earlier baselines are in the track reports.

| Gate | Budget | Current | Check |
| --- | --- | --- | --- |
| Rendered frame, p95, driving, vsync off | < 16.6 ms | 14.40 ms (p50 12.90, max 14.85) | `WINDOWED=1 tools/test.sh test_perf` |
| Rendered frame, p95, packed crowd of 23 | < 16.6 ms | 13.13 ms (p50 11.68) | same |
| Rendered frame, p95, busy world (30 live runs, 20 commitments, 39 minds) | < 16.6 ms | 15.31 ms (p50 13.93) | same |
| Draw calls per frame (asserted windowed) | < 1000; target < 400 not met | 412 | same |
| Video memory | < 1 GB | 265 MB | same |
| Simulation-only frame, p95, driving | < 4 ms | 1.86 ms (p50 1.39) | `tools/test.sh test_perf` (headless) |
| Simulation-only frame, p95, packed crowd | < 4 ms | 2.53 ms | same |
| Simulation-only frame, p95, busy world | < 4 ms | 2.46 ms | same |
| Interpreter microbench, 1000 plan steps / 1000 Pred evals | < 40 ms / < 35 ms at load < 4 | 20.55 ms / 15.82 ms at load 2.8 | `test_ir_properties:test_microbench_steps_and_preds` |
| HUD cost per frame | asserted in test_menus | 0.045 ms | `test_menus:test_hud_frame_cost` |
| Full gameplay suite | green; a runtime error fails its test | 328/328 in about 6 min | `LIMIT=3000 tools/test.sh` |
| Every script compiles (src, scenes, tests, tools) | no errors | 183 scripts, none | `tools/check.sh` |
| Asset validation | 31/31, byte-identical rebuild | not rerun in this pass | `tools/blender/pipeline.sh` |

Gameplay gates, enforced by tests:

- Responsiveness: on-foot run reaches ~3.9 m in the first second of input; the car reaches > 11 m/s in 2 s, brakes at >= 8 m/s², and does not roll at full lock (peak tilt < 0.25 rad).
- Interaction: the milestone chain test (steal -> witness -> report -> pursuit -> escape -> save/load) passes headless and windowed.
- Fairness: at 2+ stars the guard's first hit lands >= 0.8 s after it acquires the player, and one burst cannot kill a full-health player; a player who answers the first hit downs the guard (test_firefight).
- Persistence: save -> load -> save is identical for every entity field except continuous transforms.
- Readability: the player is never hidden by roofs, walls facing the camera, or backdrop buildings (test_showcase).

Subjective quality is judged from windowed screenshots by a reviewer. No numeric score is invented for it.
