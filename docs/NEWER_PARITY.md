# Newer DS 1.19 | Compatibility checklist

## Windows build 201 | Beta 3

- [x] Confirm C03_1 and E06_1 normal exits using controller inputs and four local UDP processes with personal credit and solo resume.
- [x] Verify visible motion on sets 4, 7, 16 and 18 in G02_1, H11_1, H02_1 and F06_1 respectively. The original suggested starting rooms did not all contain active tiles.
- [x] Check simulated achievement awards through the native scheduler and a local mock service.
- [ ] Verify a real RetroAchievements unlock in eligible solo Original play before promoting that feature.
- [ ] Verify full campaign progression on this build and public internet sessions.

## Windows build 200 | Beta 2

- [x] Preserve the verified original through setup and install Newer 1.19 directly from the official Windows archive.
- [x] Confirm four-player clears of 1-1 and 1-2 with a guest rehost and independent credit.
- [x] Verify the counter increases during the 8-10 ride and the updated recording reaches the normal exit locally and in four UDP processes.
- [x] Inspect the changing color panel on Rainbow Road and check four-process entry in both rooms flagged for shared zoom changes.
- [ ] Confirm visible animated tiles in sets 4, 7, 16 and 18 and review the broader campaign after the stable merge.
- [ ] Verify a RetroAchievements unlock on a real account before advertising it in the trailer.

## Windows build 199 | Upstream integration

- [x] Clear 1-1 with four local UDP processes and verify matching stories and individual credit.
- [x] Rehost a guest copy, earn replay credit and resume solo on all three guests.
- [x] Rehost the 1-1 guest save and clear both rooms of 1-2 with four UDP processes. Confirm the normal exit, second Star Coin and solo resume.
- [ ] Host a large Newer save with all four character selections and with individual cameras for two. Change one pick and confirm the room keeps its story, progress and campaign ID.
- [ ] Join Quick Play during a checkpoint retry and confirm each player keeps the right character, flag, reserve and HUD. Verify a vacant seat can be filled again.
- [ ] Compare original and Newer platform contacts, cart tracking, shared and separate cameras, door graphics and shell models. Check original campaign options after switching back.
- [x] Install from the extracted Windows ZIP in a fresh profile, discover and apply the official archive, reject a corrupt archive without damaging the installation, load a patched image and restart.
- [ ] Confirm upgrade from an existing installation and full four-player completion on the merged build.

## Windows build 198 | Rehosting and interrupted writes

- [ ] Rehost a late-game guest save with four profiles and compare all 584 bytes of the selected slot on each peer. Repeat with two separate cameras, a normal small save and a fresh room.
- [ ] Reject truncated or damaged compact room files without starting an empty adventure.
- [ ] Interrupt a checkpoint after staging. Recover only when the previous backup and the receipt match both files. Repeat after replacing the primary and with a damaged stage.
- [ ] Continue the same adventure in another window, then save again from the first window. Reopen both entries solo and as host. Check Off and each file for personal credit.

## Windows build 197 | Cannon routes

- [ ] Use each world cannon in the original and expansion campaigns. Confirm the shared story saves at the destination and the personal file stays in place until the source cannon is reached.
- [ ] Repeat World 5 with credit enabled, disabled and a different slot. Confirm the Newer cannon opens World 6, the castle opens World 7, and replays award no Star Coins.
- [ ] Remove the rider during approach, tilt, flight and after the fade begins. Before the fade, another eligible player should be able to board without freezing the timer. After the fade the map should load only once.
- [ ] Retry through rollback and rehost from a guest profile. Confirm connected worlds appear without reloading the map.

## Build 196 | Pending gameplay checks

- [ ] Join before and after a checkpoint, retry from a different area and compare the entrance, flag and remembered coins on all four PCs.
- [ ] Touch flags in each seat and collect two Dragon Coins together. Compare cues and the next reward after an area change and rollback.
- [ ] Earn both branches of the original World 2 and 5 castles in separate runs. Approach each castle on a personal file with a different power-up. Check the selector and map markers, including after save and reload.
- [ ] Check the Newer World 5 castle opens World 7 and leaves World 6 to the cannon. Confirm paid gates still require payment.

## ARM64 source after build 195

- [ ] Walk both ways over all 19 top profiles, including the steep joins and ramp-to-flat edges. Repeat during jumps, cart release and rewind. Sloped ceilings and slope-specific acceleration are still open.

## Windows build 195 | Quick Play and personal credit

- [ ] Join on the map and during a level in each campaign. Resume the confirmed adventure offline and rehost from each computer.
- [ ] Join after earlier progress, then earn new credit. Check that catch-up and rival play give no personal rewards. Repeat with credit off and with a different target file.
- [ ] Force rollback over a pickup and a clear, then disconnect during the map transition. Check that the guest receives the confirmed result exactly once.
- [ ] Check Newer DS resources, reserve icon and ending after joining from the standard title. Check fallback to the last Newer DS slot if nobody answers.
- [ ] Repeat the full four-player campaign on this revision. No new gameplay results are claimed.

