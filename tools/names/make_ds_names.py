"""make_ds_names.py ROM: writes data/ds_names.json, the order of the files of the USA version as check numbers of their names (no
names, no content). scripts/ui/data/rom_versions.gd finds the same files in another version of the game with it."""
import json, struct, sys
from pathlib import Path

rom = Path(sys.argv[1]).read_bytes()
u16 = lambda b, o: struct.unpack_from("<H", b, o)[0]
u32 = lambda b, o: struct.unpack_from("<I", b, o)[0]


def number(path):
    """FNV-1a. A folder of three capital letters is the region (USA, EUR, CHN) and counts as USA."""
    parts = path.split("/")
    parts = ["USA" if len(p) == 3 and p.isalpha() and p.isupper() and i < len(parts) - 1 else p for i, p in enumerate(parts)]
    h = 0x811C9DC5
    for c in "/".join(parts).encode():
        h = (h ^ c) * 0x01000193 & 0xFFFFFFFF
    return h


def names(b, table):
    out = {}
    def walk(k, path):
        o, fid = table + u32(b, table + (k & 0xFFF) * 8), u16(b, table + (k & 0xFFF) * 8 + 4)
        while b[o]:
            n, name = b[o] & 127, b[o + 1:o + 1 + (b[o] & 127)].decode("ascii")
            if b[o] & 128:
                walk(u16(b, o + 1 + n), path + name + "/")
                o += 3 + n
            else:
                out[fid] = path + name
                fid, o = fid + 1, o + 1 + n
    walk(0xF000, "")
    return [out[i] for i in sorted(out)], min(out)


def archive(d):
    o = 16
    while d[o:o + 4] != b"BTNF":
        o += u32(d, o + 4)
    return names(d, o + 8)[0]


def unpacked_program(rom):
    """The first part of the program, unpacked: two archives with menus and texts are in it."""
    at, size, base = u32(rom, 0x20), u32(rom, 0x2C), u32(rom, 0x28)
    d = rom[at:at + size]
    k = next(i for i in range(0, 0x8000, 4) if u32(d, i) == 0xDEC00621) - 0x1C
    d = d[:u32(d, k + 0x14) - base]
    head, more = u32(d, len(d) - 8), u32(d, len(d) - 4)
    o, s, t, stop = bytearray(d) + bytearray(more), len(d) - (head >> 24), len(d) + more, len(d) - (head & 0xFFFFFF)
    while s > stop:
        s -= 1
        f = d[s]
        for _ in range(8):
            if s <= stop:
                break
            if f & 0x80:
                n, back = (d[s - 1] >> 4) + 3, ((d[s - 1] & 15) << 8 | d[s - 2]) + 3
                s -= 2
                for _ in range(n):
                    t -= 1
                    o[t] = o[t + back]
            else:
                s, t = s - 1, t - 1
                o[t] = d[s]
            f = f << 1 & 255
    return bytes(o)


files, first = names(rom, u32(rom, 0x40))
fat = u32(rom, 0x48)
packs = {}
for i, p in enumerate(files):
    if p.startswith("ARCHIVE/") and p.endswith(".narc"):
        a, b = struct.unpack_from("<II", rom, fat + (first + i) * 8)
        packs[str(number(p))] = [number(n) for n in archive(rom[a:b])]
main, o = unpacked_program(rom), 0
for key in ("menu", "message"):
    o = main.index(b"NARC", o + 1)
    list_ = archive(main[o:o + u32(main, o + 8)])
    assert list_[0].startswith(key)
    packs[key] = [number(n) for n in list_]
all_ = [number(p) for p in files]
assert len(set(all_)) == len(all_) and first == 131
text = json.dumps({"first": first, "files": all_, "packs": packs}, separators=(",", ":"))
Path(__file__).resolve().parents[2].joinpath("data", "ds_names.json").write_text(text, encoding="ascii", newline="\n")
print(len(all_), "files,", len(packs), "archives,", len(text), "bytes")
