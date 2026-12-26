"""Stage the 1.0.4 core with a native Godot player. No cartridge data is staged."""
import argparse
import os
from pathlib import Path
import plistlib
import re
import shutil
import sys
from export import HERE, ROOT, WORK, pkg, engine, presets, VERSION

sys.path.insert(0,str(ROOT / "core/portable"))
from bundle import universal

STAGE = WORK / "campaign-stage"
CORE = WORK / "full104"
OUT = WORK / "out/campaign"
PROJECT = '''config_version=5
[application]
config/name="Vanilla Deluxe"
config/version="1.0.4"
config/use_custom_user_dir=true
config/custom_user_dir_name="VanillaDeluxe-Portable"
config/icon="res://icon.svg"
run/main_scene="res://main.tscn"
[display]
window/size/viewport_width=1152
window/size/viewport_height=648
window/handheld/orientation=6
window/stretch/mode="canvas_items"
window/stretch/aspect="expand"
[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
textures/vram_compression/import_etc2_astc=true
textures/default_filters/use_nearest_mipmap_filter=false
'''
EXTENSION = '''[configuration]
entry_symbol = "vd_init"
compatibility_minimum = "4.8"
reloadable = false

[libraries]
windows.x86_64 = "res://bin/vd.dll"
android.arm64 = "res://bin/libvd.arm64.so"
android.x86_64 = "res://bin/libvd.x86_64.so"
macos = "res://bin/libvd.dylib"
ios = "res://bin/VDCore.xcframework"
'''


def stage(team, linux=False):
    pkg.WORK = WORK
    pkg.STAGE = STAGE
    lib = STAGE / "bin"
    lib.mkdir(parents=True,exist_ok=True)
    (STAGE / "project.godot").write_text(PROJECT)
    (STAGE / "main.tscn").write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://player.gd" id="1"]\n[node name="VanillaDeluxe" type="Control"]\nanchors_preset=15\nanchor_right=1.0\nanchor_bottom=1.0\nscript=ExtResource("1")\n')
    shutil.copyfile(HERE / "icon.svg",STAGE/"icon.svg")
    for file in ("player.gd","validate_port.gd","windows-courses.json"):
        shutil.copyfile(HERE/file, STAGE/file)
    # Use the tagged project's cartridge importer. RomStore also depends on
    # the original Windows frontend, so stage only the table the importer reads.
    store = (ROOT/"scripts/port/rom_store.gd").read_text(encoding="utf-8")
    table = re.search(r"(?ms)^const OV0_TABLES := \{.*?^\}",store).group()
    versions = (ROOT/"scripts/ui/data/rom_versions.gd").read_text(encoding="utf-8")
    versions = versions.replace("RomStore.OV0_TABLES","OV0_TABLES")
    versions = versions.replace("class_name RomVersions", "extends RefCounted\nconst NdsRom = preload(\"res://nds_rom.gd\")\n"+table)
    (STAGE/"rom_versions.gd").write_text(versions, encoding="utf-8")
    reader = (ROOT/"scripts/port/nds_rom.gd").read_text(encoding="utf-8")
    (STAGE/"nds_rom.gd").write_text(reader.replace("class_name NdsRom",""), encoding="utf-8")
    (STAGE/"data").mkdir(exist_ok=True)
    shutil.copyfile(ROOT/"data/ds_names.json",STAGE/"data/ds_names.json")
    for folder,original,dest in [("windows","vd.dll","vd.dll"),("android-arm64","libvd.so","libvd.arm64.so"),
                                ("android-x64","libvd.so","libvd.x86_64.so")]:
        shutil.copyfile(CORE / folder / original,lib / dest)
    universal(CORE,lib/"libvd.dylib")
    xc = lib/"VDCore.xcframework"
    slices = []
    for folder,variant in [("ios-arm64",""),("sim-arm64","simulator")]:
        name = "ios-arm64" + ("-simulator" if variant else "")
        (xc / name).mkdir(parents=True,exist_ok=True)
        shutil.copyfile(CORE / folder / "libvd.a",xc / name / "libvd.a")
        info = dict(LibraryIdentifier=name,LibraryPath="libvd.a",SupportedArchitectures=["arm64"],SupportedPlatform="ios")
        if variant:
            info["SupportedPlatformVariant"]=variant
        slices.append(info)
    (xc/"Info.plist").write_bytes(plistlib.dumps(dict(AvailableLibraries=slices,CFBundlePackageType="XFWK",XCFrameworkFormatVersion="1.0")))
    extension=EXTENSION
    if linux:
        shutil.copyfile(CORE/"linux-x64/libvd.so",lib/"libvd.so")
        extension += 'linux.x86_64 = "res://bin/libvd.so"\n'
    (STAGE / "vd.gdextension").write_text(extension)
    # Register the extension at startup on the first import too. Late
    # registration during the initial scan crashed the 4.8 Windows editor.
    cache=STAGE/".godot"
    cache.mkdir(exist_ok=True)
    (cache/"extension_list.cfg").write_text("res://vd.gdextension\n", newline="\n")
    (STAGE / "export_presets.cfg").write_text(presets("Vanilla Deluxe","org.vanilladeluxe.campaign",team or "LOCALTEAM0"))


