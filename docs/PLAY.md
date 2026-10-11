# Playing Faultline

Faultline is a city you can talk to. Walk up to people, type what you want to do, and the city works out how to do it. Crimes have witnesses, rumors spread, and a letter under a door changes how someone feels about you.

This page is for playing the current build (milestone-1). It covers how to start it, the controls, what to try first, and what does not work yet.

## Start the game

You need Godot 4.7 (the `godot` command) and, for the talking parts, llama.cpp's `llama-server` with the Qwen3.5-4B model file at `~/models/Qwen3.5-4B-Q4_K_M.gguf`.

1. Start the model server in its own terminal and leave it running:

   ```sh
   llama-server -m ~/models/Qwen3.5-4B-Q4_K_M.gguf --host 127.0.0.1 --port 8080 -c 4096 -ngl 99 --jinja --reasoning-budget 0
   ```

   Wait until it prints that it is listening on 127.0.0.1:8080. Loading takes a few seconds.

2. Start the game from the repository folder:

   ```sh
   godot --path /Users/lecktang/Documents/gta-clone
   ```

   The title screen opens over the live neighborhood. Choose **New game**.

3. To play in Manhattan instead (Flatiron district, built from NYC open data), open the NYC scene directly:

   ```sh
   godot --path /Users/lecktang/Documents/gta-clone scenes/nyc.tscn
   ```

   This skips the title screen. You start on the Fifth Avenue sidewalk by the Flatiron's tip, with your car at the curb.

The game looks for the model at `http://127.0.0.1:8080` when it starts. If the server is not running, the game still works: typed intents and conversations fall back to a small built-in script, which knows far fewer phrasings. To point the game at another server, set `FAULTLINE_LLM_URL` before starting it, for example `FAULTLINE_LLM_URL=http://127.0.0.1:8081 godot --path ...`. Set `FAULTLINE_LLM_URL=off` to play without a model.

Start the server before the game. The game checks for it once, at start.

## Controls

A card with the controls shows when play starts. It fades on your first move. Press H to bring it back.

| Key | What it does |
|---|---|
| W A S D or arrow keys | Walk, or drive when in a car |
| Shift | Sprint |
| Enter | Say what you do: opens a box to type an intent |
| T | Talk to the nearest person who will talk |
| J | Journal |
| Tab | Phone. A and D switch apps, W and S pick, Enter acts, Tab closes |
| E | Act on what you face (open a door, buy, pick up, get in a car). Hold E for more verbs |
| G | Steal, burn or throw |
| Q | Eat or heal |
| Left mouse | Fire or swing |
| Right mouse | Aim |
| F | Punch or melee |
| R | Reload |
| 1 to 5 | Weapon slots |
| X | Next weapon |
| Space | Handbrake |
| Z and C | Rotate the camera |
| Mouse wheel | Zoom |
| F5 and F9 | Quicksave and quickload |
| F7 | Toggle rain |
| Esc or P | Pause |
| H | Show the controls card |

When a plan card is up:

| Key | What it does |
|---|---|
| Enter | Do the plan |
| 1, 2 | Pick another reading of your words |
| The last number | Just do it, as a plain action |
| Esc | Drop the plan |

## Things to try

Each of these was played against the live model in a new game (measured, 2026-10-10). Names come from the people in your game. The first new game has Ana, Jonah, Marta (the corner shop), and Sal (the diner). Who is outside depends on the hour.

