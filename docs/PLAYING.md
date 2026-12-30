# Vanilla Deluxe: how to play

By Seimy and Hero88go.

New Super Mario Bros. DS as a PC program. You need Windows 10 or 11 (64-bit) and **your own ROM of the USA version, of the Chinese one (iQue) or of the Japanese one** (`.nds`, a zip with it is fine). No game files are included. This is a free fan project. It will never be sold.

## Start
1. Unzip the whole folder anywhere, for example to your games folder. Do not start the game from inside the zip.
2. Start `Vanilla Deluxe.exe`. Nothing is installed.
3. Drop your ROM on the window or choose it. Or put it beside the program before you start. This is only needed once.

Windows may say "Windows protected your PC", because this program is not signed. Click "More info", then "Run anyway".

Keep `nsmb_core.exe` and `nsmb_core.windows.x86_64.dll` in the same folder. The game does not start without them.

## Six styles
The game asks once how it should look. **F8** goes to the next style at any time, and Options, Video, **Style** shows them all.

**DS Textures** (Options, Video) is for the styles in 3D: what still has its picture from the DS keeps its sharp pixels, or is drawn smooth. Deluxe starts with sharp, Wii U with smooth.

| Style | What it is |
|---|---|
| Original | The DS game: its own menus, both screens, the exact pixels. The level is wide and the lower screen lies under it. The first choice |
| Original Widescreen | The same game on one wide screen, with its own menus, coins, time and items. On the map, the Touch button opens the list of the worlds |
| Original + New UI | The DS picture, wide and on one screen, redrawn in high resolution (Options, Video, Classic Look), with the menus of the PC version |
| Hybrid | Original + New UI with Wii U player, enemy and power-up models and interactive block faces in courses, when imported and available |
| Wii U | Scenery, characters, world maps, display and menus out of your own New Super Mario Bros. U |
| Deluxe | The game in 3D, with 13 looks to choose from and to mix, and the menus of the PC version |

Hybrid needs your own imported Wii U actor files. Life portraits, player indicators, coin and timer icons and the course/map HUD lettering use the Wii U display assets where present, while keeping the New UI layout, menus and other icons. Missing pictures and unsupported glyphs keep their normal New UI look. The Hybrid reserve items sit in compact rings below the course name, one per player, with the actual bound key or button at the lower-right. They are still clickable or usable with the normal item button. It changes the course picture only, not the game rules or saves; maps and menus retain the Original + New UI presentation. If a model is unavailable or the classic renderer cannot be used (including independent two-console pictures), the DS visuals remain.

In Original and Original Widescreen, Esc (or Select on a controller) opens the menu of the PC version. Each style remembers what you change in it.

**Exactly like on a DS, 4:3?** In the style Original: Options, Video, set **Screens** to *Large and Small* and **Classic Picture** to *DS (4:3)*.

**Language:** the menus are in English, Spanish and Simplified Chinese. The game takes the language of Windows. Options, Game, **Language** changes it.

**Alone as somebody else:** on the page after the file, choose Mario, Luigi, the Yellow Toad or the Blue Toad. On the map, Menu, **Change Character** takes another one.

**Worlds on the map:** Q shows all worlds. The three small stars of each one stand for: every course finished, every Star Coin, every path open.

The option pages show what most players look for. **More Options** at the end shows the rest: DLSS, ray tracing, screen settings and so on.

## The Japanese version

Taken since 1.0.95 in the same way as the Chinese one. We have no such game, so nobody has tried it with the real one yet: press F1 when something is wrong.

## The Chinese version (iQue)
Choose its `.nds` file like the USA one. The game then shows its texts and pictures. We could only test it with files we made ourselves to be like it, not with a real one: if something is wrong, press F1 and tell us. Versions 1.0.4 and 1.0.5 could stop at the start with some of these files ("HaltWithRegisters"). 1.0.6 repairs that by itself. If it asks for your file, choose it once more. Online, both players need the same version of the DS game.

## Portable data

To keep settings, saves, ROM copies and caches beside the program, create an empty file named `portable.txt` in the same folder as `Vanilla Deluxe.exe` and `nsmb_core.windows.x86_64.dll`. The game then uses `data/VanillaDeluxe` in that folder. Existing files in AppData are left where they are. When launched by RecompLauncher, the launcher's own data folder takes precedence.

## Better models from your own Wii U game (optional)
With your own dump of New Super Mario Bros. U, Deluxe graphics use its characters and objects, and the style **Wii U** also takes its scenery and menus. Without it, Deluxe uses the DS ones.

