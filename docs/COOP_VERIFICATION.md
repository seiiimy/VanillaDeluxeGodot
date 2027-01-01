# Vanilla Deluxe | Windows 1.1 Beta 3 verification report

## Windows build 201 | 1.1 Beta 3

The Windows build incorporates 1.0.991 through 51fa414. The extracted package passed clean setup, exact original preservation, automatic discovery, native patching, rejection of a damaged archive, manual patch and image selection, and restart. Godot loaded 385 staged resources. Optional DLSS support was unavailable without the NGX SDK.

### Shared camera routes

C03_1 and E06_1 cleared with revised inputs on both Beta 2 and Beta 3. No level edits, teleports or forced exits were needed. On C03_1 three jumps were delayed by 30, 2 and 3 frames to finish climbing. E06_1 required a different approach to the rotating platforms and final ice pillars. Both recordings start from earlier guest saves. The shared zoom limit stays in place.

On build 201, C03_1 returned to the map with normal exit 08 after 6,110 ticks and E06_1 after 6,130. Each also passed with four local Windows processes, separate profiles, 20 ms simulated delay, 3 ms jitter and 0.5% loss. Each run confirmed the native story block, normal exit and personal credit on every peer. All three guests resumed solo. No state differences or repairs were reported. A surviving teammate can finish for the group. These checks do not establish a public internet playthrough, four individual finishers, secrets or full completion. See docs/NEWER_NETWORK_201.jsonl and tools/routes in the source.

### Animated tiles

The native renderer was compared with a private control build showing only the first animation picture. The test uses forced entry and camera placement to isolate tiles. Across 86 frames, 68 differed at moving phases and 18 matched the first picture exactly. Co-op state digests matched. Reproduce with tools/check_newer_tiles.py and a private mounted campaign.

| Tileset | Room | Visible motion | Frames differing from control |
| --- | --- | --- | --- |
| 4 | G02_1 | Spikes | 21 of 26 |
| 7 | H11_1 | Tank treads | 20 of 26 |
| 16 | H02_1 | Liquid | 21 of 26 |
| 18 | F06_1 | Twinkling stars | 6 of 8 |

### RetroAchievements

The build 201 native test ran 3,400 steps and 1,270 corrections. The simulated awards occurred on the same steps as the plain run. The separate local menu and mock service suite passed 46 checks with 80 requests during development. This does not confirm a live award. The feature applies to eligible solo Original play only. No real unlock was submitted or verified.

## Windows build 200 | 1.1 Beta 2

Includes the eight handoff fixes and published changes through stable 1.0.99 (5636fcb). The first integrated build rewrote the padding of a verified US base, preventing archive installation. Setup now preserves the original bytes for that exact image. A new regression check compares the saved copy with the input before discovering the campaign.

The final Windows export loaded 384 resources. The extracted package passed clean setup, exact base preservation, automatic archive discovery, native patching, corrupt archive rejection with the previous installation intact, explicit archive and patched image selection, and restart. Input hashes stayed unchanged.

Automated gameplay used the build 200 native code with controller recordings and private profiles on one Windows PC. These are local tests with network simulation. No external internet session or manual end-to-end playthrough was performed.

- Four UDP processes cleared 1-1, then a guest hosted the shared story and cleared both rooms of 1-2. All four earned personal credit and retained matching stories. All three guests resumed solo. The sessions used a 20 ms delay, 3 ms jitter and 0.5% packet loss. No state differences or repairs were reported. The updated 1-2 recording earned the normal exit only. The Beta 1 second Star Coin result belongs to that earlier recording.
- A separate four-seat replay in 8-10 (H10_1) began from a previously earned H08_1 guest save. Two transitions now take 90 fewer frames each. Removing those waits from the recording cleared the course in 6,077 ticks. The coin counter rose from 23 to 60. The local course timer changes from 250 to 350 in the minecart room, then back to 250. The first UDP test mistakenly expected 350 at entry. After correcting that expectation to 250, a four-process run passed with the normal exit, matching saves, personal credit and solo resume. See NEWER_PAIR_NETWORK_200.jsonl for all three clear records.
- Four-process entry checks passed for C03_1, E06_1, F10_1 and H10_1 with 300 simulated ticks per course. Older full-length inputs for C03_1 and E06_1 entered the expected rooms and failed to earn normal exits. When players spread apart the camera now caps zoom sooner. Both routes need new completion evidence. A missed recording alone cannot establish that the level is blocked.
- Native frames at ticks 765 and 775 showed the Rainbow Road color panel changing. The other four tilesets still need visual confirmation at the relevant tiles. The independent handoff reported 80 starts and 11 synchronized entry checks before the stable merge. The historical CSV covers multiple older builds.

Remaining checks include a full campaign on this build, secrets and collectibles, real internet reconnects, a real RetroAchievements unlock and broader visual and audio coverage. DLSS was omitted because the optional NGX SDK was unavailable. No mobile build was produced.

## Windows build 199 | Windows tester beta

GitHub main and core-source-port and the local v1.0.7 branch reached 5b28fdd, including stable v1.0.96 and subsequent graphics fixes. The integration combines character choices with the Newer story protocol. The compact room file now omits the fixed four-byte version before encoding. A full save uses at most 729 characters, leaving space for a four-seat roster.

The extracted ZIP passed clean base setup, automatic campaign discovery, native patching, corrupt archive rejection with the installation preserved, manual archive and patched image selection, and restart. The installer left the inputs unchanged. The staged Godot resource check loaded 382 resources on retry after an initial timeout.

The following checks used automated controller inputs and test instrumentation on one Windows PC. The older 1-1 recording wiped both locally and across four processes. After changing only the inputs, a fresh native replay of tools/routes/A01_1_199.txt earned normal exit 08 and returned to the map in 4,100 ticks with zero bad rollbacks.

Four isolated UDP profiles then cleared 1-1 with simulated 20 ms delay, 3 ms jitter and 0.5% packet loss. Each received personal credit and a matching shared story. Host and guests recorded 433, 418, 411 and 423 corrections respectively with zero differences and zero repairs. The story digest was 90bcf0d323e39c8ae17ab162aee87799a2f64279480ac832057b608c07a007da.

A guest story then hosted a second four-process run using A01_1_rehost_199.txt. All four received personal credit for replaying 1-1 with zero differences or repairs. The original story stayed unchanged. All three guests resumed solo with the clear intact and their ordinary saves unchanged. The resulting shared block digest was 1393c69791c0b4d9ea93aeaf2ce472e93f2f6f14e25c698edde9fe12c543829c.

The old 1-2 recording failed on this build. Revised controller inputs in A02_1_199.txt cleared both areas from the 1-1 guest save in 5,125 ticks, earning mask 0x0A (normal exit and second Star Coin) with zero bad rollbacks. No game code changed. A separate rehosted run with four UDP processes under the same network conditions reproduced the exit and award. Each profile matched the native story block, with zero differences or repairs. All three guests resumed solo. See NEWER_PAIR_NETWORK_199.jsonl in the source tree for the input and story block hashes and per-peer counts.

The CSV records earlier builds. All 80 normal exits have historical four-profile evidence, with 1-1 and 1-2 reconfirmed on build 199. Upgrade, full progression, secret exits, collectibles, the ending, controller coverage, visual and audio parity, reconnects and play over the public internet remain unverified on this build.

## Windows build 198 | Untested

Adds a 734-byte maximum for the encoded room file, including its format marker and checksum for dense saves. The native reader still accepts the original zero-run format. Interrupted story updates use a receipt for the previous and next file contents. When an already changed story is detected before a save, a separate history entry keeps the new continuation. Simultaneous writes from separate processes are not locked.

No launch, gameplay, rehosting, clean installation, network or regression checks ran for this build. Prior course results remain historical. GitHub main 0815aa81 and core-source-port a404f4c are integrated. Local v1.0.7 matched a404f4c and the latest stable release was v1.0.93. DLSS is omitted because the NGX SDK is unavailable.

## Windows build 197 | Untested

The cannon launch now records the destination before the map transition clears the normal course award. Personal credit applies it at the corresponding cannon. The map updates world connections on arrival. The cannon can reset after losing a rider before the fade.

No launch, gameplay, network, regression or clean installation checks ran for this revision. The historical clear counts below belong to earlier builds. Current source includes GitHub main 0815aa81 and core-source-port a404f4c. The local branch v1.0.7 matched a404f4c and the latest stable release was v1.0.93. The Windows package omits DLSS because the NGX SDK is unavailable.

## Build 196 | Untested

This revision changes Newer Quick Play checkpoint transfer, checkpoint voices, Dragon Coin state and personal map credit. The native link is version 14. Keep all files together and use matching builds. At packaging, main 0815aa81 and core-source-port a404f4c were already integrated. The local development tip matched a404f4c. Stable remained v1.0.93.

No gameplay, network, regression, clean installation or hardware tests ran for this revision. Older clears across builds do not establish 80 four-player clears on this version. This release targets Windows only.

## Build 195 | Untested

The code now records confirmed Quick Play story events on a separate channel for guests and hosts. The build includes a new native frame layout. Keep the executable and libraries together. No launch, gameplay, network or regression tests were run for this revision. Local native development and GitHub core-source-port were at a404f4c, main at 0815aa81, and the stable release was v1.0.93 at packaging time.

## Build 194 | Untested

The latest changes cover shared credit recovery, airborne cart ownership, Hammer equipment installation, reconnect handling and Quick Play campaign selection. No gameplay or multiplayer tests were run for this build. The mobile preview changes are source only. GitHub main 0815aa81 and core-source-port a404f4c are in this branch. The latest stable tag observed was v1.0.93.

## Build 193 | Untested

Packaging only. No gameplay, network or interface tests were run for this revision. Earlier results below apply to the named builds.

## Build 192 final castle

The repaired H12_1_192 route reached the ending after 32,406 frames with four local controller slots. See NEWER_H12_LOCAL_192.jsonl. Five distinct local normal clears and two four-profile UDP clears (1-1 and 1-2) are documented on this build. The interrupted final castle network run is excluded.

## Build 192 | Internal testing only

Includes the upstream optional Toad model loader through a404f4c. No model pack is distributed. The graphics test completed 83 built-in checks. The headless UI suite reported 922,633 assertions passed and zero failures, with the same shutdown warnings noted below. The native decoder, shared cart, adapter protocol and link tests passed. An unmodified single-screen gameplay capture at World 8-A frame 1495 shows four riders without any custom model pack. Rendering with a real external model pack remains unverified.

Build 192 reproduced the saved four-controller results for 1-1, 1-2, the World 8 tank course and World 8-A. Four local UDP profiles also passed 1-1 followed by 1-2, including the guest story handoff. See NEWER_PAIR_NETWORK_192.jsonl. These checks do not cover all 80 courses on this version.

## Build 191 | Internal testing only

Merged upstream through 98c5991 including the wider shared camera, teammate bounce visuals, flagpole wait and optional Windows updater. Beta installs suppress stable release checks and refuse stable replacement. The upstream and beta UI tests ran headlessly with 922,625 assertions passing and zero failed. Error-path tests produced diagnostic output. The dummy renderer reported 5 materials, 5 shaders, 23 CanvasItems and 57 ObjectDB instances at shutdown. Native decoder, adapter protocol, shared cart and link checks passed. No NGX SDK was present for DLSS.

Fresh local four-seat controller replays earned normal exits on 1-1, World 8-A and the World 8 tank course. The tank clear also earned the first two Star Coins. The final castle recording missed on this build. At tick 1065 the second player was at x=529 instead of x=722 after the new camera and recall timing. The team lost the attempt in the first area. Another approach reached the next section through the door but lost the attempt there. World 1-2 also missed with the old controls from the new World 1-1 save. Earlier evidence is historical. Do not use it as a current-build pass count.

Revised World 1-1 and 1-2 routes passed locally and on four independent local UDP profiles in sequence. The first network comparison had incorrectly used the build 190 reference. All four files matched the new local build 191 story. A fresh run against that reference passed. The World 1-2 session used the resulting first guest story. See NEWER_A01_NETWORK_191.jsonl and NEWER_A02_NETWORK_191.jsonl. Both earned the normal exit without Star Coins. No Internet test was run.

