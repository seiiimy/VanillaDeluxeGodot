"""tidy(file, when): the last touch for our programs and libraries before they are given away. Virus scanners guess by the looks of a
file they do not know, and three things looked odd in ours: a build time that is no time at all (the linker writes a check number
there), a left over part with debug notes under the name "/4", and no checksum. Nothing that runs is changed.
"""
import struct
import sys
from pathlib import Path


def tidy(path, when):
    d = bytearray(Path(path).read_bytes())
    u16, u32 = lambda o: struct.unpack_from("<H", d, o)[0], lambda o: struct.unpack_from("<I", d, o)[0]
    pe = u32(0x3C)
    assert d[:2] == b"MZ" and d[pe:pe + 4] == b"PE\0\0", path
    count, table, names, symbols = u16(pe + 6), pe + 24 + u16(pe + 20), u32(pe + 12), u32(pe + 16)
    aligned = lambda v, to: (v + to - 1) // to * to
    while True:
        row = table + (count - 1) * 40
        name = bytes(d[row:row + 8]).rstrip(b"\0").decode("latin1")
        if name[:1] == "/" and names:           # a long name stands behind the symbols
            at = names + symbols * 18 + int(name[1:])
            name = bytes(d[at:d.index(b"\0", at)]).decode("latin1")
        if not name.startswith(".debug_"):
            break
        start = u32(row + 20)                   # the last part of the file: cut off
        used = [u32(table + i * 40 + 20) + u32(table + i * 40 + 16) for i in range(count - 1)]
        assert max(used) <= start, path
        del d[max(used):]
        d[row:row + 40] = bytes(40)
        count -= 1
        last = table + (count - 1) * 40
        struct.pack_into("<H", d, pe + 6, count)
        struct.pack_into("<I", d, pe + 24 + 56, aligned(u32(last + 12) + u32(last + 8), u32(pe + 24 + 32)))       # size in memory
        names = 0
        struct.pack_into("<II", d, pe + 12, 0, 0)
    struct.pack_into("<I", d, pe + 8, int(when))
    at = pe + 24 + 64
    struct.pack_into("<I", d, at, 0)
    whole = bytes(d) + bytes(len(d) & 1)
    total = sum(struct.unpack(f"<{len(whole) // 2}H", whole))
    while total >> 16:
        total = (total & 0xFFFF) + (total >> 16)
    struct.pack_into("<I", d, at, total + len(d))
    Path(path).write_bytes(d)


if __name__ == "__main__":
    for f in sys.argv[2:]:
        tidy(f, sys.argv[1])
