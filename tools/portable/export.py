"""Build isolated Godot platform trials. Never produces a production release."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "tools" / "package"))
import package as pkg

WORK = ROOT / "core/build/portable"
TARGETS = {"macos": ("macOS", "Mac.zip"), "android": ("Android", "Android.apk"),
           "linux": ("Linux", "Linux.x86_64"), "ios": ("iOS", "iOS.zip"), "web": ("Web", "index.html")}
TRIAL = "res://scenes/port/rom_loader.tscn"
VERSION = (pkg.HERE / "VERSION").read_text().strip()
ENGINE = json.loads((pkg.HERE / "engine.json").read_text())["version"].replace("-", ".")
ALLOWED = {".gd", ".tscn", ".json", ".uid", ".gdshader", ".gdshaderinc", ".glsl", ".glslinc",
           ".ttf", ".cfg", ".godot", ".txt", ".md", ".gdextension"}


def presets(label, bundle, team):
    text = ""
    for n, (key, (platform, suffix)) in enumerate(TARGETS.items()):
        options = {}
        if key == "macos":
            options = {"application/bundle_identifier": bundle, "application/short_version": VERSION,
                       "application/version": VERSION, "binary_format/architecture": "universal",
                       "codesign/codesign": 1, "notarization/notarization": 0}
        elif key == "ios":
            options = {"application/bundle_identifier": bundle, "application/app_store_team_id": team,
                       "application/short_version": VERSION, "application/version": "1",
                       "application/export_project_only": True, "architectures/arm64": True,
                       "user_data/accessible_from_files_app": True,
                       "user_data/accessible_from_itunes_sharing": True}
        elif key == "android":
            options = {"package/unique_name": bundle, "package/name": label, "package/signed": True,
                       "version/code": 1, "version/name": VERSION, "gradle_build/use_gradle_build": False,
                       "architectures/arm64-v8a": True, "architectures/armeabi-v7a": False,
                       "architectures/x86": False, "architectures/x86_64": True, "screen/immersive_mode": True}
        elif key == "linux":
            options = {"binary_format/architecture": "x86_64", "binary_format/embed_pck": True}
        elif key == "web":
            options = {"variant/extensions_support": False, "variant/thread_support": False,
                       "html/canvas_resize_policy": 2, "progressive_web_app/enabled": False}
        text += f'[preset.{n}]\nname="{key}"\nplatform="{platform}"\nrunnable=true\n'
        text += 'export_filter="all_resources"\ninclude_filter="*.json,*.cfg,*.glslinc"\n'
        text += 'exclude_filter="export_presets.cfg,*.nds,*.sav,*.bin,*.zip,*.dll,*.exe,*.md"\n'
        text += f'export_path=""\n\n[preset.{n}.options]\n'
        text += "".join(f"{k}={json.dumps(v)}\n" for k, v in options.items()) + "\n"
    return text


def stage(profile, team="", bundle=None):
    trial = profile == "trial"
    label = "Vanilla Deluxe " + ("World 1 Test" if trial else "Menu Test")
    bundle = bundle or "org.vanilladeluxe." + profile
    if not re.fullmatch(r"[A-Za-z][\w-]*(\.[A-Za-z][\w-]*)+", bundle, re.ASCII) or "_" in bundle:
        raise ValueError("Invalid bundle identifier")
    pkg.WORK = WORK
    pkg.STAGE = path = WORK / (profile + "-stage")
    for file, name in pkg.files_to_stage():
        if file.suffix.lower() not in ALLOWED:
            raise ValueError("Unexpected project resource: " + name)
    pkg.stage(TRIAL if trial else pkg.STARTS["menus"], VERSION, profile)
    (path / pkg.GFX).unlink(missing_ok=True)
    shutil.copyfile(HERE / "icon.svg", path / "icon.svg")
    config = path / "project.godot"
    text = config.read_text(encoding="utf-8")
    for section, key, value in (
        ("application", "config/name", label),
        ("application", "config/icon", "res://icon.svg"),
        ("application", "config/custom_user_dir_name", "VanillaDeluxe-" + profile),
        ("display", "window/handheld/orientation", 4),
        ("display", "window/stretch/scale_mode", "fractional"),
        ("display", "window/size/window_width_override", 1152),
        ("display", "window/size/window_height_override", 648),
        ("rendering", "renderer/rendering_method", "gl_compatibility"),
        ("rendering", "renderer/rendering_method.mobile", "gl_compatibility"),
        ("rendering", "textures/vram_compression/import_etc2_astc", True),
    ):
        text = pkg.set_key(text, section, key, json.dumps(value))
    if trial:
        text = re.sub(r'^VdReport=.*\n', '', text, flags=re.M)
        text = pkg.set_key(text, "display", "window/size/viewport_height", "216")
        text = pkg.set_key(text, "autoload", "TrialPad", '"*res://trial_pad.gd"')
        shutil.copyfile(HERE / "trial_pad.gd", path / "trial_pad.gd")
        shutil.copyfile(HERE / "trial_start.gd", path / "scripts/port/rom_loader.gd")
        # The legacy pause screen can return to the PC-only menu.
        shutil.copyfile(path / TRIAL[6:], path / "scenes/port/main_menu.tscn")
    config.write_text(text, encoding="utf-8")
    (path / "export_presets.cfg").write_text(presets(label, bundle, team), encoding="utf-8")
    print("Staged", label, "in", path, flush=True)
    return path


def engine(exe, *args):
    code, bad, log = pkg.engine(exe, "--path", pkg.STAGE, *args, timeout=300)
    print(log, flush=True)
    if code or bad:
        raise RuntimeError(f"Godot failed ({code}): " + "\n".join(bad[:8]))
    return log


def prepare_xcode(out, team):
    # Godot requires a Team ID even for a project-only export. Leave the
    # selector unset when no account was given. Do not invent a signing team.
    project = out / "VDTrial.xcodeproj/project.pbxproj"
    if team == "LOCALTEAM0":
        text = project.read_text(encoding="utf-8")
        text = re.sub(r"(?m)^[ \t]*(?:DevelopmentTeam|DEVELOPMENT_TEAM) = LOCALTEAM0;\n", "", text)
        project.write_text(text, encoding="utf-8", newline="\n")
        opts = out / "VDTrial/export_options.plist"
        opts.write_text(opts.read_text().replace("LOCALTEAM0", ""), newline="\n")
    shutil.copyfile(HERE / "simulator.command", out / "simulator.command")
    (out / "simulator.command").chmod(0o755)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("targets", choices=(*TARGETS, "stage"), nargs="+")
    parser.add_argument("--profile", choices=("trial", "menus"), default="trial")
    parser.add_argument("--godot", default=os.getenv("GODOT", "godot"))
    parser.add_argument("--team", default=os.getenv("APPLE_TEAM_ID", ""))
    parser.add_argument("--bundle")
    parser.add_argument("--rom", type=Path, help="Optional local headless test, never copied into the exported app")
    args = parser.parse_args()
    if args.team and not re.fullmatch("[A-Z0-9]{10}", args.team):
        parser.error("APPLE_TEAM_ID must be a ten-character identifier")
    if "ios" in args.targets and not args.team:
        print("Unsigned project only. Select your development team in Xcode.")
        args.team = "LOCALTEAM0"
    stage(args.profile, args.team, args.bundle)
    if args.targets == ["stage"] and not args.rom:
        return
    if not subprocess.check_output([args.godot, "--version"], text=True).strip().startswith(ENGINE + "."):
        parser.error("Use Godot " + ENGINE)
    engine(args.godot, "--import")
    if "loaded " not in engine(args.godot, "--script", pkg.HERE / "game/load_all.gd"):
        raise RuntimeError("Godot resource check did not finish")
    if args.rom:
        if args.profile != "trial" or not args.rom.is_file():
            parser.error("--rom requires the trial profile and a local file")
        if "TRIAL PASS" not in engine(args.godot, "--script", HERE / "smoke.gd", "--", args.rom.resolve()):
            raise RuntimeError("World 1 test did not finish")
    for key in args.targets:
        if key == "stage":
            continue
        out = WORK / "out" / args.profile / key
        out.mkdir(parents=True, exist_ok=True)
        suffix = TARGETS[key][1]
        target = out / (suffix if key == "web" else "VDTrial.zip" if key == "ios" else "VD-" + args.profile + "-" + suffix)
        target.unlink(missing_ok=True)
        engine(args.godot, "--export-debug" if key in ("android", "ios") else "--export-release", key, target)
        if not target.is_file() and not (key == "ios" and list(out.glob("*.xcodeproj"))):
            raise RuntimeError("Missing export: " + str(target))
        if key == "ios":
            prepare_xcode(out, args.team)
        print("Exported", key, "to", out, flush=True)


if __name__ == "__main__":
    main()
