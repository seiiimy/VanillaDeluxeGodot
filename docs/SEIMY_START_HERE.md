# Seimy: start here

The handoff for Vanilla Deluxe. State: version 1.0.992, 31 December 2026. This page replaces every older handoff. You can work on every part of the project.

## Where things are
| What | Where |
|---|---|
| Newest code | branch `core-source-port`. `main` is the same after every release |
| Downloads | [newest release](https://github.com/seiiimy/VanillaDeluxeGodot/releases/latest) |
| Website | https://vanilla-deluxe-look.pages.dev (Hero publishes it, its files are not in this repo) |
| Old branches | `avances-limpio`, `avances-2026-12-07`: do not start new work there |

## Set up once
1. `git clone -b core-source-port https://github.com/seiiimy/VanillaDeluxeGodot`
2. Install Python 3.12, then `py -3.12 -m pip install ninja numpy`
3. `winget install LLVM.LLVM` (version 23 or newer)
4. Visual Studio Build Tools with "Desktop development with C++"
5. Your own `.nds` file (USA)

For looks, menus and models, Godot 4.8 and the `scripts/` folder are enough. The C++ tools build the game itself.

## Which file for which change
| You want to change | Look here |
|---|---|
| Deluxe scenery, shapes, Peach's castle | `scripts/core/hd/world/hd_shapes.gd`, `hd_background.gd` |
| One art style | `scripts/core/hd/world/themes/style_NAME.json` for colours and light. Miniature, Clay, Papercraft, Storybook, Wool and Anime Sky also have `scripts/core/hd/world/style_LETTER_name.gd` |
| Look of a surface | `scripts/core/hd/world/shaders/` |
| The six styles | `scripts/ui/data/ui_styles.gd`, how the menus are drawn: `scripts/port/menu/menu_skin_ds.gd` and `menu_skin_wiiu.gd` |
| Wii U scenery | `scripts/core/hd/wii/wiiu_ground.gd`, `wiiu_distance.gd` |
| Other versions of the DS game | `scripts/ui/data/rom_versions.gd` |
| Characters from the Wii U files | `scripts/core/hd/wii/`. `table.gd` says which model and animation is used for what |
| How the power-ups move on screen | `scripts/core/hd/wii/carry_pose.gd` |
| What the power-ups do | `core/deluxe/deluxe_powers.cpp`, explained in `docs/DELUXE_MODE.md` |
| Original power-up sounds | `scripts/core/hd/wii/suit_sounds.gd` makes them from the player's own files, `scripts/core/suit_voice.gd` plays them |
| Classic picture | `scripts/core/classic/` |
| Menus and texts | `scripts/port/menu/`, `scripts/ui/`, texts in `scripts/ui/ui_text.gd`, Chinese in `scripts/ui/ui_text_zh.gd` (every new text needs both) |
| DS pictures over the 3D styles (goal text, Mega bar) | `scripts/ui/play/hud_over.gd` |
| Pictures of the new items in the DS look | `core/deluxe/deluxe_pictures.cpp` |
| RetroAchievements | `scripts/core/cheevos.gd` and `scripts/ui/screens/cheevo_screen.gd`, in the game `core/achievements/` (rules and messages: `achievements.h`, memory: `ds_map.h`). After changing a class or a variable of the game: `tools/achievements/make_layouts.py` |
| Flag and pipes in co-op | `core/coop/coop_goal.cpp` |
| Online | `scripts/net/`, `core/net/`, `docs/ONLINE.md` |
| Low delay and DLSS | `scripts/core/gfx/`, `core/ext/nv/` |

`core/game/` is the original game. Leave it alone unless you fix a difference to the DS.

## Making an update
1. New branch: `git checkout -b my-fix core-source-port`
2. Make one small change.
3. Look at it in the game: 1-1, one cave, one castle and a second art style. `SCRIPT ERROR` or `SHADER ERROR` in the Godot output means something is broken, even when the picture looks almost right.
4. Raise the number in `tools/package/VERSION`.
5. Build and test. Put your new number where `VERSION` stands:
   ```
   py -3.12 tools/package/package.py --rom "your game.nds"
   py -3.12 tools/package/try_out.py "core/build/package/out/VanillaDeluxe-VERSION.zip" --rom "your game.nds" --work C:\vdtest --headless
   ```
   The last line must be `OK`. `--headless` runs the tests that need no picture. Hero runs the ones with pictures.
6. Open a pull request into `core-source-port`.

## Release
The public downloads have DLSS in them, so they are built like this:
```
py -3.12 core/ext/nv/fetch.py --accept-nvidia-licence
py -3.12 tools/package/package.py --rom "your game.nds" --dlss core/build/third_party
py -3.12 tools/package/package.py --rom "your game.nds" --dlss core/build/third_party --dlss5 --keep-core --name VanillaDeluxe-VERSION-DLSS5
```
The first line accepts NVIDIA's licence, and it needs 7-Zip.

Hero has the big test set and an RTX 5070. Ask him before a public release: he runs the tests, uploads both zips, moves `main` and changes the download button on the website.

## Rules
- Never commit a ROM, Wii U files, or anything taken out of them.
- Online, both players need the same version.
- Credit is always "Seimy and Hero88go".

## What the last versions brought
- **1.0.992:** see the [release notes](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.992).
- **1.0.991:** see the [release notes](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.991).
- **1.0.99:** see the [release notes](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.99).
- **1.0.98:** see the [release notes](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.98).
- **1.0.97:** see the [release notes](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.97).
- **1.0.96:** see the [release notes](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.96).
- **1.0.95:** see the [release notes](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.95).
- **1.0.94:** see the [release notes](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.94).
- **1.0.93:** see the [release notes](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.93).
- **1.0.92:** see the [release notes](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.92).
- **1.0.91:** see the [release notes](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.91).
- **1.0.9:** see the [release notes](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.9).
- **1.0.8:** see the [release notes](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.8).
- **1.0.7:** see the [release notes](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.7).
- **1.0.6:** see the [release notes](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.6).
- **1.0.5:** the style Original Widescreen (scripts/ui/play/hud_ds.gd, scripts/port/menu/menu_ds_parts.gd), a page of styles with real pictures (style_preview.gd, style_picture.gd), menu pictures made of the graphics of each style, and a world map of its own for the Wii U style. The Wii U style also has the display of the Wii U game (scripts/ui/play/hud_wiiu.gd) and the right ground tiles (scripts/core/hd/wii/wiiu_ground.gd). The adventure for up to 4 players, on one PC and online (docs/COOP.md). A message that explains Windows error 4551. RecompLauncher can install, set up and start the game (pull request 14). `recomplauncher.json` tells it how: keep its settings in step with the options.
- **1.0.4:** four styles (Original as the first choice, Original + New UI, Wii U, Deluxe), the Chinese version (iQue), a crash with ray tracing fixed, knocked Goombas, shorter options, easier invitations, portable data, and pull requests 15 and 17 to 22.
- **1.0.3:** against false virus alarms. All of our DLLs show name, author and version, and `nsmb_vk_layer.dll` went from 120 KB to 11 KB (pull requests 11 and 12).
- **1.0.2:** the Super Acorn moves like in the Wii U game, original sounds for the three extra power-ups, castle roof closed. Players choose their Wii U files once more to get the sounds.
- **1.0.1:** full styles in 1-1, calmer backgrounds, sky when flying high, lighter faces and hair.

Tested for 1.0.5: both downloads with the package tests, online between two copies on one PC, and on an RTX 5070 low delay, all DLSS modes, DLSS 5, window sizes, full screen and F8.

## Open
**Virus alarms**
- A player's Windows Defender deleted `nsmb_core.exe` ("severe trojan"). Defender's normal scan finds nothing in it, so this is its guess for files it does not know. 1.0.4 looks less odd to it (`core/ext/tidy.py`). What helps most: send the file to Microsoft as a developer, https://www.microsoft.com/wdsi/filesubmission. A certificate would help for good.
- Check both 1.0.4 zips and the four `nsmb_` DLLs on VirusTotal. `nsmb_ngx.windows.x86_64.dll` is the important one.
- Send the reports to Cynet and DeepInstinct. Seimy has the text.

**Players asked for**
- Versions for Linux and Steam Deck, Mac and phones

Issues 2 to 7 are from before the port was finished. Check them against 1.0.4 and close what is done.

**Not tested by a person yet**
- The whole game from start to finish
- Online between two real homes (`docs/FIRST_ONLINE_TEST.md`)
- Real controllers, only simulated ones

**Known**
- Deluxe can be slow without a graphics card of its own. Classic is the safe choice there.
- The first start of DLSS can take a minute or more on a busy PC.
- The pump in 2-6 has not been compared with the DS yet.

## Text for your AI helper
> Read `docs/SEIMY_START_HERE.md`, `docs/BUILDING.md`, `docs/CORE_INTERFACE.md` and `docs/DELUXE_MODE.md`. Work in a new branch from `core-source-port`. Make one small change at a time and check the Godot output for SCRIPT ERROR and SHADER ERROR. Do not change `core/game/`. Never commit a ROM, Wii U files or anything taken out of them. Open a pull request, and do not publish a release without asking.