## Windows build 194 | New implementation awaiting gameplay verification

- [ ] Hold a cart jump through the initiating seat’s departure. Check crouch state on reboarding, a damaged linked ride and the second flag repair.
- [ ] Interrupt personal credit after a shared save, resume, then import a different file and confirm old credit stays separate.
- [ ] Join live games from Quick Play with matching and missing expansion files. Repeat after host migration. Check Direct and YouGame guest readiness when the host changes campaigns.
- [ ] Install just the exported Hammer pair from a folder and ZIP. Check each character independently, the reserve icon, missing parts and switching to the original campaign.
- [ ] Replay the complete campaign with four independent profiles. All historical results below remain specific to their recorded builds.

## ARM64 preview source after build 193

- [ ] Follow the 11 linked room records in NEWER_LINKED_ROOMS.csv and the late castle route through resource 184 on ARM64. Check logical world, course, destination entry and all four positions. Direct opening of link battle resources must remain disabled.
- [ ] One walker falls while three keep moving. Check bubble follow, manual release at 60 ticks, delayed release in a corner and automatic return at 300 ticks.
- [ ] Board with a fallen seat. Check that only the other seats can initiate jumps, then return on foot after release.
- [ ] Rewind across a fall, return and checkpoint contact. Verify a total wipe still offers the last surviving flag.
- [ ] Check the software bubble rim on both image paths. The preview still lacks full character rendering and a complete damage system.

## Windows build 193 | Awaiting gameplay verification

- [ ] Check installation from a 1.19 room with missing and mismatched local data.
- [ ] Check ice bursts and simultaneous projectile sounds.
- [ ] Check player-supplied Hammer gear on both supported bodies in Hybrid and Wii U styles.
- [ ] Complete all 80 courses with four network peers on this revision.

## Build 192 final castle

The repaired H12_1_192 route reached the ending after 32,406 frames with four local controller slots. See NEWER_H12_LOCAL_192.jsonl. Five distinct local normal clears and two four-profile UDP clears (1-1 and 1-2) are documented on this build. The interrupted final castle network run is excluded.

## Windows build 191

- [x] Verify four local UDP peers through World 1-1 and 1-2 using the guest story between sessions.
- [x] Repeat the World 1-1, World 8 tank and World 8-A normal exits with four local controllers.
- [ ] Repair the final castle approach after the camera changes. Retest all courses and alternate paths on this build.
- [ ] Verify pole waiting, teammate bounce and wide framing on live displays with remote players.
- [x] Reject stable updater requests and replacement in the campaign beta in headless tests.

## Windows builds 189 and 190

- [x] Reach the post-credits save prompt on four local UDP processes. Verify the network story before guest solo map initialization.
- [x] Inspect four crowded riders on level track and a slope in World 8-A. Replay through the normal exit with four local controllers.
- [ ] Review the change on each enhanced renderer, during reversals, while crouching and when a rider rejoins. Check that the first draw after dismount restores full scale.
- [ ] Recheck the entire campaign on one build, including optional branches and all Star Coins.

## Windows build 188 | Local 1.0.94

- [ ] Check Hybrid and Wii U Hammer player models, shell animation and reserve icons with the expansion enabled. Compare with the unchanged original shell.
- [ ] Exercise HUD repositioning at fractional scales, campaign switching and room close, reopen and join after a level transition.
- [ ] Inspect first Hybrid draw after shader import. Recheck the final castle and all older routes on this revision.

## Windows build 187 awaiting graphics review

- [ ] Check the Windows game, core and both graphics library revisions after a fresh install and upgrade. Check fullscreen, windowed and low latency presentation in the original campaign and expansion with each graphics style.

## Windows build 186 awaiting gameplay review

- [ ] Enter the final gate carrying a teammate in both seat orders. Check the intro, defeat, rescue switch and scripted credits while holding Run. Verify no throw, frozen passenger or automatic pickup after the lock ends.
- [ ] In J05_1 remove the closest seat during the approach and return a helper after the party has posed. Compare positions, zoom, voice, pause with all seats absent, lead selection and the single room exit after rollback.
- [ ] Compare coins, score, lives, current power and reserve at the castle clear, after all nine credits areas, after leaving for the map and after rehosting. Check that the credits challenge tally stays separate.

## ARM64 cart boarding and Windows shared contact rules

- [ ] From the campaign entrance, compare walking, turning, held run, variable jump height, wall stops, half-tile edges, one-way floors and a falling seat against Windows. Verify the parked cart sprite, camera and occupied cart after a natural approach.
- [ ] Rewind across boarding and release. Check independent input edges, landing, the original seat IDs and spent cart visibility. Repeat with a second vehicle in the same area.

- [ ] Check parked carts on approach, ascent and descent in B04_1 and H10_1. Confirm seats outside the eligible mask cannot initiate boarding.
- [ ] Check each H10_2 entrance and both travel directions. Confirm the selected rail, camera origin, first held jump and four occupied seats match Windows. Reject a second boarding request during a live ride without changing the rewind history.
- [ ] At each cart exit compare the released seats, position and velocity with Windows. Rewind the release tick, replay a corrected input, and confirm no enemy or checkpoint activation happens after leaving the cart.

