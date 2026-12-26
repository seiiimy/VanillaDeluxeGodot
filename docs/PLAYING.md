# Vanilla Deluxe: how to play

By Seimy and Hero88go.

New Super Mario Bros. DS as a PC program. You need Windows 10 or 11 (64-bit) and **your own ROM of the USA version, or of the Chinese one (iQue)** (`.nds`, a zip with it is fine). No game files are included. This is a free fan project. It will never be sold.

## Start
1. Unzip the whole folder anywhere, for example to your games folder. Do not start the game from inside the zip.
2. Start `Vanilla Deluxe.exe`. Nothing is installed.
3. Drop your ROM on the window or choose it. Or put it beside the program before you start. This is only needed once.

Windows may say "Windows protected your PC", because this program is not signed. Click "More info", then "Run anyway".

Keep `nsmb_core.exe` and `nsmb_core.windows.x86_64.dll` in the same folder. The game does not start without them.

## Five styles
The game asks once how it should look. **F8** goes to the next style at any time, and Options, Video, **Style** shows them all.

| Style | What it is |
|---|---|
| Original | The DS game: its own menus, both screens, the exact pixels. The level is wide and the lower screen lies under it. The first choice |
| Original Widescreen | The same game on one wide screen, with its own menus, coins, time and items. On the map, the Touch button opens the list of the worlds |
| Original + New UI | The DS picture, wide and on one screen, redrawn in high resolution (Options, Video, Classic Look), with the menus of the PC version |
| Wii U | Scenery, characters, world maps, display and menus out of your own New Super Mario Bros. U |
| Deluxe | The game in 3D, with 13 looks to choose from and to mix, and the menus of the PC version |

In Original and Original Widescreen, Esc (or Select on a controller) opens the menu of the PC version. Each style remembers what you change in it.

**Exactly like on a DS, 4:3?** In the style Original: Options, Video, set **Screens** to *Large and Small* and **Classic Picture** to *DS (4:3)*.

**Language:** the menus are in English and Simplified Chinese. The game takes the language of Windows. Options, Game, **Language** changes it.

The option pages show what most players look for. **More Options** at the end shows the rest: DLSS, ray tracing, screen settings and so on.

## The Chinese version (iQue)
Choose its `.nds` file like the USA one. The game then shows its texts and pictures. We could only test it with files we made ourselves to be like it, not with a real one: if something is wrong, press F1 and tell us. Versions 1.0.4 and 1.0.5 could stop at the start with some of these files ("HaltWithRegisters"). 1.0.6 repairs that by itself. If it asks for your file, choose it once more. Online, both players need the same version of the DS game.

## Portable data

To keep settings, saves, ROM copies and caches beside the program, create an empty file named `portable.txt` in the same folder as `Vanilla Deluxe.exe` and `nsmb_core.windows.x86_64.dll`. The game then uses `data/VanillaDeluxe` in that folder. Existing files in AppData are left where they are. When launched by RecompLauncher, the launcher's own data folder takes precedence.

## Better models from your own Wii U game (optional)
With your own dump of New Super Mario Bros. U, Deluxe graphics use its characters and objects, and the style **Wii U** also takes its scenery and menus. Without it, Deluxe uses the DS ones.

1. On the first start, or later in Options, Game, choose the folder or the zip of the dump. Any folder of it is fine, also the one above it. No need to unzip.
2. That is all. The game remembers the place, so leave the files there.

The three extra power-ups also get their original sounds. The dump needs its `CAFE` folder for that. If you chose your files in an older version, choose them once more (the game asks you): the world maps and the display of the style Wii U are made from them. This takes about a minute and about 300 MB on your disk.

It has to be an extracted dump (folders named `code`, `content`, `meta`). Encrypted `.wux`, `.wud` and `.app` files cannot be read. Online, each player sees their own look: it does not matter if only one of you has the files.

## NVIDIA DLSS and DLSS 5 (optional)
There are two downloads. They hold the same game and play together online.

- The zip **without** `DLSS5` in its name is for everybody. On an NVIDIA RTX card you can turn on DLSS in Options, Video.
- The zip **with** `DLSS5` in its name also has NVIDIA's own DLSS 5 library. It is a bigger download. DLSS 5 is off until you turn it on.

Without an RTX card, take the first one. Everything else works the same.

## Vanilla and Deluxe
**Vanilla** is the original game. **Deluxe** is the same game with three more power-ups: the Ice Flower (freezes enemies), the Propeller Mushroom (press jump again in the air) and the Super Acorn (hold jump to glide, press run in the air for one push up). Each has its own files.

In Deluxe, some blocks that hold a Fire Flower in Vanilla hold one of the three others. You can see which one it is: a blue flower, an orange mushroom with a propeller, or an acorn.