A separate build 191 local audit reproduced three of the 80 recordings chosen by the audit tool. The matched courses were 1-1, World 8-A and the World 8 tank course. The 77 misses included an earlier 1-2 recording. The linked rerun above used the revised recording instead. See NEWER_REPLAY_191.jsonl. The single-worker recovery pass on build 190 repeated 76 earlier misses with automatically generated inputs. It recovered 1-2 locally. The other 75 need targeted input or gameplay work.

## Build 190 | Release status

**Internal testing only.** Two of 80 existing normal exit recordings reproduced the expected story on this revision. World 8-A and the final castle both matched. The other 78 missed the required exit bit. None of these misses counts as a current clear. They do not establish that players cannot finish those courses. See NEWER_REPLAY_190.jsonl for the route and executable hashes.

This local audit replayed four controllers from the map with the recorded starting saves. Each course ran independently. Earlier UDP clears remain historical. On the World 8 tank route the same controller inputs start from the same positions but the characters spread out differently by frame 810. Revised inputs reached the boss, where the pipe transition was 22 frames later. Check each miss against actual gameplay before deciding whether to repair the game or its recording.

After that first audit, revised recordings for World 1-1 and the World 8 tank course passed locally and over UDP. The tank route took 12,208 frames and earned 0b after a 22-frame pipe timing adjustment and revised boss jumps. Two characters survived the battle. A separate World 1-2 recording passed locally from its earlier guest story. These are independent replays. They do not establish a continuous game. The recovery tool keeps the search and fresh replay in separate folders and reports only local results.

All six isolated installation cases passed on the initial build 190 archive. The extracted Windows game passed 2,160 automated layout cases across six graphics choices. Those checks use headless geometry and do not validate rendered effects or audio.

## Build 190 | Shared minecart presentation

Three or four seated players draw at five eighths of their usual scale with their feet aligned to the rotated cart rim. Simulation, jump ownership and the original seat coordinates are unchanged. One or two riders keep their usual scale. The standalone cart test checks all 16 occupancy masks and 630 rollback frames. World 8-A frames 1495 and 1530 show the four riders on flat track and a slope in the native framebuffer. All 119 diagnostic samples through tick 1772 matched the previous build, as did the co-op checksum. Full process state hashes differed. The full local replay earned 08 for cell 186 and returned to the map at tick 6257 with no bad rollbacks. This is a local replay. The latest four-process result for that course is from build 188.

## Build 189 | Final castle and ending

The team has cleared all 80 normal exits individually across builds. The last course used 32,006 controller frames from the earned World 8-A guest story. Four Windows processes on one PC ran over UDP with independent profiles, delay, jitter and simulated loss (20 3 0.005). The team reached the rescue, credits and save prompt and earned 08 for cell 187. The peers reported 4,862 rollback corrections and one wait in total. All four saved the same story as the local replay. See NEWER_H12_NETWORK.jsonl.

The first comparison failed because guest solo map initialization reduced the running score by 50,000 and marked the castle seen. The host was still on the ending screen. The repeat preserved every original network save and opened an exact copy in a separate solo profile. Each guest had to retain the clear and preserve personal progress. The network comparison still requires byte equality.

Build 189 includes the Wii U door ledge fix through 3b5bf1f. The headless UI suite reported 920,947 checks with zero failures and shutdown resource warnings. Live rendering, audio, physical devices, wide-area multiplayer and a continuous clear on the latest build remain unverified.

## Build 188 | Local 1.0.94 integration

Includes 3a2886f from the local development branch. GitHub main was still at 0815aa8 when checked. This is an experimental integration, not a published upstream release.

The Windows build linked the portable, co-op, visit and network test executables. Patch decoder, adapter, shared vehicle and link checks passed. The UI suite found a style button spacing failure at 2034 by 1398. After adjusting the button height, 920,947 assertions passed with no failures. The dummy renderer reported leaked resources on shutdown. A separate clean export exposed a Hybrid shader preload error. Loading it on first use allowed staging, import, script load, export and base setup to pass. This does not verify live Hybrid graphics or gameplay.

The extracted Windows archive passed base setup, native offline archive import and a second launch without arguments to setup. The campaign hash matched the expected 1.19 image and both source files were unchanged. This checks setup only. The separate four-process UDP replay of World 8-A passed again on the merged code with 717 rollback corrections and no waits. The adventure hash matched build 187. See NEWER_H10_NETWORK_188.jsonl.

The final castle passed a 32,006-frame local native controller replay on build 188. From the World 8-A guest story the four-seat team entered from the map, traversed areas 173, 174, 173 and 175, defeated Bowser Jr. and lured Bowser through the bridge. Only one character was active at the end of the chase. All four returned in rescue room 184. The switch fired and the game ran the playable credits in area 140 before reaching the save prompt in scene 12. No input was supplied during the credits challenge. Cell 187 earned normal exit mask 08 without star coins. A shorter trace ending during the credits earned the bit but failed certification as intended. The verifier still requires scene 9 on other courses. The adaptive search previously reported a stall after a pipe because it compared different rooms. A repeat with the area-aware distance check continued past that pipe.

All 80 normal exits have passed local controller replays across builds. This is not a single clean playthrough on the latest revision. Build 189 subsequently passed the final castle UDP test.

## Build 187 | World 8-A normal exit

The previous input trace missed the brick floor. The powered-up player now takes a short run-up and breaks through. The revised cart inputs account for boarding acceleration. Starting with the verified H08_1 guest, the local four-controller run entered H10_1 from the map, traversed areas 169, 170 and 169, recorded mask 08 for cell 186 and returned to the map in 6,257 frames. The group lost one life. Some riders temporarily left the cart around a warp and a jump. The clear does not establish correct rider behavior throughout.

Four separate local UDP processes used timed controller input with delay settings 20 3 0.005. Each reported zero differences, zero repairs and one wait. Corrections by seat were 172, 181, 181 and 186. All four shared story hashes matched the local result. The rehost and guest solo resume checks passed. See NEWER_H10_NETWORK.jsonl and tools/routes/H10_1.txt in the source tree. This was automated native gameplay on one PC. It does not establish a remote internet clear or verify the packaged launcher. The new guest reached the castle on the map and entered area 173. A full H12 clear remains open.

## Development build 187 | Graphics integration unverified

Rebuilt the graphics extension and Vulkan layer from the same checkout as the game core with the pinned Vulkan 1.4.357 headers. The native layer exports vkNegotiateLoaderLayerInterfaceVersion. The Windows exporter checks the graphics revision and compares both staged graphics binaries with the current build. The optional NVIDIA NGX SDK was absent, so this package omits DLSS. No gameplay, presentation timing or physical GPU checks were run.

## Development build 186 | Gameplay unverified

The Windows native library compiled with shared carry release for the final gate, arena, rescue and scripted credits. The rescue now tracks active participants for lineup changes and waits if all seats are returning. The online checksum includes the rescue participant mask and counters retained during playable credits. On a direct exit to the map, the code refreshes the save cache after restoring the party. No gameplay, network, rendering or save-persistence checks were run for these changes. Use matching builds on every peer. H10 and H12 remain open.

## Development build 185 | Gameplay unverified

The native core compiled with shared pursuit height, dive origin, velocity and fractional coordinates in the chase checksum. The dive draws one random offset per simulation step, independent of active player count. No new gameplay, rendering, listening or network results. Earlier clears do not verify this build. H10 and H12 remain open. Use matching revisions on every peer.

## Development build 184 | Gameplay unverified

The older build 160 four-seat encounter trace recorded a 288-pixel view starting at x=925 on step 4710 during the barrage before pursuit. The mounted H12_3 arena starts at x=976 and ends at x=3344. The old trace came from a direct encounter probe. It does not establish a course clear.

This revision uses the arena position for horizontal scroll and zoom. It retains vertical tracking and shake, caps the movement limit at the right wall and excludes players in the other room from targeting. The sound driver now adjusts the existing sequence layers during the roar and approach to the last bridge. These changes are based on the supplied room geometry and the earlier public encounter source. Camera alignment, audio levels, rollback, natural entry and a complete four-profile run remain unverified.

## Development build 183 | Gameplay unverified

The campaign uses state_checksum for its live network comparison. That path now reads each configured player's state, the temporary campaign credit and adventure records, and the cart, midpoint, chase, sky and credits state in Newer DS levels. Personal saves and individual credit settings are excluded. The separate coop_hash diagnostics now include later seats even when an earlier seat is absent. Neither change proves a synchronized run.

Before release, compare four separate profiles after correcting late inputs across a boarding, enemy hit, room change and map save. Repeat with a carrier in each seat, an empty earlier slot, distinct personal credit settings and a guest rehosting the saved story. Confirm that identical peers produce no spurious differences. Check the two-player separate-camera case as well. No gameplay or network tests were run for this revision.

## Development build 180 | Gameplay unverified

The H10_1 build 160 local replay reached the map at step 6228. The separate UDP host log stops at tick 5066 without a completion record. It does not establish the cause of the interruption. The newer cart rebound and final duel changes require fresh four-profile runs. Older runs cannot establish either result.

## Development build 179 | Gameplay unverified

Shared adventures now save the last castle before the credits and the completion flag when the ending prompt opens. Solo continuation uses the independent story chip and requests mirrored writes at the same map checkpoints. Ordinary offline files do not request this mode. Solo and Host validate the campaign and recheck the story with backup recovery at selection time.

No game or regression tests ran on these changes. The native build includes a matching extension and game executable. Check crash recovery, write failures, the two final snapshots, rollback, late inputs, and continuing solo before rehosting. Older four-profile results do not cover this build.

## Build 178

The H12_3 celebration now tracks which seats are grounded and posing, clears lingering flames and keeps the shared timer advancing when the original grounded player leaves and a remaining active player is airborne. The clock still waits for the first landing. The pose mask participates in the multiplayer state hash. No four-player, rollback, visual or full-clear results are available for this change.

## Build 177

The solo castle scene now requests the other character's model and idle animation on command 21, without registering another player. Existing multiplayer seats keep their own actors. Command 24 requires 300 credits coins and holds the sequence for the win animation. Check the 299 and 300 boundaries, including a late corrected input. The companion has no separate controller or collision.

The castle screen now uses the additional 128 tiles from mounted file 2868. The character ceiling follows each view. Power, reserve, lives and score are restored again when the save panel initializes, after player destruction. No gameplay, visual, audio, save or network checks ran on these changes.

## Build 176

The native ending now requests G06_3 after the rescue. The supplied 1.19 file contains the initial entrance and nine numbered entrances in flat area 140. Its command stream opens eight control windows. Build 176 reads these commands, changes scenery and control state, uses the alternate movement tables for the third section, and sends the party to the existing save panel at the end. This is source and data evidence only.

No playback, rollback, save or multiplayer checks ran for this change. Verify all nine transitions, the castle framing, animation choices, low gravity, music continuity and party state after saving. Loading the area again for each transition can change fade duration. The closing lineup uses a fixed 24-pixel spacing for additional players. Build 176 did not yet load the solo companion.

## Earlier builds

Build 174 changes first-launch file pairing, moving actor activation, depth, pickup persistence and credit scenes. The Windows core compiled and linked. No gameplay, setup, listening or visual review ran on these changes. Earlier multiplayer results predate the new activation distances. The ending still lacks interactive player movement and victory animations.

Build 173 changes room audio and effect selection. Source inspection identified 57 markers and 12 referenced three-file sets in the local 1.19 data. These counts do not establish correct playback. No audio or gameplay checks ran for this export.

Build 171 adds bonus pickup types beyond Dragon Coins. The counts in Compatibility.txt come from course records. They do not demonstrate that every pickup can be reached, drawn or awarded correctly.

The moving lava implementation changes two routes, G08_2 and H12_1. Earlier clears predate this hazard. No fresh gameplay evidence establishes that these routes are clearable or visually correct in this build.

Build 169 adds scripted enemy, collectible, projectile and effect spawns. Confirm that events fire once per activation or repeat at the authored interval and that a checkpoint reload or rollback does not duplicate rewards. None of these new behaviors has been tested in play.

This build changes movement timing for both characters in Newer DS. Earlier controller recordings may take different paths. The new electric hazard behavior in H12_2 and spin platform alignment in G10_1 have no fresh gameplay results. No startup or play checks ran during this export.