1. On the first start, or later in Options, Game, choose the folder or the zip of the dump. Any folder of it is fine, also the one above it. No need to unzip.
2. That is all. The game remembers the place, so leave the files there.

The three extra power-ups also get their original sounds. The dump needs its `CAFE` folder for that. If you chose your files in an older version, choose them once more (the game asks you): the world maps and the display of the style Wii U are made from them. This takes about a minute and about 300 MB on your disk.

It has to be an unpacked dump: a folder, or a zip of it, with the three folders `code`, `content` and `meta` in it. A dump made with Dumpling on the Wii U looks like that. Packed or encrypted files (`.wua`, `.wux`, `.wud`, `.app`) cannot be read. Online, each player sees their own look: it does not matter if only one of you has the files.

In Hybrid, tilt the right stick down and release to show or hide the course progress bar during a course. The game remembers this through the existing Shown in a Level setting; clicking the right stick still uses the stored item.

## Render Resolution and HDR
**Render Resolution** (Options, Video) is the size in which the 3D styles are drawn, from 40 to 200 % of your window. Below 100 % is faster, above it the edges are finer. Automatic finds what your PC can do. Hybrid uses this same choice for its imported 3D models, while its DS scenery and HUD retain their usual resolution.

**HDR** (Options, Video, More) makes the sun, lava and coins brighter than white in the Wii U and Deluxe styles. The game asks once when Windows runs your screen in HDR mode, and has to start again for it. It uses Direct3D 12, so ray tracing and DLSS are not there with it. We could not look at it on a real HDR screen yet.

## NVIDIA DLSS and DLSS 5 (optional)
There are two downloads. They hold the same game and play together online.

- The zip **without** `DLSS5` in its name is for everybody. On an NVIDIA RTX card you can turn on DLSS in Options, Video.
- The zip **with** `DLSS5` in its name also has NVIDIA's own DLSS 5 library. It is a bigger download. DLSS 5 is off until you turn it on.

Without an RTX card, take the first one. Everything else works the same.

## Vanilla and Deluxe
**Vanilla** is the original game. **Deluxe** is the same game with three more power-ups: the Ice Flower (freezes enemies), the Propeller Mushroom (press jump again in the air) and the Super Acorn (hold jump to glide, press run in the air for one push up). Each has its own files. You do not want them? Options, Game, New Power-Ups: Off.

In Deluxe, some blocks that hold a Fire Flower in Vanilla hold one of the three others. You can see which one it is: a blue flower, an orange mushroom with a propeller, or an acorn.

Deluxe also has a **spin** on R: on the ground it is a spin jump, in the air one quick turn that holds you up for a moment. L still moves the camera.

## Two, three and four players
- **The adventure on one PC:** choose a file, then **2 Players**, **3 Players** or **4 Players**, and then every player chooses a character: Mario, Luigi, the Yellow Toad or the Blue Toad. Everybody needs a controller, and the keyboard counts as one. The page shows who has which one. You can plug in more at any time, also in a level.

  | Player | Figure |
  |---|---|
  | 1 | Mario |
  | 2 | Luigi |
  | 3 | Yellow Toad |
  | 4 | Blue Toad |

  **Names:** Options, Game, **Your Name**. Online it stands in the room, in the messages and over your figure. **Names Over Players** switches that off.

  All play in one picture and share lives and coins, and everybody has a stored item of his own. Somebody else shall have another controller? Options, Controls, Players.
- **The flag:** when one of you takes it, the others have a moment to reach it, too. **Pipes:** when one goes into a pipe, the others can come after. Whoever does not is taken along.
- **A camera each, for two on one PC:** on the page with the number of players, take 2 Players and press Up or Down (or click **One Camera**). Both then have both screens of a DS for themselves and can walk apart.
- **Mario vs. Luigi and minigames on one PC:** Select a Game, **Play Together**, then **Mario Vs. Luigi** or **Minigames**.
- **Online:** Select a Game, **Play Together**, **Online**. Choose the game there: co-op for 2 to 4 (and the file you want to go on with), Mario vs. Luigi or minigames for up to four players. Then:
  1. One of you takes **Create a Room** and gets a code of six letters and digits, for example K7QX9M. Send it, or just say it.
  2. The others take **Join a Room** and type it. At the sixth one the game joins by itself. The same code works for all of them.
  3. Everybody presses **Ready**, and the one who made the room starts.

  The code is the key to an encrypted note that lies in the public address book of file sharing programs (Mainline DHT) while the room is open. There is no server of ours, and the game itself runs from PC to PC. Some networks at schools or at work block that: then choose **Long Invitation** in place of Room Code, for all of you. One takes **Invite a Friend** and sends the text, the other one copies it and takes **Paste an Invitation**, and sends back the answer that his game copies.

  Several can also sit at one PC: left and right in the room change **Players on This PC**, up to three. When somebody leaves, the game goes on for the others, see below.

  Both need the same version of the program. Windows may ask about the firewall: allow Vanilla Deluxe. If you cannot connect, the game says what helps. In co-op the progress is kept on the PC of the one who made the room.
