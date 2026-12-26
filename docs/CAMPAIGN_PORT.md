# Vanilla Deluxe 1.0.4 portable campaign

The portable build uses [the official v1.0.4 tag](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.4) at 6cfe782. The earlier World 1 trial has a separate export script and save folder. This branch leaves the Windows release project and its existing saves in place.

## Playing

Select **Choose File** and supply your own unmodified USA .nds file or a ZIP that contains it. The USA file is 32 MiB with SHA-1 a22713711b5cd58dfbafc9688dadea66c59888ce. The 1.0.4 iQue conversion path is included. Only the USA input was available for these checks. On iOS, you can also place your file in the app's Documents directory through Files and reopen the app.

**Original** starts the game's own title, file selection, minigames and options. Touch the lower screen or use the controls configured under **Controls**. The two screens stack in portrait. Tap the pause icon on a phone or press Escape on desktop to open the 1.0.4 menu. **More Modes** provides the project's file selector, Deluxe power-ups, local multiplayer and network play. The in-game Start button still belongs to the game.

The portable app stores separate three-slot saves for Vanilla and Deluxe. Use the in-game save prompts. When upgrading from an early portable trial, back up campaign.sav before replacing the app. The 1.0.4 save manager can import that DS save file. Your original Windows release uses a separate app directory.

## Crossplay

Everyone needs the matching Crossplay build. The earlier Windows stable build uses a different service and protocol. New Windows players should unzip both files together and run VanillaDeluxe.exe. The native console, Godot client and room protocol are shared by Windows, Linux, Android, macOS and iOS.

1. Open **More Modes**, then **Play Together** and the online option.
2. Choose co-op, versus, or two to four minigame players with the third button. Create a room and share the private ten-character code with the other players.
3. Friends select **Join a Room** and enter the code. The game starts when all seats are filled. Each device controls one seat and sees its own screens in linked games.
4. **New** starts a separate online co-op save. **Continue** requires matching online saves on both devices. Save before leaving. A disconnected room ends for everyone.

The room service relays buttons, stylus coordinates, pause events, game settings and periodic consistency checks over WSS. No cartridge, screen contents or saves travel through it. The game waits for each player's inputs, with a nine-tick buffer. This is lockstep, so slow connections or slow devices can stall play. The Windows stable rollback protocol is separate. Use private codes only with people you trust.

## Scope

The portable player supports Classic graphics, widescreen campaign play, local co-op, versus and minigames. It uses the release's menu scripts, file picker, font, touch-screen layout and save manager. The original game pictures and sound are read from the player's file. Mobile-specific changes include touch controls, a larger portrait import panel and display placement. Windows-only integrations, the optional HD and Wii U renderers and legacy rollback are outside the portable player.

The production Windows game has a 32-bit address space, overlay lifetimes, cooperative threads and platform-specific drawing and mixing. Godot exports the outer application. The native game code is compiled separately for each architecture. LLVM keeps 32-bit guest pointers, then wasm2c emits C for ahead-of-time compilation. No JavaScript engine or downloadable executable code is used on the device. Each local instance runs one scheduled game thread at a time and restores both stacks on a switch. The world-map travel return data has dedicated storage so it cannot overwrite the path reveal flags.

## Rebuild on Windows

Use 64-bit Python 3.12, LLVM 23 with LLD, MSVC headers and libraries, Godot 4.8 stable with matching export templates, and a Java and Android SDK setup. Node with --experimental-wasm-jspi is needed only for the intermediate tests. Keep the following local tool directories in core/build/portable/sdk.

- wasi-sysroot-35.0+m and libclang_rt-35.0+m from WASI SDK 35
- binaryen-version_134.a and wabt-1.0.42 including the wasm2c runtime and headers
- simde at 71fd833d9666141edcd1d3c109a80e228303d8d7
- android-ndk-r29 with the Windows x86_64 LLVM sysroot, API 24 libraries and compiler-rt builtins
- zig-x86_64-windows-0.14.1 with its Darwin headers and libSystem stub

Run from the checkout root. Set GODOT and CARTRIDGE to absolute paths. A configured APPLE_TEAM_ID is optional for the project export. Use an isolated export profile with the Android SDK, JDK and debug key set. Use a fresh build directory when changing compilers, flags or SDKs.

~~~powershell
py -3.12 core/portable/build.py -j 3
py -3.12 core/portable/link.py
py -3.12 core/portable/generate.py
py -3.12 core/portable/link.py --arm
py -3.12 core/portable/generate.py --arm
py -3.12 core/portable/native.py -j 3 windows android-arm64 android-x64 mac-arm64 mac-x64 ios-arm64 sim-arm64
py -3.12 core/portable/mac_check.py
py -3.12 tools/portable/campaign.py --godot $env:GODOT --rom $env:CARTRIDGE smoke windows android macos ios
~~~