The new checkpoint behavior has no four-player gameplay results yet. In particular, confirm that the first E08 checkpoint returns all players to entrance 14 in area 1, the next checkpoint advances the restart, and either G09_2 flag works from a clean start.

The four-player results below predate the new weather, projectiles, springboards, minecart camera, opening, credits and final battle code in 993743d. This package has no fresh gameplay or installation results. Keep all peers on the same ZIP. The earlier tester build 160 is a separate package.

## Historical replay coverage

Build 155 tested 75 prior normal-exit recordings locally from their saved starting points. Twelve reproduced the same story, four reached the exit with different story data and 59 missed their recorded exit. This is a controller regression audit. It did not run a connected campaign or verify internet play. The recordings cover different branches and some branches spend different amounts of currency. See NEWER_REPLAY_155.jsonl for the exact tested routes, including alternate recordings. A02 and A03 used repaired inputs during this audit. Subsequent UDP retests of A01, A07, B01, B08, G01 and H01 supersede their misses. The D10 shortcut was also tried separately on build 157 and missed the exit after pipe spacing changed. Its revised four-profile result supersedes that miss. Do not treat the historical total as a pass count for the latest build.

On build 158 a direct four-seat final encounter probe loaded both models, reached the first fight and registered two damage thresholds. A separate direct rescue test used the ground-pound switch and checked the four-player line-up with two-step rollback. These tests do not establish a playable ending. The boss's attack timings, collisions, chase, audio and final fall require further comparison.

## Windows native checks after merging 1.0.93

GitHub main and release v1.0.93 both pointed to 0815aa8 at the upstream check. The beta includes that commit. The merged UI and confirmed-session fixes passed 914,055 headless UI checks, 36,283 core checks, 55 save checks and 163 Hammer reserve checks on build 153. Microphone testing was excluded. Godot reported leaked objects and render resources at shutdown. The deliberate crash-handler probe is part of the test suite.

Build 155 includes the shared cart fixes and a camera correction for the final castle lift. The focused camera test passed and a four-seat controller test reached the second room at frame 3,181. This does not establish a castle clear. The Windows patch decoder, shared vehicle, simulated adapter and link tests passed. These checks do not cover public internet conditions or physical controllers.

## Windows native checks through 6c5bcea

The Windows branch includes the widescreen enemy changes, the completed-save layout and pause-menu corrections. On the earlier ee400c3 merge the muted headless suite passed 829,869 UI checks, 36,191 core checks, 51 state checks and 163 Hammer reserve checks. The microphone test was excluded. The crash in the crash-handler test is intentional. Godot still reported leaked objects at shutdown. The subsequent HDR options test passed 39,361 checks after merging e79b9f0.

The build with the first World 8 castle cannonball support and the widescreen fix passed the native actor, shared vehicle, patch decoder, GameCube adapter simulation and link tests. This does not verify every cannonball, a physical adapter, HDR output or every level.

## H11 normal exit

All four peers agreed on the clear and second Star Coin after the cannon and boss particle fixes. See NEWER_H11_NETWORK.jsonl.

## H05 normal exit

The route from the bridge boss crossed the final platforms. Four UDP profiles agreed on the exit and first Star Coin. See NEWER_H05_NETWORK.jsonl.

## F08 normal exit

The party resumed from the World 6 castle guest save, opened the paid side path and reached the flag with all four characters. All four UDP profiles agreed on the normal exit and first Star Coin. See NEWER_F08_NETWORK.jsonl.

## H06 normal exit

A 10,985-frame replay crossed areas 162 and 163 and returned to the map. Four UDP profiles agreed on the normal exit. See NEWER_H06_NETWORK.jsonl.

## A02 replay after 1.0.93

The revised 4,001-frame route takes the upper path through areas 3 and 4. Four local UDP profiles agreed on the exit and the story. See NEWER_A02_RETEST_NETWORK.jsonl. This replaces the earlier normal recording without increasing the historical count.

## H01 replay after 1.0.93

After adjusting the first jump, the descent and the return from the staggered pipe, the route passed areas 151, 152 and 151 from the World 6 castle guest save. Four local UDP profiles agreed on the exit and the story. See NEWER_H01_RETEST_NETWORK.jsonl. This replaces the earlier normal recording without increasing the historical count.

## G01 replay after 1.0.93

The route adjusts the bridge approach and jump timing for the revised starting positions. Player four finished the course. Four local UDP profiles agreed on the exit and the story. See NEWER_G01_RETEST_NETWORK.jsonl. This replaces the earlier normal recording without increasing the historical count.

## A03 replay after 1.0.93

The revised controller trace passed from the previously earned 1-2 save. Four local UDP profiles agreed on the exit and the story. See NEWER_A03_RETEST_NETWORK.jsonl. This replaces the earlier normal recording without increasing the historical count.

## H07 normal exit

The 6,615-tick recording crossed areas 164 and 161. Four profiles agreed on the normal exit and the guest passed rehosting and solo resume. See NEWER_H07_NETWORK.jsonl.

## A07 replay after 1.0.93

Replayed the revised four-controller route from an earned campaign save. Four local UDP profiles agreed on the exit and the story. See NEWER_A07_RETEST_NETWORK.jsonl. This replaces the earlier normal recording without increasing the historical count.

## B01 replay after 1.0.93

The revised route crossed the room transition and earned the normal exit. Four local UDP profiles agreed on the exit and the story. See NEWER_B01_RETEST_NETWORK.jsonl. This replaces the earlier normal recording without increasing the historical count.

## A01 replay after 1.0.93

The revised route passed the brick wall and earned the normal exit from a new story. Four local UDP profiles agreed on the exit and the story. See NEWER_A01_RETEST_NETWORK.jsonl. This replaces the earlier normal recording without increasing the historical count.

## B08 replay after 1.0.93

The repaired castle recording reached the boss through all three rooms and earned mask 0x09. Four local UDP profiles agreed on the exit and the story. See NEWER_B08_RETEST_NETWORK.jsonl. This replaces the earlier normal recording without increasing the historical count.

## Final castle fireball check

A direct four-controller test in the final room reached the chase. The frame at tick 4700 showed only the upper-left quarter of each falling fireball on build 159. Build 160 samples the full 32 by 32 image. A rendered replay confirmed the complete sprites at tick 4700 and the end of this volley by tick 4830. The input sequence survived the duel and the first attack sequence. This does not establish a complete fight or castle clear.

## Same-room pipe regression

Use search_course.py with the mounted expansion, B02_1 guest save (SHA-256 bea80158bee361477a76f79cc6696f9c778bae1d2f0d31e93b137f3621cc6fe5), tools/routes/B03_1_pipe_probe.txt and a fresh output directory. Expand the controller changes first with check_coop_story.expand_route. With four controllers, P1 remains at x1432. P2 reaches x1632 before the upward exit. At frame 3841 build 158 moved P2 sideways to x1432. With the same inputs build 159 held x1632 through frame 3886, emerging at y561. After the fix, the A07, B01 and B08 four-controller replays reproduced the same story hashes as their four-profile network runs on build 158. The adapter and link tests passed. This short probe only tests pipe alignment. It does not finish the course.

## H08 normal exit

Build 159 replayed four controller inputs from the H07 guest save through areas 165 and 166. Four local UDP profiles agreed on the normal exit and story with simulated latency, jitter and loss. See NEWER_H08_NETWORK.jsonl.

## B03 replay after 1.0.93

The repaired route crossed both switch groups, returned through the last pipe and reached the flag. Four local UDP profiles agreed on the exit and the story. See NEWER_B03_RETEST_NETWORK.jsonl. This replaces the earlier normal recording without increasing the historical count.

## D10 replay after 1.0.93

The repaired 4-Castle shortcut ran for 11,989 ticks. It visited all six rooms in order, opened the underwater gate, brought all four players into the boss room and returned to the World 5 map. Four local UDP profiles agreed on the exit and the story. See NEWER_D10_RETEST_NETWORK.jsonl. This replaces the earlier normal recording without increasing the historical count.

## B07 replay after 1.0.93

The new recording visits all three rooms and earns the exit plus the third Star Coin. Its story differs from the earlier exit-only recording. Four local UDP profiles agreed on the exit and the story. See NEWER_B07_RETEST_NETWORK.jsonl. This replaces the earlier normal recording without increasing the historical count.

## Retesting after player contact changes

The totals below count historical four-peer clears. A separate local audit on build 142 replayed 57 earlier recordings from the same earned guest saves. Of these, 27 reproduced the story exactly, four reached the exit with changed story data and 26 missed the recorded clear. A missed recording requires investigation and does not by itself prove that the level cannot be completed. This audit did not repeat the UDP checks.

4-Castle subsequently passed with a repaired route locally and on four UDP peers. The following recordings still need follow-up from that audit.

* Missed clears — G09_1, F02_1, E10_1, E08_1, E03_1, E02_1, E01_1, D05_1, D03_1, D02_1, D01_1, C08_1, C06_1, C05_1, C04_1, C03_1, C01_1. A01_1, A02_1, A03_1, A07_1, B01_1, B03_1, B07_1 and B08_1 were repaired and reverified after the 1.0.93 merge.
* Changed story — C02_1, B02_1, A08_1, A06_1.

## Windows beta 136

Includes the local hotfix branch through 453c6d5. Four isolated UDP profiles verified 6-Tower, 6-3, 6-4, 7-Tower and 7-4 after the player-contact change. Earlier route totals include earlier builds. The two latest runs used separate peer groups in parallel. Network checks use simulated delay, jitter and loss on one Windows host. They do not test home routers or Internet matchmaking.

The beta 136 core also adds per-player boost panels for the timed tower. Full route verification remains open. Before the panel change, the muted headless checks passed 834,323 UI assertions, 36,180 core checks, 51 save-state checks and 163 Hammer reserve checks. The UI process still reports resource leaks on shutdown. Hardware HDR, GPU output, real controllers and audio were not checked. Newer quick saves have their own eight slots. Online sessions do not allow state restores.

## Scope

Windows beta on feature/coop-progress-newer-ds, based on the requested 993dd48. The existing four-player implementation and menus were merged from local work at f3ddfa6, d668ece and 4d81545. The other working trees were left alone. Profiles, logs, native images, generated data and test frames stayed outside the source tree. All tests used background execution and dummy audio. Microphone and live USB controller access were disabled.

**The campaign is incomplete.** Forced area loads, short controls tests and online opening-level sessions cannot certify completion. The initial A01_1 bots ran out of lives. A later four-controller run with timed jumps reached the normal exit from a fresh map and recorded mask 08. It did not earn any star coins. The next five normal exits also passed from successive guest saves. The 1-A branch also passed over UDP. The castle, 2-1 and 2-2 passed both locally and over UDP. 2-3 passed locally and on four UDP peers. 2-4 passed on four controllers and four local UDP peers. The tower, 2-A and 2-6 also passed. 2-5 and the World 2 castle also passed, completing all 17 normal exits in the first two worlds. World 3 added 3-1, 3-2, 3-3, the tower, 3-A, 3-B, 3-C, 3-Ghost House and 3-Castle. The World 5 cannon branch added 5-1, 5-2, 5-Tower, 5-3 and 5-Ghost House. That makes 80 of 80 normal exits verified across builds. Verified totals by world are World 1 (8), World 2 (9), World 3 (9), World 4 (10), World 5 (10), World 6 (11), World 7 (11), World 8 (12). A full continuous run and a 100 percent save remain open.

## Windows beta 128

Includes local 1.0.92 changes through 12cf4bc including the World 6 ledge and Wii U style fixes. The native rebuild passed patch decoder, cart, adapter and link tests. The 6-2 simultaneous cannon entry replay, 6-A and 7-2 matched on four isolated UDP profiles. The 6-3 volcanic shower test confirmed four players passed below the breakable floor from a direct area start. The 6-3 full exit remains open.

## Windows beta 126

Includes the public 1.0.91 release and the local 1.0.92 base through 7a76589. The native rebuild passed the patch decoder, shared cart, adapter and link tests. The headless suite through bef1ace passed 828,740 UI checks, 36,162 core checks and 163 Hammer reserve checks. The UI harness reported resource leaks at shutdown. The core suite includes an intentional crash recovery exercise. The curved pipe rendering change in 7a76589 landed after that suite and before the 7-1 UDP clear. Visual inspection of that change is still open.

