"""Verify the World 2 or 5 cannon from its confirmed secret guest save.

Supply the mounted image, guest save and a fresh output directory. The warp
opens World 5 or 6. It does not count as a course exit or a network verification.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys

TOOLS = Path(__file__).resolve().parent
chain = runpy.run_path(str(TOOLS / 'check_campaign_chain.py'))
story = chain['story']


def replay(args, trace, save, name):
    out = args.out / name
    # No search or route overrides. search_course compares every input
    # produced by the running four-seat core to the supplied trace.
    cmd = [sys.executable, '-I', TOOLS / 'search_course.py', args.image,
           save, trace, out, '--core', args.core]
    with (args.out / f'{name}.log').open('xb') as log:
        subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT, check=True, timeout=1900,
                       creationflags=story['FLAGS'],
                       env=dict(os.environ, VD_MUTE='1', VD_NO_USB='1', SDL_AUDIODRIVER='dummy'))
    lines = (out / 'run.txt').read_text(errors='replace').splitlines()
    frames = [json.loads(line.split(' ', 2)[2]) for line in lines if line.startswith('step ')]
    snapshot = (out / 'snapshot.bin').read_bytes()
    guest = chain['guest_copy'](snapshot)
    if not frames or not any(line.startswith(f'confirmed map world {args.target} node 0,') for line in lines):
        raise RuntimeError(f'{name} did not confirm the World {args.target+1} map')
    if any(snapshot[2312:2312 + 200]) or any(line.startswith('earned world ') for line in lines):
        raise RuntimeError(f'Unexpected exit credit during {name}')
    if not any(line.startswith('end: step ') and ' scene 9 ' in line
               and line.endswith(', 0 bad rollbacks') for line in lines):
        raise RuntimeError(f'{name} did not finish on the map')
    return frames, guest


def destination(frame, target):
    return (frame['kind'] == 9 and frame['world'] == target and frame['level'] == 0
            and frame['node'] == 0 and frame['worlds'][target])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('image', 'story', 'out'):
        parser.add_argument(name, type=Path)
    parser.add_argument('--core', type=Path, default=TOOLS.parent / 'core/build/coop_test.exe')
    parser.add_argument('--world5', action='store_true')
    args = parser.parse_args()
    if args.world5:
        world, start, node, group, area, route, target = 4, 8, 20, 10, 106, 'E11_1_warp', 5
    else:
        world, start, node, group, area, route, target = 1, 12, 13, 9, 43, 'B10_1_warp', 4
    args.target = target
    initial = story['story_block'](args.story.read_bytes())
    if initial[0x20] != world or initial[0x28] != start:
        parser.error('Start from the confirmed secret exit guest save')
    args.out.mkdir(parents=True)
    trace = story['expand_route'](TOOLS / f'routes/{route}.txt', args.out, 4)
    frames, guest = replay(args, trace, args.story, 'warp')
    if (frames[0]['kind'] != 9 or frames[0]['worlds'][target] or frames[0]['world'] != world
            or frames[0]['level'] != start or not destination(frames[-1], target)):
        raise RuntimeError('Expected the secret exit map followed by a newly opened world')
    entered = launched = False
    for frame in frames:
        if frame['kind'] != 3:
            continue
        if (frame.get('course') != [world, group, 0, area] or frame['level'] != node
                or frame['node'] != 16 or not frame.get('newer')):
            raise RuntimeError('Unexpected course during cannon replay')
        players = [p for p in frame['players'] if p['plays']]
        entered |= sorted(p['slot'] for p in players) == [0, 1, 2, 3]
        launched |= any(p['animation'] == 61 and p['x'] > (4000 if args.world5 else 1200) * 4096
                        and -p['y'] < 320 * 4096 for p in players)
    if not entered or not launched:
        raise RuntimeError('Missing four-player entry or cannon flight')
    # Boot a separate native process from only the published guest story.
    save = args.out / 'guest.sav'
    save.write_bytes(guest)
    idle = args.out / 'neutral.txt'
    idle.write_text('0 0 0 0\n' * 120, encoding='ascii')
    boot, _ = replay(args, idle, save, 'reboot')
    if not all(destination(frame, target) for frame in boot):
        raise RuntimeError('The new guest did not resume on the destination map')
    evidence = dict(route=route, area=area, world_opened=target+1, course_exits=0,
                    ticks=len(trace.read_text().splitlines()),
                    story_sha256=hashlib.sha256(story['story_block'](guest)).hexdigest())
    (args.out / 'warp.json').write_text(json.dumps(evidence, indent=2) + '\n', encoding='ascii')
    print(f'Verified four-player cannon flight and World {target+1} guest restart. No exit credited.')


if __name__ == '__main__':
    main()