The second link disables automatic vectorization in the graphics and audio sources for ARM. The explicit vector operations for drawing scanlines stay enabled. The ARM variant is used by Android arm64, Apple silicon Macs, iPhone, iPad and the Apple silicon iOS simulator. Use the same toolchain and flags when comparing results.

For Linux x86_64 run **bash core/portable/linux.sh** with GCC and G++ in Linux or WSL after generating C. Then repeat the campaign.py command with the **linux** target. Use **py -3.12 tools/portable/deliver.py PATH** for archive checks and packaging. The optional **--qa** checks a separately generated QA build. The current player has a built-in opt-in test, so the QA package is unnecessary for release verification.

## Verification

The course sweep opens each entry in the eight production course groups. It checks for a live player and level scene after 760 frames. The parity test compares state and pixels for the first course of each world at frame 800. The replay tests apply the recorded buttons and stylus one step at a time, with rasterization disabled. Supply the uninterrupted reference save paired with the reference states. The joined search's intermediate save differs from that reference. These fixtures are local only.

~~~powershell
py -3.12 core/portable/sweep.py $env:CARTRIDGE
py -3.12 core/portable/compare.py $env:WINDOWS_TEST_EXE $env:CARTRIDGE
node --experimental-wasm-jspi core/portable/replay.mjs $env:CARTRIDGE full.keys full.ref full_p.sav
py -3.12 core/portable/local_test.py $env:CARTRIDGE
py -3.12 core/portable/extended_test.py $env:WINDOWS_TEST_EXE $env:CARTRIDGE
py -3.12 core/portable/native_replay.py $env:CARTRIDGE full.keys full.ref full_p.sav
py -3.12 tools/portable/android_test.py $env:GODOT
py -3.12 core/portable/arm_check.py --sample-render
py -3.12 core/portable/mac_check.py
~~~

Set **VD_ARM=1** to repeat sweep.py, compare.py and replay.mjs with the ARM version of the intermediate program. Keep that test separate from running the actual machine code on a phone. The --sample-render test draws frames 120, 400, 600, 799 and 800 as it steps the game. Without this switch it draws all frames.

The Android test package has a separate application ID. Supply a private fixture.nds and optional w1.sav through w8.sav in its own files directory. The ARM64 check links the production console and generated game objects against static Android libraries. It sends the final raw screens to standard output for hashing. Its diagnostics go to standard error. Neither test installs a cartridge in the distributed app.

## Verifying the exported apps

Each package has an opt-in check. No cartridge is packaged. Verification operates inside the private vd-checks directory and writes result.json. The suite imports a local USA cartridge, checks portrait and landscape touch targets, simultaneous controls, stylus mapping, pausing, sound, save backups, three independent file resets, damaged save rejection, Luigi and the minigame menu. Additional checks run a two-player campaign, compare the widescreen frame with the reference, enter a versus match, confirm independent views and test stylus routing, packets and individual minigame screens with two to four players. These checks inject input and cannot measure the behavior of physical controllers. The verifier opens the game's 9, 10, 10, 11, 11, 12, 11 and 12 courses across Worlds 1–8.

Each course runs for 760 steps with scripted input, sound mixing and the last 206 steps rendered. At the final step the suite checks the scene, position, turn, timer, audio frame count and SHA-256 of both screens. The reference video and game state come from the Windows v1.0.4 test program. The audio counts come from the portable sweep. The suite verifies course openings only. Finishing a course, optional exits, all collectibles and every minigame require separate tests.

For the desktop executable use **--headless --audio-driver Dummy -- --verify-vd104 /absolute/path/to/game.nds**. For a new mobile test profile put the cartridge in **vd-checks/fixture.nds** and a one-line **verify-vd104** in **vd-checks/request.txt** under the app's files directory on Android or Documents on iOS. The request is consumed on launch. The Android emulator must support OpenGL ES 3. Use a private profile and remove it after the run. Check the completed report with **python3 check_results.py Android /path/to/result.json --arch x86_64** or substitute the OS and architecture of the run. Keep windows-courses.json beside check_results.py.

For the independent Windows table run **py -3.12 core/portable/course_reference.py PATH_TO_CORE_TEST_EXE PATH_TO_USA_FILE** after the two sweeps. Compare core/build/portable/verification/windows.json with tools/portable/windows-courses.json. Run **node --experimental-wasm-jspi core/portable/map_regression.mjs PATH_TO_USA_FILE full.keys** with and without **--idle**. This checks the World 1 tower's scripted hidden state, prompt, reappearance and next course. Repeat with VD_ARM=1.

