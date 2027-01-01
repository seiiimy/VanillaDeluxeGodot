# Vanilla Deluxe | Windows 1.1 Beta 3

Build 201 includes the Windows 1.0.991 fixes for three- and four-player cameras, moving platforms and the finish line. Use the same beta on every PC. Keep stable installations in a separate folder.

- Moving platforms now clear the contact flags for players three and four when they step off. The individual camera fixes help keep objects visible for all four players.
- Minecart riders now collect coins along the rails. Rainbow Road has moving color panels and its music starts correctly.
- Used long question blocks display their spent artwork. The shared camera stops before the level edges expose missing tiles. Distant hills and clouds remain steady during zoom. Poison stays opaque over pits.
- Deluxe and Wii U show the campaign’s own HD art and the selected HUD in Newer DS. Custom 3D scenery for Newer DS is unavailable.
- Revised recordings cleared C03_1 and E06_1 with four local network profiles. See Verification.txt for test coverage.
- Beta 1 Android remains a separate download. These fixes are Windows only.

**Optional Hammer gear** works with your own exported MMIM assets in Hybrid or Wii U style with a supported body. Drop a folder named `mod_assets`, `mod_assets.zip` or `Hammer.zip` on the main menu. You can also put `mod_assets` or `mod_assets.zip` beside the executable before starting. No Ice Flower file is required.

Use `mmim_hammer_helmet.json`, `mmim_hammer_helmet.png`, `mmim_hammer_shell.json` and `mmim_hammer_shell.png` at the top level for Mario. Put Luigi’s own four files under `luigi/`. The ZIP can also wrap everything in `mod_assets/`. The optional reserve icon is `reserve_hammer.png` or `hammer_suit.png`. The installer copies only recognized gear and icons. Incomplete pairs use the existing outfit. The expansion itself needs none of these cosmetics.

Use the same build and campaign version as the host. A named co-op story retains a copy for each participant. In Quick Play, **My file · Auto** follows the saved personal credit setting for the campaign. Press that button to choose Off or a specific file for this visit. The host still uses their normal file. Co-op guests and hosts also get independent copies in **Co-op stories** once the game confirms a shared map save. Choose Solo or Host there. A guest joining mid-level should wait for the next confirmed map save. The catch-up replay and rival play do not earn personal credit. Quick Play joins during a level still need testing.

If a friend’s 1.19 room needs Newer DS, choose **Leave & install** when you try to ready up. Select the Windows 1.19 .7z or patched .nds, choose **Online co-op** and rejoin with the room code. If you already extracted the patcher, put its data/patches folder under Campaigns/Newer DS beside the game before the first launch.

**Newer DS is experimental.** The game runs native code with your local campaign data. Some custom objects, routes, bosses and effects still need work. A course can load and still be impossible to finish. Use the separate beta saves.

## Start playing

1. Extract the whole ZIP to a new folder. Open Vanilla Deluxe.exe.
2. Choose your original US .nds when asked. You can also put it beside the executable before starting.
3. Play Original for the standard rules. If you prefer the original DS menus, Esc or Select opens the port menu.

**Newer DS is a campaign.** It uses the same native game and display settings as the original courses. No emulator is required.

**For one screen**, press F8 and choose **Deluxe**, **DS Widescreen** or **DS + New UI**. These styles start with the HUD on the game view. The optional **DS** style starts with both screens.

**Extra Power-Ups** is the existing option for the original courses with Ice Flower, Propeller Mushroom and Super Acorn. **Newer DS Beta** appears on the file screen once installed. No separate item mod is needed. In Newer DS, press Select in a level to drop your own stored item. The existing Use stored item control still works. A nearby teammate can pick up the item.

## Add Newer DS

On first launch, you can drop your original US game and the Newer DS archive together. If you already have the patched game, drop the original and patched .nds files together in either order. Setup checks both files before choosing the original. You can also drop a folder containing just the pair. Keep the originals in a safe place.

