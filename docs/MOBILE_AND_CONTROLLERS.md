# iPhone, iPad, Surface Duo and controllers

## Build 189 component checks

After integrating 1.0.94, both ARM64 preview archives needed the fixed-point division implementation and local input handling without the desktop visitor service. The iOS Mach-O and Android ELF base and preview archives now pass the scheduler tests under ARM64 instruction emulation. The checks include signed division, inclined rails, four-seat input isolation, two packed preview frames, area changes and a World 2-4 cart jump. The terrain test expanded 6,930 pages in 176 areas. These are component checks. There is no installable phone build, full mobile campaign or verified mobile network session.

## What is implemented

The iOS and Android UI paths support automatic orientation, safe area conversion and separate fingers for walking, running, jumping and touching the lower screen. Menu opens the pause menu. Pad collapses the on-screen buttons for a connected controller. Rotating, changing display geometry or losing focus clears held touches. Suspending a local game opens the pause menu. Resuming recomputes the safe bounds. Both platforms skip desktop window changes and request the system file picker even when a controller was used last.

When Android reports a full-length interior cutout through Godot, the game places one DS picture on either side of it. The touch controls avoid the gap, and the lower DS screen receives stylus input on the right or bottom panel. With no reported hinge, the usual single-display layouts apply. A Surface Duo may require a separate Android bridge to report the hinge. Device spanning and native file-picker access remain unverified.

The input code shares the same button words across the keyboard, touch controls, gamepads and rollback. The GameCube adapter's native USB reader is Windows specific. USB and Bluetooth gamepads using the general gamepad path still need to be paired, exposed and mapped by the OS and engine. The project recognizes Mayflash and Lossless GameCube names, supported adapter identifiers, Xbox and XInput, DualShock 4, DualSense, Nintendo controllers and 8BitDo devices using the standard controller modes. Names and button labels do not install a Bluetooth driver.

## Test evidence

The Windows headless test suite covers 2670 × 1878 and 2034 × 1398 in the interface size list. The mobile checks cover those two sizes, 2556 × 1179, 2340 × 1080 and 2048 × 1536, each in both orientations. They exercise simulated safe insets and pixel scaling, multitouch, direction changes, releases, resizing and button masks. They also check screen placements. No physical device was paired, unplugged or reconfigured.

Run the split-display checks separately without a game image in an imported Godot project. These simulate a 2784 × 1800 display in both orientations with an 84-pixel gap, uneven safe insets and a half-size viewport. They check screen placement, simultaneous run and jump, stylus coordinates, input release and return to one display.

```sh
godot --headless --audio-driver Dummy --path . res://scripts/ui/tests/handheld_checks.tscn
```

## Four-seat ARM64 gameplay components

Use `vd_frame_step_party` to submit one to four controllers before VBlank. The first seat also supplies hardware keys, microphone and stylus. Layout bits select jump and run bindings per seat. `vd_frame_input` exposes down, pressed, released and repeated keys plus touch coordinates through the native participant and slot input routines. The previous `vd_frame_step` call remains available for one controller.

`vd_jump_step` uses the game's launch and vertical movement routines for an unobstructed jump. The caller supplies horizontal speed, power, jump stage and permission to take off. Collision checks, ground detection, character animation and action selection still need a running course scene.

The ARM64 course preview now accepts `board_cart` with the actual entrance coordinates or one live foot position and vertical speed per seat. Windows and the preview use the same rail contact check. Both paths recognize the two exit zones in the cart settings and release the party with the outgoing velocity. The host can supply its own positions or use `start_walk` and `step_course` to control small players before boarding and after release. The latter keeps one correction history for the entire sequence. It handles flat ground, half-tile quadrants and top-only floors. It uses the default character order. Carrying, scripted entrances, slopes and dynamic ground remain open. The updated iOS and Android archives each contain 86 ARM64 objects and passed the 43-symbol audit. No device, visual or gameplay result accompanies these changes.