The extra test **py -3.12 core/portable/tape.py TARGET PATH_TO_USA_FILE RUNS** replays full.keys, checks full.ref and compares all bytes against full_p.sav. The Linux target uses the local Ubuntu-24.04 WSL distribution. The android-x64 target uses the dedicated VD104 AVD and its private fixture. Set **--serial** if the local emulator has another port. It never targets a physical phone. Both tests link the production native console and gameplay objects and disable drawing. They bypass the Godot interface.

## Additional local checks

The extended Windows test uses the untouched v1.0.4 test executable and the same native game objects as the portable player. For each course it runs scripted movement, running and repeated jumps. It compares every simulated step for 2,400 steps with drawing disabled. It can be split across processes by setting **--lanes N** and using each **--lane** from 0 to N minus 1. The resulting summaries are in core/build/portable/extended.

On a Windows build host with Ubuntu-24.04 on WSL, run the following from the repository root. Use the same compilers as the build. The ARM checks require a disposable, headless VD104 emulator on emulator-5588 with the private app verification fixture, plus qemu-aarch64-static at /data/local/tmp/qemu-arm64 inside that emulator. Use **--build-only** on probe_worlds.py to compile without starting a test.

~~~powershell
py -3.12 core/portable/apple_probe.py mac-x64 mac-arm64 ios-arm64 sim-arm64
py -3.12 core/portable/probe_worlds.py mac-x64 --rom $env:CARTRIDGE --runs $env:RUNS
py -3.12 core/portable/arm_check.py --sample-render
py -3.12 core/portable/probe_worlds.py mac-arm64 ios-arm64 sim-arm64 android-arm64
~~~

The Apple compatibility harness uses the two game dylibs from this build and links the two iOS game archives into test libraries. It checks that the original read-only machine code is present in each test executable. It supplies Linux or Android library calls and thread-local storage. Guest traps abort the test. The x86-64 test runs in WSL. The ARM64 tests use instruction emulation. The ARM course test draws frames 555, 759 and 760 plus any required display captures. Its reference covers the first course of each world. The Intel test covers all 86 courses. These tests do not run the Apple OS, frameworks, signing, GPU, Godot application or physical input.

## Apple builds

The iOS device project uses Godot's release template and the Xcode Archive action uses Release. The project explicitly exports the static Godot entry point and preserves external symbols during stripping. Verify the **exported IPA**, since a successful archive can still lose the entry point. On a Mac, unpack it into a fresh folder and run the checks there.

```sh
codesign --verify --strict --deep Payload/VD104.app
xcrun lipo -verify_arch arm64 Payload/VD104.app/VD104
xcrun nm -gU Payload/VD104.app/VD104 | grep ' _vd_init$'
xcrun dyld_info -exports Payload/VD104.app/VD104 | grep ' _vd_init$'
```

The Mac ZIP contains the ad-hoc signed Intel and Apple silicon application. The iOS project targets iOS 15 and later. For hardware, open VD104.xcodeproj in Xcode, choose your development team in Signing & Capabilities, select a device and run. Use a unique bundle identifier if needed. No upload or signing credentials are included.

The Godot 4.8 export template's simulator engine lists two architectures, but the actual archive contains only x86-64 objects. See [Godot issue 118161](https://github.com/godotengine/godot/issues/118161). The device engine and the two game libraries contain ARM64 code. The simulator requires an Apple silicon Mac, Xcode and an installed iOS runtime. **prepare-simulator.command** checks the architecture of the actual archive. On its first run it can fetch Godot's pinned 4.8 source and build the missing engine with SCons, installing SCons and zstandard in a private Python environment. It caches that build under ~/Library/Caches/VanillaDeluxe. To use an existing matching arm64 simulator build, set VD_SIMULATOR_ARCHIVE to its absolute path. The device library stays unchanged. **simulator.command** runs that preparation before an interactive Simulator launch.

For unattended local checks keep the entire transfer folder together and run **bash Check-Apple.command "/absolute/path/to/game.nds"**. The script verifies the app signature, tests the native Mac executable, runs the exported Mac app headlessly in a temporary home, links both iOS targets with Xcode and tests the app on a newly created temporary simulator. It saves macOS.json and iOS.json under Checks on success. Omitting the cartridge skips the gameplay runs. The script deletes only its temporary simulator and temporary files. These checks require a Mac and do not replace signing or on-device play.
