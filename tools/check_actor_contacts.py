"""Test six campaign actors with synthetic i686 contacts, using a prebuilt Windows core.

First run python core/build.py -j 1 core.lib. This test recompiles only the
actors under test and its own harness. It never writes to the shared build.
"""
import argparse
import os
from pathlib import Path
import re
import subprocess
import tempfile

CORE = Path(__file__).resolve().parents[1] / 'core'
ACTORS = ('ov059/bellows_cork_parent', 'ov088/w_negi', 'ov090/spring_mushroom',
          'ov097/height_bump_surface', 'ov097/pendulum_platform', 'ov107/pendulum_chain')


def run(*args):
    result = subprocess.run(args, cwd=CORE, capture_output=True, text=True, errors='replace', timeout=120,
                            creationflags=subprocess.CREATE_NO_WINDOW | subprocess.BELOW_NORMAL_PRIORITY_CLASS)
    if result.stdout or result.stderr:
        print(result.stdout + result.stderr, end='')
    result.check_returncode()
    return result.stdout


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--build', type=Path, default=CORE / 'build', help='existing core/build.py output directory')
    args = ap.parse_args()
    build = args.build.resolve()
    ninja = build / 'build.ninja'
    if os.name != 'nt' or not ninja.is_file():
        ap.error('Requires an existing Windows build from core/build.py -j 1 core.lib')
    lines = ninja.read_text(encoding='utf-8').splitlines()

    def value(prefix):
        return next(line[len(prefix):] for line in lines if line.startswith(prefix))

    # Use the same object order as coop_test.exe. The archive alone can resolve
    # weak game data symbols to zero, including the sine table and player slots.
    objects = value('build core.lib: lib ').split()
    libs = value('  libs = ')
    flags = [arg.strip('"') for arg in re.findall(r'"[^"]*"|\S+', value('gflags = '))]
    clang, linker = value('clang = '), value('lld = ')
    with tempfile.TemporaryDirectory(prefix='actor_contacts_') as directory:
        out = Path(directory)
        inputs = [build / obj for obj in objects]
        for actor in ACTORS:
            name = 'obj/src_' + actor.replace('/', '_') + '.cpp.obj'
            index = objects.index(name)
            line = next(i for i, s in enumerate(lines) if s.startswith('build ' + name + ': gcc '))
            lang = lines[line + 2].strip()
            if not lang.startswith('lang = '):
                ap.error('Unexpected language rule for ' + name)
            inputs[index] = out / Path(name).name
            run(clang, *flags, *lang[7:].split(), '-g0', '-c', 'game/src/' + actor + '.cpp', '-o', inputs[index])

        test = out / 'contacts.obj'
        run(clang, *flags, '-g0', '-std=c++17', '-fno-sized-deallocation', '-fcheck-new',
            '-Xclang', '-fno-wchar', '-Xclang', '-mno-constructor-aliases',
            '-c', 'coop/tests/actor_contacts.cpp', '-o', test)
        rsp = out / 'link.rsp'
        rsp.write_text(libs + '\n' + '\n'.join('"' + str(p) + '"' for p in inputs + [test]), encoding='utf-8')
        exe = out / 'contacts.exe'
        run(linker, '/nologo', '/out:' + str(exe), '/machine:x86', '/safeseh:no', '/opt:ref', '/opt:noicf',
            '/subsystem:console', '/threads:1', '/base:0x10000000', '/dynamicbase:no', '/largeaddressaware:no',
            'legacy_stdio_definitions.lib', '@' + str(rsp))
        if 'Passed 36 ownership cases on six actors' not in run(exe):
            raise RuntimeError('The actor test did not report all cases')


if __name__ == '__main__':
    main()
