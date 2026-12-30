"""Check 4-Castle's BG3 transition in native search_course.py replay output.

Capture --shot 4600 --shot 4950 --shot 5050 on the original underwater
route. Add --shot 1200 --shot 2350 for --controls. This checks neither an
exit nor the final GPU compositor.
"""
import argparse
from collections import Counter
import json
from pathlib import Path
import re
import struct


def inspect(path, underwater):
    # coop_test's uncompressed top-down BGRA capture includes the lower
    # status panel. Only the 256x192 playfield can expose stale BG3 tiles.
    raw = path.read_bytes()
    if (len(raw) != 54 + 256 * 384 * 4 or raw[:2] != b'BM'
            or struct.unpack_from('<IIiiHHI', raw, 10) != (54, 40, 256, -384, 1, 32, 0)):
        raise ValueError(f'{path} is not a native coop_test capture')
    colors = Counter(struct.iter_unpack('BBB x', raw[54:54 + 256 * 192 * 4]))
    # Palette filler 0x7c1f is magenta above the water and violet under
    # the water blend. Require visible scenery too, so hiding the entire
    # layer or returning a black frame cannot turn the regression green.
    holes = sum(n for (b, g, r), n in colors.items() if b >= 235 and r >= 192 and g <= 42)
    scenery = sum(colors[b, 32, 8] for b in (69, 77, 81, 89, 93, 101, 109))
    print(f'{path.name}  magenta={holes}  submerged BG3={scenery}  colors={len(colors)}')
    return holes < 64 and len(colors) >= 64 and (not underwater or scenery >= 512)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('out', type=Path)
    parser.add_argument('--controls', action='store_true')
    args = parser.parse_args()
    log = (args.out / 'run.txt').read_text(errors='replace')
    states = {int(tick): json.loads(state)
              for tick, state in re.findall(r'^step (\d+) (\{.*\})$', log, re.M)}
    end = re.search(r'^end: step (\d+) scene 3 .* 0 bad rollbacks$', log, re.M)
    if not end or int(end[1]) <= 5050:
        raise SystemExit('Incomplete 4-Castle replay')
    failed = []
    for tick, area in ((1200, 85), (2350, 128), (4600, 181), (4950, 181), (5050, 181)):
        sample = max((t for t in states if tick - 14 <= t <= tick), default=None)
        if sample is None or states[sample].get('course') != [3, 9, 0, area]:
            raise SystemExit(f'Expected 4-Castle area {area} near tick {tick}')
        if (args.controls or area == 181) and not inspect(args.out / f'{tick}.bmp', area != 85):
            failed.append(tick)
    if failed:
        raise SystemExit(f'4-Castle background failed at {failed}')
    print('4-Castle BG3 transition passed')


if __name__ == '__main__':
    main()
