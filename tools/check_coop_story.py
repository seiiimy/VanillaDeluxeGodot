"""Run two to four isolated headless players on this PC with no STUN, router setup, or real input."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import runpy
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
valid_input = runpy.run_path(str(ROOT / "tools/search_course.py"))["valid_input"]
FLAGS = 0x08004000 if os.name == "nt" else 0  # CREATE_NO_WINDOW | BELOW_NORMAL_PRIORITY_CLASS


def replay_package(args):
    """Recover the official 1.19 package, never the mounted game or another user's profile."""
    if not args.reuse_mount:
        return None
    if (not args.campaign or not args.trace or args.host_pack or args.guest_pack or args.missing):
        raise ValueError("--reuse-mount requires a matching --campaign --trace replay")
    # Match the exact base and supported installer inputs, including the guest's
    # alternate format. Unknown versions must use the normal installer.
    data = ROOT / "scripts/ui/data"
    ids = dict(re.findall(r'^const (US_SHA256|OFFLINE_119|PATCH_119|IMAGE_119) := "([0-9a-f]{64})"',
                          (data / "native_campaign.gd").read_text() +
                          (data / "campaign_pack.gd").read_text(), re.MULTILINE))
    formats = {".nds": "IMAGE_119", ".srl": "IMAGE_119", ".7z": "OFFLINE_119",
               ".xdelta": "PATCH_119", ".xdelta3": "PATCH_119", ".vcdiff": "PATCH_119"}
    for path in {args.campaign, args.same_pack} - {None}:
        expected = formats.get(path.suffix.lower())
        if not expected or hashlib.sha256(path.read_bytes()).hexdigest() != ids[expected]:
            raise ValueError(f"--reuse-mount needs a verified 1.19 campaign input: {path}")
    if hashlib.sha256(args.rom.read_bytes()).hexdigest() != ids["US_SHA256"]:
        raise ValueError("--reuse-mount needs the verified original US game")
    # Pin the byte layout produced by NativeCampaign.mount for this pair.
    mount = args.reuse_mount.read_bytes()
    if hashlib.sha256(mount).hexdigest() != "170da539e6c889e8056d0e64a4ee3b7cd40ca424d1ec4bca61bb69f94c0c6642":
        raise ValueError("Unexpected 1.19 mounted image")
    package = memoryview(mount)[0x236000:int.from_bytes(mount[0x48:0x4c], "little")]
    if hashlib.sha256(package).hexdigest() != ids["IMAGE_119"]:
        raise ValueError("Mounted campaign does not match the installer")
    return ids["IMAGE_119"], package


def prepare_package(out, replay):
    digest, package = replay
    folder = out / "user/campaigns/newer_ds"
    (folder / "packages").mkdir(parents=True)
    with (folder / "packages" / (digest + ".nds")).open("xb") as f:
        f.write(package)
    with (folder / "current.txt").open("xb") as f:
        f.write(digest.encode("ascii"))
    return folder / "packages" / (digest + ".nds")


def story_block(chip):
    """Check both copies of file 1, ignoring device settings outside that file."""
    if len(chip) != 8192:
        raise ValueError("Truncated story chip")
    block = chip[256:850]
    if block != chip[4352:4946] or block[2:10] != b"Mario2d\0":
        raise ValueError("Story blocks are inconsistent or missing")
    checksum = sum(block[2:10])
    for byte in block[10:]:
        checksum = (((checksum << 1) & 0xffff) | (checksum >> 15)) ^ byte
    if checksum != int.from_bytes(block[:2], "little"):
        raise ValueError("Story checksum mismatch")
    return block[10:]


