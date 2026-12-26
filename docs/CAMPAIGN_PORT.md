# Vanilla Deluxe 1.0.4 portable campaign

The portable build uses the local 1.0.4 snapshot at 400e0ce. The earlier World 1 trial has a separate export script and save folder. This branch leaves the Windows release project and its existing saves in place.

## Playing

Supply your own unmodified 32 MiB USA Nintendo DS game file. The supported SHA-1 is a22713711b5cd58dfbafc9688dadea66c59888ce. Select **Choose game file** once. On iPhone or iPad, copy the file into the app's folder in Files, then tap **Choose game file**. The file stays on the device. No cartridge, user save or input recording belongs in a package.

Select a file, Mario or Luigi and the optional Deluxe power-ups. **Play** continues the selected slot. **New game** confirms before replacing that slot. The three slots live together in campaign.sav in the app's own storage. A previous copy is kept as campaign.sav.bak. Use the game's save prompts. Pausing flushes the save data the game has actually written. It does not create a save state.

| Input | Action |
| --- | --- |
| Arrows, WASD, D-pad or left stick | Move |
| Z or Space, X, Shift, C | DS A, B, X and Y |
| Q and E | L and R |
| Enter and Backspace | Start and Select |
| Escape, Tab | Pause or resume, swap screens |
| Click or tap the lower screen | Stylus |
| M during play | Simulate the microphone |
| M while paused | Return to menu |

Touch controls support simultaneous movement, run and jump. On mobile the top bar pauses play or exchanges the screens. The game pauses on focus loss.

## Scope

This is the single-console campaign and its two-screen renderer, sound, original save format and minigames entry point. The portable front end has its own file menu. Windows multi-console co-op, link play, online rollback, desktop integrations and alternate high-resolution or Wii U graphics are outside this build. The later local iQue import changes are outside this snapshot. The core uses a deterministic clock that advances with game ticks.

The production Windows game has a 32-bit address space, overlay lifetimes, cooperative threads and platform-specific drawing and mixing. Godot exports the outer application. The native game code is compiled separately for each architecture. LLVM keeps 32-bit guest pointers, then wasm2c emits C for ahead-of-time compilation. No JavaScript engine or downloadable executable code is used on the device. The native host runs one scheduled game thread at a time and restores both stacks on a switch. The world-map travel return data has dedicated storage so it cannot overwrite the path reveal flags.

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
py -3.12 tools/portable/campaign.py --godot $env:GODOT --rom $env:CARTRIDGE smoke android macos ios
~~~

The second link disables automatic vectorization in the graphics and audio sources for ARM. The explicit vector operations for drawing scanlines stay enabled. The ARM variant is used by Android arm64, Apple silicon Macs, iPhone, iPad and the Apple silicon iOS simulator. Use the same toolchain and flags when comparing results.

For Linux x86_64 run **bash core/portable/linux.sh** with GCC and G++ in Linux or WSL after generating C. Then repeat the campaign.py command with the **linux** target. Use **py -3.12 tools/portable/deliver.py PATH** for archive checks and packaging. Add **--qa** to check that the Android QA app and user app have the same compiled player script and native libraries.

## Verification

The course sweep opens each entry in the eight production course groups. It checks for a live player and level scene after 760 frames. The parity test compares state and pixels for the first course of each world at frame 800. The replay tests apply the recorded buttons and stylus one step at a time, with rasterization disabled. Supply the uninterrupted reference save paired with the reference states. The joined search's intermediate save differs from that reference. These fixtures are local only.

~~~powershell
py -3.12 core/portable/sweep.py $env:CARTRIDGE
py -3.12 core/portable/compare.py $env:WINDOWS_TEST_EXE $env:CARTRIDGE
node --experimental-wasm-jspi core/portable/replay.mjs $env:CARTRIDGE full.keys full.ref full_p.sav
py -3.12 core/portable/native_replay.py $env:CARTRIDGE full.keys full.ref full_p.sav
py -3.12 tools/portable/android_test.py $env:GODOT
py -3.12 core/portable/arm_check.py --sample-render
py -3.12 core/portable/mac_check.py
~~~

Set **VD_ARM=1** to repeat sweep.py, compare.py and replay.mjs with the ARM version of the intermediate program. Keep that test separate from running the actual machine code on a phone. The --sample-render test draws frames 120, 400, 600, 799 and 800 as it steps the game. Without this switch it draws all frames.

The Android test package has a separate application ID. Supply a private fixture.nds and optional w1.sav through w8.sav in its own files directory. The ARM64 check links the production console and generated game objects against static Android libraries. It sends the final raw screens to standard output for hashing. Its diagnostics go to standard error. Neither test installs a cartridge in the distributed app.

On macOS unpack the Mac ZIP. The app is ad-hoc signed. For the iOS export, open VD104.xcodeproj in Xcode, select your own development team for a device build, then run on the phone. Use a unique bundle identifier if your signing team requires it. The project includes ARM64 device and Apple silicon simulator libraries. The included simulator.command takes an optional local cartridge path. Check-Apple.command in the handoff folder checks the app signature and links both iOS targets without signing. Passing a local cartridge path also runs an 800-frame silent test executable linked from the same game objects as the Mac app. No step uploads to a store.
