"""Build the ARM64 parts of the native engine. No ROM or player data required."""
from pathlib import Path
import argparse
import os
import platform
import shutil
import subprocess
import tempfile
if __package__:
    from .ios_abi import audit
    from .ios_tiles import generate
    from .ios_actors import generate_actors
else:
    from ios_abi import audit
    from ios_tiles import generate
    from ios_actors import generate_actors

ROOT = Path(__file__).resolve().parents[1]
CORE = ROOT / 'core'
SOURCES = ['hw/gfx2d.cpp', 'hw/gfx3d.cpp', 'hw/wide.cpp', 'hw/snd_out.cpp',
           'ext/lzma/LzmaDec.c', 'ext/lzma/Lzma2Dec.c', 'ios/components.cpp', 'ios/hardware.cpp', 'hw/snd_spu.cpp', 'ios/audio_memory.cpp']
SOURCES += [str(p.relative_to(CORE)) for p in sorted((CORE/'game/libs/NitroSDK/fx/src').glob('*.c'))]
SCHEDULER = ['ios/host_fiber.cpp', 'ios/switch_arm64.S', 'ios/interrupts.cpp', 'platform/sys_irq.cpp',
             'game/src/autoload_3/thread_and_vram_state.cpp', 'game/src/autoload_3/launcher_thread_and_idle_stack.c',
             'game/libs/autoload_2/src/thread_scheduler_2.c', 'game/libs/autoload_2/src/thread_scheduler_4.c',
             'game/libs/autoload_2/src/thread_sync_and_console_info_7.c']
SCHEDULER += ['game/libs/itcm/src/' + name + '.c' for name in (
    'thread_scheduler', 'irq_thread_queue', 'word_base_and_irq_callback_info', 'irq_callback_info_index',
    'interrupt_table_entry_nop', 'interrupt_control_4', 'interrupt_control_6', 'interrupt_control_9')]
SCHEDULER += ['game/libs/NitroSDK/os/src/' + name + '.c' for name in (
    'interrupt_table_init', 'interrupt_control', 'interrupt_control_2', 'interrupt_control_3',
    'interrupt_control_5', 'interrupt_control_7', 'thread_scheduler_3', 'thread_sync_and_console_info_8')]
SOURCES += SCHEDULER + ['ios/frame.cpp', 'ios/dma.cpp', 'platform/sys_vram.cpp']
GRAPHICS = ['game/libs/autoload_2/src/geometry_render_state_2.c']
GRAPHICS += [str(p.relative_to(CORE)) for p in sorted((CORE/'game/libs/NitroSDK/gx/src').glob('*.c'))]
SOURCES += GRAPHICS + ['ios/graphics_memory.cpp']
SOURCES += [str(p.relative_to(CORE)) for p in sorted((CORE/'game/libs/NitroSDK/fs/src').glob('*.c'))]
SOURCES += ['game/libs/autoload_2/src/' + name + '.c' for name in (
    'file_archive_access_2', 'file_archive_access_4', 'file_archive_access_6', 'file_archive_access_8',
    'file_command_handlers', 'fifo_callback_and_command_translation')]
SOURCES += ['game/src/autoload_2/file_command_table_and_digest_key.c',
            'game/src/autoload_3/file_archive_list_and_fifo_flag.cpp',
            'game/src/autoload_3/file_system_rom_state.cpp', 'ios/rom.cpp']
COURSE = ['game/src/main/' + name + '.cpp' for name in (
    'course_table', 'course_entries', 'frame_counter', 'rect_records')]
COURSE += ['game/src/autoload_3/course_tables_rect_entries.cpp', 'ios/course.cpp', 'ios/tiles.cpp', 'ios/actors.cpp']
COURSE += ['game/src/main/input_repeat.cpp', 'game/src/main/slot_input.cpp', 'ios/party.cpp']
COURSE += ['game/src/ov011/slot_player_facing_power_acceleration.cpp', 'ios/jump.cpp']
SOURCES += ['game/libs/itcm/src/fixed_arctangent.c', 'game/libs/itcm/src/fixed_vector_math_3.c',
           'game/src/autoload_2/arctangent_table.cpp',
           'game/src/autoload_2/sine_table.cpp']
SOURCES += COURSE
GODOT_PREVIEW = ['ext/gd.cpp', 'ios/preview.cpp', 'ios/godot_preview.cpp']


def call(*cmd):
    result = subprocess.run(cmd, cwd=CORE, capture_output=True, creationflags=0x08004000 if os.name == "nt" else 0)
    if result.stdout or result.stderr:
        print((result.stdout + result.stderr).decode(errors="replace"))
    result.check_returncode()