def expand_route(path, base, players):
    """Expand a checked-in controller change list into a private per-frame trace."""
    rows = path.read_text(encoding="ascii").splitlines()
    if not rows or not rows[0].startswith("# Frame then"):
        return path
    previous = None
    output = []
    for row in rows[1:]:
        tick, *buttons = row.split()
        tick = int(tick)
        if tick > 60000 or (tick <= len(output) if previous is not None else tick != 0):
            raise ValueError("Invalid route frame")
        output.extend([previous] * (tick - len(output)))
        if buttons == ["END"]:
            if row != rows[-1] or not output:
                raise ValueError("Unexpected route ending")
            expanded = base / "route.txt"
            expanded.write_text("\n".join(output) + "\n", encoding="ascii")
            return expanded
        if len(buttons) != players or any(not valid_input(int(x)) for x in buttons):
            raise ValueError("Invalid controller masks")
        previous = " ".join(buttons)
    raise ValueError("Missing route ending")


def trace_core(trace, base, players):
    """Link a disposable test executable using the original game and a timed pad.

    The menu normally samples the pad when it draws. A replay must change the
    local input on an exact turn. Both peers still send their own inputs over
    the live connection. The release executable and its objects stay untouched.
    """
    import sys
    sys.path.insert(0, str(ROOT / "core" / "ext"))
    import build as ext

    net = ROOT / "core" / "net"
    frames = [list(map(int, row.split())) for row in trace.read_text().splitlines()]
    if not (100 < len(frames) <= 60000 and all(
            len(row) == players and all(valid_input(b, 0x8000) for b in row) for row in frames)):
        raise ValueError(f"Expected {players} controller masks per line from coop_test --pad-out")
    inputs = ",\n".join("{" + ",".join((str(value) + "u" for value in row)) + "}" for row in frames)
    source = (net / "session.cpp").read_text()
    where = "        lines_.put(config_.local, ++committed_, latch_.commit());"
    if source.count(where) != 1:
        raise RuntimeError("Game input API changed")
    script = """        static const unsigned int pads[][%d] = {
%s
        };
        Input local;
        if (committed_ >= 0 && committed_ < %d && config_.local < %d)
        {
            const unsigned sample = pads[committed_][config_.local];
            local.pad = sample & 0x7fff;
            local.touch = (sample >> 15) & 1;
            local.x = (sample >> 16) & 255;
            local.y = sample >> 24;
        }
        latch_.read(local);
""" % (players, inputs, len(frames), players)
    unit = base / "session.cpp"
    unit.write_text(source.replace(where, script + where))
    obj = base / "test-session.obj"
    ext.run([ext.tool("clang++"), "--target=i686-pc-windows-msvc", *ext.FLAGS,
             "-fwrapv", "-fno-strict-aliasing", "-I" + str(net), "-c", unit, "-o", obj])
    link = ext.BUILD / "link"
    # The extension build extracts its own copy of core.lib. Linking that copy
    # after only rebuilding the native tests can silently replay an older game.
    response_list = link / "nsmb_core.rsp"
    archive = ext.BUILD / "core.lib"
    if not response_list.exists() or (archive.exists() and archive.stat().st_mtime_ns > response_list.stat().st_mtime_ns):
        raise RuntimeError("Run core/ext/build.py --test after rebuilding core.lib before network replays")
    listing = response_list.read_text()
    target = str(link / "objects" / "session.obj")
    if listing.count(target) != 1:
        raise RuntimeError("Build core/ext/build.py for this checkout first")
    response = base / "test.rsp"
    response.write_text(listing.replace(target, str(obj)))
    # Move linker output into the isolated test folder as well.
    ext.BUILD = base
    program = base / "trace_core.exe"
    ext.build(program, ext.GAME, [*ext.HOST, ext.EXT / "host" / "host_ahead.cpp", ext.EXT / "host" / "host_state.cpp",
              ext.EXT / "host" / "host_partner.cpp", ext.EXT / "host" / "classic_feed.cpp"],
              ("dbghelp", "oldnames", "ws2_32", "bcrypt", "iphlpapi", "user32"),
              [f"-Wl,@{response}", *ext.QUIET, "-Wl,/base:0x10000000", "-Wl,/dynamicbase:no",
               "-Wl,/largeaddressaware:no", "-Wl,/safeseh:no", "-Wl,/opt:noref", "-Wl,/opt:noicf"])
    return program


