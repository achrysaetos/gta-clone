# Demo media

Base: milestone-1 at 2c44286. Output: `README.md`, `docs/media/faultline_demo.mp4`, `docs/media/faultline_demo.gif`, and `docs/media/screens/*.jpg`.

## Rebuild the media

```sh
tools/tour/record.sh /tmp/demo              # Movie Maker, 1600x900 at 30 fps, live model; about 4 min
python3 tools/tour/edit.py /tmp/demo --crf 28 \
	--gif 23.8:26.5,130.5:133,147:150,154:156,200:201.8
```

`tools/tour/demo.gd` extends the MVP tour (`tools/tour/tour.gd`). It adds title cards, captions, and a real-time counter during each model wait, and it logs segment and wait frames to `demo.json`. `edit.py` keeps the first 1.5 s and the last 0.6 s of each long wait and cuts the middle, then encodes with libx264 and raises the CRF until the mp4 is at most 30 MB. GIF ranges are seconds of the edited video, so pick them again after a new recording. `--only NAME,...` records a subset of segments. The tour code is under `tools/`, so the test suite does not run it. `tools/check.sh` compiles it.

Movie Maker renders frames as fast as it can, so a game-time timeout would expire before the model answers. The demo's waits use wall time. `Engine.get_frames_drawn()` stops while nothing changes on screen (the paused title), so the frame log uses `Engine.get_process_frames()`.

## The recorded take (measured)

- Raw take: 6196 frames, 3:26.5 at 30 fps, recorded in 3:53. Edited: 3:28.2 at CRF 28, 24.2 MB. GIF: 12 s, 640x360, 10 fps, 7.7 MB.
- Model waits in this take: letter card 6.5 s, letter writing 4.5 s, juggle card 4.0 s, Marta's first word 2.2 s (reply complete after 4.9 s). Two waits were long enough to cut.
- Rumor believers 2 to 5. The letter cost $2 and lay at Ana's building. The sledgehammer broke the wall in 2 blows. A witness reported the shots, wanted reached 2 stars after 5.8 s, and the patrol car came within 45 m in 3.5 s.
- `demo.json` failures: none.

## Fixes made while watching the takes

| Seen in a take | Fix |
|---|---|
| The title card held for 7 minutes of video | The frame clock used `get_frames_drawn`, which stops on a static screen; switched to `get_process_frames` |
| No rain on screen | `h.tap("toggle_weather")` presses the action, but `Weather` reads input events; the demo sends a key event (F7) |
| Fifth Avenue walk hidden behind faded towers | Walk north from the start corner, where the street is open at the default yaw |
| No sampled frame of the first take caught the blast | Slow motion (`Engine.time_scale` 0.3) for the blast, labeled in the caption |
| Talk counter vanished at once | Marta's bubble changes to "..." on Enter; the counter now waits for the first word after it |

## Open

| Row | Evidence |
|---|---|
| A fire burns on the Arbor Court sidewalk from the talk segment on, and it is still there right after `World.rebuild`. Cause unknown. | `docs/media/screens/11_breach.jpg`, two takes (measured); cause not traced (guess: a fire node outside the rebuilt content, or NPC arson) |
| Many NPC speech bubbles overlap in the dusk fire scene ("Security! ... stealing") | video at 2:16 (measured) |