## Windows build 185 awaiting gameplay review

- [ ] H12_3 pursuit. Check the gradual ascent, bobbing and first attack delay. Cross two seats during ascent and confirm that targeting stays stable.
- [ ] H12_3 dive. Check lateral vibration, a 40-tick windup, fixed-point descent, trail and block-specific fragments. Compare a solid impact, stacked bridge and unsupported gap.
- [ ] H12_3 recovery. Check the hover and dive sounds, impact shake ending on tick 20, contact-dependent recovery sound and eventual defeat. Confirm peers agree through rollback.

## Windows build 184 awaiting gameplay review

- [ ] Enter H12_3 through the previous room. Move the four players to opposite edges and check that the duel remains centered at x=1120. Check the initial pan, camera shake, vertical jumps, returning players and both camera modes where available.
- [ ] Follow the chase to the right wall at x=3344. Check that the last bridge, boss dive, celebration and path out remain visible. Compare the view across a corrected input and a player departure.
- [ ] Listen to the installed sequence at the duel, roar, chase and bridge. Confirm that the first two layers fade together, the last layer enters near the bridge, and the win cue plays at normal volume.

## Windows build 183 awaiting gameplay review

- [ ] In B04_1 and H10_1 approach a cart while holding an item or carrying a teammate. Walk past first, then board. Check both seat orders, the release, rider count, jump control, late inputs and return after a warp.
- [ ] Check that all four profiles agree on enemy activation, blink duration, checkpoint ownership, held jump buttons and damage between the three H10_2 rides. Compare the resulting adventure after rehosting.

## ARM64 developer preview 182 awaiting gameplay review

- [ ] Compare the five B04_1 enemy placements and the H10_2 enemy with Windows. Inspect body direction, wheel rotation, falls, camera bounds, rebound control, hit protection and a wreck with all four seats.
- [ ] Touch the B04_1 checkpoint after damage. Rewind across the contact, change the leading rider, and check the flag, repair and counters. Check retry_checkpoint after a wreck and a fall. Network play is still missing from the mobile preview.

## Builds 163 through 180 awaiting gameplay review

- [ ] Stomp an enemy cart with each seat as jump owner, release before and after contact and hold another player's button through landing. Check that each jump shortens at most once, ownership lasts until rail contact, and a fresh press from another seat works after landing.
- [ ] In H12_3, cross the first damage threshold during a bullet volley. Compare the return frame and damage after rollback and actor recovery. Confirm the next attack uses the updated damage stage.

- [ ] In each campaign, finish the last castle, leave on separate profiles before and after the credits, and rehost from each saved adventure. Compare Star Coins and ending flags. Personal completion should wait until the final castle is reached locally.
- [ ] Continue a co-op adventure solo, clear a course, pay for a route, close and reopen, then host the updated adventure. Verify the previous backup, retry after an interrupted write, and compare unrelated personal slots to their pre-run contents.
- [ ] Try renamed original and patched files in both orders, an original with the offline archive or extracted patch directory, an invalid original and two expansions together. Confirm replacing the base game uses the newly saved copy.
- [ ] Compare four-seat activation and draw order in H06_2, G10_1 and H10_2, C04 fish facing, E08 and F12 ghosts, short fire trails and moving pickups over collectible tiles.
- [ ] Compare the eight credit scenes, scrolling backdrops, castle and fireworks. Check the playable G06_3 sequence with one through four seats. Verify the third section changes gravity and the fourth returns to normal. Compare final poses, NPC placement, solo companion entry and victory timing.
- [ ] Complete the solo sequence with each selectable brother. Check that the other appears on the left at the castle, the camera stays with the active seat, and no additional profile is created.
- [ ] Check the castle screen for gaps at tile indices 128 to 255. Confirm no win cue at 299 credits coins and a timed voiced celebration at 300. Check the saved power and reserve after the old actors have been destroyed.
- [ ] Check the transition from J05_1 after the rescue and the return to the save panel after the final fade. Reopen each profile and confirm that the castle clear persists and credit pickups did not modify lives, score, coins or powers.
- [ ] Roll back across every change of scenery and input lock. Compare entry, actor positions, script cursor, coin count and victory state on all peers. Check mid-roll departure and accidental death.

- [ ] Listen for independent pipe, item, power loss, Hammer and jump-stage cues. Check simultaneous jumps with different powers on four seats.
- [ ] Compare the 57 room audio markers. These include 50 selections referencing 12 local sequence, sample and bank sets, six tempo markers and one reset. Check room changes, the 100-second warning, pause, death, map return and rollback. The shared tempo follows the fastest active player in the marked room.

- [ ] Check the 23 additional bonus pickup placements. There are three 3-Ups, four ten-second clocks, five hundred-second clocks and eleven ten-coin pickups. Compare single and simultaneous touches, shared and separate lives, the 99-coin boundary, pipe re-entry, departure and rollback.

