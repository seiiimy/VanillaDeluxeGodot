"""Run the mobile scheduler archive under ARM64 instruction emulation (requires unicorn and LLVM)."""
from pathlib import Path
import argparse
import struct
import tempfile

from build_ios_core import call, common_flags, language, tool
from unicorn import Uc, UC_ARCH_ARM64, UC_MODE_ARM, UC_PROT_READ
from unicorn.arm64_const import UC_ARM64_REG_LR, UC_ARM64_REG_PC, UC_ARM64_REG_SP, UC_ARM64_REG_X0, UC_ARM64_REG_X1


def load_elf(blob, load):
    entry, phoff = struct.unpack_from('<QQ', blob, 24)
    stride, count = struct.unpack_from('<HH', blob, 54)
    for i in range(count):
        kind, _, offset, address, _, size, memsize = struct.unpack_from('<IIQQQQQ', blob, phoff + i * stride)
        if kind == 1:
            load(address, memsize, offset, size)
    return entry


def load_macho(blob, load):
    # Link without chained fixups and use the preferred address (zero slide).
    pos = 32
    text = entryoff = None
    for _ in range(struct.unpack_from('<I', blob, 16)[0]):
        command, stride = struct.unpack_from('<II', blob, pos)
        if command == 0x19:  # LC_SEGMENT_64
            name, address, memsize, offset, size = struct.unpack_from('<16sQQQQ', blob, pos + 8)
            if address:
                load(address, memsize, offset, size)
            if name.rstrip(b'\0') == b'__TEXT':
                text = address - offset
        elif command == 0x80000028:  # LC_MAIN
            entryoff = struct.unpack_from('<Q', blob, pos + 8)[0]
        pos += stride
    return text + entryoff


def run(blob, loader, rom):
    # Link all code, data and stacks above 4 GiB to expose truncated host pointers.
    # Include the freestanding test allocator and a separate 1 MiB stack.
    base, end = 0x100000000, 0x102800000
    cpu = Uc(UC_ARCH_ARM64, UC_MODE_ARM)
    cpu.mem_map(base, end - base)

    def load(address, memsize, offset, size):
        if address < base or address + memsize > end - (1 << 20):
            raise ValueError('Test image outside mapped space')
        cpu.mem_write(address, blob[offset:offset + size])
    entry = loader(blob, load)
    card = 0x110000000
    if rom:
        cpu.mem_map(card, (len(rom) + 4095) & ~4095, UC_PROT_READ)
        cpu.mem_write(card, rom)
    cpu.reg_write(UC_ARM64_REG_X0, card if rom else 0)
    cpu.reg_write(UC_ARM64_REG_X1, len(rom))
    cpu.reg_write(UC_ARM64_REG_SP, end - 16)
    cpu.reg_write(UC_ARM64_REG_LR, end - 4)
    # The private campaign sweep decodes the image and palette streams in
    # every populated area. Keep the synthetic-card path inexpensive.
    cpu.emu_start(entry, end - 4, count=2_400_000_000 if rom else 60_000_000)
    if cpu.reg_read(UC_ARM64_REG_PC) != end - 4:
        raise RuntimeError('Scheduler did not return within instruction limit')
    result = cpu.reg_read(UC_ARM64_REG_X0)
    if result:
        raise RuntimeError(f'check_scheduler.cpp failed at step {result}')


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('output', type=Path, help='build_ios_core.py outputs for both cross-check targets')
    ap.add_argument('--rom', type=Path, help='optional private Newer DS 1.19 image for campaign and BG2 tests')
    ap.add_argument('--godot-preview', action='store_true', help='check the static preview session with --rom')
    args = ap.parse_args()
    out = args.output.resolve()
    rom = args.rom.read_bytes() if args.rom else b''
    if args.rom and not rom:
        ap.error('Empty campaign image')
    if args.godot_preview and not rom:
        ap.error('--godot-preview requires --rom')
    archive = 'libVDMobileCourse.a' if args.godot_preview else 'libVDComponents.a'
    android = out / 'android-cross-check' / archive
    ios = out / 'cross-check' / archive
    flags = ['-DVD_CHECK_PREVIEW'] if args.godot_preview else []
    if not android.exists() or not ios.exists():
        ap.error('First build the cross-check and android-cross-check archives')
    with tempfile.TemporaryDirectory(dir=out) as folder:
        obj = Path(folder) / 'test.o'
        elf = Path(folder) / 'test.elf'
        macho = Path(folder) / 'test.macho'
        source = 'ios/check_scheduler.cpp'
        call(tool('clang'), *common_flags('aarch64-linux-android29', True), *language(source),
             *flags, '-fPIC', source, '-o', obj)
        call(tool('ld.lld'), '--threads=1', '-static', '--image-base=0x100000000',
             '-e', 'test_scheduler', obj, android, '-o', elf)
        run(elf.read_bytes(), load_elf, rom)
        print('Android ARM64 ELF scheduler emulation passed')
        call(tool('clang'), *common_flags('arm64-apple-ios15.0', True), *language(source), *flags, source, '-o', obj)
        call(tool('ld64.lld'), '--threads=1', '-arch', 'arm64', '-platform_version', 'ios', '15', '15',
             '-no_fixup_chains', '-e', '_test_scheduler', obj, ios, '-o', macho)
        run(macho.read_bytes(), load_macho, rom)
        print('iOS ARM64 Mach-O scheduler emulation passed')
    if args.godot_preview:
        print('Verified native course preview ownership, failed entry, area change and two packed frame checksums')
        return
    print('Verified SDK thread lifecycle, mutex contention, interrupts and stack rewind above 4 GiB')
    print('Verified VRAM remapping, input, scanline IRQs and dual screen routing')
    print('Verified four participant pads, touch, opposite keys, repeat, layout masks and airborne jump steps')
    print('Verified packed RGBA output before and after a display swap, capacity, alias and session guards')
    print('Verified mapped DMA copies, strides, overlap, bounds, repeat, reload and completion IRQ')
    print('Verified SDK GX initialization, matrix commands, VRAM pointers and DMA fill IRQ')
    print('Verified 3D FIFO triangles, layer composition and a delayed swap across VBlank')
    print('Verified NitroFS mounts, rejected malformed tables, path and file ID lookup, seek and async read')
    print('Verified course setup, entrance fallback, bounds and retention after malformed table rejection')
    print('Verified native process lists, parent gates, WorldObject movement and 16 countdown actors')
    if rom:
        print('Verified World 1-1 course and background data against the supplied image (10,548 bytes)')
        print('Verified native course table setup, World 1-1 starts and bounds, 176 areas and 4 empty slots')
        print('Counted 12,149 object records and 92,998 map placements before gameplay filtering')
        print('Expanded 6,930 pages in 176 areas including 71 padded offset lookups and one empty script')
        print('Loaded 172 BG1 and 170 BG3 scenery layers and verified four World 1-1 frame checksums')
        print('Verified terrain flags, switches, alternate tiles and giant interactions for all four seats')
        print('Verified ten hits on a World 1-1 timed brick and expiration after 200 active ticks')
        print('Verified World 2-4 rail motion, single-step guard, seat four jump ownership and release')


if __name__ == '__main__':
    main()