## 4-6 pipe regression

Run `tools/check_newer_pipe.py IMAGE GUEST_SAVE` with the mounted campaign and the 4-5 guest save. At frame 1,920 the active player had reached the lower room but the other three still referenced the upper room. The previous poison actor at y=496 kept the contact surface at y=504. After the shared-view fix all four room IDs were 1 and the active poison actor at y=1,008 set the surface at y=1,016. The prior log failed this check and the corrected native replay passed. Fresh local replays of 4-4, 4-Ghost House and 4-5 still passed after the change. The pipe check alone gives no exit credit.

## 4-5 on local 1.0.92

The 6,304-frame input replay started from the ghost house guest save. All four players entered. One character was active through much of the cave. Four returned to the surface and two were active at the end. The team earned the normal exit without Star Coins. The local four-process UDP replay verified the same story with simulated latency, jitter and loss. See NEWER_D05_NETWORK.jsonl.

## 4-6 on local 1.0.92

The 4,550-frame replay started from the 4-5 guest save. All four entered and one character remained active through the lower room. A ground pound lowered the hill. The team earned the normal exit without Star Coins and four local UDP processes verified the story with simulated latency, jitter and packet loss. See NEWER_D06_NETWORK.jsonl.

## 5-4 on local 1.0.92

The 4,450-frame four-pad replay started from the World 5 Ghost House guest save. All four entered and slot 2 finished the stage. Four separate local UDP profiles with simulated delay, jitter and packet loss saved the same story as the independent replay. See NEWER_E04_NETWORK.jsonl.

## 4-Castle on local 1.0.92

The 11,707-frame replay resumed from 4-6 and visited rooms 85, 128, 181, 85, 128 and 86. All 16 underwater switch flags activated. Four characters entered the final room, triggered the bridge sequence and unlocked World 5. Four local UDP profiles matched the independent story under simulated network impairment. The old underwater background showed 4,492, 11,880 and 13,612 magenta pixels at ticks 4600, 4950 and 5050. The fixed replay had zero at all three ticks and both control frames. Use tools/check_newer_castle_bg.py with --controls on those captures. These samples do not establish full visual parity. See NEWER_D10_NETWORK.jsonl.

## 4-A on local 1.0.92

A 6,317-frame route spent five coins at the gate and earned Star Coin 1 plus the normal exit. Four entered and one finished. Four local UDP profiles confirmed the same story as the four-pad replay from the 4-Tower guest save. See NEWER_D07_NETWORK.jsonl.

## 5-A on local 1.0.92

After taking the two-coin secret exit on 2-3 and the 2-A cannon branch, the team spent five coins to unlock 5-A. All four entered. One finished the 8,398-tick route. Each of the four independent local UDP profiles matched the locally verified completion. See NEWER_E05_NETWORK.jsonl.

## 5-Castle on local 1.0.92

The original particle bank had 30 emitters. The boss needs entries 32 and 33, so the expansion uses the SandWorm bank. Two intro regression routes checked that the door cannot trap the other players and the timer resumes after the team introduction. Four entered the final room and two were active at the end. A 7,625-frame replay from 5-4 returned to World 7. Four local UDP profiles confirmed the same story. See NEWER_E10_NETWORK.jsonl.

## 6-1 on local 1.0.92

The four-pad replay from the World 5 cannon guest used F01_1_coins1 and returned to the map after 6,597 ticks with the first Star Coin. One character was active at the goal approach. Four local UDP profiles confirmed the same story. See NEWER_F01_NETWORK.jsonl.

## 5-B on local 1.0.92

The 5,939-frame route starts from a 5-Tower guest save, spends five Star Coins, crosses the rotating platforms and ice pillars, and revives a defeated teammate at 100 coins. One player finishes. All four local UDP profiles matched the saved story. See NEWER_E06_NETWORK.jsonl.

## 5-C on local 1.0.92

From the 5-B guest save, the 5,635-frame run activated both switches and returned to the map. All four players reached the flag and all four local UDP profiles matched the story. See NEWER_E07_NETWORK.jsonl.

## 7-1 on local 1.0.92

Fixed a stale platform contact that caused a native crash at step 2928. The original 3,010-step reproducer now completes with zero bad rollbacks. From the 5-Castle guest save, four players entered 7-1 and player two finished. All four local UDP profiles matched the story. See NEWER_G01_NETWORK.jsonl.

## 6-2 on local 1.0.92

The four-controller run traversed areas 109, 118, 110 and 109. The original run used player one alone for the launcher. Build 128 repeated the clear with all four pressing down together. The team reached the flag and all four UDP stories matched after 7,834 frames. A rider could lose all upward velocity to teammate contact. The simultaneous-entry reproducer stalled at y=1984 before the fix. Afterward the third player launched, all four reached the upper room and the final saved story matched the original run. See NEWER_F02_NETWORK.jsonl.

## 7-Ghost House on local 1.0.92

All four players reached the flag after six room visits. The 7,820-frame run earned the normal exit and the first two Star Coins. All four local UDP peers matched the saved story. See NEWER_G09_NETWORK.jsonl.

## 6-A on local 1.0.92

The 7,439-frame route used a guest save after the World 5 cannon and paid five Star Coins. Four players entered and one reached the flag after the two switches, asteroid crossing and pipe transition. The third Star Coin and the normal exit persisted on four profiles. See NEWER_F07_NETWORK.jsonl.

## 7-2 on local 1.0.92

Using the 7-Ghost House guest save, four players entered and player four finished. The 4,480-frame route returned to the map and matched across four UDP profiles. See NEWER_G02_NETWORK.jsonl.

## 7-3 on local 1.0.92

The 4,680-frame route started with four players. Players one and four used a team jump to activate the bridge switch, and player one reached the exit. All four local UDP profiles matched the saved story. See NEWER_G03_NETWORK.jsonl.

## 7-Tower on local 1.0.92

The 7-3 guest entered both rooms. After the spike controller fix all four reached the boss, with three stomps from P3, P2 and P3. The four UDP profiles agreed on the story and guests resumed solo. See NEWER_G10_NETWORK.jsonl.

## 6-Tower on local 1.0.92

The zero-life 6-2 guest cleared rooms 122 and 123 using 12,374 ticks of controller inputs. All four reached the boss room. Three hits and braking at the edge led back to the map. Four UDP saves matched the native story, including guest solo resume. See NEWER_F09_NETWORK.jsonl.

## 6-3 on local 1.0.92

The 6-Tower guest cleared the volcanic route through areas 111, 112 and 111. Four UDP profiles agreed with the native save. The separate actor regression checks that falling volcanic debris breaks the floor. See NEWER_F03_NETWORK.jsonl.

## 7-4 on local 1.0.92

The 7-Tower guest cleared areas 134 and 136. The four UDP profiles agreed on the story after returning to the map. See NEWER_G04_NETWORK.jsonl.

## 6-4 on local 1.0.92

The 6-3 guest replayed 5,799 ticks with four controllers. One player survived to clear the course. All four UDP profiles stored the same story. See NEWER_F04_NETWORK.jsonl.

## 6-Tower 2 on local 1.0.92

Four controllers completed the timed sprint from the 6-4 guest. All UDP peers matched the story and earned mask 0x0c for the exit and third Star Coin. The flag now stays within the active camera as boosted players move ahead. See NEWER_F10_NETWORK.jsonl.

## 6-6 on local 1.0.92

The 6-5 local guest cleared areas 116 and 117. One player completed the route. The four UDP profiles agreed on exit credit and the story after rehosting. This test used a locally earned 6-5 guest, independent of 6-5 network verification. See NEWER_F06_NETWORK.jsonl.

## 6-Castle on local 1.0.92

Four peers cleared rooms 126 and 127, earned exit and coin credit (0x0a) and reached World 8. Review player three at x552 near the battle gate. The party clear does not establish unrestricted movement for that player. See NEWER_F11_NETWORK.jsonl.

## 7-5 on local 1.0.92

All four controllers entered the cave and returned outside after the event-triggered giant beetle fix. Player two finished. Four local UDP profiles agreed on normal exit 0x08, rehosting and solo resume. See NEWER_G05_NETWORK.jsonl.

## 6-5 on local 1.0.92

Use --take F05_1_shortcut after the second tower. Player two survives the middle section and clears the spring jump. The original F05_1 route supplies the local guest used in the separate 6-6 test. Only the alternate route passed four-process testing here. See NEWER_F05_NETWORK.jsonl.

## 8-1 on local 1.0.92

Started on the World 8 map earned by clearing 6-Castle. Player four reached the pipe with no spare lives. All four entered the descending lift room. The team returned to the desert, cleared the flag and retained the same story on all four profiles. See NEWER_H01_NETWORK.jsonl.

## 7-6 secret exit

The route from 7-5 uses the pendulum ropes and earns 0x12. Four local UDP profiles agreed on story credit and the save after rehosting. See NEWER_G06_SECRET_NETWORK.jsonl.

## 4-Castle after the 1.0.92 contact changes

The old input sequence failed in the first underwater section after the contact update. On build 143, use --take D10_1_shortcut with the 4-6 guest and --take B09_1_shortcut. The revised 11,515-frame route changes swimming and door timing and visits the same six areas (85, 128, 181, 85, 128, 86). The local clear opened World 5. Four UDP peers agreed on normal credit 0x08 and the story after rehosting, with 4,213 rollback corrections in total. See NEWER_D10_SHORTCUT_NETWORK.jsonl. This replaces the earlier replay for current testing without adding another exit to the count.

## 7-6 on local 1.0.92

The team crossed ten rope sections and earned the second Star Coin and normal exit (0x0a). Four UDP peers agreed on the save. A separate replay verified the secret exit. See NEWER_G06_NETWORK.jsonl.

## 8-2 on local 1.0.92

Starting with the 8-1 guest, player three crossed the underground sand section. All four returned via the pipe. Four UDP profiles agreed on the normal exit and saved story. See NEWER_H02_NETWORK.jsonl.

## 8-Tower on local 1.0.92

The 8-2 guest cleared rooms 167 and 168. Player three defeated the boss. All four UDP profiles agreed on the normal exit and third Star Coin after rehosting. See NEWER_H09_NETWORK.jsonl.

## 7-5 secret exit

The route stops the giant shell before the red pipe and earns 0x12. Four local UDP profiles agreed on story credit and the save after rehosting. See NEWER_G05_SECRET_NETWORK.jsonl.

## 7-A on local 1.0.92

The guest from the 7-5 secret exit reached the normal exit with the third Star Coin on the restored projectile layout. Four UDP peers agreed after 461 corrections. See NEWER_G08_NETWORK.jsonl.

## 7-7 on local 1.0.92

Player four reached the flag through the rocket sequence. The local trace shows Mini active at tick 5500 and normal size restored by tick 5515. Four UDP profiles agreed on the resulting guest story. See NEWER_G07_NETWORK.jsonl.

## 8-3 on local 1.0.92

The route uses a Mushroom and takes damage crossing the final Munchers. Four UDP profiles reproduced the clear from the 8-Tower guest save. See NEWER_H03_NETWORK.jsonl.

## 8-4 on local 1.0.92

Player three crossed the ropes and lava. Four UDP peers agreed on the exit and the third Star Coin after rehosting. See NEWER_H04_NETWORK.jsonl.

## 7-Castle on local 1.0.92

The 7-A guest reached rooms 149 and 150. After the boss defeat the party collected the key and opened World 8. The restored story matched on four UDP peers. See NEWER_G11_NETWORK.jsonl.

## World 4-Ghost House on local 1.0.92

The 6,350-frame four-controller replay continued from the 4-4 guest save. All four crossed the temporary floor to the middle door. Player four rode the left lift while the other three moved back. The group reached the last area and all four reached the flag. The normal exit earned mask 08 without a Star Coin. Four isolated local UDP processes verified the same story, credit and rehost availability with simulated delay, jitter and loss. See NEWER_D08_NETWORK.jsonl. This leaves the secret route and collectibles open.