1. **A love letter.** Press Enter and type `write a love letter to Ana and slip it under her door`. After about 8 seconds a plan card says you need paper first: go to Marta, buy a notebook, then write the letter and leave it at Ana's door. Press Enter. The card says "Working on it..." for about 6 seconds while the model writes the letter. Then you walk to the shop, pay $2, and walk to Ana's building. The letter lies at her door. When she comes home and reads it, she likes you more.
2. **A rumor.** Stand near a group and type `tell Jonah that the diner is closing`. This phrasing is known, so it runs at once with no confirm. You walk to Jonah and tell him. Within a minute he passes it on: believers went from 2 to 5. People who believe it eat at the diner less, and Sal works out who started it.
3. **Juggling.** Type `juggle three oranges`. Nothing in the game models juggling, so the card offers "Just do it: juggle three oranges (skillful, impressive)". Press Enter. People nearby see it and think better of you.
4. **An insult.** Type `insult Jonah` next to him. It is done as a rude act, and he likes you less.
5. **A kindness.** Type `help Jonah`. It reads as kind.
6. **A gift.** Type `give Jonah a flower`. It reads as generous and romantic.
7. **Baking.** Type `bake a cake for my neighbor`. It reads as generous.
8. **A stall.** Type `make a lemonade stand`. It is done as a plain action (polite, sincere). It does not build a stall yet.
9. **A conversation.** Walk into the corner shop, stand by Marta and press T. Type `Hi Marta, what do you sell here?` and press Enter. After about 13 seconds her answer appears word by word above her head and in the chat box ("I sell soda, chips, medkits, ..."). Press Esc to leave.
10. **Starting a rumor without a listener.** Type `start a rumor that the diner is closing`. The model picks someone to tell. In our run it picked Sal, the diner's owner, which works but is not clever.

Things that do not need the model:

- **The phone.** Press Tab. The map marks the ATM, property for sale and your contacts. A and D switch to contacts, messages and the bank.
- **A sledgehammer.** Pick one up from the sidewalk by Arbor Court (press E on it), walk into the brick walk-up next door, face an inside wall on the ground floor and press G. Two blows open a hole you can walk through, and people route through it.
- **Manhattan.** In `scenes/nyc.tscn`, walk around the Flatiron at Broadway, Fifth Avenue and 23rd Street, or get in your car with E.

## Limits of this build

**The model is slow.** Every call goes to a 4-billion-parameter model on this machine.

- A typed intent the game does not know takes two to three model calls before the card shows. The card came up after 7.5 to 23 seconds, median 11 seconds, at load about 3 (measured in this build). Track M's evaluation measured a median of 7.1 seconds to pick a behavior (ROUTE) and 5.0 seconds to fill in its details (BIND).
- A letter adds about 5 to 6 seconds of writing after you press Enter.
- In conversation, the first word takes 13 to 14 seconds and the full reply about 17 seconds.
- Known phrasings ("tell X that Y is Z", "buy X from Y", "leave X a note") skip the model and run at once.

**Many intents become a plain action.** The game knows three real plans: deliver a note, spread a claim, and buy something. Everything else becomes a tagged deed, such as perform, craft, give or hurt. The world reacts to the deed's tone ("kind", "rude", "romantic") but nothing new is built, bought or moved. The tone comes from the model and is sometimes wrong. In our runs "sing a song for Jonah" and "leave Jonah a note" both read as threatening.

**No new multi-step plans.** The local model cannot compose a new plan out of steps. In the design evaluation it got 8 of 20 right. The game therefore never asks it to. A stronger model (the Claude API) could compose new plans that the local model then reuses. That waits on your decision about using the API.

**Known gaps.**

- Apartment buildings show no door. A letter "under her door" lies on the sidewalk at the building's front. From the default camera angle the building is cut away and the letter seems to lie on empty ground. Press Z twice to look at the front.
- When several people speak at once their speech bubbles overlap and can be hard to read.
- Typing `buy a notebook from Marta` while you already carry a notebook can be read as the one in your pocket, and it then becomes a plain action (inferred from one live run; it works when you carry none).
- Learned phrasings are forgotten when you load a save (track K request M4).
- Plans show where they go only on the card. Nothing marks the spot in the world.
- Second-hand rumors fade after about two people.
- The scenarios above were tested in the default neighborhood only. Manhattan starts and runs without errors, but typed intents there are untested.
