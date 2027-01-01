"""Build a player-safe Windows beta with the project's existing tools and a private setup test.
Usage: python -I tools/package/export_newer_beta.py EDITOR TEMPLATE LAYER OUTPUT [--bundle | --export-only]
"""
import os, sys, shutil, subprocess, json, hashlib, zipfile
from pathlib import Path
repo = Path(__file__).resolve().parents[2]
lab = Path(sys.argv[4]).resolve()
lab.mkdir(parents=True, exist_ok=True)
for key in ("APPDATA","LOCALAPPDATA"):
    os.environ[key] = str(lab / "test-profile")
os.environ.update(VD_MUTE="1", VD_NO_USB="1", SDL_JOYSTICK_HIDAPI="0", SDL_AUDIODRIVER="dummy")
(lab / "test-profile").mkdir(exist_ok=True)
sys.path.insert(0, str(repo/"tools"/"package"))
import package as p
import runpy
beta = runpy.run_path(str(repo/"tools/beta/build_info.py"))
for binary in (*p.NATIVE,*p.GRAPHICS):
    builder = "core/ext/nv/build.py" if binary in p.GRAPHICS else "core/ext/build.py"
    raw = (repo/"core"/"build"/binary).read_bytes()
    if any((beta[key]+"\0").encode("utf-16-le") not in raw for key in ("title", "version")):
        raise RuntimeError(f"Rebuild {binary} for {beta['title']} with {builder} --newer-beta")
del raw
p.STAGE = lab / "godot-stage"
if "--bundle" not in sys.argv and p.STAGE.exists():
    raise RuntimeError("Choose a new output folder for each export")
engine, template, layer=map(Path, sys.argv[1:4])
assert engine.is_file() and template.is_file() and layer.is_file()
builddir=repo/"core"/"build"
if layer.read_bytes() != (builddir/p.GRAPHICS[1]).read_bytes():
    raise RuntimeError("The supplied Vulkan layer differs from this build. Use core/build/nsmb_vk_layer.dll")
preview=lab/"Vanilla Deluxe - Newer DS Beta"
logs=lab/"logs"
logs.mkdir(exist_ok=True)
preview.mkdir(exist_ok="--bundle" in sys.argv)
version="1.1.0"
def godot(name,*args,exe=engine):
    log=logs/(name+".log")
    cp=subprocess.run([str(exe),"--headless","--audio-driver","Dummy","--log-file",str(log),*map(str,args)],
        stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=1200 if "--export-release" in args else 600,creationflags=0x08004000,cwd=repo)
    data=(log.read_text(errors="replace") if log.is_file() else "")+"\n"+cp.stdout.decode(errors="replace")
    errors=[line for line in data.splitlines() if ("SCRIPT ERROR" in line or "ERROR:" in line or "Parse Error" in line) and "Failed to read the root certificate" not in line]
    print(name,cp.returncode,"errors",len(errors),flush=True)
    if cp.returncode or errors:raise RuntimeError(errors[:8] or data[-1000:])
    return data