The earlier Windows regression run used the local base branch through 8889da4. The offline achievement checks passed 23 translation cases. A 5,300-step recorded original 1-1 run with prediction set to 2 made 1,876 corrections, with all 662 memory samples identical and matching award frames. The earlier 1,900-step smoke input with prediction disabled did not exercise rollback or enough awards. This test uses a mock service. The four-process 4-6 replay preceded the achievement and beat changes. After merging 8889da4, the four-pad 4-6 replay with beat comparisons and two-frame rollback from step 2900 reached the map at 4550 with zero rollback differences. Its snapshot matched the earlier replay byte for byte. This muted test does not verify audible synchronization.

Windows regression results on the 1.0.92 integration included 830,798 UI assertions (microphone group excluded), 36,162 core checks including intentional crash handling, and 163 Hammer reserve checks. All passed. Godot reported resource leaks at headless UI test shutdown. A separate launch from the Windows ZIP did not show those warnings. The exported UI passed 1,200 layout cases using 80 earlier entry samples. These tests do not establish GPU rendering or visual parity.

## World 4-4 on local 1.0.92

The 5,930-tick replay started from the tower guest save. Four controllers used the spring, rode under the wall and triggered the red switch. Four separate Windows processes then confirmed the same story and first Star Coin over local UDP with 20 ms delay, 3 ms jitter and 0.5% simulated loss. Each peer reported 455 to 463 corrections and six or seven waits. See NEWER_D04_NETWORK.jsonl. The earlier run failed invitation and seat checks. The passing run explicitly selected direct invitations. Public room codes and Internet play remain separate tests.

The native controls regression used forced entry and power states. It confirmed two throws per player, both loop texture layers and all four minecart jump owners with two-frame replay. These checks do not count as exits.

## World 1 branches

Run `tools/check_campaign_chain.py IMAGE NEW_OUTPUT --through A08_1` for the direct route. The 8,000-frame castle replay moves from area 17 to 19 through the door, earns 08, saves in World 2 and returns to the map. The first replay sent the wrong player into the lava during the ending. `tools/check_castle_switch.py OUTPUT/A08_1/run.txt` rejected the old result and passed after the switch retained its first rider. Four UDP peers reached the World 2 map with the same story, 2,411 corrections, 10 waits and no differences or repairs. All three guests resumed solo. One guest rehosted 2-1.

Use another output with `--take A01_1_coins12 --take A03_1_coins12 --take A04_1_coins1 --omit A08_1 --through A06_1` to travel from 1-5 to 1-A. The four controllers spent the five earned Star Coins, hit the checkpoint and reached the normal exit in 5,330 frames. The second player finished alone. Four network profiles matched the local guest save at each of the seven courses on this route. Across the final stage they logged 2,054 corrections, 15 waits and zero differences or repairs. All three guests resumed solo. NEWER_CHAIN_SIDE.jsonl records these results. These are two branches from fresh files. The omit option leaves nodes unplayed and provides no unlocks. Use --resume to verify the recorded inputs and save snapshots before extending an existing chain. Reused evidence does not establish a fresh regression pass.

## World 2

The direct route continues with --omit A06_1 --through B01_1. Four controllers entered 2-1 from the preceding guest copy and traversed areas 21 and 23, earning the third Star Coin and normal exit (0C) at 5,180 frames. Edited route candidates that died at the moving platforms, slide and cannon pipes were discarded. Rendering at frames 2,410, 2,530 and 2,760 exposed partial point digits. The 1.19 graphics use ten 32 by 16 entries, corrected to show 200, 400 and 800. The original uses narrower frames except for the extra life. Four peers earned 0C and matched the local story with 1,729 corrections, 12 waits and no differences or repairs.

The shader queue and cache changes f578f28 and dcd3c1c and the 22ad994 minigame display fix were merged. The headless UI suite recorded 788,843 passes and zero failures, excluding the microphone. That test does not establish GPU load times.

The first 2-3 normal clear followed the 2-2 guest save for 9,050 ticks. It crossed areas 26, 27, 26, 27 and 26 in order, picked up Dragon Coins 2 and 4, used both pipe cannons, opened the switch bridge and reached the flag with the first player. The confirmed result was 08. Four UDP peers independently matched the story after 3,337 corrections and 110 waits with zero differences or repairs. This run started from a locally earned 2-2 guest file. Use --start-at B03_1 with tools/check_network_chain.py to reproduce this individual test. NEWER_B03_NETWORK.jsonl includes the starting story digest. The secret route branched from the same guest save and used the timed bridge to reach the pipe before it closed. All four peers matched the earned 10 hexadecimal mask after 3,130 corrections and 17 waits with no differences or repairs. See NEWER_B03_SECRET_NETWORK.jsonl. A complete collectible run is still open.

The normal route through 2-4 ran for 7,440 ticks from the 2-3 guest save, crossed both minecart rooms and returned to the map with mask 08. All four seats initiated jumps. The recorded replay checks both rooms, passenger spacing, a moving enemy cart and rebounds. A signed angle had indexed before the sine table, hiding the vehicle and compressing the outer seats to two pixels. The same sampled positions now span 30 to 30.6 pixels. Six inspected images cover slopes, loops and ceiling travel. Four UDP peers matched the local story with 493 corrections, 12 waits, zero differences and zero repairs. All three guests resumed solo. See NEWER_B04_NETWORK.jsonl. The separate 5,860-tick route earned the secret exit on both the native replay and four UDP peers. The party held jump before boarding the second cart and rode the ceiling to the hidden goal. The second network run recorded 318 corrections and 84 waits without any state differences or repairs. See NEWER_B04_SECRET_NETWORK.jsonl. From that guest save, a separate local input test went down through the bonus house, then right to 2-6.

The 1-4 collectible route continues from the nine-coin tower guest file. Player two carries player four, jumps, and player four jumps free to reach the last coin. A 7,600-tick local replay returned to the map with all twelve coins. Four UDP profiles matched the same save through 3,431 corrections with zero waits, differences or repairs. See NEWER_A04_COINS_NETWORK.jsonl.

The next replay entered the 1-5 bonus pipe, used the moving mushrooms and returned with all three Star Coins. The party left with 15 coins total. All four players crossed the bonus area. Only player two remained active at the flag. The four UDP profiles agreed after 2,293 corrections and 11 waits with zero differences or repairs. See NEWER_A05_COINS_NETWORK.jsonl.

### Tower and side routes

Each result below has an independent four-pad local replay and a network run on four local UDP profiles. Each started from its own previously earned guest story. All four network profiles agreed with the local result and reported zero differences and repairs. A four-player run can end with fewer than four active characters.

| Course | Guest seed | Areas visited | Ticks | Active at finish | Corrections | Waits | Receipt |
|---|---|---|---:|---:|---:|---:|---|
| 2-Tower | 2-4 normal | 37, 38, 39 | 8,116 | 4 | 4,168 | 51 | NEWER_B08_NETWORK.jsonl |
| 2-A | 2-3 secret | 34, 35, 36 | 10,000 | 1 | 8,970 | 5 | NEWER_B07_NETWORK.jsonl |
| 2-6 | 2-4 secret | 32, 33, 32, 49, 50, 32 | 9,920 | 4 | 6,107 | 29 | NEWER_B06_NETWORK.jsonl |

The tower run exercised the two cannons, horizontal wrapping, a ceiling switch and the boss fight. The team earned the first Star Coin. The 2-A run used the Mini Mushroom and the water shaft. The 2-6 route passed through the bonus house and earned the third Star Coin. Its six room visits included five transitions. The 2-5 run continued from the tower, crossed areas 30, 31 and 30, crossed the swinging ropes and earned the third Star Coin. All four finished at the pole. The 6,470-tick replay matched the four network saves after 2,077 corrections and six waits with no differences or repairs. See NEWER_B05_NETWORK.jsonl. The regular route from 2-5 into 2-6 also passed locally, including coin three. Both the shortcut and regular guest saves reached the World 3 map after the castle fight in separate four-seat local runs. The network run started from the shortcut guest, crossed areas 40, 41 and 42, and confirmed the normal exit after 7,180 controller ticks. Three characters remained active at the end of the fight. Four matching profiles recorded 2,253 corrections and one wait with no differences or repairs. See NEWER_B09_NETWORK.jsonl.

The 2-A secret used the Mini pipe and returned to the map in 5,100 ticks. The four profiles matched after 1,923 corrections, 48 waits and zero differences or repairs. See NEWER_B07_SECRET_NETWORK.jsonl. The left path leads to the World 2 cannon. Its separate 2,250-tick local replay unlocked World 5, published a guest story and booted that guest on the World 5 map. The cannon awards no course exit. Four UDP profiles also matched the destination story and guests resumed independently, with 86 corrections, 59 waits and no repairs or differences. NEWER_B10_WARP_NETWORK.jsonl is a transport check, separate from the 80 normal courses. Use --world2-cannon with the 2-A secret path in check_campaign_chain.py to continue into World 5.

### World 5 via the cannon

The four-player story from the cannon continued to 5-1. Player four reached the goal after the lift and snowballs. A fresh 4,100-tick replay earned 08, then all four UDP profiles matched the published story without differences or repairs. The seed in NEWER_E01_NETWORK.jsonl is the locally verified cannon guest. This did not exercise travel from World 4.

From the guest file after the World 2 castle, 3-1 returned to the map with the first Star Coin and normal exit (09). Four processes logged 3,186 corrections and no waits. Two separate branches from the 5-1 guest file cleared 5-2 normally (08) and through the secret (10). Both visited 89, 90 and 89. Four processes logged 1,864 corrections and seven waits for the normal branch and 932 corrections with no waits for the secret. Each set of profiles matched the corresponding local guest file and passed solo resume. See NEWER_C01_NETWORK.jsonl, NEWER_E02_NETWORK.jsonl and NEWER_E02_SECRET_NETWORK.jsonl.

The 5,890-tick 3-2 run doubled back under the bridge, swam beneath the spikes, bounced over the final obstacles and used the horizontal pipe. The third seat finished for the group. The network replay matched after 3,113 corrections. The 5,440-tick secret route used the Mini Mushroom and a teammate bounce to enter the high pipe and reach the hidden flag. Four profiles confirmed 10 hex in the same cell (NEWER_C02_SECRET_NETWORK.jsonl). The 9,666-tick 5-Tower replay solved three bomb puzzles, climbed the tower, entered the boss room and won. It matched after 5,226 corrections. Both returned to the map with 08, with no network waits, differences or repairs. See NEWER_C02_NETWORK.jsonl and NEWER_E09_NETWORK.jsonl. The 5-3 guest continuation cleared both rooms, 91 and 92, after the autoscroll. Player one finished for the team. The four UDP story files matched the 8,226-tick replay (NEWER_E03_NETWORK.jsonl).

The World 3 tower took 11,984 ticks from the 3-2 guest file. The team crossed the honeycomb walls, climbed between the Piranha Plants and used the horizontal pipe to room 182. The upper pipe took all four to the boss in room 62. The map recorded 08, and four network profiles matched with 8,208 corrections, no waits, no differences and no repairs (NEWER_C08_NETWORK.jsonl).

A07_1_coins123 collected the three tower Star Coins after the first nine. The four network saves matched after 2,947 corrections with no waits (NEWER_A07_COINS_NETWORK.jsonl). A local continuation through 1-4 and 1-5 retained all 18 coins. From that save A06_1_coins123 paid five to enter 1-A and collected three more on a route with two underwater trips. The four profiles confirmed 21 collected, 16 spendable and the normal exit (NEWER_A06_COINS_NETWORK.jsonl). The 1-Castle continuation crossed rooms 17, 18, 17 and 19. All four entered the boss room and one finished. The World 2 save retained all 24 World 1 Star Coins with 19 available. The network replay logged 3,238 corrections and no waits (NEWER_A08_COINS_NETWORK.jsonl). Use --world1-side --through A08_1 with --take for each World 1 coins123 route to run this itinerary from a blank story.

