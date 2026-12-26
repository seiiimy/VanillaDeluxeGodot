#!/bin/bash
# With both Apple ZIPs in the same folder, check macOS signatures, optionally
# play 800 frames silently, then link both iOS targets. Never submits an app.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d -t VanillaDeluxe104)"
trap 'if [[ -n "$tmp" && "$tmp" == */VanillaDeluxe104.* ]]; then /bin/rm -rf -- "$tmp"; fi' EXIT
/usr/bin/ditto -x -k "$here/Vanilla-Deluxe-1.0.4-Mac.zip" "$tmp"
/usr/bin/ditto -x -k "$here/Vanilla-Deluxe-1.0.4-iOS-Xcode.zip" "$tmp"
app="$tmp/Vanilla Deluxe.app"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$app"
if [[ $# -gt 0 ]]; then
    [[ -f "$1" ]]
    echo 'Checking the local cartridge and running the silent game test'
    [[ "$(/usr/bin/shasum -a 1 "$1" | cut -d ' ' -f 1)" == a22713711b5cd58dfbafc9688dadea66c59888ce ]]
    cp "$here/Checks/native-mac" "$tmp/check"
    chmod +x "$tmp/check"
    nice -n 15 "$tmp/check" "$1" > "$tmp/pixels"
    [[ "$(/usr/bin/shasum -a 256 "$tmp/pixels" | cut -d ' ' -f 1)" == d1a7f2e787628ec5013b3977201ed5865185008aafabd4f635ac7b97d0f2ff8f ]]
fi
cd "$tmp/VD104-iOS"
check_build() {
    nice -n 15 xcodebuild -quiet -project VD104.xcodeproj -scheme VD104 \
        -configuration Debug -destination "$1" -derivedDataPath "$tmp/Build" \
        -jobs 2 ARCHS=arm64 ENABLE_DEBUG_DYLIB=NO CODE_SIGNING_ALLOWED=NO build
    binary="$tmp/Build/Build/Products/Debug-$2/VD104.app/VD104"
    xcrun nm -gU "$binary" > "$tmp/$2-names"
    grep -Eq ' _vd_init$' "$tmp/$2-names"
    echo "$2 linked successfully with the native extension"
}
check_build 'generic/platform=iOS' iphoneos
check_build 'generic/platform=iOS Simulator' iphonesimulator
echo 'Apple package checks passed. Device signing and gameplay on iOS are separate checks.'