def configure_ios_archive(project, text):
    # Godot resolves this static extension by name. A successful link can
    # still produce an unusable app when Xcode strips the entry point.
    flags = "-Wl,-u,_vd_init -Wl,-exported_symbol,_vd_init"
    text = text.replace("-Wl,-U,_vd_init", flags)
    text = text.replace("-Wl,-u,_vd_init -Wl,-export_dynamic", flags)
    if 'STRIP_STYLE = "non-global"; ENABLE_DEBUG_DYLIB = NO;' not in text:
        text = text.replace("CURRENT_PROJECT_VERSION =",
                            'STRIP_STYLE = "non-global"; ENABLE_DEBUG_DYLIB = NO; CURRENT_PROJECT_VERSION =')
    if text.count(flags) != 2 or text.count('STRIP_STYLE = "non-global"; ENABLE_DEBUG_DYLIB = NO;') != 2:
        raise ValueError("Unexpected iOS target layout. Check the Godot template.")
    scheme = project.parent / "xcshareddata/xcschemes/VD104.xcscheme"
    head, start, archive = scheme.read_text().partition("<ArchiveAction")
    archive = archive.replace('buildConfiguration = "Debug"', 'buildConfiguration = "Release"', 1)
    if not start or 'buildConfiguration = "Release"' not in archive:
        raise ValueError("Missing VD104 Archive action")
    scheme.write_text(head + start + archive, newline="\n")
    return text


def finalize_ios(out, team):
    proj=out/"VD104.xcodeproj/project.pbxproj"
    text=proj.read_text()
    # Static XCFrameworks belong in Link Binary With Libraries only.
    ref=re.search(r'(?m)^\s*(\w+) = \{isa = PBXFileReference;[^\n]+name = "VDCore.xcframework";',text)[1]
    copy_ref=re.search(r'(?m)^\s*(\w+) = \{isa = PBXBuildFile; fileRef = '+ref+r'; [^\n]*CodeSignOnCopy',text)
    if copy_ref:
        text=re.sub(r"(?m)^[ \t]*"+copy_ref[1]+r"(?:,| = .*?)$","",text)
    text=configure_ios_archive(proj, text)
    if not team:
        text=re.sub(r"(?m)^[ \t]*(?:DevelopmentTeam|DEVELOPMENT_TEAM) = LOCALTEAM0;\n","",text)
        opts=out/"VD104/export_options.plist"
        opts.write_text(opts.read_text().replace("LOCALTEAM0",""),newline="\n")
    proj.write_text(text,newline="\n")
    # The player imports local documents and simulates microphone input.
    # Keep any configured purpose strings, omit only the blank defaults.
    path = out / "VD104/VD104-Info.plist"
    info = plistlib.loads(path.read_bytes())
    for permission in ("NSCameraUsageDescription", "NSPhotoLibraryUsageDescription",
                       "NSMicrophoneUsageDescription"):
        if info.get(permission) == "":
            del info[permission]
    path.write_bytes(plistlib.dumps(info, sort_keys=False))
    simulator=(HERE/"simulator.command").read_text().replace("VDTrial","VD104").replace("Trial.nds","Game.nds")
    simulator=simulator.replace('cd "$(dirname "$0")"', 'cd "$(dirname "$0")"\nbash ./prepare-simulator.command')
    simulator=simulator.replace('ARCHS="$(uname -m)"', 'ARCHS=arm64 ENABLE_DEBUG_DYLIB=NO')
    prep=out/"prepare-simulator.command"
    prep.write_text((HERE/prep.name).read_text(),newline="\n")
    prep.chmod(0o755)
    launcher=out/"simulator.command"
    launcher.write_text(simulator,newline="\n")
    launcher.chmod(0o755)


def main():
    p=argparse.ArgumentParser()
    p.add_argument("targets",nargs="*",choices=["macos","ios","android","linux","smoke","stage"])
    p.add_argument("--godot",type=Path,required=True)
    p.add_argument("--rom",type=Path)
    args=p.parse_args()
    team=os.getenv("APPLE_TEAM_ID","")
    stage(team, "linux" in args.targets)
    if args.targets==["stage"]: return
    engine(args.godot,"--import")
    for key in args.targets:
        if key=="smoke":
            log=engine(args.godot,"--script",HERE/"native_smoke.gd","--",args.rom.resolve())
            if "NATIVE PASS" not in log: raise RuntimeError("Native test incomplete")
            continue
        out=OUT / key
        out.mkdir(parents=True,exist_ok=True)
        target=out / {"android":"VD104.apk","linux":"VD104.x86_64"}.get(key,"VD104.zip")
        engine(args.godot,"--export-release" if key in ("macos","linux","ios") else "--export-debug",key,target)
        if key=="ios":
            finalize_ios(out, team)


if __name__=="__main__":
    main()
