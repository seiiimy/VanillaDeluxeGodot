"""Match the DS library at division edge cases before native lowering."""
from pathlib import Path
import re
import subprocess


def lower(folder, wabt):
    def run(tool, *args):
        subprocess.run([str(wabt / "bin" / tool), *args], cwd=folder, check=True)
    run("wasm2wat", "cast.wasm", "-o", "cast.wat")
    wat = (folder / "cast.wat").read_bytes().rstrip()
    if not wat.endswith(b")"):
        raise ValueError("expected a Wasm module")
    wat = re.sub(rb"(?m)^([ \t]+)(i(?:32|64))\.(div|rem)_([su])\r?$", rb"\1call $ds_\2_\3_\4", wat[:-1])
    for bits in (32, 64):
        ty = f"i{bits}"
        for op in ("div", "rem"):
            for sign in "su":
                # Dividing by one gives the required dividend and zero remainder.
                guard = "(local.get 1)"
                if op == "div" and sign == "s":
                    guard = f"""(i32.or ({ty}.eqz (local.get 1))
                        (i32.and ({ty}.eq (local.get 0) ({ty}.const {-1 << (bits-1)}))
                        ({ty}.eq (local.get 1) ({ty}.const -1))))"""
                else:
                    guard = f"({ty}.eqz (local.get 1))"
                wat += f"""
  (func $ds_{ty}_{op}_{sign} (param {ty} {ty}) (result {ty})
    ({ty}.{op}_{sign} (local.get 0) (select ({ty}.const 1) (local.get 1) {guard})))
""".encode()
    (folder / "game.wat").write_bytes(wat + b")\n")
    run("wat2wasm", "game.wat", "--debug-names", "-o", "game.wasm")
