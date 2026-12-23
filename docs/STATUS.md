# Status

_Updated 2026-12-22, 20:23 (US Arizona)_

The code is on branch `core-source-port`, draft pull request 8.

| Part | State |
|---|---|
| Decompilation checked against measured values | Done |
| Whole game compiles and links for PC | **Done.** One 5 MB program, 32-bit |
| Game starts and shows the title | **Done.** Title, file select, opening, map and level 1-1 run |
| 1-1 matches the original frame by frame | **Done.** Eight recorded runs, 13,633 frames, no differences |
| 2D graphics | **Done.** Identical to 19 recorded frames, both screens |
| 3D graphics | **Done.** Identical to the same 19 frames |
| Sound | **Done on its own.** Identical to the original sound driver for all 52 songs and 450 effects. Not checked inside the full game yet |
| Recordings of the original | World 1 and sound done. Worlds 2 to 8 being recorded now |
| World 1 | **Done.** 1-2 to 1-5, 1-A, tower and castle also match with no differences: player, every object, score, camera. Each was compared for about 1,620 frames with one scripted run, so boss fights and other routes still need testing |
| Worlds 2 to 8 | In progress. Every area is being started and tested for crashes |
| Inside Godot 4.8 | Runs. Now moving to a 64-bit display with the core in its own small process |
| Controllers | Written, not tested with real ones yet |
| Unlocked frame rate and fast response | In progress |
| Menus, options, one-screen HUD, Vanilla / Deluxe choice | In progress, based on Seimy's Wii-style menu |
| Widescreen | In progress |
| Classic graphics | Exact DS look done, good upscaling in progress |
| Deluxe graphics (full 3D remake) | Started with 1-1 |
| Online play, peer to peer with rollback | Started |
| Co-op, Deluxe power-ups | Mario vs. Luigi and co-op started. Deluxe power-ups later |

The comparisons use a DS emulator (melonDS) as the original. Nobody has played it by hand yet.

## Known about the older tests
- `tools/regresion.sh` compares animation names with the port's own earlier output. It does not check physics.
- `tools/finales.sh` moves Mario next to the goal and triggers the boss hits. It checks that endings work, not that a level can be played through.
