"""Try short four-pad inputs against successive targets in one native process.

Usage: route_waypoints.py IMAGE STORY PREFIX PLAN.json OUT [--start TICK]
PLAN is a list of targets. Each has an area (native flat index), a box
[left, top, right, bottom] in pixels, and choices in priority order.
Each choice is a list of [ticks, mask] or [ticks, p1, p2, p3, p4] segments.
Set optional slot (0..3) to require a particular player, or seats (1..4)
to require several in the box. Each target uses the final tick of a choice.
The first match advances the cached state, after a deterministic replay.
The output is a candidate for search_course.py, never completion evidence.
For many short alternatives, set batch_size on a target (1..16, default 1).
Each group shares a log and consumes one native batch. Choices still match
in order, even if multiple paths in one group succeed.

With --session, subsequent lines on stdin are JSON plans or plan file paths.
Send "quit" or close stdin to exit. A miss leaves the last matched prefix
available for another plan. Use [] as the initial plan to start with no
targets. Candidate paths for later requests live under request001, etc.
Use "probe [[40,2064],[25,2065]]" to inspect a suffix without advancing.
Retry with another probe, or use "accept 40" to advance only the first
40 ticks of the latest probe. Accepted advances cannot be undone.
The native 30-minute deadline includes startup and time waiting for plans.
"""
import argparse
import json
from pathlib import Path
import queue
import runpy
import sys
import threading
import time

TOOLS = Path(__file__).resolve().parent
lib = runpy.run_path(str(TOOLS / 'compare_routes.py'))


def expand(segments):
    rows = []
    for count, *buttons in segments:
        if len(buttons) == 1:
            buttons *= 4
        if (type(count) is not int or count < 1 or count + len(rows) > 3600
                or len(buttons) != 4 or any(type(x) is not int or not 0 <= x < 4096 for x in buttons)):
            raise ValueError('Invalid input segment')
        rows.extend([buttons] * count)
    if not rows:
        raise ValueError('Empty choice')
    return rows