For an open area, pass a minecart object index to `vd_course_cart_begin` once the boarding rules are satisfied. Advance it with `vd_course_cart_step` and an occupied-seat mask once per input frame. It reads the campaign's paths and nodes directly and uses the shared rail logic. The optional [Godot course preview](../core/ios/CART_VIEW.md) can start at a selected cart, track the camera and rewind 32 input frames with their four-seat histories. Enemy carts can damage the shared vehicle and a checkpoint can repair it within a ride. The untested preview API can restore the party at a flag after a wreck or fall. Rider rendering, retry UI, transitions and network rollback still require the full course scene. Mobile cart encounters, acceleration, slope alignment and controller restoration have no device or gameplay results yet.

Both ARM64 instruction tests passed with four independent pad states, mixed button layouts, touch bounds, key repeat, jump launch, early release and a fresh session. With the supplied 1.19 image, the tests opened World 2-4, selected a real rail cart and rejected a duplicate step. Seat four initiated the jump. A press from seat one left ownership unchanged, and releasing seat four shortened the jump. This short test ends in the air. Landing, rearming and completing the ride on mobile remain unverified.

The freestanding instruction test uses a 16 MiB allocator in a 40 MiB address range above 4 GiB. Its test-only free function does nothing, so the allocator must hold the stacks from successive independent sessions. These sizes do not estimate app memory requirements.

## ARM64 developer builds

Use LLVM with Clang, llvm-ar, llvm-nm, ld.lld and ld64.lld on PATH or set CORE_CLANG to their bin directory. The instruction test also requires Python with the unicorn package (tested with 2.1.4). No game image is needed.

```sh
python tools/build_ios_core.py OUTPUT --target cross-check
python tools/build_ios_core.py OUTPUT --target android-cross-check
python tools/check_ios_scheduler.py OUTPUT
```

The base archives include the fixed-point arctangent routine and angle tables. The Godot preview adds three objects for the extension and mobile course view. The iOS target uses ARM64 Mach-O and the Android target uses AArch64 ELF. They include the renderers, mixer, hardware math, archive decoder, cart and shared save logic, native stack switch, SDK thread initialization, mutexes, interrupt handlers, VRAM banking, mapped DMA, SDK GX graphics routines, NitroFS file commands, course resources, foreground tile expansion, the first native actor and frame stepping. Native entry points and fiber pointers live outside the 32-bit saved registers.

Each build checks that every public C function in `core/ios/components.h` has exactly one global code definition before replacing the output archive. Both current cross-check archives passed with 42 functions. The previous pair passed with the old header and failed against the current header because `vd_frame_copy` was missing. To check an existing archive without running it, use either command below. These checks cover symbol names and definitions. They do not check argument types or the final app link.

```sh
python tools/ios_abi.py OUTPUT/cross-check/libVDComponents.a --format macho
python tools/ios_abi.py OUTPUT/android-cross-check/libVDComponents.a --format elf
```

The test linked and executed both scheduler variants in ARM64 instruction emulation with code, data and stacks above 4 GiB. It exercised SDK launcher, worker and idle threads, stack markers, a contended mutex, host yields, regular and timer interrupts, replay of a stack-local counter after rewind, wakeup by interrupt, thread exit, join and shutdown. Stack copies contain native return addresses and are valid only inside one running session. They exclude globals, hardware and game memory. Remote stack imports are disabled.

The in-process interface in core/ios/components.h accepts a compiled entry function via vd_frame_start. Each vd_frame_step advances 263 scanlines and composes the two displays. vd_frame_display returns the selected top or bottom buffer until the next step or vd_frame_stop. The emulation test used a synthetic SDK program. Its first two frames verified bank A mapping in both directions, buttons, touch, microphone level, two vertical blanks, 526 horizontal blanks, a scanline 96 palette change across all 49,152 pixels of each display and a screen swap.

For a caller-owned frame, allocate `VD_FRAME_BYTES` (393,216 bytes) and call `vd_frame_copy(destination, capacity_in_bytes)` on the simulation thread after a successful step. It returns 1 for a complete 256 × 384 RGBA8 image with the top display first, matching the buffer layout of the portable 1.0.4 Godot bridge. Both ARM64 instruction tests compared all 98,304 pixels before and after a display swap, checked the trailing guard word and confirmed rejection of null, undersized and overlapping buffers, calls before the first frame and calls after shutdown. These checks stop at the buffer. The 1.1 mobile app still needs a gameplay bridge and on-device display verification.