After 3-1, a separate branch paid five at the first junction to reach 3-A. The 11,850-tick run visited rooms 51, 52, 53, 52, 53 and 51. All four guest and host files matched after 7,871 corrections with no waits (NEWER_C04_NETWORK.jsonl). The earlier 1-4 and 1-5 network tests used a separate branch without the three tower coins. A second network run continued from the 12-coin tower guest through 1-4 and 1-5 (NEWER_A04_A05_TOWER_COINS_NETWORK.jsonl), matching the 18-coin guest used for 1-A. Run tools/check_world1_coins.py to validate the thirteen linked reports through 2-Tower, handoff hashes, all 39 coin bits and 93,465 frames of four-controller inputs. These linked reports span multiple builds and sessions. The 2-1 coin continuation used the high red pipe and the green cannon. The 5,510-tick replay and all four profiles confirmed the normal exit with all three coins (NEWER_B01_COINS_NETWORK.jsonl), bringing the total to 27 earned and 22 spendable. The 7,822-tick continuation through 2-2 collected another three, giving 30 earned and 25 spendable. All four profiles matched the guest save after 2,822 corrections and eight waits (NEWER_B02_COINS_NETWORK.jsonl).

In 2-3 the third seat pressed Select to use its own stored mushroom and broke the bricks below the third Star Coin. The 9,396-tick continuation crossed both cannons and the bridge. All four UDP peers matched with 3,409 corrections and no waits (NEWER_B03_COINS_NETWORK.jsonl), leaving 33 earned and 28 unspent. Holding Select produced one release, and a simultaneous tap did not consume another item in the targeted native input tests. The next 7,665 ticks cleared both rooms of 2-4 with all four riders and all three Star Coins. All four profiles agreed after 520 corrections and 27 waits (NEWER_B04_COINS_NETWORK.jsonl). That story has 36 earned and 31 unspent. A 9,145-tick continuation through 2-Tower reached both switches, collected the three Star Coins and defeated the boss. The four profiles agreed after 4,505 corrections and 8 waits (NEWER_B08_COINS_NETWORK.jsonl), with 39 earned and 34 left to spend.

Run tools/check_newer_cannon.py MOUNTED_IMAGE B06_SHORTCUT_GUEST to launch one controller at a time. Before the fix, a non-leading rider could fall behind the shared camera and die. Each of the four seats now triggers the transition and all four players reach the second castle room. This is a local native controller test. A separate four-process replay on the rebuilt core matched the previous castle story and input hashes, with 2,182 corrections, nine waits and no differences or repairs (NEWER_B09_CANNON_NETWORK.jsonl).

### Test speed and hotfix validation

The Windows build includes public 1.0.8 through 424d993, local item HUD and Toad graphics fixes through fa090d5 and the 1.0.9 overlapping player fix at 9b8c1c0. Additional local changes through e35277f cover driver recovery, cave lamps, switching graphics, first-run style selection, minigame screens, save import formats and optional cheats. The expanded UI suite recorded 821,080 passes with no failures, excluding the microphone. The controller tests cover all six settings categories and the save campaign selector. Online sessions disable cheats. Physical GPU and minigame visuals still need review. Earlier course records retain their original build coverage. The native test suite also passed vehicle ownership and rollback, enemy cart contacts, patch decoder, adapter and link tests.

For route discovery, tools/compare_routes.py can keep a bounded native checkpoint in memory. Each advance replays the chosen controller rows twice with hash checks. Only a full independent input replay earns local credit. The optional --reuse-mount test path validates the original game, installer and mounted image before giving each peer a private campaign copy. Network startup still mounts each copy. This path skips installation and does not count as a cold install test. On the two 2-3 runs the initial map appeared at 50.2 and 29.3 seconds respectively. Host load varied between runs.

## World 4 tower

The 4-3 guest story reached the rising lift in area 83, triggered the timed walls and transferred to the second lift. Four seats entered the boss room in area 84. Three remained active after the fight. The 8,451-tick replay earned 08 and returned to the map. All four local UDP clients matched the story with 891 corrections, 55 waits and zero differences or repairs (NEWER_D09_NETWORK.jsonl). The search used a 96-tick horizon and 60-tick advances. Only the full replay from the previous course counts.

## One-screen co-op

The Newer DS Hammer Suit reserve now uses the mounted campaign's sprite and palette. The optional local Deluxe icon still takes priority. The original campaign retains its blue shell. With VD_ROM set to the base file and VD_MOUNTED set to the private 1.19 mount, run Godot headless with dummy audio and res://scripts/ui/tests/hammer_reserve_checks.tscn. The 163 checks cover exact decoded pixel hashes, all four slots, both HUD drawing paths, hit areas, style overrides and switching campaigns. These use simulated reserve states. Natural Hammer Suit acquisition remains open.

The native test tool writes both internal pictures into a single diagnostic image. The game UI arranges those pictures according to each player's display settings. Changing campaigns does not require switching to the two-screen DS style.

The exported Windows UI passed 1,200 headless layout checks. Run tools/check_campaign_matrix.py MOUNTED ENTRIES --players 4 and then tools/beta/check_layout.py GODOT EXTRACTED_EXE ENTRIES. Godot loads the embedded pack from the executable. The test passes the recorded four-seat state at step 800 of each of the 80 forced entries to PlayView at 1280×720, 1920×1080 and 2560×1080. Deluxe with its own drawing enabled and disabled, DS Widescreen and DS + New UI each kept a single view with HUD space. The optional DS style retained both views. A test game source supplies frame sizes and drawing ownership. This checks the layout rules only. It does not render the game on a GPU or establish a course clear.

For the World 5 ghost house secret route, use the 5-3 guest story and the E08_1 secret trace with tools/check_coop_story.py and --one-screen-at 2840 --course-cell 108 --secret --timer 400 --players 4. The four local UDP peers used Deluxe at 1920x1080, DS Widescreen at 1280x720, DS + New UI at 1920x1080 and DS Widescreen at 2560x1080. Each reported one main view within the window, HUD space at the sides, an empty lower view and no lower strip during the chase. The headless renderer uses the fallback picture. This checks layout state at one point and does not establish GPU image quality or full-width scenery.

The core suite completed 36,136 checks with zero failures, including the four-player draw order when characters overlap and the removal of depth layers when they separate. The crash at frame 30 is intentional in the recovery test.

## Converted game startup

Local hotfix 6d0d71d addresses overlapping memory ranges for the first two program sections of the converted iQue edition. Run tools/check_converted_overlay.py GODOT US_ROM. It uses a private copy of the US game, applies the built-in conversion and makes the first section extend 32 bytes into the second. The rebuilt Windows core loaded the map and reached original 1-1 with four slots after 850 ticks with zero bad rollbacks. This synthetic regression does not establish boot or language support on an actual Chinese release.

## Native visual regression checks

The 1.19 scenery file table has 28 differences from the base game. At step 810 the updated renderer restored the moon and stars in F04_1 and F06_3 and the sky gradient in F05_1. A02_1 gained cave lighting and B09_3 displayed its wood interior. The corresponding upper screens differed by 37,965, 46,772, 27,822, 16,858 and 16,731 pixels. A01_1 was identical. These are forced room inspections with four slots at the first available entrance. They establish the specific image changes only. The red switch in B03_2 was inspected at step 1,870 from the 2-2 guest save.

## Controller comparisons and camera regression

Use `tools/compare_routes.py IMAGE STORY PREFIX OUT SUFFIX1 SUFFIX2 --start TICK` to replay a long prefix once and try four-pad continuations from a rollback checkpoint. Each trial restores the original simulation hash. The four-seat 2-3 comparison at tick 5,750 produced identical samples for duplicate candidates. Seven samples matched a fresh uninterrupted replay. Only an uninterrupted replay with an earned exit is eligible for the campaign ledger.

At 5,960 and 6,060 the vertical cannon in 2-3 left both players offscreen. The camera now keeps the launched rider in view during that split. An initial approach affected the earlier wall jump at 2,700 so the correction now starts only during a launch. The updated frames show a rider at 5,960 and both at 6,060. The camera can still show the shaft during rapid ascent. The regular Mushroom in 1-2 was blue and red at tick 2,990. Using the 1.19 item palette restored the red cap and white spots in the replay.

A01_1_coins123 and A02_1_coins123 earned 0F in successive local four-seat runs. The 6,380-tick 1-2 trace picked up the moving first Star Coin, climbed the hidden upper passage, collected a Mushroom and ground-pounded the brick shaft with teammates to reach the third coin. A03_1_coins123 continued from that guest and returned to the map with 0F after 5,020 ticks. Five-step rollback checks covered the moving pickups in 1-2 and 1-3. See tools/routes/newer_first_moving_coins.md. Four processes earned all nine Star Coins in the first three stages and cleared the tower with those nine, matching the local save after each rehost. The next replay on the nine-coin branch stalled near the Goomba in area 9. The direct branch passed this section. That difference remains under investigation. See NEWER_CHAIN_COINS.jsonl.

## Additional native checks

A01_1_coins123 starts from blank, takes the vine to the sky and clears with mask 0F after 6,420 inputs per seat. This is a local test. The separate Triple Block replay in tools/check_newer_triple_blocks.py tests six shared activations worth 18 coins and 1,800 points in the side room. In 2-2, the switch now throws four visible pipe pieces worth 400 total. A 4,560-tick diagnostic run matched all 304 prior sampled player arrays with two-step rollback active. That partial route did not reach the exit.

The subsequent 6,770-frame B02_1 replay cleared locally and on four UDP peers with 3,401 corrections, 33 waits and no differences or repairs. A pair of reset triggers referenced absent zone 4. The original final-castle fallback treated it as occupied, clearing event 12 on the same tick that the lower switch activated it. The expansion now ignores an absent zone. The replay records event 25 in the lower room, 12 and 13 at the wall, player three crossing x4784, mask 08 and a return to the map. Reproduce with --omit A06_1 --through B02_1. The original gate fallback remains available in the base game.

The network ledger records the versions tested at each milestone. Adding new actors changed some end scores and story hashes. Two full direct local replays through 2-1 produced identical updated ledgers. NEWER_CHAIN.jsonl records a separate four-process pass through 2-2 after the score changes. The 1-A route and secret runs were recorded on earlier builds.

## Earlier network replays and hotfix checks

A blank file reached 1-5 through 1-1, 1-2, 1-3, the tower and 1-4. In each later network game a guest hosted the preceding adventure. Across six courses the 24 network story files matched the corresponding local progress, including both checksummed copies. NEWER_CHAIN.jsonl records the input hashes, story hashes, waits and rollback corrections. The first five runs preceded the final pipe fix. All six had zero reported differences or repairs. These were automated inputs on four local UDP processes with separate profiles and delay, jitter and packet loss.

In 1-5, player four reached the final pipe alone. Previously the shared view kept player one's old bounds. Updating the bounds let the traveler survive, but the flag remained missing until the room used by the object scan also changed. A first network attempt linked stale game objects and reproduced the earlier death. Rebuilding the extension and relinking the test produced a normal exit on all four peers. The 4,600-frame trace recorded mask 08, 1,536 corrections and 67 waits across four peers. All three guests resumed solo. Rebuild core.lib and then run core/ext/build.py --test before recording a new network series.

Run tools/check_network_chain.py EDITOR ROM ARCHIVE PATCHED_IMAGE LOCAL_OUTPUT NETWORK_OUTPUT after the local chain. A repeated run validates saved evidence and continues at the next course. Choose a fresh network output for a full rerun. The alternate local traces A02_1_secret and A07_1_secret reached both secret exits. Separate four-process network replays of A02_1_secret and A07_1_secret each earned 0x10 and matched their local guest story copies. Guest solo resumes passed. The first recorded 11,095 corrections and 96 waits, the second 2,460 corrections and 31 waits. Both reported zero differences or repairs. A01_1_coins12, A03_1_coins12 and A04_1_coins1 collected five Star Coins in sequence. The local replay and four peers spent all five to open path 15 and clear 1-A. Use --take ROUTE with tools/check_campaign_chain.py and end --through at the target course. These alternate exits and partial coin sets are separate from the six normal exits.

The branch incorporates P Switch and cave updates through e3cf677, castle statues through 0931db9 and the castle bridge update 9da2618. The bridge test passed 34 checks. The P Switch script passed 4,648 checks. Castle geometry and pose checks passed 15 cases with cold and cached assets. The UI suite passed 788,842 checks including simulated Android hinge layouts. No physical mobile device or full mobile game boot was verified.

## Working branch after the graphics hotfixes