- [ ] Compare G08_2 and H12_1 moving lava against the original expansion. Verify all 12 frames, crest height, seam alignment, offscreen behavior, room boundaries, player death and enemy transformations. The two placed waves use a 96-tick cycle.

- [ ] Confirm all 174 sprite 20 placements in 16 areas, including event resets and repeat intervals. The native dispatcher reads the referenced 16-byte records from block 14. This is a count of authored placements only.
- [ ] Check A06_1 and G05_3 pipe enemies, B02_1 and D03_2 debris, E09_2 and H01_1 bombs, F07_1 and F09_1 block effects, F10_1 and F10_2 coin releases, G05_1 sign, G07_1 shots, H02_2 chain and anchor, H10_2 coins and Star Coin, H11_1 cannonballs and H12_1 fireballs and smoke.

- [ ] Compare simultaneous Mario and Luigi jumps, turns, speed changes, giant transformations and underwater transitions. Newer 1.19 selects movement values per player.
- [ ] Check the four offset spin platforms in G10_1 for rider alignment on all seats.
- [ ] Check the 22 conductive blocks in H12_2. Confirm the three electrical enemies charge the intended blocks, the artwork and sparks match, and damage, cooldown and rollback agree across profiles.

- [ ] Check all 78 placed flags, including rotated stakes, world-specific artwork, event activation, alternate entrances, and competing touches on the same frame. The eight worlds use nine local flag texture files.

- [ ] Check Sun and Moon dives, projectile paths, lightning and breakable blocks, including room transitions.
- [ ] Compare snowballs, bombs, iron balls, mushroom bounce height and large springboard contact in all player slots.
- [ ] Check minecart camera angles and distance through curves, jumps and rollback.
- [ ] In H12_3, have different players land before and after frame 20 of the win. Check that late landings join the current pose, remaining flames disappear, the party returns to idle at 220, and the exit event fires at 420. Repeat with the first grounded player leaving, then roll back over each transition.
- [ ] Check final battle targeting, item throws, impacts and victory progression from the course entrance.
- [ ] Review the fresh-save opening and local credits artwork. Credits gameplay and full custom sound bank support still require review.

## Earlier evidence

The 1.19 bouncy-brick change adjusts the minimum compression step of the squashable platform (actor 233). The native source now checks attached players for that action flag. The supplied course object tables have zero direct placements of sprite 175. Dynamic spawns and in-game motion remain unverified.

This is Windows 1.1 Beta 1. **80 of 80 normal exits passed local four-controller and four-process UDP tests across builds. 10 secret exits also passed, including 3-2, 5-2 and 5-Ghost House. The final castle reached the save prompt on all four profiles.** These are historical results. On build 190 only World 8-A and the final castle reproduced their exits in the initial local 80-course audit. See Verification.txt for scope and retests.