Passing NULL for the 3D layer now renders the native polygon list when the display or capture needs it. The renderer latches a pending swap before VBlank DMA and draws after the game can upload textures. A caller can still override the 3D layer for a frame. The ARM64 test runs SDK graphics initialization, loads and multiplies matrices, checks VRAM pointers and delivers a DMA fill interrupt. It sends two triangles by FIFO DMA and checks all 49,152 composited pixels against a 128 × 96 rectangle and two backdrop colors. A second swap sent during VBlank clears the next frame.

vd_dma_start accepts DS bus addresses. The tests covered immediate 16-bit and 32-bit copies, overlapping transfers, stepping in both directions, fixed addresses, a VBlank completion interrupt and 384 visible-line transfers with destination reload. Invalid spans disarm the channel before the offending transfer. Fixed 32-bit geometry port writes feed the renderer. Timing 7 drains the geometry FIFO synchronously. Repeating FIFO DMA, other timing modes, remaining SDK calls with host pointers, audio sequencing and game startup still require integration.

Cross-checks use declaration-only headers in core/ios/cross-headers, serial rendering and heap-backed stacks. The SDK paths use threaded rendering and protected pages below stacks. Use --target iphoneos or --target iphonesimulator with Xcode on macOS. For Surface Duo, set ANDROID_NDK_HOME and use --target android to build an arm64-v8a library for API 29. Both SDK paths still need verification.

### Static course preview in Godot 4.8

The optional `VDMobileCourse` extension loads native course resources, reports entrance metadata and renders a static map at a chosen camera position. It uses the shared Godot C binding, the ARM64 SDK thread driver and the native tile renderer. It has no player update loop, HUD or network session. The launcher does not select it as a game backend.

```sh
python tools/build_ios_core.py OUTPUT --target cross-check --godot-preview
python tools/build_ios_core.py OUTPUT --target android-cross-check --godot-preview
python tools/check_ios_scheduler.py OUTPUT --godot-preview --rom PATH_TO_PRIVATE_1_19_IMAGE
python tools/check_ios_godot.py PATH_TO_WINDOWS_X64_GODOT_4_8 PATH_TO_PRIVATE_1_19_IMAGE
```

The first two commands create separate `libVDMobileCourse.a` archives with 83 objects and 43 public functions each. The additional symbol is `vd_mobile_course_init`, the GDExtension entry point. Cross-check archives use freestanding test headers. The same preview option is available on the SDK build targets. A device app would still need SDK libraries and final linking with the entry point retained and exported.

The third command exercises the native preview session under ARM64 instruction emulation. Both targets checked exclusive ownership, rejection of an invalid entrance, changing areas after closing a session and the World 1-1 scenery checksums at (112, 320) and (119, 323). The fourth command builds an isolated native x64 test DLL using Windows fibers in place of the ARM64 stack switch. It runs a temporary project in headless Godot with dummy audio. The host check passed typed and dynamic registration, four staggered starts, session cleanup, the same two scenery checksums and the foreground-only checksum at (112, 320). The isolated Windows profile also reported a root certificate store read error. This test makes no network requests.

Use one instance on the main thread and pass a verified private image. The host test checks the 1.19 SHA-256 before starting Godot. The native mount checks filesystem structure. Keep the input immutable while mounted. Use `-1` for the default entrance or an exact entry ID from 0 through 127. The final argument enables scenery.

```gdscript
var preview := VDMobileCourse.new()
if preview.open_course(verified_bytes, 0, -1, 4, true):
    var info := preview.course_info()
    if preview.draw_map(info.left, info.bottom - 192):
        var rgba := preview.image()
    preview.stop()
```

`image()` returns a caller-owned packed copy of both screens, or an empty array until the first successful draw. The course occupies the top half. The bottom half contains no gameplay UI. Calling `stop()` or releasing the instance frees the frame session and card reference.

### Reading a game image in memory

The host verifies the image identity, then calls `vd_rom_mount` with an immutable A2DE image. The host retains the bytes until successful replacement or `vd_rom_unmount`. Mount checks file table bounds, directory links and file ranges before the SDK can use them. A rejected image leaves the previous mount available. With the session stopped, `vd_rom_read_file` accepts a path such as `rom:/course/A01_1.bin`. Pass a null output and zero capacity to query its remaining size.

