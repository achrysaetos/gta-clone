# Quality gates

Measured on the target machine (Apple M1, 16 GB, 1600x900, Forward+). Re-measure with `WINDOWED=1 tools/test.sh perf` and update this file when a number moves.

| Gate | Budget | Current (2026-10-09) | Check |
| --- | --- | --- | --- |
| Rendered frame, p95, driving, zoom 34, vsync off, 28 NPCs + 4 traffic cars | < 16.6 ms | 12.0 ms (p50 10.6) | test_perf (windowed) |
| Simulation-only frame, p95, 28 NPCs + 4 traffic cars | < 4 ms | 2.18 ms (was 0.25 ms with no crowd; yield and separation checks scan all humanoids) | test_perf (headless) |
| Draw calls per frame (asserted windowed) | < 1000 now; target < 400 NOT met | 812 (was ~1385 before the palette bake) | test_perf (windowed) |
| Video memory | < 1 GB | 188 MB | test_perf note |
| World boot (build + navmesh bake, 0.15 m cells) | < 250 ms | ~170 ms | test_smoke timing |
| Full gameplay suite | green, < 60 s headless | green, 61 tests, ~10 s | tools/test.sh |
| Asset validation | 31/31, byte-identical rebuild | 31/31, identical | tools/blender/pipeline.sh |

Gameplay gates, enforced by tests:

- Responsiveness: on-foot run reaches ~3.9 m in the first second of input; the car reaches > 11 m/s in 2 s, brakes at >= 8 m/s², and does not roll at full lock (peak tilt < 0.25 rad).
- Interaction: the milestone chain test (steal -> witness -> report -> pursuit -> escape -> save/load) passes headless and windowed.
- Fairness: at 2+ stars the guard's first hit lands >= 0.8 s after it acquires the player, and one burst cannot kill a full-health player; a player who answers the first hit downs the guard (test_firefight).
- Persistence: save -> load -> save is identical for every entity field except continuous transforms.
- Readability: the player is never hidden by roofs, walls facing the camera, or backdrop buildings (test_showcase).

Subjective quality is judged from windowed screenshots by a reviewer. No numeric score is invented for it.
