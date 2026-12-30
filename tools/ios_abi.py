"""Check a mobile component archive against the public C API without running game code."""
import argparse
from collections import Counter
import os
from pathlib import Path
import re
import shutil
import subprocess


HEADER = Path(__file__).resolve().parents[1] / 'core/ios/components.h'


def check_symbols(header, symbols, *, apple, preview=False):
    # The C API uses simple function declarations. Exclude comments, including
    # examples of calls, before collecting names and ignore private helpers.
    declarations = re.sub(r'//[^\n]*|/\*.*?\*/', '', header, flags=re.S)
    required = set(re.findall(r'\b(vd_\w+)\s*\(', declarations))
    if not required:
        raise ValueError('No vd_ functions declared in public header')
    if preview:
        required.add('vd_mobile_course_init')
    exported = Counter()
    for line in symbols.splitlines():
        fields = line.split()
        if len(fields) < 2 or fields[1] != 'T':
            continue
        # nm -P uses the symbol first. Mach-O prefixes C names with "_".
        name = fields[0]
        if apple:
            if not name.startswith('_'):
                continue
            name = name[1:]
        exported[name] += 1
    missing = sorted(required - exported.keys())
    repeated = sorted(name for name in required if exported[name] > 1)
    if missing or repeated:
        raise ValueError(f'Missing public functions {missing}, duplicate definitions {repeated}')
    return len(required)


def audit(archive, *, apple, nm, header=HEADER, preview=False):
    result = subprocess.run([*nm, '-g', '-P', archive], check=True, capture_output=True,
                            text=True, errors='replace',
                            creationflags=0x08004000 if os.name == 'nt' else 0)
    return check_symbols(header.read_text(encoding='utf-8'), result.stdout, apple=apple, preview=preview)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive', type=Path)
    parser.add_argument('--format', choices=('macho', 'elf'), required=True)
    parser.add_argument('--header', type=Path, default=HEADER)
    parser.add_argument('--godot-preview', action='store_true', help='Require the Godot preview entry point')
    parser.add_argument('--nm', default=shutil.which('llvm-nm', path=os.environ.get('CORE_CLANG')) or 'llvm-nm')
    args = parser.parse_args()
    try:
        count = audit(args.archive, apple=args.format == 'macho', nm=[args.nm], header=args.header,
                      preview=args.godot_preview)
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.error(str(error))
    print(f'{args.archive} defines all {count} public component functions')


if __name__ == '__main__':
    main()