The branch includes the shared model fix ec7fd9e and scenery fix 7f076fd. A native before-and-after capture at the World 1 gate showed white lettering and a gray shadow replacing unreadable black glyphs. At step 1530 of a four-seat 1-5 input replay, slots 1–4 reported progress fractions 0.1716, 0.0739, 0.2119 and 0.2209. Two-frame rollback produced zero mismatches. The UI suite passed 788,840 checks, including guest progress and compatibility with older cores. The subsequent ultrawide wall correction passed 72 headless camera samples. Those checks cover geometry without a rendered GPU comparison.

Run `python -I -B tools/check_newer_routes.py PATCHED_IMAGE --compiler CLANGXX --guide PRIVATE_JSON` with the player's raw 1.19 image. This compares the native map adapter against all eight map tables. The planned route covers 80 normal exits, 16 secret reveals and seven paid paths. Its 35 Star Coin requirement excludes optional houses. These are map calculations. Earned exits are tracked separately in NEWER_FOUR_PLAYER.csv.

For difficult jumps, `tools/search_course.py` accepts `--start FRAME --steps LIMIT --platforms`. It simulates 96 ticks of possible controller inputs, commits 48 ticks of the selected sequence and reevaluates. The same inputs must pass a separate clean replay and four networked processes before a course counts.

## Windows build update

The branch includes the later 3D castle exit and screen edge adjustments (479bd5d) and the library retry, error messages and red coin fixes (fdc6992). The new UI run counted 788,837 passes with zero failures, excluding live microphone access. Native decoder, vehicle, adapter and link tests passed again. Visual review of the 3D styles and real hardware is outstanding. The 80-start sweep below predates the new course-limit reporting field. The 1-3 rerun and tower session tested that field.

## 1.1 integration

Merge e339f1e brings in 2ad6764, including public main 8dabb7c and the existing item, co-op, camera, graphics and achievement work. Rebuilt native Windows libraries, the game process and the controller and UDP test executables. Patch decoder, cart, adapter protocol and process communication tests passed. The first menu run reported 21 failures. Added missing Simplified Chinese text and kept startup preferences under More Options. The rerun had 788,529 passes and zero failures. The sandbox reported a system certificate store warning. No external account or service was tested.

Merge 8d8fd82 adds the late map transition fix 00aae50. The follow-up 2e34a9e shortens the graphics wait on return to the map. These two changes affect display scripts. The UDP and controller results were measured on the same native code before these display changes. A visible 3D map transition still needs inspection. The exported game loaded 322 resources and passed isolated setup. A new test profile found the original and unopened archive beside the game and installed a byte-identical campaign. The Apple ARM64 component archive rebuilt with 16 objects. There is no iPhone app in this package.

Four controllers cleared the normal exit in A01_1 from the map. Four loopback processes then cleared it with 1,470 corrections in total, no state differences, repairs or waits, and identical shared stories. Guest departure passed. The new run also repeated all four minecart jump owners, both loop texture layers and the forced Hammer test. Earlier regression evidence below is retained for comparison.

### Continuing from another player's copy

A former guest rehosted the A01_1 clear. A 6,600-frame four-seat controller trace moved from node 1 to node 2, entered A02_1, traversed A02_3, returned to A02_1, entered A02_2 and reached the normal exit. The local run recorded mask 08 and arrived at node 3. Four separate network processes replayed the route under the same requested delay, jitter and loss. All four verified the second normal exit and personal credit. Across the four peers there were 11,886 corrections, eight waits, zero differences and zero repairs. The three guests opened their new stories solo and returned to the map without changing their ordinary files. The source story stayed byte-identical. This verifies local loopback and automated controller input. No public internet session or manual multiplayer was tested.

Repeat with tools/check_coop_story.py and the same four-player campaign arguments, adding --rehost PATH_TO_GUEST_STORY --course-cell 2 --trace tools/routes/A02_1.txt --timer 400. Use a guest copy from the first clear before continuing. The route file only contains frame numbers and controller masks.

## Four-player evidence

The native UDP harness ran 80 separate course starts, each with four game processes using local loopback. Each test selected the primary area and ran 240 confirmed network steps under requested 20 ms one-way delay, 3 ms jitter and 0.5 percent loss. Every group ended in the intended course with four distinct slots, matching complete state hashes, zero reported differences and zero repairs. Peers reported 7,232 rollback corrections combined. All 80 were repeated after the native hotfix merge. All 80 results in this report use the rebuilt net_core_test.exe with SHA-256 f34eec6de419995ea066f9d19da9133b5f7056b8631fd2cf42e4fd64a9042ae4. This test bypasses normal map access. The numerical evidence is in NEWER_FOUR_PLAYER.csv in source and Four player tests.csv in the package.

The separate A01_1 test started on a fresh map, used ordinary input masks and returned to the map after earning the normal exit. A rendered run repeated the identical recorded inputs. Captures showed the clear banner, castle approach and return to the map. This is automated gameplay. There was no manual playthrough. Full visual accuracy remains open, including the pole pattern, map art and fourth-player visibility during the finish.

The networked A01_1 replay used a disposable build with timed controller inputs on each peer. All four processes reached the shared story clear, awarded personal normal-exit credit and reported zero state differences and zero repairs. The first run then failed a separate host departure check. Its real-time timeout had begun before a slow guest finished the simulated wait before leaving. The harness now waits for an explicit leave request before starting the same 15-second deadline. The rerun passed all four processes including departure, with identical story save SHA-256 ed7e29e70c4605841d1a6e9517219885c3d38e56cff785a249f2675e4d0a9404.

The next guest save opened A03_1 normally. Early attempts lost the party over poison. A later 4,500-frame replay started all four characters with zero spare lives. One survived the low tunnel and enemy, the falling blocks and tilting platforms and reached the normal exit. A fresh process without search reproduced all inputs, showed Level Clear at frame 3410, earned mask 08 and returned to the map. No star coins were collected. Foreground clouds partially occlude characters. Visual fidelity remains open.

The first A03_1 network run awarded personal credit to all four seats. A guest sampled the clock at 294.36 seconds and failed the five-second window. The host state now exposes the loaded course limit so the harness can compare it exactly while checking the remaining time. The rerun passed all four processes with the expected 300-second limit, 2,181 corrections, 21 waits, zero differences and zero repairs. All three guests resumed on the solo map with unchanged personal files. Replay tools/routes/A03_1.txt with --course-cell 3 --timer 300 from a guest story after A02_1.

The first tower (A07_1) opened from the guest story after A03_1. The 6,350-frame route climbed the first area, used the door, brought all four players into A07_2, beat the boss and returned to the map with normal mask 08. Use tools/routes/A07_1.txt with --course-cell 4 --timer 400. The map icon type is 13, distinct from the course index 4 stored in the story. Both replay checks now use the latter. The four-process run after fdc6992 passed with personal credit for all four, 3,919 corrections, 62 waits, zero differences and zero repairs. All three guests resumed solo without changing their personal files. This does not test the third area or all boss variants.

The next guest story reached 1-4 (A04_1) through the map. The 7,600-frame route entered the pipe to A04_3, rode the giant Wiggler, used the overhead pipe into A04_2 and reached the flag with all four slots. Replay tools/routes/A04_1.txt with --course-cell 5 --timer 500. After 381b3b6 all four processes recorded session mask 08 and matching personal exit credit. Across peers there were 3,030 corrections, 218 waits and zero differences or repairs. The wait count needs performance follow-up. All three guests resumed solo without changing their personal saves. Both copies of the 584-byte campaign block passed checksum verification and matched across all four post-resume saves.

### Searching and replaying controller routes

Use tools/search_course.py IMAGE STORY TRACE OUT --start N --steps M to keep the first N ticks from a raw --pad-out file and try ordinary inputs from there until M. This is a headless test tool for rightward courses. Use --climb on vertical courses to score height and try midair reversals. It explores nine input patterns per 60 ticks and checks the restored state hash after each trial. Long waits, pipes, complex paths and bosses need additional input choices. Preserve successful segments and change later inputs in a new output directory. Keep images, stories and output folders private.

Run the same tool with the generated inputs.txt as TRACE and a fresh OUT, omit --start, and pass --normal CELL and optional --shot FRAME arguments. CELL uses the zero-based world times 25 plus the map node. Only a replay with the expected entrance, earned normal exit and map return writes changes.txt. Use the compact file with tools/check_coop_story.py --trace and the matching --course-cell, --players 4 and --rehost. A search run alone never verifies an exit. Use --secret CELL instead of --normal CELL for alternate exits, and --coins MASK for specific Star Coins. On the network harness pass --secret alongside --course-cell CELL and use the same --coins MASK. Each peer checks the confirmed session record separately from existing map flags and personal credit.

Use tools/check_campaign_chain.py IMAGE OUT for a local blank-save regression through the recorded routes. The confirmed map supplies the next process with its file. Each run records map position, area sequence, session earnings and campaign data hash in completed.jsonl. The network replay remains a separate check. The first five courses passed in sequence from a blank chip after 381b3b6. Each file matched all four corresponding network campaign blocks after solo resume where applicable (20 comparisons). See NEWER_CHAIN.jsonl for per-course data hashes.

## Earlier beta reruns

- The first 4,850-step attempt in each primary area found a crash in H07_1 after 79 other runs exited normally. The game indexed a five-entry path handler table with loop mode 5. After correcting the table access and implementing loop motion, H07_1 ran all 4,850 steps and ended after the party lost its lives. The time budget includes menu, map, defeat and retry frames. No clear was awarded by this check.
- Three 1,130-step tests matched after two-frame rollback. In H10_2 jump ownership passed through all four seats and reset after each landing. B04_2 loaded three loop objects and two texture layers. A01_1 registered two throws per player with the Hammer suit forced for testing.
- A four-process game rehosted a prior shared story. The players used separate profiles with the same expansion installed from two different local formats. The test requested 20 ms delay, 3 ms jitter, 0.5 percent loss and a 1,350 ms outage. All processes reported zero test failures. This checks recovery during the session and solo resume after it. Joining after a process has quit remains unverified.
- The Windows export loaded 315 resources and passed --prepare. A fresh profile discovered the original and the unopened 1.19 Windows archive. Both the copied original and the imported campaign matched the expected files. The sandboxed Godot log also reports an unavailable Windows root certificate store. The local checks do not establish public internet or TLS behavior.
- See Mobile and controllers.txt for the ARM64 build boundary. The beta ZIP only runs on Windows.

## Inputs and installation