if "--bundle" not in sys.argv:
    print("staging",flush=True)
    files=p.stage(p.STARTS["menus"],version,"Newer DS 1.1 Beta 3", None)
    preset=p.stage_preset(template,beta["version"])
    root=p.STAGE
    for name in ["scripts/ui/data/native_campaign.gd","scripts/port/mod_assets.gd","scripts/ui/data/campaign_pack.gd","scripts/ui/data/story_progress.gd"]:
        assert name in files, name
    assert not any(n.endswith((".sav",".nds",".srl",".xdelta")) for n in files)
    project=root/"project.godot"
    project.write_text(p.set_key(project.read_text(encoding="utf8"),"application","config/custom_user_dir_name",json.dumps("VanillaDeluxe-CampaignBeta")),encoding="utf8")
    project.write_text(p.set_key(project.read_text(encoding="utf8"),"application","config/name",json.dumps(beta["title"])),encoding="utf8")
    conf=root/"export_presets.cfg"
    conf.write_text(p.set_key(conf.read_text(encoding="utf8"),"preset.0.options","shader_baker/enabled","false"),encoding="utf8")
    target=root/"core"/"build"
    target.mkdir(parents=True,exist_ok=True)
    (root/"core"/".gdignore").touch()
    shutil.copy2(builddir/p.GRAPHICS[0],target/p.GRAPHICS[0])
    print(len(files),"files",flush=True)
    godot("campaignexport-import","--path",root,"--import")
    if "--export-only" not in sys.argv:
        data=godot("campaignexport-load","--path",root,"--script",p.HERE/"game"/"load_all.gd")
        assert "loaded " in data
        print([s for s in data.splitlines() if "loaded " in s][-1],flush=True)
    godot("campaignexport-export","--path",root,"--export-release",preset,preview/p.GAME_EXE)
    for f in (*p.NATIVE,p.GRAPHICS[0]):
        shutil.copyfile(builddir/f,preview/f)
    shutil.copyfile(layer,preview/p.GRAPHICS[1])
    if not (preview/"Licenses").exists():p.write_licenses(engine,preview/"Licenses")
    config=(repo/"recomplauncher.json").read_text(encoding="utf-8").replace("{data}/VanillaDeluxe/", "{data}/VanillaDeluxe-CampaignBeta/")
    assert json.loads(config)["name"] == "Vanilla Deluxe"
    launcher = json.loads(config)
    launcher["name"] = beta["title"]
    (preview/"recomplauncher.json").write_text(json.dumps(launcher, indent=2),encoding="utf-8")
    (preview/"Campaigns").mkdir(exist_ok=True)
    (preview/"Read me.txt").write_text("Windows 1.1 Beta 3. Use a separate folder.",encoding="utf-8-sig")
    if "--export-only" in sys.argv:
        print("Export only. Script load and startup checks skipped.",flush=True)
        sys.exit(0)
    print("ready for isolated setup check",flush=True)
    result=godot("campaignexport-prepare","--prepare","--game="+os.environ["VD_ROM"],exe=preview/p.GAME_EXE)
    assert "Ready to play" in result
    print("setup OK",flush=True)
else:
    sources = {"Read me.txt": "COOP_PREVIEW.md", "Compatibility.txt": "NEWER_PARITY.md",
               "Verification.txt": "COOP_VERIFICATION.md", "Mobile and controllers.txt": "MOBILE_AND_CONTROLLERS.md",
               "Four player tests.csv": "NEWER_FOUR_PLAYER.csv"}
    for name, source in sources.items():
        shutil.copyfile(repo/"docs"/source,preview/name)
    shutil.copyfile(repo/"tools/beta/release_notes.md",preview/"Changes.txt")
    shutil.copyfile(repo/"core/ext/lzma/README.md",preview/"Licenses/LZMA2.txt")
    names = set(sources) | {"Changes.txt", p.GAME_EXE, *p.NATIVE, *p.GRAPHICS, "recomplauncher.json",
                           "Licenses/Font fonts.txt","Licenses/Godot Engine.txt","Licenses/Graphics.txt",
                           "Licenses/LZMA2.txt","Licenses/Vanilla Deluxe.txt"}
    actual = {f.relative_to(preview).as_posix() for f in preview.rglob("*") if f.is_file()}
    if names != actual:
        raise RuntimeError(f"Unexpected or missing release files {names ^ actual}")
    for name in (*p.NATIVE,*p.GRAPHICS):
        if (preview/name).read_bytes() != (builddir/name).read_bytes():
            raise RuntimeError("Re-export after rebuilding native binaries")
    for binary in (*p.NATIVE, *p.GRAPHICS, p.GAME_EXE):
        contents = (preview/binary).read_bytes().lower()
        if any(marker.encode(enc) in contents for marker in ("c:/users/", "c:\\users\\")
               for enc in ("ascii", "utf-16le")):
            raise RuntimeError(f"Local profile path in {binary}. Check debug symbols before packaging.")
    if any(f.is_symlink() for f in preview.rglob('*')):
        raise RuntimeError("Do not bundle links")
    target = lab/"Vanilla-Deluxe-1.1-Windows-Beta-3.zip"
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED, compresslevel=4) as z:
        for name in sorted(names | {"Campaigns/"}):
            z.write(preview/name, preview.name + "/" + name)
    with zipfile.ZipFile(target) as z:
        assert z.testzip() is None
        for name in names:
            assert z.read(preview.name + "/" + name) == (preview/name).read_bytes()
    sha = hashlib.sha256(target.read_bytes()).hexdigest()
    target.with_suffix(".zip.sha256").write_text(sha + "  " + target.name + "\n",encoding="ascii")
    print("Verified",len(names),"files",target,sha)
