"""Exercise the mobile preview with native Windows x64 code and an isolated headless Godot 4.8 host."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from build_ios_core import CORE, SOURCES, GODOT_PREVIEW, common_flags, generate, generate_actors, language, tool


def run(cmd, cwd, env=None):
    result = subprocess.run(cmd, cwd=cwd, env=env, timeout=180, capture_output=True,
                            creationflags=subprocess.CREATE_NO_WINDOW | subprocess.BELOW_NORMAL_PRIORITY_CLASS)
    output = (result.stdout + result.stderr).decode(errors='replace')
    # Isolated Windows profiles can lack a CA store. Keep this diagnostic
    # visible in the log, but it cannot affect the offline preview check.
    unexpected = [line for line in output.splitlines() if 'ERROR:' in line and
                  line.strip() != 'ERROR: Failed to read the root certificate store.']
    if result.returncode or unexpected:
        errors = [line for line in output.splitlines() if 'error:' in line]
        raise RuntimeError('\n'.join(errors) if errors else output[-2600:])
    return output


def host(work, project):
    generate(CORE, work)
    generate_actors(CORE, work)
    flags = common_flags('x86_64-pc-windows-msvc', False)
    flags += ['-DVD_SINGLE_THREAD', '-DVD_PORTABLE_SIMD', '-DVD_PREVIEW_HOST_TEST', '-I' + str(work),
              '-fms-runtime-lib=static']
    # MSVC mangles global data names in C++ translation units. Match the
    # linkage of the SDK's C files without editing shared game headers.
    linkage = work / 'linkage.h'
    linkage.write_text('''#include "types.h"
extern "C" {
#include "autoload_3/thread_and_vram_state.h"
#include "autoload_3/main_thread_and_idle_thread_stack.h"
#include "autoload_3/file_archive_list_and_fifo_flag.h"
#include "autoload_3/file_system_rom_state.h"
}
''')
    objects = []
    for source in SOURCES + GODOT_PREVIEW + ['ios/check_preview_win64.cpp']:
        if source in ('ios/host_fiber.cpp', 'ios/switch_arm64.S'):
            continue
        obj = work / (Path(source).stem + '.obj')
        lang = language(source)
        if '-std=c++17' in lang and not source.startswith(('ext/', 'hw/')):
            lang += ['-include', linkage]
        run([tool('clang'), *flags, *lang, source, '-o', obj], CORE)
        objects.append(obj)
    run([tool('clang++'), '-fuse-ld=lld', '-fms-runtime-lib=static', '-shared', *objects,
         '-Wl,/threads:1', '-o', project / 'preview.dll'], work)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('godot', type=Path)
    ap.add_argument('rom', type=Path)
    args = ap.parse_args()
    if os.name != 'nt':
        ap.error('This isolated host check requires Windows x64')
    with args.rom.open('rb') as stream:
        digest = hashlib.file_digest(stream, 'sha256').hexdigest()
    if digest != '85ebd2cefe2eb56ae1b97bbcc562025bff0dcbe4073a4140a92f919b87fe09f6':
        ap.error('Supply the verified Newer DS 1.19 image')
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        project = work / 'project'
        cache = project / '.godot'
        cache.mkdir(parents=True)
        host(work, project)
        (project / 'project.godot').write_text('config_version=5\n[application]\nconfig/name="CourseTest"\n')
        (project / 'preview.gdextension').write_text(
            '[configuration]\nentry_symbol="vd_mobile_course_init"\ncompatibility_minimum="4.8"\n'
            '[libraries]\nwindows.x86_64="res://preview.dll"\n')
        (cache / 'extension_list.cfg').write_text('res://preview.gdextension\n')
        shutil.copyfile(CORE / 'ios/check_preview.gd', project / 'check.gd')
        env = os.environ.copy()
        for key in ('APPDATA', 'LOCALAPPDATA', 'USERPROFILE', 'TEMP', 'TMP'):
            (work / key).mkdir()
            env[key] = str(work / key)
        output = run([args.godot.resolve(), '--headless', '--audio-driver', 'Dummy', '--single-threaded-scene',
                      '--path', project, '--log-file', work / 'engine.log', '--script', 'res://check.gd',
                      '--', args.rom.resolve()], project, env)
        if 'VDMobileCourse passed' not in output:
            raise RuntimeError(output[-1600:])
        print(output.strip())


if __name__ == '__main__':
    main()