def matches(target, state):
    if state.get('kind') != 3 or state['course'][3] != target['area']:
        return False
    left, top, right, bottom = target['box']
    slots = {p['slot'] for p in state['players'] if p['plays']
             and left <= p['x'] // 4096 <= right and top <= -p['y'] // 4096 <= bottom}
    return len(slots) >= target.get('seats', 1) and ('slot' not in target or target['slot'] in slots)


def describe(session, sample):
    tick, state = sample
    active = [(p['slot'], p['x'] // 4096, -p['y'] // 4096)
              for p in state.get('players', []) if p['plays']]
    print(f"Batch {session.batches-1:03} tick {tick} course {state.get('course')} {active}", flush=True)


def advance(session, rows, path, label):
    end = session.advance(rows)
    with path.open('x', encoding='ascii') as stream:
        for row in session.prefix:
            print(*row, file=stream)
    print(f'{label}, through tick {end - 1}, {path}', flush=True)


def solve(session, plan, out, *, interactive=False):
    for number, target in enumerate(plan):
        size = target.get('batch_size', 1)
        choices = target['choices']
        for start in range(0, len(choices), size):
            group = [expand(choice) for choice in choices[start:start + size]]
            for index, (rows, samples) in enumerate(zip(group, session.compare(group), strict=True), start):
                if interactive:
                    describe(session, samples[-1])
                if matches(target, samples[-1][1]):
                    advance(session, rows, out / f'candidate{number:03}.txt', f'Target {number}, choice {index}')
                    break
            else:
                continue
            break
        else:
            if interactive:
                print(f'No choice reached target {number}', flush=True)
                return
            raise RuntimeError(f'No choice reached target {number}')


def validate(plan, limit):
    if not isinstance(plan, list) or not plan:
        raise ValueError('Provide at least one target')
    for t in plan:
        if not isinstance(t, dict):
            raise ValueError('Expected a target object')
        size = t.get('batch_size', 1)
        if type(size) is not int or not 1 <= size <= 16:
            raise ValueError('Invalid batch size')
        limit -= (len(t['choices']) + size - 1) // size
        if limit < 0:
            raise ValueError('Not enough native batches remaining')
        if (not t['choices'] or not 1 <= t.get('seats', 1) <= 4
                or not 0 <= t.get('slot', 0) <= 3 or len(t['box']) != 4
                or any(type(v) is not int for v in [t['area'], *t['box']])):
            raise ValueError('Invalid target')
        for choice in t['choices']:
            expand(choice)


def session_loop(session, deadline):
    # Block on stdin without polling or leaving a worker after the native
    # deadline. Only the main thread may submit a simulation request.
    requests = queue.Queue(maxsize=1)

    def read_plans():
        for line in sys.stdin:
            requests.put(line.strip())
            if line.strip() == 'quit':
                return
        requests.put('quit')

    threading.Thread(target=read_plans, daemon=True).start()
    number = 0
    probe = None
    while session.batches < 127 or probe:
        print(f'Ready: prefix {len(session.prefix)}, batches left {127-session.batches}', flush=True)
        try:
            line = requests.get(timeout=max(0, deadline - time.monotonic()))
        except queue.Empty:
            return
        if line == 'quit':
            return
        if not line:
            continue
        command, _, data = line.partition(' ')
        try:
            if command == 'accept':
                count = int(data)
                if not probe or not 1 <= count <= len(probe):
                    raise ValueError('Choose a valid length from the latest probe')
            elif command == 'probe':
                if session.batches >= 127:
                    raise ValueError('Only accept or quit is available')
                rows = expand(json.loads(data))
            else:
                plan = json.loads(line if line.startswith('[') else Path(line).read_text(encoding='utf-8-sig'))
                validate(plan, 127 - session.batches)
        except (ValueError, KeyError, TypeError, OSError) as e:
            print(f'Invalid plan: {e}', flush=True)
            continue
        if command == 'probe':
            probe = rows
            samples, = session.compare([probe])
            for sample in samples:
                describe(session, sample)
            continue
        number += 1
        out = session.out / f'request{number:03}'
        out.mkdir()
        if command == 'accept':
            advance(session, probe[:count], out / 'candidate000.txt', f'Accepted {count} probe ticks')
        else:
            (out / 'plan.json').write_text(json.dumps(plan), encoding='utf-8')
            solve(session, plan, out, interactive=True)
        probe = None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ('image', 'story', 'prefix', 'plan', 'out'):
        parser.add_argument(key, type=Path)
    parser.add_argument('--start', type=int)
    parser.add_argument('--scout', metavar='AREA', help='Direct start for practice only. Use - as story.')
    parser.add_argument('--session', action='store_true', help='Accept further plans on stdin for the same cached prefix')
    parser.add_argument('--core', type=Path, default=TOOLS.parent / 'core/build/coop_test.exe')
    args = parser.parse_args()
    prefix = lib['read_trace'](args.prefix)
    if args.start is not None and not 0 < args.start <= len(prefix):
        parser.error('Invalid prefix length')
    plan = json.loads(args.plan.read_text(encoding='utf-8-sig'))
    # Reserve a batch in --session so an accepted final probe can still
    # advance before the native worker exits after batch 128.
    if not args.session or plan != []:
        try:
            validate(plan, 127 if args.session else 128)
        except (ValueError, KeyError, TypeError) as e:
            parser.error(str(e))
    scout = None
    if args.scout:
        if str(args.story) != '-':
            parser.error('Supply - instead of a save for a direct start')
        matrix = runpy.run_path(str(TOOLS / 'check_campaign_matrix.py'))
        for (world, _, group, _, _, name), door in matrix['areas'](args.image.read_bytes(), True):
            if name == args.scout and door is not None:
                scout = (world - 1, group - 1, int(name.split('_')[1]) - 1, door)
                break
        if not scout:
            parser.error('No entry found for ' + args.scout)
    deadline = time.monotonic() + 1799
    with lib['CachedPrefix'](args.core, args.image, args.story, prefix[:args.start], args.out, scout=scout) as session:
        solve(session, plan, args.out, interactive=args.session)
        if args.session:
            session_loop(session, deadline)


if __name__ == '__main__':
    main()