def missing_classes(root):
    """Find new or moved scripts before launching several copies of a stale project."""
    cache = root / ".godot/global_script_class_cache.cfg"
    registry = cache.read_text(encoding="utf-8") if cache.is_file() else ""
    names = set(re.findall(r'"class": &?"(\w+)"', registry))
    paths = set(re.findall(r'"path": "res://([^"]+)"', registry))
    for script in (root / "scripts").rglob("*.gd"):
        text = script.read_text(encoding="utf-8-sig")
        match = re.search(r"^class_name\s+(\w+)", text, re.MULTILINE)
        if match and (match[1] not in names or script.relative_to(root).as_posix() not in paths):
            yield match[1]


def ensure_classes(editor, base):
    missing = sorted(missing_classes(ROOT))
    if not missing:
        return
    # The runtime does not discover new class_name entries after a hotfix.
    # Import once with an empty profile, before linking or starting any peers.
    profile = base / "import"
    profile.mkdir()
    env = dict(os.environ, APPDATA=str(profile), LOCALAPPDATA=str(profile),
               XDG_DATA_HOME=str(profile), XDG_CONFIG_HOME=str(profile), XDG_CACHE_HOME=str(profile),
               VD_NO_USB="1", VD_MUTE="1", SDL_AUDIODRIVER="dummy", SDL_JOYSTICK_HIDAPI="0")
    print("Refreshing project classes", *missing, flush=True)
    with (profile / "console.txt").open("xb") as output:
        subprocess.run([editor, "--headless", "--audio-driver", "Dummy", "--path", str(ROOT),
                        "--log-file", str(profile / "import.log"), "--import"],
                       stdout=output, stderr=subprocess.STDOUT, env=env, cwd=ROOT,
                       creationflags=FLAGS, timeout=420, check=True)
    remaining = sorted(missing_classes(ROOT))
    if remaining:
        raise RuntimeError(f"Project import failed for {remaining}. See {profile}")