**Easiest** — Put Newer_DS_1_19_Windows.7z in the Campaigns folder next to the executable. Start the game with your original US .nds. The game reads the patch directly. Leave the archive intact. No external patcher is launched.

Already set up? Drop the .7z or patched .nds on the title screen, or go to Options → Game → Add Expansion. Choose Play or Online co-op. Use Update Newer DS to change versions. An invalid update keeps the previous package. Automatic discovery skips installed campaigns.

This beta recognizes the exact official 1.19 Windows archive with the compatible US base. For a different distribution use a player-supplied patched .nds or .srl. You can also select a ZIP containing one supported game, a compatible US VCDIFF patch or the extracted patch folder. Keep only one candidate in Campaigns. Other revisions may load with missing or incompatible features. Back up your saves before changing versions.

RecompLauncher can pass the optional file at setup. The command-line form is --prepare --game="C:\Games\nsmb.nds" --campaign="C:\Games\Newer_DS_1_19_Windows.7z".

## Play together

1. Everyone uses this build. For Newer DS, everyone installs the same campaign locally. You can join Original without installing Newer DS.
2. In Play Together, open Game Settings. Choose Co-op, the game, a file and a camera. Choose Done. Exchange invitations and replies in the room. The room holds up to four players.
3. Left and right change **Also save to my file**. Choose a slot or Off. Credit starts enabled. Use the shoulder buttons to choose a character. In the room, hosts use up and down to change setup. Use the local player option shown in the host controls to adjust seats. Guests can use up and down to adjust local seats where supported. People sharing a PC share its profile and credit selection.
4. Finish the course and wait for the map. Every participating profile keeps the confirmed story, even with personal credit off. If you leave during a course, expect to resume from your last confirmed save.
5. Open Select a File → Co-op stories. Choose Solo to continue alone or Host to start another room with that story. Solo continues the selected adventure and saves automatically at map checkpoints. Hosting creates a new copy for each participant. The previous adventure stays available.

To resume a late-game save, choose **Co-op stories** and then **Host**. The game automatically packs larger files for the room. If it detects that another window changed the story since you opened it, look for your separate entry in **Co-op stories**. Avoid saving from two windows at the same time.

At the final castle, the game saves the shared clear before the credits and records completion at the ending prompt. Wait for the room to confirm progress before disconnecting. These new save points are experimental. Keep a backup of any save you import.

Personal credit merges earned exits and Star Coins without replacing lives, score, location or unrelated unlocks. Each coin counts once. Later exits wait for you to reach the course yourself. Paid paths still cost coins. When you use a world cannon together, the destination opens on your personal map once you reach the cannon. Older builds did not record cannon rides, so replay those launches to earn the shortcut. When you reach a castle you cleared together, select the earned world on the map. If an older save lacks the branch taken at an original World 2 or 5 castle, replay that castle to unlock its destination.

On a shared cart, any rider can start a jump. The player who starts it controls the jump until landing. The next jump is open to everyone.

## Display and input

Use Options → Display for fullscreen, borderless or windowed play. F11 or Alt+Enter toggles fullscreen. Check the controls menu for connected pads and remap as needed. Connect Bluetooth pads through the operating system. GameCube adapters in PC mode use gamepad input. Compatible Wii U mode adapters use the native Windows USB reader when accessible. Do not switch modes during a session.

## Files and backups

This Windows beta keeps its profile in %APPDATA%\VanillaDeluxe-CampaignBeta. Earlier preview saves stay in their previous folder. It leaves the regular installation alone. To bring in a save, import a copy of the full 8 KB .sav under Save Data for the matching game. Some DS save editors discard deferred credit.

The save folders are saves\vanilla, saves\deluxe and saves\newer_ds. Each has a stories subfolder. Optional packages live in campaigns\newer_ds. The ZIP includes no ROM, patch, replacement models or saves. See Compatibility.txt and Verification.txt for the test scope and known issues. First-time rendering may stutter because shaders are compiled locally.
