#!/bin/bash
# Build and start a local iPhone simulator. No developer account or uploads.
set -euo pipefail
cd "$(dirname "$0")"
sim="$(xcrun simctl list devices available -j | /usr/bin/python3 -c '
import json, sys
phones = [d for os, devices in json.load(sys.stdin)["devices"].items()
          if ".iOS-" in os for d in devices if d["name"].startswith("iPhone")]
if not phones:
    sys.exit("Install an iOS simulator runtime from Xcode Settings first.")
print(next((p for p in phones if p["state"]=="Booted"), phones[-1])["udid"])
')"
derived="$PWD/.sim-build"
xcodebuild -project VDTrial.xcodeproj -scheme VDTrial -configuration Debug \
  -destination "platform=iOS Simulator,id=$sim" -derivedDataPath "$derived" \
  CODE_SIGNING_ALLOWED=NO ARCHS="$(uname -m)" ONLY_ACTIVE_ARCH=YES build
app="$(find "$derived/Build/Products/Debug-iphonesimulator" -maxdepth 1 -name '*.app' -print -quit)"
bundle="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")"
xcrun simctl bootstatus "$sim" -b
xcrun simctl install "$sim" "$app"
if [ -n "${1:-}" ]; then
  test -f "$1"
  data="$(xcrun simctl get_app_container "$sim" "$bundle" data)"
  cp "$1" "$data/Documents/Trial.nds"
fi
open -a Simulator
xcrun simctl launch "$sim" "$bundle"