def pair(args):
    base = Path(tempfile.mkdtemp(prefix="coop-", dir=args.out)).resolve()
    print("Test folder", base, flush=True)
    view_step = getattr(args, "one_screen_at", 0)
    if view_step and (view_step < 1 or not args.trace or not args.campaign):
        raise ValueError("Specify a positive tick in a Newer DS replay")
    warp = getattr(args, "warp_guest", None)
    if warp:
        if not (args.campaign and args.trace and args.rehost and args.players == 4
                and args.course_cell in (38, 120) and not args.secret and not args.coins):
            raise ValueError("Use --warp-guest only for the four-seat World 2 or 5 cannon replay")
        before, after = (story_block(p.read_bytes()) for p in (args.rehost, warp))
        expected = (1, 12, 4, 0) if args.course_cell == 38 else (4, 8, 5, 0)
        if (before[0x20], before[0x28], after[0x20], after[0x28]) != expected:
            raise ValueError("Expected the side course guest and a separately verified destination guest")
    package = replay_package(args)
    ensure_classes(args.editor, base)
    seats = ("host", "guest", "guest2", "guest3")[:args.players]
    replay_id = package[0] if package else ""
    temporary_images = []
    if package:
        for who in seats:
            temporary_images.append(prepare_package(base / who, package))
        del package
    if args.trace:
        args.trace = expand_route(args.trace, base, args.players)
    program = trace_core(args.trace, base, args.players) if args.trace else None
    processes = {}
    passed = True
    try:
        for seat, who in enumerate(seats):
            out = base / who
            if not replay_id:
                out.mkdir()
            if view_step and who in ("guest", "guest3"):
                # DS Widescreen opens the offline title when leaving co-op.
                # Seed an unused chip and require every byte to survive.
                chip = out / "user/saves/vanilla/nsmb.sav"
                chip.parent.mkdir(parents=True, exist_ok=True)
                with chip.open("xb") as f:
                    f.write(b"\xff" * 8192)
            env = {k: v for k, v in os.environ.items() if not k.startswith("VD_")}
            campaign = args.campaign or (args.host_pack if who == "host" else None)
            if who == "guest" and (args.guest_pack or args.same_pack):
                campaign = args.guest_pack or args.same_pack
            if who == "guest" and args.missing:
                campaign = None
            if warp:
                env["VD_WARP_GUEST"] = warp.resolve().as_posix()
            if view_step:
                env["VD_ONE_SCREEN_AT"] = str(view_step)
            if replay_id:
                env["VD_REUSE_PACKAGE"] = replay_id
            env.update(APPDATA=str(out), LOCALAPPDATA=str(out), XDG_DATA_HOME=str(out),
                       XDG_CONFIG_HOME=str(out), XDG_CACHE_HOME=str(out), VD_ROLE=who, VD_SEAT=str(seat), VD_COUNT=str(args.players),
                       VD_ROM=args.rom.resolve().as_posix(), VD_MEET=(base / "invite").as_posix(),
                       VD_NO_USB="1", VD_MUTE="1", SDL_AUDIODRIVER="dummy", SDL_JOYSTICK_HIDAPI="0",
                       VD_OUT=out.as_posix(), VD_CASE="coop", VD_LOOK="classic", VD_SECONDS="20",
                       VD_DELUXE="1" if args.deluxe else "", VD_BAD=args.delay,
                       VD_CAMPAIGN=campaign.resolve().as_posix() if campaign else "",
                       VD_NEWER="1" if args.campaign else "", VD_EXPECT_TIME=str(args.timer),
                       VD_RAIL="1" if args.rail else "", VD_BLACKOUT=str(args.blackout),
                       VD_INCOMPATIBLE="1" if args.missing or args.guest_pack else "",
                       VD_EARN_MASK=str((16 if args.secret else 8) | args.coins), VD_COURSE_CELL=str(args.course_cell), VD_TRACE=args.trace.resolve().as_posix() if args.trace else "",
                       VD_CORE_EXE=program.as_posix() if program else "",
                       VD_NO_CREDIT="1" if args.no_guest_credit and who == "guest" else "",
                       VD_REHOST=args.rehost.resolve().as_posix() if args.rehost else "",
                       VD_SAVE=args.save.resolve().as_posix() if args.save else "")
            with (out / "console.txt").open("wb") as output:
                processes[who] = subprocess.Popen(
                    [args.editor, "--headless", "--audio-driver", "Dummy", "--max-fps", "120", "--path", str(ROOT),
                     "--log-file", str(out / "peer.log"), "res://scripts/net/tests/campaign_program.tscn"],
                    stdout=output, stderr=subprocess.STDOUT, cwd=ROOT, env=env, creationflags=FLAGS)
        # The scene budgets up to 210 seconds of play alone. Include
        # headless engine startup, package verification, joining, and solo resume.
        deadline = time.monotonic() + (600 if args.trace else 540) + (args.players - 2) * 100
        for who, proc in processes.items():
            code = proc.wait(timeout=max(0.1, deadline - time.monotonic()))
            # A failed process launch may not reach the Godot logger.
            log_path = base / who / "peer.log"
            if not log_path.exists():
                log_path = base / who / "console.txt"
                print(who, "exited before peer.log", hex(code & 0xffffffff), flush=True)
                passed = False
            log = log_path.read_text(errors="replace")
            print(who, code, *log.splitlines()[-10:], sep="\n", flush=True)
            if (code or "finished, 0 failed" not in log or "SCRIPT ERROR" in log
                    or (view_step and "ok: single gameplay viewport " not in log)
                    or (replay_id and "ok: verified replay package " + replay_id not in log)):
                passed = False
                if code:
                    break
    finally:
        for proc in processes.values():
            if proc.poll() is None:
                proc.terminate()
                proc.wait(timeout=10)
        # Reuse-mode tests stage four private copies of the same verified
        # image. Keep profiles, logs and saves, but release the staged images
        # once the peers close. Never touch an installer input or mount.
        for image in temporary_images:
            if image.is_file() and hashlib.sha256(image.read_bytes()).hexdigest() == replay_id:
                image.unlink()
    if not passed:
        return 1
    if args.missing or args.guest_pack:
        print("Campaign mismatch rejected")
        return 0
    mode = "newer_ds" if args.campaign else "deluxe" if args.deluxe else "vanilla"
    for who in processes:
        root = base / who / "user" / "saves"
        allowed = {root / mode, root / mode / "stories"}
        unrelated = {p for p in root.rglob("*.sav") if p.parent not in allowed}
        expected = {root / "vanilla/nsmb.sav"} if view_step and who in ("guest", "guest3") else set()
        if unrelated != expected or any(p.read_bytes() != b"\xff" * 8192 for p in expected):
            raise RuntimeError("Unrelated campaign save changed")
    stories = [list((base / who / "user" / "saves" / mode / "stories").glob("*.sav"))
               for who in processes]
    if args.rehost:
        source = base / "host" / "user" / "saves" / mode / "stories" / "0000000000000001.sav"
        if source.read_bytes() != args.rehost.read_bytes():
            raise RuntimeError("Rehosting changed the starting story")
        stories[0].remove(source)
        # Solo play writes DS settings outside the campaign data.
        if any(len(group) != 1 for group in stories) or len({group[0].name for group in stories}) != 1:
            raise RuntimeError("Rehosted copies do not match")
        blocks = [story_block(group[0].read_bytes()) for group in stories]
        if len(set(blocks)) != 1:
            raise RuntimeError("Rehosted story data differs between peers")
        if warp and blocks[0] != after:
            raise RuntimeError("Cannon destination differs from independent local replay")
        print(mode, "rehost and solo resume passed", hashlib.sha256(blocks[0]).hexdigest())
        return 0
    if not all(len(paths) == 1 for paths in stories):
        raise RuntimeError("Each peer should have one story")
    host = stories[0][0]
    data = host.read_bytes()
    if len(data) != 8192 or any(group[0].name != host.name or group[0].read_bytes() != data for group in stories[1:]):
        raise RuntimeError("Different confirmed stories")
    print(mode, args.players, "matching stories", hashlib.sha256(data).hexdigest())
    return 0


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("editor", type=Path)
    parser.add_argument("rom", type=Path)
    parser.add_argument("--out", type=Path)
    parser.add_argument("--players", type=int, default=2, choices=(2, 3, 4))
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--deluxe", action="store_true")
    mode.add_argument("--campaign", type=Path, help="install this local campaign in both profiles and select it")
    parser.add_argument("--reuse-mount", type=Path, metavar="IMAGE",
                        help="seed private profiles from a verified 1.19 mount for repeated --trace runs")
    parser.add_argument("--warp-guest", type=Path, help="Compare a cannon replay to the local check_campaign_warp.py guest")
    parser.add_argument("--host-pack", type=Path, help="install only on host while selecting the original mode")
    parser.add_argument("--timer", type=int, default=0, help="expected starting timer for the synthetic probe")
    mismatch = parser.add_mutually_exclusive_group()
    mismatch.add_argument("--guest-pack", type=Path)
    mismatch.add_argument("--missing", action="store_true")
    mismatch.add_argument("--same-pack", type=Path, help="another format of the same local campaign")
    parser.add_argument("--rail", action="store_true", help="check alternating cart jumps on a synthetic rail")
    parser.add_argument("--blackout", type=int, default=0, help="milliseconds of complete packet loss during play")
    parser.add_argument("--save", type=Path)
    parser.add_argument("--rehost", type=Path)
    parser.add_argument("--one-screen-at", type=int, default=0, metavar="TICK",
                        help="Check live single-screen layout on each peer at a gameplay tick")
    parser.add_argument("--trace", type=Path)
    parser.add_argument("--secret", action="store_true", help="Require the alternate exit for this replay")
    parser.add_argument("--coins", type=int, choices=range(8), default=0, help="Required Star Coin bits earned in this run")
    parser.add_argument("--course-cell", type=int, choices=range(200), metavar="INDEX", default=1,
                        help="Expected normal exit, zero-based world * 25 + map node")
    parser.add_argument("--no-guest-credit", action="store_true")
    parser.add_argument("--delay", default="")
    raise SystemExit(pair(parser.parse_args()))
