"""Check the shared scenery and terrain selectors against an unmounted 1.19 image.

Runs only the native C++ helper in ARM64 emulation. Overlay data is read-only.
Requires the cross-check toolchain used by check_ios_scheduler.py.
"""
import argparse
import hashlib
from pathlib import Path
import struct
import tempfile

from build_ios_core import CORE, call, tool
from check_ios_scheduler import load_elf, run
from ios_tiles import unique
from ndsrom import Rom, blz

SHA119 = '85ebd2cefe2eb56ae1b97bbcc562025bff0dcbe4073a4140a92f919b87fe09f6'
# Byte offsets in decompressed overlay 0 for this revision only.
TABLES = [
    ('gBg1CharFileIds', 1, 'Image', 0x30d74),
    ('gBg1ScreenFileIds', 1, 'Screen', 0x31234),
    ('gFirstPaletteFileIds', 1, 'Palette', 0x31364),
    ('gBg3CharFileIds', 3, 'Image', 0x30fd4),
    ('gBg3ScreenFileIds', 3, 'Screen', 0x31104),
    ('gSecondPaletteFileIds', 3, 'Palette', 0x315c4),
]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('image', type=Path)
    args = parser.parse_args()
    if hashlib.sha256(args.image.read_bytes()).hexdigest() != SHA119:
        parser.error('Expected an unmounted Newer DS US 1.19 image')
    rom = Rom(args.image)
    offset = struct.unpack_from('<I', rom.d, 0x50)[0]
    index, _, _, _, _, _, file_id, flags = struct.unpack_from('<8I', rom.d, offset)
    overlay = rom.file_by_id(file_id)
    if flags & 0x01000000:
        overlay = blz(overlay)
    if index or len(overlay) < max(row[3] for row in TABLES) + 76 * 4:
        raise ValueError('Invalid scenery table bounds')
    layers = (CORE / 'game/src/ov000/tile_map_view_display_layers.cpp').read_text(encoding='utf8')
    source = ['#include "newer_scenery.h"', '#include "newer_terrain.h"', '#include "newer_strike.h"',
              'typedef unsigned u32; typedef int s32; typedef unsigned short u16;',
              'static bool approved;', 'namespace newer { bool layout119() { return approved; } }',
              'extern "C" int verify(const unsigned *overlay, unsigned) {', 'unsigned changed = 0;']
    for n, (table, layer, part, base) in enumerate(TABLES):
        source.append('static const ' + unique(layers, rf'^u32 {table}\[76\] = \{{.*?\}};'))
        source.append(f'''
    for (unsigned i = 0; i != 76; ++i) {{
        unsigned stock = newer::scenery_file(false, {layer}, i, newer::{part}, {table});
        unsigned custom = newer::scenery_file(true, {layer}, i, newer::{part}, {table});
        if (stock != {table}[i]) return {1000 + n * 100} + i;
        if (custom != overlay[{base // 4} + i]) return {2000 + n * 100} + i;
        changed += stock != custom;
    }}''')
    source.append('if (changed != 28) return 3000;')
    terrain = (CORE / 'game/src/ov000/tile_map_view_ov000.cpp').read_text(encoding='utf8')
    source.append('static const ' + unique(terrain, r'^u32 gTileFlagsBelow100\[256\] = \{.*?\};'))
    strike = (CORE / 'game/src/ov000/reactive_object.cpp').read_text(encoding='utf8')
    for name in ('gStrikeTileValuesKind1', 'gStrikeObjectCodesKind1'):
        source.append('static ' + unique(strike, rf'^const [su]\d+ {name}\[16\] = \{{.*?\}};'))
    source.append('''
    for (unsigned i = 0; i < 256; ++i) {
        unsigned stock = gTileFlagsBelow100[i];
        approved = false;
        if (newer::terrain_flags(i, stock) != stock) return 4000 + i;
        approved = true;
        unsigned reference = overlay[0x2fda4 / 4 + i];
        if (newer::terrain_flags(i, stock) != reference) return 6000 + i;
    }
    unsigned code = newer::terrain_flags(0x31, gTileFlagsBelow100[0x31]) & 0x3f;
    u16 tile = 0xffff;
    unsigned content = 0;
    if (code != 53 || !newer::brick_strike(code, gStrikeTileValuesKind1, gStrikeObjectCodesKind1,
                                          tile, &content) || tile || content != 11) return 7000;
    approved = false;
    if (newer::brick_strike(code, gStrikeTileValuesKind1, gStrikeObjectCodesKind1, tile)) return 7001;
    return 0;
}''')
    with tempfile.TemporaryDirectory() as folder:
        root = Path(folder).resolve()
        cpp, obj, elf = root / 'scenery.cpp', root / 'scenery.o', root / 'scenery.elf'
        cpp.write_text('\n'.join(source), encoding='utf8')
        call(tool('clang'), '-target', 'aarch64-none-elf', '-std=c++98', '-O2', '-ffreestanding',
             '-fno-rtti', '-fno-exceptions', '-Icoop', '-c', cpp, '-o', obj)
        call(tool('ld.lld'), '--threads=1', '-static', '--image-base=0x100000000',
             '-e', 'verify', obj, '-o', elf)
        run(elf.read_bytes(), load_elf, overlay)
    print('Verified 456 stock IDs and all 456 private 1.19 IDs including 28 changed scenery files')
    print('Verified 256 stock and 256 private collision flags including the extended 0x31 strike')


if __name__ == '__main__':
    main()
