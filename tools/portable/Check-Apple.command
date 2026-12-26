#!/bin/bash
# Run from the transfer folder on a Mac. No sign-in, uploads or existing simulator.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d -t VanillaDeluxe104)"
sim=''
cleanup() {
    if [[ -n "$sim" ]]; then
        xcrun simctl shutdown "$sim" >/dev/null 2>&1 || true
        xcrun simctl delete "$sim" >/dev/null || echo "Could not remove temporary simulator $sim" >&2
    fi
    if [[ -n "$tmp" && "$tmp" == */VanillaDeluxe104.* ]]; then /bin/rm -rf -- "$tmp"; fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM
/usr/bin/ditto -x -k "$here/Vanilla-Deluxe-1.0.4-Mac.zip" "$tmp"
/usr/bin/ditto -x -k "$here/Vanilla-Deluxe-1.0.4-iOS-Xcode.zip" "$tmp"
app="$tmp/Vanilla Deluxe.app"
check="$here/Checks/check_results.py"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$app"
rom=""
if [[ $# -gt 0 ]]; then
    [[ -f "$1" ]]
    rom="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
    echo 'Checking the local USA cartridge and running the silent game test'
    [[ "$(/usr/bin/shasum -a 1 "$rom" | cut -d ' ' -f 1)" == a22713711b5cd58dfbafc9688dadea66c59888ce ]]
    cp "$here/Checks/native-mac" "$tmp/check"
    chmod +x "$tmp/check"
    nice -n 15 "$tmp/check" "$rom" > "$tmp/pixels"
    [[ "$(/usr/bin/shasum -a 256 "$tmp/pixels" | cut -d ' ' -f 1)" == d1a7f2e787628ec5013b3977201ed5865185008aafabd4f635ac7b97d0f2ff8f ]]
    exe="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Contents/Info.plist")"
    mkdir -p "$tmp/home/Library/Application Support"
    HOME="$tmp/home" CFFIXED_USER_HOME="$tmp/home" nice -n 15 "$app/Contents/MacOS/$exe" \
        --headless --audio-driver Dummy -- --verify-vd104 "$rom"
    result="$tmp/home/Library/Application Support/VanillaDeluxe-Portable/vd-checks/result.json"
    /usr/bin/python3 "$check" macOS "$result"
    cp "$result" "$here/Checks/macOS.json"
fi
cd "$tmp/VD104-iOS"
check_build() {
    nice -n 15 xcodebuild -quiet -project VD104.xcodeproj -scheme VD104 \
        -configuration Debug -destination "$1" -derivedDataPath "$tmp/Build" \
        -jobs 2 ARCHS=arm64 ENABLE_DEBUG_DYLIB=NO CODE_SIGNING_ALLOWED=NO build
    product="$tmp/Build/Build/Products/Debug-$2/VD104.app"
    xcrun nm -gU "$product/VD104" > "$tmp/$2-names"
    grep -Eq ' _vd_init$' "$tmp/$2-names"
    echo "$2 linked with the native extension"
}
check_build 'generic/platform=iOS' iphoneos
bash ./prepare-simulator.command
check_build 'generic/platform=iOS Simulator' iphonesimulator
if [[ -z "$rom" ]]; then
    echo 'The signature and Xcode link checks passed. Gameplay was skipped.'
    exit 0
fi
[[ "$(uname -m)" == arm64 ]] || { echo 'An Apple silicon Mac is required for ARM64 Simulator gameplay.' >&2; exit 1; }
sim="$(/usr/bin/python3 - <<'PY'
import json, subprocess, sys, uuid
def run(*args):
    return subprocess.check_output(["xcrun", "simctl", *args], text=True)
versions = [rt for rt in json.loads(run("list", "runtimes", "-j"))["runtimes"]
            if rt["isAvailable"] and ".iOS-" in rt["identifier"]]
if not versions:
    sys.exit("Install an iOS simulator runtime in Xcode.")
rt = max(versions, key=lambda row: tuple(map(int, row["version"].split("."))))
types = rt.get("supportedDeviceTypes") or json.loads(run("list", "devicetypes", "-j"))["devicetypes"]
for device in types:
    if not device["name"].startswith("iPhone"):
        continue
    try:
        uid = run("create", "VD104-"+uuid.uuid4().hex[:10], device["identifier"], rt["identifier"]).strip()
    except subprocess.CalledProcessError:
        continue
    print(uuid.UUID(uid))
    break
else:
    sys.exit("An available iPhone simulator type is required.")
PY
)"
[[ -n "$sim" ]]
xcrun simctl bootstatus "$sim" -b
xcrun simctl install "$sim" "$product"
bundle="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$product/Info.plist")"
container="$(xcrun simctl get_app_container "$sim" "$bundle" data)"
[[ -n "$container" && -d "$container/Documents" ]]
private="$container/Documents/vd-checks"
mkdir "$private"
cp "$rom" "$private/fixture.nds"
printf 'verify-vd104\n' > "$private/request.txt"
xcrun simctl launch "$sim" "$bundle" --audio-driver Dummy
/usr/bin/python3 "$check" iOS "$private/result.json" --arch arm64 --wait 2400
cp "$private/result.json" "$here/Checks/iOS.json"
echo 'Mac and iOS Simulator checks passed. A signed device run still requires an iPhone or iPad.'
