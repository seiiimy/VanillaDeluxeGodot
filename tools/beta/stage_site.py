"""Make a complete local preview from the maintained static site. Never deploy."""
from pathlib import Path
import argparse
import hashlib
import json
import shutil
import subprocess

REPO = "seiiimy/VanillaDeluxeGodot"
TAG = "v1.1.0-beta.2"
ZIP = "Vanilla-Deluxe-1.1-Windows-Beta-2.zip"


def published_action(archive):
    data = json.loads(subprocess.check_output(["gh", "api", f"repos/{REPO}/releases/tags/{TAG}"]))
    if data["draft"] or not data["prerelease"] or data["tag_name"] != TAG:
        raise ValueError("The beta must be a published prerelease with the specified tag")
    asset = next(a for a in data["assets"] if a["name"] == ZIP)
    sha = hashlib.sha256(archive.read_bytes()).hexdigest()
    if archive.name != ZIP or asset.get("digest") != "sha256:" + sha or asset["state"] != "uploaded":
        raise ValueError("Public asset must match the verified local ZIP")
    url = f"https://github.com/{REPO}/releases/download/{TAG}/{ZIP}"
    if asset["browser_download_url"] != url:
        raise ValueError("Unexpected asset URL")
    return (f'<a class="cta" href="{url}">Download Windows 1.1 Beta 2</a>'
            f'<a href="https://github.com/{REPO}/releases/tag/{TAG}">Release notes</a>')


def stage(src, dst, action):
    src, dst = src.resolve(), dst.resolve()
    if dst == src or dst.is_relative_to(src) or dst.exists():
        raise ValueError("Use a new output folder outside the source")
    index = (src / "index.html").read_text(encoding="utf8")
    marker = "<h2>Up next</h2>"
    if index.count(marker) != 1 or (src/"beta").exists():
        raise ValueError("Expected the original site with an Up next section")
    for file in ("data.json", "party.js", "party/party.json", "bar.js", "launch/bar3d.js", "launch/launch.js"):
        if not (src/file).is_file():
            raise ValueError("Missing site file " + file)
    release = json.loads((src/"data.json").read_text(encoding="utf8"))["release"]
    if release["url"] != f"https://github.com/{REPO}/releases/latest":
        raise ValueError("Review stable link before staging")
    files = list(src.rglob("*"))
    for p in files:
        if p.is_symlink() or getattr(p, "is_junction", lambda: False)() or p.name.startswith("."):
            raise ValueError("Unexpected link or hidden file " + str(p))
        if p.is_file() and (p.stat().st_size > 25*1024*1024 or
                (p.suffix.lower() not in {".html",".webp",".json",".js",".svg",".txt",".bin",".png",".css",".ico"}
                 and p.name not in {"_redirects","_headers"})):
            raise ValueError("Unexpected website file " + str(p))
    link = '<a class="link" href="./beta/">Windows Beta</a>'
    template = Path(__file__).with_name("beta.html").read_text(encoding="utf8")
    if template.count("{{ACTION}}") != 1:
        raise ValueError("Invalid page template")
    shutil.copytree(src, dst)
    (dst/"index.html").write_text(index.replace(marker,marker+link), encoding="utf8", newline="\n")
    (dst/"beta").mkdir()
    (dst/"beta/index.html").write_text(template.replace("{{ACTION}}",action),encoding="utf8",newline="\n")
    for p in files:
        if p.is_file() and p != src/"index.html" and p.read_bytes() != (dst/p.relative_to(src)).read_bytes():
            raise RuntimeError("Content changed in " + str(p))
    if (dst/"index.html").read_text(encoding="utf8").replace(link, "") != index:
        raise RuntimeError("Unexpected home page change")
    print("Staged",dst,"with",sum(p.is_file() for p in files),"original site files and a separate beta page")


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("source",type=Path)
    ap.add_argument("out",type=Path)
    ap.add_argument("--published",type=Path,metavar="ZIP",help="Enable download only after verifying the uploaded prerelease")
    args = ap.parse_args()
    action = (published_action(args.published) if args.published else
              '<strong class="note">Beta download pending release</strong>')
    stage(args.source,args.out,action)