- **When somebody leaves an online co-op game:** the others play on, also when it was the one who made the room. Then the one who joined first keeps the game, under the same code, but nothing is saved from there on: the file belongs to whoever made the room. A free place can be taken again at any time with the code. A lost connection comes back by itself, your place is kept for two minutes. After a crash the game asks **Join the game again?** at the next start. (With a camera for each player it is as before: the game ends when the one who made the room leaves.)
- **Pick up and throw your friend:** stand beside each other, press and hold run. Let go to throw. Hold Down while letting go to put your friend down gently. The one who is held gets free with jump.

## Quick Play: play with anybody
Select a Game, **Quick Play**. The game looks for somebody who is playing right now, and you float into that level in a bubble. Press jump to begin. If nobody is there, your own last file starts, and others can come to you while you play.

- **Who Can Join Me?** is in Options, Game, and in the menu over the game: **Nobody** (as it comes), **Friends** with the code shown there, or **Anyone**. You can change it at any time.
- Visitors fight, jump and collect coins with you. The flag, pipes, doors and Star Coins stay yours, and only what you do goes into your save.
- **Send Home** lets a visitor go, **Block** keeps him away.
- **Rivals:** with **Let Rivals In** somebody may come who plays against you. Jump on him three times and he is out. When you lose a life, he has won. That life is not taken from you.
- There is no server and no account. The PCs find each other in the public address book of file sharing programs and then talk directly. So people you meet can see your internet address (IP). There is no chat.
- Two PCs behind very strict routers cannot reach each other. Save states, cheats and achievements rest while your game is open.

How it works: [QUICKPLAY.md](QUICKPLAY.md).

## Cheats
Options, **Cheats**: Infinite Lives, No Damage (falling, lava and being crushed still count), No Time Limit, and Early Jump (jump also counts when you press it a moment before you land). They work at once, alone or together on one PC, never online. All are off at first, and then the game is the original, step for step.

## Save states
The menu over the game, **Save States**: eight places, each with a small picture, for the adventure alone or together on one PC. **F5** puts the game into the first place, **F7** takes it back from there. The Vanilla and the Deluxe game have eight places each.

A state is this exact moment, with everything in it. That is why it only works in the same version of the program and on the PC that made it, and not online. What you saved in the game itself stays as it is when you load one. So save in the game, too.

## RetroAchievements
Options, Game, **RetroAchievements**: sign in with your account from retroachievements.org. They count in Vanilla, for one player, in casual mode, and not with cheats. The achievements were made for the European version of the game. The RetroAchievements team allowed us to use them, and the game translates them. A few that need something nobody has found yet are marked as not possible.

Nobody had earned one with a real account when 1.0.92 came out. If one does not come, press F1 and tell us which.

## Saves from an emulator
Options, **Save Data**, **Import**, or drop the file on the window. It reads `.sav` (DS cards, melonDS), `.dsv` (DeSmuME, DraStic), `.srm` (RetroArch) and `.duc` (Action Replay). Your save so far is kept: **Undo** brings it back.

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
| F5 / F7 | Quick save state: keep / load |
| F8 | The next style: Original, Original Widescreen, Original + New UI, Hybrid, Wii U, Deluxe |
| F1 | Report a bug: type what happened, press Enter |
| F2 | In the main menu, when it says that a new version is out: put it in |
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
- Online was tested between several copies on one PC, with made-up delay and loss. Room codes were tested over the real internet. We have not played between two homes ourselves yet.
- The game starts in the style Original, F8 goes to the others. Deluxe: on a PC without a graphics card of its own it can still be slow.
- Controllers were tested with simulated devices only.
- **Discord:** while you play, your friends there see the world, the level and who plays, and can join your room. Options, Game, **Discord Status** switches it off.
- **New versions:** at the start the game asks GitHub once which version is the newest, and the main menu says so. Nothing else is sent, and nothing is loaded before you say yes. Options, Game, **New Versions** switches it off.
- **Update Now** loads the new version from the release page, compares it with the checksum GitHub gives, changes the files of the game and starts it again. The version before lies in the folder `previous version` until the new one stands in its menu. If a file cannot be changed, everything stays as it was. It needs a folder that can be written, so not `C:\Program Files`: there the page opens instead.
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
