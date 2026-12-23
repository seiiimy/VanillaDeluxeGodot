# Status

_Updated 2026-12-22, 19:55 (US Arizona)_

The code is on branch `core-source-port`, draft pull request 8.

| Part | State |
|---|---|
| Decompilation checked against measured values | Done |
| Whole game compiles and links for PC | **Done.** One 5 MB program, 32-bit |
| Game starts and shows the title | **Done.** Title, file select and the whole opening run. It stops when the opening ends, being fixed now |
| 2D graphics | **Done.** Identical to 19 recorded frames of the original, both screens |
| 3D graphics | **Done.** Identical to the same 19 frames |
| Sound | **Done.** Identical to the original sound driver for all 52 songs and 450 effects |
| Recordings of the original | 1-1 done (8 runs). Rest of World 1 and sound in progress |
| Godot 4.8, controllers, unlocked frame rate | In progress |
| Menus, options, one-screen HUD, Vanilla / Deluxe choice | In progress |
| Widescreen | Started |
| 1-1 matches the original frame by frame | Next |
| World 1 | Not started |
| Worlds 2 to 8 | Not started |
| Co-op, Deluxe power-ups | After the original game works |

"Done" means tested on its own. Nothing has been played yet.

## Known about the older tests
- `tools/regresion.sh` compares animation names with the port's own earlier output. It does not check physics.
- `tools/finales.sh` moves Mario next to the goal and triggers the boss hits. It checks that endings work, not that a level can be played through.