def language(source):
    if source.endswith('.S'):
        return []
    if source in COURSE or source == 'ios/check_scheduler.cpp':
        return ['-std=c++17', '-fno-exceptions', '-fno-rtti', '-Icoop', '-D__option(x)=0']
    if source in GRAPHICS:
        # Register assignments use the C++ HwG3Port proxy. HW_ADDR is a
        # native pointer for the SDK's VRAM offset arithmetic, never a u32.
        return ['-x', 'c++', '-std=c++17', '-fno-exceptions', '-fno-rtti',
                '-DHW_PTR(a)=hw_ptr(a)', '-DHW_ADDR(a)=((uintptr_t)hw_ptr(a))']
    return ['-std=c++17', '-fno-exceptions', '-fno-rtti'] if source.endswith('.cpp') else ['-std=c11']


def common_flags(triple, cross):
    flags = ['-target', triple, '-ffp-contract=off', '-fwrapv', '-fno-strict-aliasing', '-O2', '-c',
             '-Ihw', '-Igame/include', '-DVD_MOBILE_CORE']
    flags.extend('-I' + str(p) for p in sorted((CORE / 'game/libs').rglob('include')))
    if cross:
        flags += ['-DVD_SINGLE_THREAD', '-DVD_FREESTANDING', '-ffreestanding', '-nostdlibinc', '-Iios/cross-headers']
    return flags


def tool(name):
    return shutil.which(name, path=os.environ.get('CORE_CLANG')) or name


def build():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('output', type=Path)
    ap.add_argument('--godot-preview', action='store_true',
                    help='Include the developer-only static course GDExtension in libVDMobileCourse.a')
    ap.add_argument('--target', choices=['iphoneos', 'iphonesimulator', 'cross-check', 'android-cross-check', 'android'],
                    default='iphoneos' if platform.system() == 'Darwin' else 'cross-check')
    args = ap.parse_args()
    target = args.target
    cross = target.endswith('cross-check')
    android = target.startswith('android')
    out = args.output.resolve() / target
    out.mkdir(exist_ok=True, parents=True)
    triple = 'arm64-apple-ios15.0' + ('-simulator' if target == 'iphonesimulator' else '')
    if android:
        triple = 'aarch64-linux-android29'
    common = common_flags(triple, cross)
    if android:
        common += ['-fPIC']
    if cross:
        cc = [tool('clang')]
        ar = [tool('llvm-ar'), 'rcsD']
        nm = [tool('llvm-nm')]
    elif android:
        ndk = os.environ.get('ANDROID_NDK_HOME')
        if not ndk:
            ap.error('Set ANDROID_NDK_HOME to the Android NDK directory')
        host = {'Darwin': 'darwin', 'Windows': 'windows', 'Linux': 'linux'}[platform.system()]
        prebuilt = Path(ndk).resolve() / 'toolchains/llvm/prebuilt' / (host + '-x86_64')
        suffix = '.exe' if os.name == 'nt' else ''
        cc = [prebuilt / 'bin' / ('clang' + suffix)]
        ar = [prebuilt / 'bin' / ('llvm-ar' + suffix), 'rcsD']
        nm = [prebuilt / 'bin' / ('llvm-nm' + suffix)]
        common += ['--sysroot=' + str(prebuilt / 'sysroot')]
    else:
        xcrun = ['xcrun', '--sdk', target]
        cc = xcrun + ['clang']
        ar = xcrun + ['libtool', '-static', '-o']
        nm = xcrun + ['nm']
        common += ['-isysroot', subprocess.check_output(xcrun + ['--show-sdk-path'], text=True).strip()]
    with tempfile.TemporaryDirectory(dir=out) as tmp:
        generate(CORE, Path(tmp))
        generate_actors(CORE, Path(tmp))
        common += ['-I' + tmp]
        objects = []
        for source in SOURCES + (GODOT_PREVIEW if args.godot_preview else []):
            obj = Path(tmp) / (Path(source).stem + '.o')
            lang = language(source)
            print(target, source, flush=True)
            call(*cc, *common, *lang, source, '-o', obj)
            header = obj.read_bytes()[:20]
            if android:
                if header[:6] != b'\x7fELF\x02\x01' or header[16:20] != bytes.fromhex('0100b700'):
                    raise RuntimeError('expected ARM64 ELF object for ' + source)
            elif header[:8] != bytes.fromhex('cffaedfe0c000001'):
                raise RuntimeError('expected ARM64 Mach-O object for ' + source)
            objects.append(obj)
        lib = Path(tmp) / ('libVDMobileCourse.a' if args.godot_preview else 'libVDComponents.a')
        call(*ar, lib, *objects)
        count = audit(lib, apple=not android, nm=nm, preview=args.godot_preview)
        lib.replace(out / lib.name)
    print(out / lib.name, len(objects), 'ARM64 objects,', count, 'public functions in a component archive.')


if __name__ == '__main__':
    build()
