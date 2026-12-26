#!/bin/bash
# Repair the missing Godot simulator slice, preserving the separate phone library.
# Requires a Mac with Xcode and its command line tools. No signing team required.
set -euo pipefail
cd "$(dirname "$0")"
archive="$PWD/VD104.xcframework/ios-arm64_x86_64-simulator/libgodot.a"
has_main() {
    xcrun lipo -verify_arch arm64 "$1" >/dev/null 2>&1 || return 1
    xcrun nm -arch arm64 -gU "$1" 2>/dev/null | awk '$NF=="_main" { found=1 } END { exit !found }'
}
if has_main "$archive"; then
    echo "Godot already includes the ARM64 simulator entry point"
    exit 0
fi
xcrun --sdk iphonesimulator --show-sdk-path >/dev/null
commit=6b1d9928daae3867beddb1110a99468b4b09cf34
cache="$HOME/Library/Caches/VanillaDeluxe/ios-$commit"
mkdir -p "$cache"
candidate="$cache/portable-websocket-v2.a"
if [[ -n "${VD_SIMULATOR_ARCHIVE:-}" ]]; then
    candidate="$VD_SIMULATOR_ARCHIVE"
elif [[ ! -s "$candidate" ]]; then
    echo "Building the missing ARM64 simulator engine from Godot 4.8 source"
    if [[ ! -d "$cache/godot/.git" ]]; then
        git clone --depth 1 -b 4.8-stable https://github.com/godotengine/godot.git "$cache/godot"
    fi
    [[ "$(git -C "$cache/godot" rev-parse HEAD)" == "$commit" ]]
    # Godot 4.8 uses zstandard when generating the GDExtension API header.
    # Run SCons with the same Python interpreter that owns the dependency.
    python3 -m venv "$cache/venv"
    "$cache/venv/bin/python3" -m pip install "scons>=4.8,<5" "zstandard>=0.23,<1"
    export PATH="$cache/venv/bin:$PATH"
    (
        cd "$cache/godot"
        nice -n 15 scons -j2 platform=ios target=template_debug arch=arm64 \
            simulator=yes module_lightmapper_rd_enabled=no vulkan=no metal=no opengl3=yes accesskit=no debug_symbols=no
        built="$(find bin -maxdepth 1 -name '*ios*template_debug*arm64*simulator*.a' -print -quit)"
        [[ -f "$built" ]] || { echo "Simulator archive was not generated" >&2; exit 1; }
        cp "$built" "$candidate.part"
        mv "$candidate.part" "$candidate"
    )
fi
has_main "$candidate" || { echo "The compiled engine has no arm64 _main" >&2; exit 1; }
xcrun otool -arch arm64 -l "$candidate" | awk '
    $1=="platform" { if ($2==7 || $2=="IOSSIMULATOR") ok=1; else wrong=1 }
    END {exit (!ok || wrong)}
' || { echo "Expected an iOS Simulator build. The device archive cannot be substituted." >&2; exit 1; }
xcrun lipo -create "$archive" "$candidate" -output "$archive.part"
has_main "$archive.part"
mv "$archive.part" "$archive"
echo "Added the genuine ARM64 iOS Simulator engine to this project"
