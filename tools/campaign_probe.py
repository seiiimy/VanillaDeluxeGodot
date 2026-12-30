"""Make a private, artificial mount test from a supplied US base.

This is NOT Newer DS, and is never shipped. Change the first course timer
and add empty index folders to exercise native selection without pretending
to test mod-specific content. Write only to a new file in a scratch profile.
"""
import argparse
import hashlib
from pathlib import Path
import struct
import zlib

US = "9f67fef1b4c73e966767f6153431ada3751dc1b0da2c70f386c14a5e3017f354"
MAGIC = b'VD-PROBE'
DIRS = [b"zc_levelpreview", b"zf_newjyotyu", b"zi_wsel", b"zj_fsel"]


def u32(data, pos):
    return struct.unpack_from("<I", data, pos)[0]


def mount_probe(data, timer=411, settings=None):
    if hashlib.sha256(data).hexdigest() != US:
        raise ValueError("Requires the original US version")
    rom = bytearray(data)
    rom[:12] = MAGIC.ljust(12, b' ')
    fnt, ns, fat, fs = struct.unpack_from("<4I", data, 64)
    names = data[fnt:fnt + ns]
    count = u32(names, 0) // 8
    shift = 8 * len(DIRS)
    root_end = u32(names, 8) - 1
    assert names[root_end] == 0
    new = bytearray()
    for index, name in enumerate(DIRS):
        new.extend(bytes([128 | len(name)]) + name + struct.pack("<H", 0xf000 + count + index))
    ft = bytearray(names[:8 * count]) + bytearray(shift)
    for i in range(count):
        struct.pack_into("<I", ft, 8 * i, u32(names, 8 * i) + shift + (len(new) if i else 0))
    ft.extend(names[count * 8:root_end] + new + names[root_end:])
    # Historical FNT layout. Keep the root count, follow the new references.
    for j in range(len(DIRS)):
        struct.pack_into("<IHH", ft, 8 * (count + j), len(ft), fs // 8 + j, 0xf000)
        ft.extend(b'\x05probe\0')
    ft_at = len(rom)
    rom.extend(ft)
    rom.extend(bytes(-len(rom) % 4))
    ft2 = bytearray(data[fat:fat + fs])
    for j in range(len(DIRS)):
        ft2.extend(struct.pack("<II", len(rom), len(rom) + 4))
        rom.extend(bytes([j + 1]) * 4)
    struct.pack_into("<4I", rom, 64, ft_at, len(ft), len(rom), len(ft2))
    rom.extend(ft2)
    offset = u32(rom, fat + 8 * 822)
    block = offset + u32(rom, offset)
    struct.pack_into("<H", rom, block + 4, timer)
    if settings is not None:
        struct.pack_into("<H", rom, block + 2, settings)
    # Prove no title / menu data from the patch program is booted.
    arm = u32(rom, 32)
    rom[arm:arm + u32(rom, 44)] = bytes(u32(rom, 44))
    return rom


def rail_probe(rom):
    """Append a synthetic rail and dismount zone to an isolated probe only."""
    at = u32(rom, 0x48) + 822 * 8
    a, b = struct.unpack_from("<II", rom, at)
    data = rom[a:b]
    blocks = []
    for i in range(14):
        off, size = struct.unpack_from("<II", data, i * 8)
        blocks.append(data[off:off + size])
    # Route 7, auto-board, speed 3, both seats, exit at x=816.
    blocks[6] = struct.pack("<HHHHI", 11, 4, 30, 0, 0x70430700) + blocks[6]
    blocks[8] += struct.pack("<HHHHB3x", 816, 256, 64, 288, 7)
    blocks[10] = struct.pack("<BBHHH", 7, 0, 0, 2, 0)
    blocks[12] = b"".join(struct.pack("<hhiiHH", x, 480, 0, 0, 0, 64) for x in [56, 1200])
    area = bytearray(112)
    for i, payload in enumerate(blocks):
        struct.pack_into("<II", area, i * 8, len(area), len(payload))
        area.extend(payload)
    struct.pack_into("<II", rom, at, len(rom), len(rom) + len(area))
    rom.extend(area)
    return rom


def integer(value):
    """Seven-bit big-endian number used by VCDIFF."""
    parts = [value & 127]
    while value >= 128:
        value >>= 7
        parts.append(128 | (value & 127))
    return bytes(reversed(parts))


def delta(source, target):
    # Copy most bytes from the source. The only substantial differences in
    # this test are the deliberately empty program and the extended directory.
    changes = [(0, 128), (u32(source, 32), u32(source, 32) + u32(source, 44))]
    course = u32(source, u32(source, 0x48) + 8 * 822)
    changes += [(course, course + 144), (len(source), len(target))]
    pos = 0
    data, ops, addresses = bytearray(), bytearray(), bytearray()
    for a, b in changes:
        if a > pos:
            ops += b'\x13' + integer(a - pos)
            addresses += integer(pos)
        if not any(target[a:b]):
            ops += b'\0' + integer(b - a)
            data += b'\0'
        else:
            ops += b'\1' + integer(b - a)
            data += target[a:b]
        pos = b
    body = integer(len(target)) + b'\0' + b''.join(integer(len(s)) for s in [data, ops, addresses])
    body += struct.pack(">I", zlib.adler32(target)) + data + ops + addresses
    return b'\xd6\xc3\xc4\0\0\5' + integer(len(source)) + b'\0' + integer(len(body)) + body


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("source", type=Path)
    p.add_argument("output", type=Path)
    p.add_argument("--timer", type=int, default=411)
    p.add_argument("--rail", action="store_true", help="add a private synthetic vehicle test")
    p.add_argument("--delta", action="store_true", help="produce a local VCDIFF for the probe")
    a = p.parse_args()
    base = a.source.read_bytes()
    blob = mount_probe(base, a.timer)
    if a.rail:
        blob = rail_probe(blob)
    if a.delta:
        blob = delta(base, blob)
    with a.output.open("xb") as f:
        f.write(blob)
    print("Synthetic rail probe" if a.rail else "Synthetic timer probe only", a.timer, hashlib.sha256(blob).hexdigest())