Starting a frame session copies the card header into shared memory and locks host file operations. The game calls `FS_Init` and uses the SDK file queue. Reads complete in memory. No mobile filesystem permissions or external storage paths are assumed. Stopping the session restores the host archive at its root.

The normal test uses a synthetic card. Both ARM64 targets exercised nested directories, case-insensitive path lookup, seeking, asynchronous reads, invalid file IDs, malformed images and the session lock. To repeat the additional comparison against a privately supplied Newer DS 1.19 image, run the following command locally.

```sh
python tools/check_ios_scheduler.py OUTPUT --rom PATH_TO_PRIVATE_1_19_IMAGE
```

The comparison mounted a read-only image above 4 GiB and verified the World 1-1 course and background files by path against all 10,548 bytes of file table entries 822 and 823. It did not execute game code from the image. The native game entry, overlay data, player code and mobile engine bridge still need integration.

### Native course setup

After mounting a verified image, call `vd_course_open` with the flat campaign area index and one to four players. Index 0 selects the first area of World 1-1. Use `vd_course_open_entry` for an explicit entrance. `vd_course_object` and `vd_course_tile` return copies of placement records. A staged course survives frame startup. Closing the course, stopping the session or replacing or unmounting the image releases it.

The mobile loader substitutes writable buffers for the desktop file slots. It validates all 14 table spans and the selected entrance before handing them to the game's `TryLoadCourseTables`. The original slot, entry, zoom and rectangle routines compute the start. The mobile code applies the same four-player spacing as `CourseScene::InitCourseSetup`. The synthetic test covers missing default IDs, malformed table offsets and preservation of an existing area after a failed load.

The optional 1.19 test runs in a native SDK thread under ARM64 instruction emulation. It checked the World 1-1 timer, entry, four player positions, camera bounds, 92 object records, 869 map placements and transitions to the second and third areas. Across 180 campaign slots, 174 loaded using the default or first-record fallback. Two required a valid alternate entrance, ID 2 for flat index 49 and ID 1 for index 55. Indices 47, 77, 108 and 133 contained no entrances or rectangles and were rejected. The 176 loaded areas contained 715 entrance records, 347 rectangles, 12,149 raw object records and 92,998 background placements.

These are resource counts before object filtering. The test entry does not run the complete course scene. Overlay kind tables, campaign object filtering, spawning actors from placements, gameplay camera updates, transitions and audio remain outside this test.

### Course tiles and scenery

Call `vd_course_build_map(seed)` after opening an area. A positive return is the number of populated 16 × 16 tile pages. Use `vd_course_map_cell(column, row)` to read the logical tile at a 16-pixel grid position. Replacing or closing the course invalidates the map. During a frame session, call `vd_course_draw_map(left, top)` before stepping to set the camera in pixels. This stage takes over VRAM banks A and E and the main display registers.

`tools/ios_tiles.py` extracts the shared game writer, its tables, wrapping and display remapping into temporary includes at build time. The mobile wrapper bounds the scripts and keeps three-byte entries aligned when a tile number contains a delimiter byte. It reads the mounted image's character data, screen entries and palettes, including the two additional tilesets in the supplied 1.19 layout.

The Windows game allocates a zero-cleared 0x800-byte offset table per tile bank and reads only the bytes present in each file. The mobile loader reproduces the zero-filled tail without reading past the file. On 1.19, `vd_course_map_fallbacks()` counts 68 such script-zero selections in flat area 140 and one each in 30, 143 and 175. `vd_course_map_skipped()` reports a single empty script in flat area 10. The original block writer also leaves that cell unchanged.

For scenery, call `vd_course_load_scenery()` once after building the map. It returns the BG1 and BG3 display bits (2 and 8) or −1 on error. The shared 2D renderer places BG2 over these layers using the selected view's parallax factors at 1:1 zoom. The 1.19 lookup shared with Windows restores BG3 indices 67–74 and the revised BG1 files at indices 36 and 51. Animated tiles, separate quad graphics, per-line scroll, screen-half swaps, actors and HUD remain outside this stage.

