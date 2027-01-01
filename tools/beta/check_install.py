"""Cold-test a locally built Windows beta using private player inputs.
Run after draft.ps1 validation. Never put the private inputs inside the ZIP.
"""
import argparse
import hashlib
import os
from pathlib import Path
import subprocess
import tempfile
import zipfile


def sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def check(game, directory, original, archive, patched):
    profile = directory / "profile"
    profile.mkdir()
    env = {k: v for k, v in os.environ.items() if not k.startswith("VD_")}
    env.update(APPDATA=str(profile), LOCALAPPDATA=str(profile), VD_MUTE="1", VD_NO_USB="1",
               SDL_AUDIODRIVER="dummy", SDL_JOYSTICK_HIDAPI="0")
    digest = sha(patched)
    if digest != "85ebd2cefe2eb56ae1b97bbcc562025bff0dcbe4073a4140a92f919b87fe09f6":
        raise ValueError("Expected the official US 1.19 patched image for this regression test")

    def launch(tag, source=None, reject=False):
        log = directory / (tag + ".log")
        cmd = [game, "--headless", "--audio-driver", "Dummy", "--log-file", log,
               "--prepare"]
        if tag == "base":
            cmd.append("--game=" + str(original))
        if source:
            cmd.append("--campaign=" + str(source))
        r = subprocess.run(cmd, cwd=game.parent, env=env, capture_output=True,
                           creationflags=0x08004000, timeout=300)
        text = log.read_text(errors="replace")
        if reject:
            ok = r.returncode == 1 and "wrong-input campaign" in text
        else:
            ok = r.returncode == 0 and "Ready to play" in text
        if not ok or "SCRIPT ERROR" in text:
            raise RuntimeError(f"{tag}: {text[-600:]}")
        print(tag, "passed", flush=True)
        return text

    def verify():
        records = list(profile.rglob("current.txt"))
        if len(records) != 1 or records[0].read_text().strip() != digest:
            raise RuntimeError("Unexpected active campaign")
        data = records[0].parent / "packages" / (digest + ".nds")
        if sha(data) != digest:
            raise RuntimeError("Installed campaign does not match the supplied patched game")

    if "Newer DS installed" in launch("base") or list(profile.rglob("current.txt")):
        raise RuntimeError("Unexpected expansion on clean install")
    originals = list(profile.rglob("rom/nsmb.nds"))
    if len(originals) != 1 or sha(originals[0]) != sha(original):
        raise RuntimeError("Setup changed the original US image before campaign import")
    inbox = game.parent / "Campaigns"
    (inbox / archive.name).write_bytes(archive.read_bytes())
    if "Newer DS added" not in launch("discover"):
        raise RuntimeError("Archive discovery or native import failed")
    verify()
    damaged = directory / "damaged.7z"
    damaged.write_bytes(b"not a valid archive")
    launch("damaged", damaged, reject=True)
    verify()
    launch("archive", archive)
    verify()
    launch("patched", patched)
    verify()
    restart = launch("restart")
    if "Newer DS installed" not in restart:
        raise RuntimeError("Restart failed to recognize the installed campaign")
    if "Checking the separate campaign" in restart:
        raise RuntimeError("Campaign was discovered twice")
    verify()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("package", "original", "archive", "patched"):
        parser.add_argument(name, type=lambda p: Path(p).resolve(strict=True))
    args = parser.parse_args()
    files = [args.original, args.archive, args.patched]
    before = list(map(sha, files))
    package = args.package
    if sha(package) != Path(str(package) + ".sha256").read_text().split()[0]:
        raise ValueError("Beta checksum mismatch")
    with tempfile.TemporaryDirectory(prefix="vd-beta-check-") as tmp:
        root = Path(tmp).resolve()
        game = root / "Vanilla Deluxe - Newer DS Beta" / "Vanilla Deluxe.exe"
        with zipfile.ZipFile(package) as z:
            for name in z.namelist():
                if not (root / name).resolve().is_relative_to(game.parent):
                    raise ValueError("Unexpected package path")
            z.extractall(root)
            for name in z.namelist():
                if not name.endswith("/") and z.read(name) != (root / name).read_bytes():
                    raise ValueError("Extracted file mismatch")
        check(game, root, *files)
    if before != list(map(sha, files)):
        raise RuntimeError("Player inputs changed")
    print("Verified clean launch, discovery, native patching, rejection, update and restart")


if __name__ == "__main__":
    main()
