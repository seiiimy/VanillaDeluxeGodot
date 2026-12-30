"""Produce the developer XCFramework on a Mac with Xcode. Does not sign or publish an app."""
from pathlib import Path
import argparse
import plistlib
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def check_bundle(bundle):
    meta = plistlib.loads((bundle/"Info.plist").read_bytes())
    observed = set()
    for record in meta["AvailableLibraries"]:
        variant = record.get("SupportedPlatformVariant", "device")
        if record["SupportedPlatform"] != "ios" or record["SupportedArchitectures"] != ["arm64"]:
            raise RuntimeError("Unexpected slice")
        root = bundle / record["LibraryIdentifier"]
        if not (root / record["LibraryPath"]).is_file() or not (root / record["HeadersPath"] / "components.h").is_file():
            raise RuntimeError("Missing library or API header")
        observed.add(variant)
    if observed != {"device","simulator"} or len(meta["AvailableLibraries"]) != 2:
        raise RuntimeError("Need ARM64 iOS device and simulator libraries")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("output",type=Path)
    args = ap.parse_args()
    if sys.platform != "darwin" or not shutil.which("xcrun"):
        ap.error("Requires macOS and Xcode. Use build_ios_core.py --target cross-check on Windows.")
    output = args.output.resolve()
    output.mkdir(exist_ok=True,parents=True)
    dest = output/"VDComponents.xcframework"
    if dest.exists():
        ap.error("Use a new output directory")
    with tempfile.TemporaryDirectory(dir=output) as folder:
        tmp = Path(folder)
        headers = tmp/"headers"
        headers.mkdir()
        shutil.copyfile(ROOT/"core/ios/components.h", headers/"components.h")
        (headers/"module.modulemap").write_text('module VDComponents { header "components.h" export * }\n')
        command = ["xcrun", "xcodebuild", "-create-xcframework"]
        for sdk in ("iphoneos","iphonesimulator"):
            subprocess.run([sys.executable, ROOT/"tools/build_ios_core.py", tmp, "--target", sdk],check=True)
            library = tmp/sdk/"libVDComponents.a"
            subprocess.run(["xcrun","lipo","-verify_arch","arm64",library],check=True)
            command.extend(["-library",library,"-headers",headers])
        bundle = tmp/dest.name
        subprocess.run([*command,"-output",bundle],check=True)
        check_bundle(bundle)
        bundle.rename(dest)
    print(dest)


if __name__ == "__main__":
    main()