- Local original US .nds SHA-256 is 9f67fef1b4c73e966767f6153431ada3751dc1b0da2c70f386c14a5e3017f354.
- Supplied Newer_DS_1_19_Windows.7z SHA-256 is b1c496ab8dc339c6781f59827da058dd097225f3e64352997a7f4a2d079c996a.
- Native application of the matching US patch produced 29,644,552 bytes, MD5 6148dc4dc3c11d1850f03f3c0a69f6d1 as in the patch metadata. Output SHA-256 is 85ebd2cefe2eb56ae1b97bbcc562025bff0dcbe4073a4140a92f919b87fe09f6.
- The archive reader uses a restricted Windows 1.19 layout and public-domain LZMA2 decoder files from [7-Zip](https://github.com/ip7z/7zip/tree/main/C). No bundled patcher was executed. The result is mounted with the base game's program resources and a local campaign file table. The patch's custom DS machine code does not run.
- The real input suite reported 337 checks passed. It covered package identity, selected data, repeat installs and invalid updates. Native decoder tests covered 256 opcodes and bounds.
- The earlier release export imported the stage and loaded 315 resources. A cold launch in an isolated profile with the original beside the executable and the archive in Campaigns produced an identical original copy and a matching installed campaign. The Windows ZIP omits private content. Do not redistribute the separate play folder.
- The standalone checks also exercised the untouched base, rejected original-as-expansion, a corrupted auto-discovery candidate, automatic install, keeping an existing installation, the US patch, a synthetic replacement, failed update and restoring the official archive. Those steps passed before the final tile read correction. The packaged build with that correction passed the fresh-profile cold start again.

## Gameplay and rendering

All 80 course starts passed native four-slot entry checks. Of 176 campaign area files, 172 have entrance records. All 172 reached the expected course and simulated at least 100 ticks with four distinct player slots. C02_2, D06_2, F01_2 and G03_2 have no entrance. These counts include forced secondary entrances. A loaded course may still contain a broken route or actors.

NEWER_AREAS.csv records per-area evidence in source. The run column identifies the original full pass (21), a 22-area graphics and movement retest (24), and an 11-area retest (25) after fixing tile loading. The latest available result is selected for each area. These are combined runs, not a clean end-to-end sweep of the final binary. file_id gives the actual file stem, test_area the native course and sub-area code. Frame hashes identify private captures, which are excluded from the build.

A first check for player slots missed clock corruption. Several tile layers exceeded the 16 KiB scratch allocation. A guarded test trapped the B04_1 write in the map loader. The updated campaign loader bounds the read to 32 KiB and walks only complete records. The test now rejects discrepancies between frame and simulation clocks. The six affected test cases B04_1, C09_1, D03_1, D03_2, E09_1 and G02_1 passed after the change. All retained level logs were checked for mismatched clocks.

The initial capture review covered all 80 starts. A later line and colour scan also flagged seven lava scenes. The long red segments there belong to the lava surface. B03_2 had a transition at frame 805, so earlier and later frames were checked. A passing colour scan cannot detect a missing enemy, overlay or animation.

| Native test | Evidence | Limits |
|---|---|---|
| World 1 map | The same view was captured before and after correcting 8-bit icon stride, extended palettes and the sub-screen palette upload. The later capture has readable map icons on both screens. | Does not verify route changes or other worlds |
| Course effects | Fixed the zero-alpha wireframes seen across gameplay, theme upload order and both extra rail tilesets. Stopped 1.19 records from allocating extra players. | Effect controllers still need individual behavior. Corrected forest background fill in all four affected opening views. Some scenes still have black or sparse backgrounds. In B04_2 an early automated jump can leave the track and hide riders. |
| H10_2 rail | Four simultaneous riders. Ownership masks 1, 2, 4, 8 with zero in between. A press from player two during the first jump left player one in control. Compared 1,130 steps with two-frame rollback and found no mismatch. | Direct entrance, timed inputs. No course clear, no network claim for this cart |
| A01_1 Hammer | Each of four players made two throws with a forced power setting. Compared 1,130 steps with two-frame rollback and found no mismatch. | Does not prove acquisition or all hit reactions |
| Cart logic | Native tests checked held input, release, rearming, ties, reverse, loops, gaps, walls, ceiling and 630 rollback frames. | Controlled rails |

## Multiplayer

- Real native processes and Godot instances, separate profiles, direct local UDP. No external service, real internet route or router setup was tested. An unavailable certificate store was logged under the isolated Windows environment.
- Four separate participants loaded the supplied 1.19 opening course, observed its 400 timer and all four player slots. With simulated 20 ms one-way delay, 3 ms jitter and 0.5 percent loss, peers reported 195–201 rollback corrections and no state differences. All four story files had SHA-256 b21d66355311ccd465a3c432374765bca22124651605212e8ac9c12a6100d1f3. This pass preceded the latest visual and seat-control edits.
- A two-player rehost with the official archive on one side and the corresponding patched image on the other passed with the same delay profile and a 1,350 ms complete outage. The logs reported 113 and 112 corrections and zero differences or repairs. The guest resumed solo. The previous story remained unchanged.
- An initial four-process rerun exited before the engine produced a peer log. One two-player run also reached the old 190 second harness cutoff after the outage. The harness now reports missing logs and gives startup, play and solo resume time within a longer overall deadline. The subsequent four-player rehost passed with a 1,350 ms outage, 181–193 corrections per participant, zero differences or repairs and all three guests resuming solo. The host received the leave notification.
- Repeated on the final native build after the layer correction. The host installed from the archive and a guest used the same patched .nds. Four separate local instances reached the opening level. The room recovered from a complete 1,350 ms outage. Peers logged 186, 187, 187 and 188 rollback corrections with zero differences or repairs. All three guests opened the same adventure independently on their solo map and the source story stayed intact.
- Earlier two-peer synthetic rail testing recovered from 1,350 ms of total packet loss, with matching saves. A short interruption is distinct from reconnecting a closed client. Fresh reconnect and host migration during active play remain open.
- Earlier missing and mismatched package tests rejected the connection. Original played with the test campaign installed on the host alone.

## Original regression and input

- On the final native build, four slots entered eight courses across eight worlds in Original and the same eight with Extra Power-Ups enabled. All 16 passed the entry and frame-clock checks. These were short startup runs.

- Earlier native Original matrix entered the first area of all 80 courses with two players for 175 ticks. Original 1-1 reached the map after the normal exit with zero differences in a two-frame replay.
- Extra Power-Ups 1-1 cleared in two separate native sessions with 40 ms one-way delay, 4 ms jitter and 1 percent loss. Saves matched. The host got credit and the helper opted out. Original rehosting and solo resume passed under simulated 35 ms delay, 6 ms jitter and 1 percent loss. These earlier checks do not cover every change in the final build.
- The 103 controlled save checks covered all three save families, deferred World 6 credit, secret-only credit, replays, duplicates, copy, erase, undo and opt-out. Shared stories preserve confirmed data per profile. Unconfirmed actions can be lost.
- The earlier headless interface suite reported 775,497 passed and zero failed, with microphone tests excluded. The native GameCube adapter and process link tests passed. No controller was physically paired. Controller identity tests simulate names, identifiers and events.
- The iOS branch of the UI has safe area, orientation, touch and lifecycle handling. Simulated iPhone Duo sizes cover both displays. No ARM64 executable, pairing test, on-device play, Apple signing or TestFlight delivery was performed. See MOBILE_AND_CONTROLLERS.md in source.

## Reproduction

Use tools/check_campaign_online.py IMAGE OUTPUT --seconds 4 with a fresh output directory to repeat the network entry checks. Run tools/check_newer_first.py IMAGE OUTPUT --render to produce the local clear and a first.txt controller trace. Supply that file as --trace to the four-player story test for a separate network attempt. For the 4,850-step test add --steps 4850 to the primary-area matrix and omit --areas. The --level option is used only by the matrix harnesses.

Use a private writable output folder and a fresh application profile, with VD_MUTE=1, VD_NO_USB=1 and the dummy audio driver. Keep mounted test data private.

1. Run Python on core/build.py -j 2 core.lib coop_test.exe net_core_test.exe and core/ext/build.py --test using the Windows toolchain.
2. Set VD_ROM to the original, VD_CAMPAIGN to the private patched image, VD_PATCH to the matching extracted US delta, VD_ARCHIVE to the archive, VD_OUT to the private output folder and VD_LOCAL_MATRIX=1. Run scenes/ui/campaign_checks.tscn headless.
3. With the generated local image, run tools/check_campaign_matrix.py IMAGE OUTPUT --areas --players 4 --render 805 and tools/check_newer_controls.py IMAGE. The CSV reports entries. The checks use internal course coordinates. The HUD may still show the original map node during a forced entry.
4. Run tools/check_coop_story.py EDITOR ROM --out OUTPUT --campaign ARCHIVE --players 4 --timer 400 --delay "20 3 0.005". Use --same-pack IMAGE with the patched .nds for the second profile. Use --rehost SAVE with a previous participant's story and --blackout 1350 for the outage test.
5. Set VD_ONLY=-_microphone for scenes/ui/tests.tscn. Actual iOS, Bluetooth, USB, live file picker, window interaction, graphics and audible playback require separate hardware validation.

## World 3 and World 5 follow-up

From the 3-Tower guest, 3-3 cleared locally and on four UDP peers in 6,075 ticks. The last red-block jump came just before the switch expired. All four saves matched after 1,407 corrections and no waits (NEWER_C03_NETWORK.jsonl).

From the 5-3 guest, the 5-Ghost House route entered the chase room, triggered event 32, completed the defeat sequence and earned the secret exit. Before the actor was connected the same switch left the team stranded. The first fix let players outrun the camera. After scrolling was corrected, the old 5,300-tick route failed. A replacement 8,210-tick replay crossed the moving lifts and reached the switch. Four UDP profiles matched the guest save after 3,712 corrections and 28 waits (NEWER_E08_SECRET_NETWORK.jsonl). The normal exit remains open. The four-seat replay had one surviving character at the switch. A separate local replay after the Toad hotfix matched the ending co-op hash.

The 3-2 secret guest opened 3-B. The Dorrie route reached the flag in 12,815 ticks, and four processes matched the normal exit after 812 corrections and 0 waits (NEWER_C05_NETWORK.jsonl).

The guest from 3-3 entered the World 3 ghost house. The third seat activated two hidden switches. The 6,194-tick replay visited areas 58 and 60 and finished with all four characters active. All four network profiles matched the local normal clear after 2,523 corrections and 15 waits (NEWER_C07_NETWORK.jsonl).

The 3-B guest continued to 3-C through areas 56, 57 and 56. Seat four dove past the wall during the water rise, and seat one finished. The 10,260-tick replay matched all four network stories after 5,749 corrections and 226 waits (NEWER_C06_NETWORK.jsonl).

## World 5 cannon

The normal 5-Ghost House route used the 5-3 guest story, traversed areas 99, 100, 99 and 101 and earned 08. The replay checks the timed switches, upper staircase and final room. All four local UDP profiles matched the story with 1,943 corrections, 18 waits and zero differences or repairs (NEWER_E08_NETWORK.jsonl). The normal and secret paths passed independently.

Taking the 5-Ghost House secret opens a path down to the World 5 cannon. In the first four-seat test a second player entering the barrel replaced the rider who was approaching it. The cannon then waited on the wrong rider. The Newer campaign now retains the player it claimed through the approach. The same 2,250 controller ticks launched the party in area 106, opened World 6 and allowed the guest to resume at its starting node. All four UDP profiles matched the local story after 84 corrections and 0 waits, with no difference, repair or course credit (NEWER_E11_WARP_NETWORK.jsonl). This flight is outside the 80 normal exits. To continue this route use --world5-cannon --take E08_1_secret with the 2-A cannon branch and --through E11_1 or a later destination.

## World 3 castle

The 3-Ghost House guest entered the castle and reached the boss after the rolling hazards and scrolling platforms. All four players were active at the start of the fight. The 11,602-tick route earned Star Coin 3 and the normal exit, returned to the start of World 4 and matched the four UDP profiles after 3,870 corrections and 7 waits (NEWER_C09_NETWORK.jsonl). The first three worlds now have 26 normal exits across linked and alternate routes. Four more verified normal exits are in World 5. These checks are separate from a full-playthrough test.

The guest from the World 3 castle carried the story into 4-1. Seat four reached the goal. Four network profiles matched the 3,688-tick local route after 1,334 corrections and 3 waits (NEWER_D01_NETWORK.jsonl).

The 4-1 guest rehosted 4-2. The first seat reached the goal after the downhill slide. Four UDP profiles matched the 3,660-tick local replay after 1,972 corrections and 0 waits (NEWER_D02_NETWORK.jsonl). The normal route used area 67 only. The second area and collectible routes remain open.

## World 4-3 soft ground

Run `tools/check_newer_dips.py IMAGE D02_1/guest.sav NEW_OUTPUT` to replay two independent four-controller approaches from the 4-2 guest save. Both traces failed on the previous executable. The ground only responded to the first two seats. After the fix, players three and four each lowered the surface at the right edge and traveled through the bent pipe into the lower cave in area 70. These are mechanic checks, with no course completion credit.

## Interrupted save recovery

The isolated Godot 4.8 scene `res://scenes/ui/save_recovery_checks.tscn` passed 123 checks with synthetic save chips and a test double for the core. Coverage includes the three save families, staging and backup files, erasure, truncated mirrors, retained corrupt originals, credit records, manual Undo and failed write retries. The headless core tests recorded 36,136 checks and the UI suite recorded 789,011 passes, both with zero failures. Live microphone input was excluded. The recovery scene does not simulate power loss on a real device.

## World 4-3 normal exit

The complete controller replay from the 4-2 guest save took 6,600 ticks and visited areas 69, 70 and 69. The fourth seat navigated the timed floor, opened the green and yellow pipes and reached the flag after all four characters emerged above ground. The shared exit earned mask 08 without any Star Coins. Four headless Windows processes matched the local story after 1,448 corrections with no differences, repairs or waits. All three guests resumed solo after the recovery changes. See NEWER_D03_NETWORK.jsonl. This is a team clear with player losses in the cave.