## Two, three and four players
- **The adventure on one PC:** choose a file, then **2 Players**, **3 Players** or **4 Players** on the page Choose a Player. Everybody needs a controller, and the keyboard counts as one. The page shows who has which one. You can plug in more at any time, also in a level.

  | Player | Figure |
  |---|---|
  | 1 | Mario |
  | 2 | Luigi |
  | 3 | Mario in yellow |
  | 4 | Luigi in light blue |

  All play in one picture and share lives and coins, and everybody has a stored item of his own. Somebody else shall have another controller? Options, Controls, Players.
- **The flag:** when one of you takes it, the others have a moment to reach it, too. **Pipes:** when one goes into a pipe, the others can come after. Whoever does not is taken along.
- **A camera each, for two on one PC:** on the page Choose a Player, take 2 Players and press Up or Down (or click **One Camera**). Both then have both screens of a DS for themselves and can walk apart.
- **Mario vs. Luigi and minigames on one PC:** Select a Game, **Play Together**, then **Mario Vs. Luigi** or **Minigames**.
- **Online:** Select a Game, **Play Together**, **Online**. Choose the game there: co-op for 2 to 4 (and the file you want to go on with), Mario vs. Luigi or minigames for up to four players. Then:
  1. One of you takes **Invite a Friend**. The invitation is copied: paste it into your chat.
  2. The other one copies that text and takes **Paste an Invitation**, or presses Ctrl + V on any page of the menu.
  3. The other one's game copies an **answer**. Paste it into the chat. The first one copies it, and you are connected.
  4. Both press **Ready**, and the one who made the room starts.

  For three or four: as soon as the first friend is there, press **Copy** again for the next one. Everybody needs an invitation of his own. Several can also sit at one PC: left and right in the room change **Players on This PC**, up to three. When somebody leaves, the game ends for all, with what was saved last.

  Both need the same version of the program. Windows may ask about the firewall: allow Vanilla Deluxe. If you cannot connect, the game says what helps. In co-op the progress is kept on the PC of the one who made the room.
- **Pick up and throw your friend:** stand beside each other, press and hold run. Let go to throw. Hold Down while letting go to put your friend down gently. The one who is held gets free with jump.

## Keys
| Key | Does |
|---|---|
| Arrow keys or W A S D | Move, duck, look up |
| Space or Z | B: jump |
| Shift or X | Y: run, throw fireballs |
| C / V | A / X |
| Comma / period | L / R |
| Enter / Backspace | Start / Select |
| Esc | Menu over the game: options, back to the title, quit |
| Q | Use the stored item |
| Tab | Show the other DS screen |
| F8 | The next style: Original, Original Widescreen, Original + New UI, Wii U, Deluxe |
| F1 | Report a bug: type what happened, press Enter |
| F11 or Alt + Enter | Full screen and back |
| Mouse | The stylus |

Xbox, PlayStation, Switch Pro and other controllers work when you plug them in. A GameCube adapter works too, when it has the WinUSB driver (the one Dolphin uses).

On a controller, Select (Back, View, Minus) opens the menu over the game.

## Saving
The game saves by itself when the original game saves. Your files are here, paste this into the Explorer's address bar:

`%APPDATA%\VanillaDeluxe`

A new version of the game uses the same folder, so your progress stays. Delete the folder to start from zero.

[RecompLauncher](https://recomplauncher.com) can install the game, set it up with your files, start it and keep it up to date. Then everything is in the game's own folder instead: `recompdata\VanillaDeluxe`. Your files from before stay in the folder above, copy them over if you want to go on with them.

## Good to know
- Programs played it from the first screen to the credits and compared every level with the DS. Nobody has played it from start to finish by hand yet.
- Online was tested between two copies on one PC with made-up delay and loss, not between two homes yet.
- The game starts in the style Original, F8 goes to the others. Deluxe: on a PC without a graphics card of its own it can still be slow.
- Controllers were tested with simulated devices only.
- The first use of Deluxe graphics takes longer, because the graphics driver prepares everything once.

## When something goes wrong
In the folder above, open `reports`:

| File | What it is |
|---|---|
| `crash-....txt` | Written after a crash. Please send this one |
| `log.txt` | The last session. Useful for all other problems |

Both list the version, Windows, the processor and the graphics card. They hold no names and no folders. Please also write what you did just before, and the version (in the title of the window).

**"Windows blocked the game" (Windows error 4551).** Smart App Control in Windows 11 does not know `nsmb_core.exe` yet. First try: right-click the downloaded zip, **Properties**, tick **Unblock**, **OK**, and unpack it again into a new folder. If that does not help, the only way is to turn it off: **Windows Security > App & browser control > Smart App Control settings > Off**. This counts for all programs. An up to date Windows 11 can turn it on again in the same place, an older one only with a reset of Windows.

**`nsmb_core.exe` is missing.** A virus scanner has probably removed it. **Windows Security > Virus & threat protection > Protection history** shows it: choose **Restore** or **Allow**, then unpack the downloaded zip again.

If the game closes at once, or the picture is wrong: update the graphics driver first. If that does not help, make a shortcut to `Vanilla Deluxe.exe` and add ` --rendering-driver opengl3` at the end of its target. This uses the older OpenGL renderer.
