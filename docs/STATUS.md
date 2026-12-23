# Status

_Updated 2026-12-23, 02:12 (US Arizona)_

The code is on branch `core-source-port`, draft pull request 8. Newest pictures and all style choices: https://vanilla-deluxe-look.pages.dev/new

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
| World 1 | All recorded runs of 1-1 to 1-5, 1-A, tower and castle match with no differences. That covers 11 of the 21 areas; the other ten are being recorded. Beating the bosses is not compared yet |
| Worlds 2 to 8 | **World 2:** all 23 areas match the original with no differences. The castle boss fight matches to the end. Reaching the goals, secret exits and the tower boss is not compared yet. All 185 areas of the game ran without a crash in one test pattern. Worlds 3 to 8 are not compared yet |
| Inside Godot 4.8 | **Runs.** The core is its own small process beside the 64-bit display. 1-1 can be reached from the new menus |
| Controllers | Written, not tested with real ones yet |
| Unlocked frame rate and fast response | Works in tests: run-ahead shows a jump about 4.5 ms after the press inside the game (screen and driver not included), with the same physics as the original |
| Menus, options, one-screen HUD, Vanilla / Deluxe choice | **First version in.** Seimy's Wii-style layout, sharp at any size. Online screens, Star Coins and the stored item in the HUD are next |
| Widescreen | In progress |
| Classic graphics | Exact DS look done, good upscaling in progress |
| Deluxe graphics (full 3D remake) | 1-1, underground, underwater, tower and castle of World 1 exist. Ten styles, Golden evening is the default, all stay as options. 1-3, the cloud room and bonus rooms are not done. Characters are the DS models |
| Online play, peer to peer with rollback | Started |
| Co-op, Deluxe power-ups | Mario vs. Luigi and co-op started. Deluxe power-ups later |

The comparisons use a DS emulator (melonDS) as the original. Nobody has played it by hand yet.

## Known about the older tests
- `tools/regresion.sh` compares animation names with the port's own earlier output. It does not check physics.
- `tools/finales.sh` moves Mario next to the goal and triggers the boss hits. It checks that endings work, not that a level can be played through.
