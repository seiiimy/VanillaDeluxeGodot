# Earlier World 1 platform tests

For the native 1.0.4 campaign, builds and test coverage, see [Campaign port](CAMPAIGN_PORT.md). This page records the earlier GDScript trial.

These builds run the earlier World 1 GDScript game from GitHub. Keep the tests separate from public releases. They use their own save folder and require a local USA .nds file.

## Try a build

| File | What to do | What has been verified |
| --- | --- | --- |
| World1-macOS.zip | Unzip and open the app on a Mac. It has an ad hoc signature. A Mac may require a locally signed build. | Universal Intel and Apple Silicon binary. No Mac device run or notarization. |
| World1-Android-debug.apk | Install the test APK on a compatible test device. Choose the local game file. | Debug signature verified. ARM64 and x86-64 libraries, minimum API 24 and target 36. No Android device run. |
| World1-iOS-Xcode.zip | Unzip on the Mac. Open VDTrial.xcodeproj, select your development team and a unique bundle ID for the device, then run in Xcode. | Generated project, icon catalog, Files settings, simulator and device libraries inspected. No Xcode build, device signing, IPA or TestFlight upload. |
| World1-Linux.zip | Unzip, then run ./VD-trial-Linux.x86_64 from the extracted folder. | Export booted under WSL. Linux Godot ran the input test on the staged game. Native Steam Deck testing is pending. |
| World1-Web.zip | From the extracted folder, run `python3 -m http.server 8000 --bind 127.0.0.1` and open [the local page](http://127.0.0.1:8000/). | Chromium loaded the local file and displayed 1-1. No public deployment. |

On iPhone, use Files to put one .nds in the app's folder, then tap Choose. For the simulator, the Xcode archive includes `simulator.command`. From its folder on a Mac with Xcode and an installed iPhone simulator, run `bash simulator.command "/path/to/game.nds"`. The optional argument copies a local file to the simulator. The script passed shell syntax validation only.

The first launch uses **Choose .nds file** and **Play 1-1**. Move with arrows or WASD, jump with Space or Z, run with Shift or X, and pause with Escape. The touchscreen supports multiple fingers for movement, run and jump. The trial controller and imported files stay separate from the Windows release.

## Source and scope

- [GitHub release v1.0.3](https://github.com/seiiimy/VanillaDeluxeGodot/releases/tag/v1.0.3) points to `5cafcc0`. Both [main and core-source-port](https://github.com/seiiimy/VanillaDeluxeGodot/commit/2fef74d7146b33b716f53200ed84970591ba61be) pointed to `2fef74d` when checked. That is the base for every test package.
- The separate local styles-1.0.4 worktree reached `400e0ce`, 33 commits ahead, with additional unstaged edits. A clean copy of that commit passed the same portable compile and menu check. Its changes are excluded from the test packages. Open GitHub PRs were inspected separately.
- Godot 4.8 stable loaded 378 resources for the test. The release menu profile booted without the Windows extensions and loaded 281 resources on the GitHub base and 292 on the local snapshot.
- In the Windows Godot runtime, the exported data packs for all five targets passed a headless 1-1 test with the local file. The test simulated three simultaneous touches, verified movement and jumping, released the buttons, paused and resumed. No full-level completion, full campaign, online or actual touchscreen play was verified. All five packages passed the resource scan and local ROM comparison.
- The Windows release uses `scripts/core/core_native.gd` to load a 64-bit GDExtension DLL and launch `nsmb_core.exe` as a separate 32-bit process. See `core/hw/hw.h`, `core/build.py`, `core/ext/link_win.cpp`, `core/platform/host_fiber.cpp`, `core/platform/host_win.cpp` and `core/platform/state.cpp`. The old GDScript loader and the completed release menu have different entry scenes. Replacing the C++ with the old loader drops campaign content, co-op, Deluxe rendering and rollback parity.

## Original port plan

1. Keep one game implementation. The experimental `core/portable/build.py` compiles all 993 freestanding translation units selected from the production build into a single relocatable wasm32 object using LLVM 23. This retains 32-bit pointers on a 64-bit host. The build translates the data-only assembly table, fixes a mismatched declaration and replaces the Windows linker aliases. Two profiling and diagnostic counters lose their machine-specific address or cycle information. The standalone runtime check executes matrix, memory and save operations with no imports.
2. Prove the first complete frame before investing in more platform packaging. The object still has 66 unresolved symbols, including toolchain symbols. Implement host memory and overlay initialization, stack switching, timers, arithmetic edge cases, graphics, sound, state and file services. Check indirect calls and data layouts against Windows. Run an offline replay and compare frame state and save bytes. The object is a compilation milestone and cannot start gameplay on its own.
3. Evaluate ahead-of-time native compilation of that 32-bit module behind a single in-process GDExtension interface. Start on a desktop host with one deterministic offline playthrough, then address ARM64, mobile controls, file import, backgrounding, thermal limits and physical controllers. The alternative of rewriting gameplay in GDScript needs a new parity effort. Native macOS has no 32-bit helper process support. Linux x86-64 is the closest desktop option for a separate i686 helper, but that route does little for the phones.
4. Validate co-op and rollback only after deterministic offline replay passes. The current browser preset has no native extension or threading support. Web multiplayer needs a separate transport solution. Desktop GPU hooks and GameCube USB access require platform-specific replacements or explicit feature gates.

## Rebuild in the source checkout

Use Python 3.11+, NumPy for ROM comparisons, the project's pinned Godot 4.8 stable and matching templates, and the SDK for each target. For the isolated Windows Android setup set JAVA_HOME and ANDROID_HOME to the installed JDK and SDK. Godot's private editor settings are in `core/build/portable/home/Godot`. On another machine set the paths in Godot and install the correct templates. Use a separate development identifier and your own signing configuration for devices.

```sh
python tools/portable/export.py --godot /path/to/godot --rom /path/to/game.nds ios android macos linux web
python tools/portable/verify.py --godot /path/to/godot --rom /path/to/game.nds
python tools/portable/export.py --profile menus stage
python core/portable/build.py -j 6
node core/portable/smoke.mjs
```

Set CORE_CLANG to the LLVM bin directory if needed. The native tests use Node.js and wasm-ld. Outputs stay below `core/build/portable`. The two stage folders are generated. Edit the source files outside them. The Windows packaging pipeline uses its original export preset.

[Godot iOS export](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_ios.html) · [macOS export](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_macos.html) · [Android export](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html) · [Web export](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html) · [Apple 32-bit compatibility](https://support.apple.com/en-us/103076) · [Android 64-bit support](https://developer.android.com/google/play/requirements/64-bit)