The private 1.19 tests on both ARM64 targets expanded 6,930 pages across 176 areas and loaded 172 BG1 and 170 BG3 layers. They checked all 49,152 output pixels through a frame checksum and a colored-pixel count at World 1-1 camera positions (112, 320) and (119, 323), first with the foreground alone and again with both scenery layers. These are ARM64 instruction-emulation checks. Device testing and connection to the mobile app are still pending.

### Terrain interactions

Pass the logical tile from `vd_course_map_cell` to `vd_course_tile_flags` for the current area's collision and interaction bits. An optional `VDTerrainState` supplies the game's 64-bit event flags, timer ID, alternate tile mode and giant-player mask. The query uses the native tile flag selectors, both gameplay flag files and the common interaction table. It does not advance actor physics. The ARM64 tests cover switches, alternate blocks, both custom cart tilesets and giant interactions for each of four seats.

### Native actors and timed bricks

The ARM64 build compiles the game's process lists, parent and child links, lifecycle gates, `WorldObject` movement methods and `CountdownTimer` factory. It uses native C++ member pointers and 16 aligned actor slots. Only the countdown kind is registered. The synthetic test exercises both timer durations, movement limits, blocked updates, ID lookup and deletion of a 16-level tree.

Call `vd_actors_step` once per game tick with the execute and draw masks. The host currently drives this pass separately from frame presentation. Closing a course requests deletion, drains the lists and clears the strike records. Until the course scene is available, brick timers are root processes.

After building a map, `vd_course_counted_strike` resolves a timed brick by its tile flags and runs the game's `AddStrikeAtTile`. The optional 1.19 test strikes World 1-1 cell (69, 22) ten times before the timer expires. The next strike after 200 active ticks must return `0x800a`. Player collisions, awarding coins, replacing bricks, model heaps and on-device gameplay remain untested and unconnected to this API.

Run `python tools/check_newer_scenery.py PATH_TO_PRIVATE_119_NDS` to compare the shared scenery and terrain lookups against data in the unmounted 1.19 image. The checker runs the C++98 selector in ARM64 emulation and treats the overlay as read-only data. It also checks that the stock tables remain unchanged.

tools/check_mobile_components.py takes the original US image, 1.19 archive and expected patched image. On 64-bit Windows, the host test verified bounded bus addresses, independent main and sub displays across 49,152 pixels each, native integer division, square root, vector magnitude, stereo sample mixing, address bounds, four seats sharing jumps, replay credit and reconstruction of the exact campaign. The renderer comparison used portable_test.exe on Windows, with six matching raw frames across A01_1, B04_1 and H10_1. It does not exercise ARM hardware instructions on a device.

On a Mac with Xcode, run python3 tools/package_ios_components.py OUTPUT to build both Apple SDK variants and combine them into VDComponents.xcframework. The packaging script checks both slices and headers. It has not been run against Apple SDKs here. It packages developer components only.

## What blocks native mobile play

There is no iPhone app, IPA, TestFlight build or Android APK in this delivery. The Windows game runs as a 32-bit process alongside a 64-bit Godot host. Packaging the existing Godot project for a phone would omit the game itself.

| Work remaining | Evidence in this checkout |
|---|---|
| Finish the game actors, sequence driver and full rollback on ARM64. Preserve game layouts for serialized records and translated pointers. | core/ext/build.py selects i686-pc-windows-msvc for the game. scripts/core/core_native.gd describes the 32-bit pointer dependency. |
| Replace child process launch, shared memory and Windows synchronization with an in-process native interface. Port network, file and audio platform calls. | core/ext/link_win.cpp and core/ext/nsmb_core.cpp implement the current host path. |
| Register the core and archive decoder in an iOS engine extension, then adapt rendering and safe file import to iOS storage. | scripts/core/core_native.gd and scripts/core/gfx/gfx_native.gd select Windows x86-64 libraries. |
| Build with an Apple SDK, sign and deploy privately on hardware. | The [Godot iOS export guide](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_ios.html) requires macOS and Xcode. No configured Apple build environment was available here. |

For device acceptance, test folding mid-jump, rotating in the menus, screen cutouts, safe touch targets, stylus drags, suspending during saves and networking, Files import, controller pairing and reconnecting, sound, sustained frame rate and rollback with Windows peers. Verify each phone display and iPad separately. A passing simulator layout alone is insufficient.
