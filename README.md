# Vanilla Deluxe

By **Seimy** and **Hero88go**.

<a href="https://recomplauncher.com/game/vanilladeluxegodot"><picture><source media="(prefers-color-scheme: dark)" srcset="https://recomplauncher.com/assets/press/launcher/badge-light.svg"><img alt="Get it on RecompLauncher" src="https://recomplauncher.com/assets/press/launcher/badge-dark.svg" height="48"></picture></a>

A native PC version of **New Super Mario Bros. DS**, with an **unlocked frame rate**, **rollback online play** and an
optional **3D look in 13 styles**. All 8 worlds, alone or with up to three friends.

![World 4 in Deluxe graphics](docs/screenshots/hero.jpg)

**It is a source port, not an emulator.** The game is compiled for PC from C++ source code: the matching
[decompilation](https://github.com/tylzars/nsmbds) of the DS game by Tyler Zars, used with permission. No DS machine code is run,
emulated or translated. (The folder `tools/emu` is only a test tool: with it we compare the port with the original on our own PCs.) Our own code stands in for the console around it: 2D and 3D graphics, sound, files, saves and controllers.
So the physics, the enemies and the levels are the real ones, because it is the real code.

The game logic runs at the DS's 60 steps per second, the picture at any rate your screen can show.

Nothing from the game is included. You bring your own copy. **Free forever.**

## Play in 4 steps
You need Windows 10 or 11 (64-bit) and **your own game file** (`.nds`, USA version or the Chinese one, iQue).

1. **[Download the newest version](https://github.com/seiiimy/VanillaDeluxeGodot/releases/latest)**: under *Assets*, take the zip **without** `DLSS5` in its name.
2. Right-click the zip, choose **Extract All**, then **Extract**.
3. Open the new folder and double-click **Vanilla Deluxe**. If Windows shows a blue warning, click **More info**, then **Run anyway**.
4. Drag your `.nds` file onto the window. You only do this once.

### Graphics card
You do not need a big one. Video memory the game used in World 1-1 at 1080p, measured on an RTX 5070:

| Graphics | Video memory |
|---|---|
| Classic | about 0.1 GB |
| Deluxe, Low | about 0.25 GB |
| Deluxe, Ultra | about 0.6 GB |

Windows and the driver need some on top. Ray tracing and DLSS are optional extras and off by default.

**Runs slowly?** In **Options, Video**, set Deluxe Quality to Low, lower Render Resolution and turn Ray Tracing off. Or choose the style Original, which needs the least.

| Key | Does |
|---|---|
| Arrow keys or W A S D | Move |
| Space or Z | Jump |
| Shift or X | Run, throw fireballs |
| Esc | Menu: options, back to the title, quit |
| F5 / F7 | Save state: keep / load |
| F8 | The next style |
| F1 | Report a bug |

Or plug in a controller. Everything else is in the **[full guide](docs/PLAYING.md)**.

## Features

### Smooth and quick
- **Unlocked frame rate:** your monitor's rate, a limit of your choice, or no limit. The physics stay exactly those of the DS.
- **Run-ahead:** the game works out the next real step before it is shown, so the extra frames add no delay. At 240 fps a jump is ready to be
  drawn about 4 ms after the press. With the timing of the DS it is about 30 ms. How it was measured: [docs/LATENCY.md](docs/LATENCY.md).
- NVIDIA Reflex, DLSS and ray traced light on cards that have them. All optional.

### Online with rollback
- **No input delay for your own character**, at any distance. Your press counts for the next step, as offline.
- **Rollback:** your PC does not wait for your friend's buttons. It assumes they stay as they are, and when something else arrives, it goes
  back to that step and plays it again with the right buttons, before the next picture.
- **Subframe rollback (early inputs):** the game runs 60 steps a second, about 17 ms each. Usual rollback sends buttons once per step and
  corrects at the next one. Here controllers are read about 1000 times a second, a press is sent the moment it happens, and your friend's PC
  corrects as soon as it arrives, in the middle of a step. In a test at 160 ms ping, the other player's press was right on the screen after
  89 ms instead of 101 ms, with about half as many visible corrections.
- **Quick Play:** one press, and you float into the level of somebody who is playing right now. Or let others come into yours: friends, anyone, or a rival who plays against you. You decide, and as it comes nobody can.
- **Nobody ends the game for the others:** whoever leaves, the rest plays on, and a free place can be taken in the middle of a level. A lost connection comes back by itself.
- **PC to PC:** no server and no account. You tell your friends a code of six letters and digits, and you are connected.
- Both games compare themselves at every step, and repair a difference instead of ending the match.
- Co-op through all worlds for 2 to 4 players, Mario vs. Luigi, and minigames for up to four, online or on one PC. Two PCs with two players each work, too.

How it works, with all numbers: [docs/ONLINE.md](docs/ONLINE.md) and [docs/QUICKPLAY.md](docs/QUICKPLAY.md).

### Two ways to play, two ways to look
- **Vanilla** is the original game. **Deluxe** adds the Ice Flower, the Propeller Mushroom, the Super Acorn and a spin on R.
- **Classic graphics** show the exact DS picture, on two screens like on the DS or wide on one. Wide only adds what lies to the left and right. **Deluxe graphics** draw the same game in 3D.
- One screen instead of two, with everything of the second DS screen in reach.
- With your own Wii U files of New Super Mario Bros. U, Deluxe graphics use its character models.
- In co-op you can pick each other up and throw. When one takes the flag, the others can still reach it, and in a pipe there is a moment to come after.
- Two on one PC can have **a camera each**, side by side.
- **Cheats**, if you want them: infinite lives, no damage, no time limit, and jumps that also count a moment early. All off at first.
- **Saves from an emulator** can be imported: `.sav`, `.dsv`, `.srm` and `.duc`.
- **Updates by itself:** the main menu says when a new version is out, one press puts it in. Saves and options stay.
- The menus are in **English, Spanish and Simplified Chinese**.

### Controllers
Xbox, PlayStation, Switch Pro and GameCube adapters. Every button can be changed, for every player.

## Six styles
The game asks once how it should look. F8 changes it at any time.

| | |
|---|---|
| ![Original](docs/screenshots/style-original.jpg) | ![Original Widescreen](docs/screenshots/style-wide.jpg) |
| **Original:** the DS game with its own menus, both screens and the exact pixels. The level is wide, and the lower screen lies under it. The first choice | **Original Widescreen:** the same game on one wide screen, with its own menus, coins, time and items |
| ![A level in Original Widescreen](docs/screenshots/style-wide-level.jpg) | ![Original with new menus](docs/screenshots/style-newui.jpg) |
| A level in Original Widescreen. Everything on it is drawn with the pictures of the DS game | **Original + New UI:** the DS picture, wide and on one screen, redrawn in high resolution, with new menus |

**Like on a real DS, 4:3 and without the wide view?** In Options, Video, set **Screens** to *Large and Small* and **Classic Picture** to *DS (4:3)*.

**Hybrid**, made by Kendoismebutmaybenot, keeps the DS scenery and Original + New UI presentation, while using available character, enemy and power-up models and interactive block faces from your imported Wii U files in courses. The life and player portraits, coin and timer icons and HUD lettering also use the Wii U display assets when available, with compact reserve-item rings below the course name and the normal bound-button hints. Missing replacements keep their normal look.

**Deluxe** draws the same game in 3D. **Wii U** takes scenery, characters and menus out of your own files of New Super Mario Bros. U.

## Deluxe has 13 looks, and you can mix them
Every look changes the whole scenery. All of them are in the game: **Options, Video, Deluxe Style**. Deluxe starts with **Clean**.

| | | |
|---|---|---|
| ![Golden Evening](docs/screenshots/golden.jpg) | ![Natural](docs/screenshots/natural.jpg) | ![Morning Mist](docs/screenshots/mist.jpg) |
| Golden Evening | Natural | Morning Mist |
| ![Storybook](docs/screenshots/storybook.jpg) | ![Knitted Wool](docs/screenshots/wool.jpg) | ![Anime Sky](docs/screenshots/anime.jpg) |
| Storybook | Knitted Wool | Anime Sky |
| ![Clay](docs/screenshots/clay.jpg) | ![Papercraft](docs/screenshots/paper.jpg) | ![Miniature](docs/screenshots/miniature.jpg) |
| Clay | Papercraft | Miniature |
| ![Lush Forest](docs/screenshots/forest.jpg) | ![Meadow](docs/screenshots/meadow.jpg) | ![Vivid](docs/screenshots/vivid.jpg) |
| Lush Forest | Meadow | Vivid |
| ![Clean](docs/screenshots/clean.jpg) |  |  |
| Clean |  |  |

**Mix your own:** take the ground from one style, the plants from another, the sky from a third. Styles that are built in their own way, like
Knitted Wool or Papercraft, only work as a whole.

![Mixing styles in the Deluxe Look menu](docs/screenshots/menu-mix.jpg)

## Screenshots

| | |
|---|---|
| ![World map](docs/screenshots/map.jpg) | ![World 8 castle](docs/screenshots/castle.jpg) |
| World map | World 8 castle |
| ![World 3](docs/screenshots/water.jpg) | ![World 3 tower](docs/screenshots/tower.jpg) |
| World 3 | World 3 tower |
| ![World 7](docs/screenshots/mushrooms.jpg) | ![Map of World 5](docs/screenshots/snowmap.jpg) |
| World 7 | Map of World 5 |

### Co-op

| | |
|---|---|
| ![Four players in Deluxe](docs/screenshots/coop-four.jpg) | ![Two players with a camera each](docs/screenshots/coop-cameras.jpg) |
| Four players in Deluxe | Two players on one PC, a camera each |

### Menus

| | |
|---|---|
| ![Title screen](docs/screenshots/menu-title.jpg) | ![Main menu](docs/screenshots/menu-game.jpg) |
| Title screen | Main menu |
| ![Files, for Vanilla and for Deluxe](docs/screenshots/menu-files.jpg) | ![Play Together: online or on one PC](docs/screenshots/menu-together.jpg) |
| Files, for Vanilla and for Deluxe | Play Together: online or on one PC |
| ![One to four players](docs/screenshots/menu-player.jpg) | ![Video options](docs/screenshots/menu-video.jpg) |
| One to four players | Video options |
| ![Every button can be changed](docs/screenshots/menu-controls.jpg) | ![The menu over the game](docs/screenshots/menu-pause.jpg) |
| Every button can be changed | The menu over the game |

## Play online with a friend
1. Both choose **Select a Game**, **Play Together**, **Online**.
2. One takes **Create a Room** and gets a code of six letters and digits, for example K7QX9M. Send it, or just say it.
3. The others take **Join a Room** and type it. The game joins by itself.
4. Everybody presses **Ready**, and the one who made the room starts.

The code finds your friend through the public address book of file sharing programs, as an encrypted note. The game itself runs from PC to PC.
Where a network blocks that, take **Long Invitation** in place of Room Code. More in the [full guide](docs/PLAYING.md).

## How exact is it?
All 80 levels were played from start to goal by test programs and compared with the DS, turn by turn. Classic graphics and sound were compared
with the DS, too. Not tried yet: a match between two real homes, and real controllers of every kind. The full list, also of what is
open: [docs/STATUS.md](docs/STATUS.md).

> **No game files are included.** You need your own legally obtained copy of the game. The ROM is read when you play, and nothing extracted
> from it is stored here, apart from the screenshots on this page. This is an unofficial fan project, not affiliated with or endorsed by Nintendo.

## Build it yourself
The game program is in `core/` ([core/README.md](core/README.md)), the menus and graphics are in `scripts/`, the downloads are made by
`tools/package/package.py`. The plan and its history: [docs/PLAN.md](docs/PLAN.md).

The first version of this project, a remake of World 1-1 by Seimy with its own physics, is still in `scripts/port/`.

## Layout
- `core/`: the game itself, the original code built for PC, with co-op and online.
- `scripts/`: menus, graphics and sound around it. `scripts/port/` is the first version (World 1-1).
- `tools/`: ROM reader, mod asset importer, FSB5 Vorbis decoder and a small .NET IL dumper.
- `docs/`: how to play, status, co-op, online, plan. Start here.

## Credits
- **[tylzars/nsmbds](https://github.com/tylzars/nsmbds)** by Tyler Zars: the decompilation of New Super Mario Bros. DS that this port is built on. Used with permission.
- **[Godot](https://godotengine.org)** 4.8 shows the picture and the menus.
- GGPO and Slippi showed how good rollback online play can be. The online code here is our own.

## License
Our own code is released under the MIT License (see `LICENSE`). The decompiled game source in `core/game/` is **not** under that license: it is used
with permission from its author. The game's assets belong to their respective owners.
