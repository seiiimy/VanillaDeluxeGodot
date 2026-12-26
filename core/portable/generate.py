"""Translate the linked 32-bit game into C, retaining unchanged native objects."""
from pathlib import Path
import argparse
import filecmp
import shutil
import subprocess
import tempfile
from native import base, wabt


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--arm",action="store_true")
    build=base.parent/"arm-codegen" if parser.parse_args().arm else base
    src=build/"native"
    src.mkdir(parents=True, exist_ok=True)
    tool = wabt / "bin/wasm2c.exe"
    with tempfile.TemporaryDirectory(dir=build) as tmp:
        stage = Path(tmp)
        subprocess.run([tool,build / "game.wasm","-n","vd","-o",stage / "vd.c",
                        "--num-outputs","16"],check=True)
        for file in stage.glob("vd*"):
            dest = src / file.name
            if not dest.exists() or not filecmp.cmp(file,dest,shallow=False):
                print("Updated",dest)
                shutil.copyfile(file,dest)


if __name__ == "__main__":
    main()