- [Official campaign](https://newerteam.com/ds/) and locally supplied US version 1.19 data.
- [Reference source](https://github.com/Newer-Team/NewerSMBDS/tree/26fa83495f5942e8bf0a6b51a7a571f3ad16f782) is older than the patch. The game runs the port's compiled logic. A patched course can request a behavior that has no native implementation yet.
- [MiiBumm's Mega Item Mod](https://github.com/MiiBumm/MiiBumms-Mega-Item-Mod) is a separate possible source of exported models. It is optional. No replacement character models or music are included.

| Feature | Evidence | Missing or unverified |
|---|---|---|
| Original and Extra Power-Ups | Original and existing item rules remain separate. F8 changes the graphics. | Full playthrough and visual comparison with the normal installation |
| Import | Native US delta and exact official Windows archive, file, ZIP, folder, automatic detection, launcher metadata, invalid-update handling | Live picker, dragging on a physical window, other patch releases and external launcher UI |
| Files | All 3,149 file entries indexed and 176 course records read. Base executable and overlays retained. | Revision-specific file use outside tested paths |
| Character selection | Port character selection and per-campaign file choice | In-course switching, special poses, Luigi physics and transition behavior |
| Four players | Existing four-player code integrated. Four distinct slots in loaded levels. Four network peers at the start of all 80 courses. | Mid-air spin, bubbles, camera and finish behavior across real routes, simultaneous losses, pipes, doors, splits and warps |
| Shared story | Per-profile confirmed saves, host and solo selection, credit opt-out, replay and deferred exits | Newer-specific map gates, secret flags and endgame round trips |
| Rollback | Process-level tests with delay, jitter and packet loss. Campaign hashes checked before play. | Long disconnection, fully reconnecting an exited client, different networks, physical devices |
| Minecarts | Cart, wheel and two loop textures, three loop placements in B04_2, both cart rooms and exits locally and on four UDP peers, jumps by each seat, rebounds, enemy cart and 30-pixel seat span on inverted track | Camera transitions, braking, rider animation, damage, restarts, checkpoints and sound |
| Hammer | Native throws and high throws in all four slots with a forced power setting. The single-screen HUD reads the 1.19 reserve sprite, with an optional Deluxe override. Tested four slots and switching back to the original shell. | Natural acquisition, losing the suit, shell behavior, enemy interactions, character meshes and animation fidelity |
| Tiles and effects | Two additional rail tilesets, theme uploads and 8-bit world icons. Avoided the stock wireframe renderer on transparent scrollers. | Several custom effect and actor records still lack their intended animation. Check weather, sky, lava, layer order, palettes and particles |
| Triple Block | Native four-seat cave test, six shared activations granted 18 coins and 1,800 points | Other variants, breaks, power-ups and all placements |
| Dragon Coins | Verified separate 2-3 pickups and changes to the shared bit mask during controller play | All five on one run, sound timing, replay and checkpoints |
| Moving objects | Read 139 motion controllers, including the moving Star Coins. Observed 20 moving regular coins in the 1-1 sky area | Verify all paths, nested groups, collections and resets in game |
| Background scenery | Applied the 28 different file IDs. Checked native frames in A02_1, B09_3, F04_1, F05_1 and F06_3. A01_1 control image was unchanged | Full scrolling, animation, layering and styles |
| Switches | Applied the palette and offset bits for 1.19. The red switch rendered correctly in B03_2 | Verify the appearance and trigger sequence of every switch |
| Breakable pipes | First wall in 2-2 opens for player three, with visible pipe pieces and 400 points from four pieces | Original timing and sound |
| Snake blocks | Native loop mode, four speed settings, automatic movement and spike handling for 1.19. H07_1 reproduced a path-end crash before the fix and passed the repeated simulation afterward. | Full circuits with riders, exact spike damage, endpoint graphics and all path variants |
| Other objects | A01_1 and B01_2 had five player actors in four-player games. Each now has four. Six platform and contact cases passed ownership checks on all seats. | Intended custom behavior of unmapped 1.19 player placeholders, Boosters, movement and rotation controllers, bouncy bricks, key paths, camera events, switches, item and triple blocks, spawners and changed checkpoints |
| Enemies | Ordinary enemy logic | Variants, custom attacks, Sun, storm clouds, snowballs, electrical hazards, cannons, plants, rolling enemies, collision and despawn rules |
| Ghost chase | Mounted model and animations, moving bounds, charge, spin and bouncing shots. Four profiles saved the 5-Ghost House secret | Intro poses and timing, sound, collision details, World 7 chase and full visual parity |
| Bosses | Ordinary encounters where compatible | Every per-castle trigger, attack pattern and completion event, final battle and transition |
| Map | Compared 158 nodes, 195 paths and 16 distinct secret reveals against a locally supplied 1.19 image. Adjusted the World 5 castle destination, tower replacements in Worlds 6 and 8, and camera movement. Verified the cannons to Worlds 5 and 6 with four profiles and guest restarts. | Remaining in-game world changes, all paid gates, shortcuts, previews and challenge flags |
| HUD | Native map capture shows white text in the 5-coin prompt. Four distinct progress values were recorded during 1-5. The PC marker now follows the local slot. | Per-device appearance, touch and all special sequences |
| Rewards | Collected all 24 World 1 Star Coins, spent five on 1-A and entered World 2 with 19 available. Tested duplicate protection on controlled saves | Exact coin locations, bonus areas, other collectibles, progression counts, shop and prize behavior |
| Presentation | Selected native-rendered frames reviewed. The course test starts on the same map node for every override. | Map labels during normal navigation, animation, HUD, touch interactions, full-screen graphics, intro, ending, credits and Deluxe rendering |
| Audio | Native room selection from player-supplied data, with file type and size checks. Effect selection by power and jump stage. | Audible playback, cached bank replacement, mixing, pause, room transitions and multiplayer sync |
| Completion | Open | Opening through ending, secret routes, 100 percent save and replay |
| Mobile | iOS touch and layout source, simulated Duo display sizes | Native ARM64 game, signing, iOS deployment, actual hardware and Apple controller tests |

## Course checks

The first-area IDs are filenames from the local campaign. A pass requires the expected world, course, area and flat index in the native game with all four slots observed for at least 100 ticks. A forced entry bypasses normal map progression. Areas without an entrance are listed separately. A frame is evidence of a draw at one instant. The online column refers to separate network peers. Entry means 240 synchronized steps in the correct course with four seats. Every Open cell needs further verification. NEWER_FOUR_PLAYER.csv contains the measurements.

| World | Map node | First area | Entry | Areas tested | Completed | Secrets and coins | Mechanics and bosses | Visual parity | Audio | Online |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 1 | A01_1 | pass | 3 of 3 | Normal, 4P local | All 3 locally and online | Vine and sky, Triple Block in cave, forced Hammer | Open | Open | 4P normal exit |
| 1 | 2 | A02_1 | pass | 3 of 3 | Normal, 4P local | All 3 Star Coins and secret, locally and online | Bonus room, moving Star Coin and two-panel brick shaft | Open | Open | 4P normal exit |
| 1 | 3 | A03_1 | pass | 1 of 1 | Normal, 4P local | All 3 locally and online | Falling blocks and tilting platforms | Open | Open | 4P normal exit |
| 1 | 4 | A07_1 | pass | 3 of 3 | Normal, 4P local | All 3 Star Coins and secret, locally and online | Tower climb, door and boss | Open | Open | 4P normal exit |
| 1 | 5 | A04_1 | pass | 3 of 3 | Normal, 4P local | All 3 Star Coins locally and online | Giant Wiggler ride and pipes | Open | Open | 4P normal exit |
| 1 | 6 | A05_1 | pass | 2 of 2 | Normal, 4P local | All 3 Star Coins locally and online | Moving platforms and final pipe with player four alone | Open | Open | 4P normal exit |
| 1 | 7 | A08_1 | pass | 4 of 4 | Normal, 4P local | All 3 Star Coins locally and online | Switch, rotating platforms, breakable blocks, boss and World 2 save | Open | Open | 4P normal exit |
| 1 | 12 | A06_1 | pass | 2 of 2 | Normal, 4P local | All 3 Star Coins locally and online | Five-coin gate, checkpoint and two underwater trips | Open | Open | 4P normal exit |
| 2 | 1 | B01_1 | pass | 3 of 3 | Normal, 4P local | All 3 Star Coins locally and online | High red pipe, lift, slide and green cannon | Open | Open | 4P normal exit |
| 2 | 2 | B02_1 | pass | 2 of 2 | Normal, 4P local | All three Star Coins | Pipe switches and lower room | Open | Open | 4P normal exit and three coins |
| 2 | 3 | B03_1 | pass | 2 of 2 | Normal, 4P local | All three Star Coins, Dragon Coins 2 and 4 on earlier run | Timed platforms, wall jumps, ground-pound panels, switch bridge and two cannons | Open | Open | 4P normal exit and three Star Coins |
| 2 | 4 | B04_1 | pass | 2 of 2 | Normal, 4P local | All three Star Coins and secret locally and online | Shared cart, all four jump owners, loops and enemy rebound | Open | Open | 4P normal exit and all three Star Coins |
| 2 | 5 | B08_1 | pass | 3 of 3 | Normal, 4P local | All three Star Coins | Wrapping, two cannons, switch and tower boss | Open | Open | 4P normal exit and all three Star Coins |
| 2 | 7 | B05_1 | pass | 2 of 2 | Normal, 4P local | Star Coin 3 locally and online | Swinging ropes | Open | Open | 4P normal exit |
| 2 | 9 | B06_1 | pass | 2 of 2 | Normal, 4P local | Star Coin 3 locally and online | Shortcut, bonus house and five room transitions | Open | Open | 4P normal exit |
| 2 | 10 | B09_1 | pass | 4 of 4 | Normal, 4P local | Open | Cannon lift from each seat locally, castle boss and World 3 map | Open | Open | 4P normal exit |
| 2 | 12 | B07_1 | pass | 3 of 3 | Normal, 4P local | Secret locally and online | Mini Mushroom, shaft and Mini pipe | Open | Open | 4P normal exit |
| 3 | 2 | C01_1 | pass | 2 of 2 | Normal, 4P local | Star Coin 1 locally and online | World 3 map to flag | Open | Open | 4P normal exit |
| 3 | 4 | C02_1 | pass | 1 of 1 + 1 untested | Normal, 4P local | Secret locally and online, Mini bounce into high pipe | Underwater tunnel, spike beds, enemy bounce and horizontal pipe | Open | Open | 4P normal exit |
| 3 | 5 | C08_1 | pass | 2 of 2 | Normal, 4P local | Open | Honeycomb climb, Piranha Plants, linked room 182 and tower boss | Open | Open | 4P normal exit |
| 3 | 7 | C03_1 | pass | 3 of 3 | Normal, 4P local | Open | Timed red-block jumps | Open | Open | 4P normal exit |
| 3 | 8 | C07_1 | pass | 3 of 3 | Normal, 4P local | Open | Hidden switches, rooms 58 and 60 | Open | Open | 4P normal exit |
| 3 | 10 | C09_1 | pass | 3 of 3 | Normal, 4P local | Star Coin 3 | Rolling hazards, scrolling platforms and boss fight | Open | Open | 4P normal exit to World 4 |
| 3 | 11 | C04_1 | pass | 3 of 3 | Normal, 4P local | First Star Coin | Five-coin gate and five room transitions | Open | Open | 4P normal exit |
| 3 | 13 | C05_1 | pass | 2 of 2 | Normal, 4P local | Open | Dorrie ride from the 3-2 shortcut | Open | Open | 4P normal exit |
| 3 | 15 | C06_1 | pass | 2 of 2 | Normal, 4P local | Open | Rising water, event 15 and dive past the wall | Open | Open | 4P normal exit |
| 4 | 1 | D01_1 | pass | 1 of 1 | Normal, 4P local | Open | Seat four at the flag | Open | Open | 4P normal exit |
| 4 | 2 | D02_1 | pass | 2 of 2 | Normal, 4P local | Open | Seat one at the flag | Open | Open | 4P normal exit |
| 4 | 3 | D03_1 | pass | 2 of 2 | Normal, 4P local | Open | Soft ground, timed platforms, paired pipes, seat four at the flag | Open | Open | 4P normal exit |
| 4 | 4 | D09_1 | pass | 2 of 2 | Normal, 4P local | Open | Lift, timed wall, switches, transfer and boss | Open | Open | 4P normal exit |
| 4 | 6 | D04_1 | pass | 2 of 2 | Normal, 4P local | First Star Coin | Spring, moving platform under the wall and switch gate | Open | Open | 4P normal exit |
| 4 | 8 | D08_1 | pass | 3 of 3 | Normal, 4P local | Open | Timed floor, middle door, player four on left lift, all four at flag | Open | Open | 4P normal exit |
| 4 | 9 | D05_1 | pass | 3 of 3 | Normal, 4P local | Open | Ground pound, lower pipe, timed wall and return to the surface | Open | Open | 4P normal exit |
| 4 | 10 | D06_1 | pass | 1 of 1 + 1 untested | Normal, 4P local | Open | Pipe, poison, timed switch and moving hills | Open | Open | 4P normal exit |
| 4 | 11 | D10_1 | pass | 3 of 3 | Normal, 4P local | Open | Two submerged sections, switch sequence and final bridge | Open | Open | 4P normal exit |
| 4 | 14 | D07_1 | pass | 2 of 2 | Normal, 4P local | First Star Coin | Five-coin gate, collapsing platforms and upward pipe | Open | Open | 4P normal exit |
| 5 | 1 | E01_1 | pass | 1 of 1 | Normal, 4P local | Open | Lift and snowballs after the World 2 cannon | Open | Open | 4P normal exit |
| 5 | 3 | E02_1 | pass | 2 of 2 | Normal, 4P local | Secret locally and online | Cannon sequence and return to main room | Open | Open | 4P normal exit |
| 5 | 5 | E09_1 | pass | 2 of 2 | Normal, 4P local | Open | Three bomb puzzles, tower ascent, pipe and boss | Open | Open | 4P normal exit |
| 5 | 7 | E03_1 | pass | 2 of 2 | Normal, 4P local | Open | Autoscroll and two rooms, first seat finished | Open | Open | 4P normal exit |
| 5 | 8 | E08_1 | pass | 3 of 3 | Normal and secret, 4P local | Open | Timed switches, upper staircase, scrolling chase and defeat | Open | Open | 4P normal and secret exits |
| 5 | 10 | E04_1 | pass | 1 of 1 | Normal, 4P local | Open | Ice, fire enemies and final ledge climb | Open | Open | 4P normal exit |
| 5 | 11 | E10_1 | pass | 3 of 3 | Normal, 4P local | Open | SandWorm, key and World 7 | Open | Open | 4P normal exit |
| 5 | 13 | E05_1 | pass | 2 of 2 | Normal, 4P local | Open | Five-coin gate and autoscroll | Open | Open | 4P normal exit |
| 5 | 16 | E06_1 | pass | 1 of 1 | Normal, 4P local | Open | Rotating platforms and ice pillars | Open | Open | 4P normal exit |
| 5 | 18 | E07_1 | pass | 2 of 2 | Normal, 4P local | Open | Both switches | Open | Open | 4P normal exit |
| 6 | 2 | F01_1 | pass | 1 of 1 + 1 untested | Normal, 4P local | First Star Coin | Low gravity and vertical descent | Open | Open | 4P normal exit |
| 6 | 4 | F02_1 | pass | 2 of 2 | Normal, 4P local | Open | Ledge climb and low gravity cannon | Open | Open | 4P normal exit |
| 6 | 5 | F09_1 | pass | 2 of 2 | Normal, 4P local | Open | Low gravity, timed platforms, springs and masked boss | Open | Open | 4P normal exit |
| 6 | 6 | F03_1 | pass | 2 of 2 | Normal, 4P local | Open | Volcanic shower and breakable floor | Open | Open | 4P normal exit |
| 6 | 7 | F04_1 | pass | 1 of 1 | Normal, 4P local | Open | Asteroid crossing | Open | Open | 4P normal exit |
| 6 | 8 | F10_1 | pass | 2 of 2 | Normal, 4P local | Third Star Coin | 75-second sprint, boost panels and camera tracking | Open | Open | 4P normal exit |
| 6 | 10 | F05_1 | pass | 2 of 2 | Normal, 4P local | Open | Hammer thrower, suspended platforms and spring jump | Open | Open | 4P normal exit |
| 6 | 11 | F06_1 | pass | 3 of 3 | Normal, 4P local | Open | Independent midair jumps and three switches | Open | Open | 4P normal exit |
| 6 | 12 | F11_1 | pass | 3 of 3 | Normal, 4P local | Open | Boss fight and World 8 transition | Open | Open | 4P normal exit |
| 6 | 13 | F07_1 | pass | 2 of 2 | Normal, 4P local | Third Star Coin | Low gravity platforms and two switches | Open | Open | 4P normal exit |
| 6 | 19 | F08_1 | pass | 1 of 1 | Normal, 4P local | Open | Low gravity and four platform switches | Open | Open | 4P normal exit |
| 7 | 1 | G01_1 | pass | 1 of 1 | Normal, 4P local | Open | Triple block rider cleanup | Open | Open | 4P normal exit |
| 7 | 2 | G09_1 | pass | 3 of 3 | Normal, 4P local | First two Star Coins | Repeated room transitions | Open | Open | 4P normal exit |
| 7 | 3 | G02_1 | pass | 2 of 2 | Normal, 4P local | Open | Four player exit | Open | Open | 4P normal exit |
| 7 | 4 | G03_1 | pass | 1 of 1 + 1 untested | Normal, 4P local | Open | Team jump and switch bridge | Open | Open | 4P normal exit |
| 7 | 5 | G10_1 | pass | 2 of 2 | Normal, 4P local | Open | Spike groups, spring shaft and masked boss | Open | Open | 4P normal exit |
| 7 | 6 | G04_1 | pass | 1 of 1 | Normal, 4P local | Open | Two rooms and flag | Open | Open | 4P normal exit |
| 7 | 7 | G05_1 | pass | 3 of 3 | Normal and secret, 4P local | Open | Giant beetles and cave barriers | Open | Open | 4P normal and secret exits |
| 7 | 8 | G08_1 | pass | 2 of 2 | Normal, 4P local | Open | Restored projectiles | Open | Open | 4P normal exit |
| 7 | 10 | G11_1 | pass | 2 of 2 | Normal, 4P local | Open | Pendulum ascent and Lakithunder | Open | Open | 4P normal exit |
| 7 | 16 | G06_1 | pass | 3 of 3 | Normal and secret, 4P local | Open | Pendulum ropes | Open | Open | 4P normal and secret exits |
| 7 | 17 | G07_1 | pass | 1 of 1 | Normal, 4P local | Open | Rocket ride and temporary Mini state | Open | Open | 4P normal exit |
| 8 | 1 | H01_1 | pass | 2 of 2 | Normal, 4P local | Open | Desert platforms and descending lift | Open | Open | 4P normal exit |
| 8 | 2 | H02_1 | pass | 3 of 3 | Normal, 4P local | Open | Sand geysers and return pipe | Open | Open | 4P normal exit |
| 8 | 3 | H09_1 | pass | 2 of 2 | Normal, 4P local | Open | Rotating spike shafts, lava and boss | Open | Open | 4P normal exit |
| 8 | 4 | H03_1 | pass | 2 of 2 | Normal, 4P local | Open | Wall jumps and Muncher crossing | Open | Open | 4P normal exit |
| 8 | 5 | H04_1 | pass | 2 of 2 | Normal, 4P local | Open | Ropes and lava | Open | Open | 4P normal exit |
| 8 | 6 | H11_1 | pass | 2 of 2 | Normal, 4P local | Open | Tank cannons and bridge boss | Open | Open | 4P normal exit |
| 8 | 7 | H05_1 | pass | 2 of 2 | Normal, 4P local | Open | Desert platforms and Fire Bro | Open | Open | 4P normal exit |
| 8 | 8 | H06_1 | pass | 2 of 2 | Normal, 4P local | Open | Scale platforms and room transfer | Open | Open | 4P normal exit |
| 8 | 9 | H07_1 | pass | 1 of 1 | Normal, 4P local | Open | Firebars and rotating platforms | Open | Open | 4P normal exit |
| 8 | 10 | H08_1 | pass | 2 of 2 | Normal, 4P local | Open | Room transition and normal exit | Open | Open | 4P normal exit |
| 8 | 11 | H10_1 | pass | 2 of 2 | Normal, 4P local | Open | Brick floor, minecarts and return to flag | Open | Open | 4P normal exit |
| 8 | 12 | H12_1 | pass | 3 of 3 | Normal, 4P local | Open | Lift, lava, gate, duel, bridge, rescue and credits | Open | Open | 4P normal exit |

The six extra first-file names A09_1, B10_1, C10_1, D11_1, E11_1 and F12_1 occur inside the 80 map groups. They are reported by flat index in NEWER_AREAS.csv. The count groups records by the nearest preceding native course start. The four records without an entrance are C02_2, D06_2, F01_2 and G03_2. The table does not claim those are playable.

The area counts above cover contiguous room groups. NEWER_LINKED_ROOMS.csv adds 11 combinations of course and destination suggested by the entrance records, including four additional room files at indices 180 through 183. All 11 passed four-slot forced entry and 175 ticks of sampling. All 11 frames at step 805 were reviewed. The bottom screen reflects the initial map node during forced entry. The dark backgrounds in G04_3 and H07_2 need comparison during normal play. A group can reuse a room from another course, and a listed door may be inactive. The report does not establish reachability. In separate controller tests the 2-6 shortcut passed through 49 and 50 and the World 3 tower pipe took all four players from 61 to 182.
