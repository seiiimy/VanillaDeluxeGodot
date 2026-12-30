"""Replay two 4-3 ground pounds on the verified 4-2 guest save. No level overrides."""
import argparse
import json
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]


def trace(slot):
    rows = [[0] * 4 for _ in range(1725)]
    for t, pad in enumerate(rows):
        for i in range(4):
            if 95 <= t < 307:
                pad[i] = 16  # visit 4-3 from 4-2
            elif 352 <= t < 366:
                pad[i] = 1
            elif 630 <= t < 1160:
                pad[i] = 2064
            elif 1160 <= t < 1410:
                pad[i] = 2064 + int((t - 1160 + i * 7) % 33 < 23)
            elif t >= 1410:
                pad[i] = 16
                for start in (1435, 1491, 1547):
                    if start <= t < start + 47:
                        pad[i] = 17 if t < start + 8 else 128
    if slot == 2:
        # Let the third seat approach after the enemy. The fourth just walks.
        tick = 1295
        for end, button in [(1337, 2080), (1348, 2064), (1380, 2065), (1430, 2064),
                            (1475, 2065), (1502, 2064), (1512, 17), (1554, 128),
                            (1568, 16), (1578, 17), (1620, 128), (1725, 16)]:
            for t in range(tick, end):
                rows[t][2] = button
            tick = end
        for row in rows[1428:]:
            row[3] = 16
    return ''.join(' '.join(map(str, row)) + '\n' for row in rows)


def verify(path, slot):
    entered = pound = lowered = False
    for line in path.read_text().splitlines():
        if not line.startswith('step ') or ' {' not in line:
            continue
        state = json.loads(line[line.index('{'):])
        if state.get('course') != [3, 2, 0, 70] or not state.get('newer'):
            continue
        players = {p['slot']: p for p in state['players']}
        entered |= set(players) == {0, 1, 2, 3}
        p = players.get(slot)
        if not p or not p['plays']:
            continue
        x, y = p['x'] // 4096, -p['y'] // 4096
        if entered and 1570 <= x < 1600:
            pound |= p['animation'] in (14, 15, 16) and 300 <= y <= 368
            lowered |= pound and 390 <= y <= 432
        if lowered and p['animation'] == 93 and x >= 1650 and y >= 455:
            print(f'Player {slot + 1} lowered the surface and entered the bent pipe')
            return
    raise ValueError(f'Player {slot + 1} missing ground pound, surface descent or pipe travel')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ('image', 'guest', 'output'):
        parser.add_argument(key, type=Path)
    parser.add_argument('--core', type=Path, default=ROOT / 'core/build/coop_test.exe')
    args = parser.parse_args()
    args.output.mkdir(parents=True)
    failed = []
    for slot in (2, 3):
        file = args.output / f'p{slot + 1}.txt'
        file.write_text(trace(slot), encoding='ascii')
        folder = file.with_suffix('')
        subprocess.run([sys.executable, '-I', ROOT / 'tools/search_course.py',
                        args.image, args.guest, file, folder, '--core', args.core],
                       stdout=subprocess.DEVNULL, check=True)
        try:
            verify(folder / 'run.txt', slot)
        except ValueError as err:
            failed.append(str(err))
    if failed:
        raise SystemExit('\n'.join(failed))


if __name__ == '__main__':
    main()
