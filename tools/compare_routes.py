"""Compare four-pad continuations after a common prefix. No saves or exit credit.

Pass the mounted image, guest save, prefix trace, output folder and one or
more short suffix traces. Each row contains four decimal DS button masks.
Use --start to cut the prefix before a particular tick. Replay the selected
inputs with search_course.py without --start before counting any exit.

Adaptive searches can reuse a single checkpoint across multiple calls.
Only the input masks and logs are written to disk.

    with CachedPrefix(core, image, story, prefix, out) as session:
        results = session.compare(choices)
        session.advance(choices[best_index(results)][:20])
        next_results = session.compare(plan(results))
"""
import argparse
import json
import os
from pathlib import Path
import runpy
import subprocess


TOOLS = Path(__file__).resolve().parent
_course = runpy.run_path(str(TOOLS / 'search_course.py'))
write_inputs = _course['write_inputs']
valid_input = _course['valid_input']


def read_trace(file):
    rows = [list(map(int, row.split())) for row in file.read_text().splitlines()]
    if not rows or any(len(row) != 4 or any(not valid_input(x) for x in row) for row in rows):
        raise ValueError(f"Expected four button masks per tick in {file}")
    return rows


def _command(core, image, story, prefix, out, interval):
    if not prefix or interval < 1:
        raise ValueError("Supply a prefix and positive sample interval")
    out.mkdir(parents=True)
    write_inputs(prefix, out)
    cmd = [core, image, '--mode', 'campaign', '--story', '--save', story, '--start', 'map',
           '--players', '4', '--no-draw', '--log', str(interval), '--steps', str(len(prefix))]
    for i in range(4):
        cmd.extend(['--p', out / f'p{i}.txt'])
    return cmd


def _background():
    return dict(creationflags=0x08004000 if os.name == 'nt' else 0,
                env=dict(os.environ, VD_MUTE='1', VD_NO_USB='1', SDL_AUDIODRIVER='dummy'))


def _inputs(choices):
    if not 1 <= len(choices) <= 128:
        raise ValueError("Supply 1 to 128 continuations")
    for rows in choices:
        if not 1 <= len(rows) <= 3600:
            raise ValueError("Each continuation must have 1 to 3600 ticks")
        if any(len(row) != 4 or any(not isinstance(x, int) or not 0 <= x < 4096 for x in row)
               for row in rows):
            raise ValueError("Expected four DS pad masks per tick")
        yield (str(len(rows)) + '\n' + ''.join('%d %d %d %d\n' % tuple(row) for row in rows)).encode('ascii')


def _results(prefix, choices, out, traces):
    results = [[] for _ in choices]
    with (out / 'run.txt').open(errors='replace') as log:
        for row in log:
            if row.startswith('trial '):
                _, i, tick, state = row.split(' ', 3)
                results[int(i)].append((int(tick), json.loads(state)))
    for i, (rows, result) in enumerate(zip(choices, results)):
        if not result or result[-1][0] != len(prefix) + len(rows) - 1:
            raise RuntimeError(f"Incomplete continuation {i}")
        if traces:
            with (out / f'trace{i}.txt').open('x') as f:
                for ticks in (prefix, rows):
                    for tick in ticks:
                        print(*tick, file=f)
    return results


def compare(core, image, story, prefix, choices, out, interval=15):
    cmd = _command(core, image, story, prefix, out, interval)
    trials = out / 'trials.txt'
    with trials.open('xb') as f:
        f.writelines(_inputs(choices))
    with (out / 'run.txt').open('xb') as f:
        subprocess.run(cmd + ['--trials', trials], stdout=f, stderr=subprocess.STDOUT,
                       check=True, timeout=1800, **_background())
    return _results(prefix, choices, out, True)


class CachedPrefix:
    """One private core process, at most 128 batches, with a hard native deadline.

    Closing stdin ends the child even when the Python caller exits unexpectedly.
    Session logs are saved under batch000, batch001, etc. Set traces=True on
    compare to also write the complete prefix plus each continuation.
    """

    def __init__(self, core, image, story, prefix, out, interval=15, *, timeout=1800, scout=None):
        if not isinstance(timeout, int) or not 1 <= timeout <= 1800:
            raise ValueError("Timeout must be 1 to 1800 seconds")
        self.prefix = tuple(tuple(row) for row in prefix)
        self.out = Path(out)
        self.cmd = _command(core, image, story, self.prefix, self.out, interval)
        if scout is not None:
            # Direct loads only in the disposable planner. Keep map replays
            # and network certification on their normal save-based path.
            if str(story) != '-' or len(scout) != 4:
                raise ValueError('Use - for the story when scouting')
            i = self.cmd.index('--save')
            self.cmd[i:i+2] = ['--level', *map(str, scout[:3]), '--entrance', str(scout[3])]
            (self.out / 'SCOUT_ONLY.txt').write_text('Direct start. Replay from a real guest before counting.\n')
        self.cmd.extend(['--trial-pipe', str(timeout)])
        self.batches = 0
        self.advances = 0
        self.process = None

    def __enter__(self):
        with (self.out / 'startup.txt').open('xb') as log:
            self.process = subprocess.Popen(self.cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                            stderr=subprocess.STDOUT, **_background())
            try:
                self._receive(log, f'trial-ready {len(self.prefix)}')
            except BaseException:
                self._close(abort=True)
                raise
        return self

    def _receive(self, log, expected):
        marker = expected.encode('ascii')
        for line in self.process.stdout:
            if line.rstrip(b'\r\n') == marker:
                return
            log.write(line)
            if line.startswith((b'trial-ok ', b'trial-ready ', b'trial-advanced ')):
                break
        raise RuntimeError(f"Missing {expected} from trial process. Check deadline and {log.name}")

    def advance(self, rows):
        """Extend the prefix by 1..3600 ticks. Return the new prefix length.

        The native test replays these inputs twice and requires equal state
        hashes. Up to 128 extensions are allowed before the final batch.
        """
        if self.process is None or self.batches >= 128 or self.advances >= 128:
            raise RuntimeError("No active prefix or session limit reached")
        steps = tuple(tuple(row) for row in rows)
        payload = next(_inputs([steps]))
        end = len(self.prefix) + len(steps)
        with (self.out / 'startup.txt').open('ab') as log:
            try:
                self.process.stdin.write(b'-1\n' + payload)
                self.process.stdin.flush()
                self._receive(log, f'trial-advanced {end}')
                with (self.out / f'advance{end}.txt').open('xb') as trace:
                    trace.write(payload.split(b'\n', 1)[1])
            except BaseException:
                self._close(abort=True)
                raise
        self.prefix += steps
        self.advances += 1
        return end

    def compare(self, choices, *, traces=False):
        if self.process is None or self.batches >= 128:
            raise RuntimeError("No active prefix or batch limit reached")
        # Validate every input before sending the batch header. An invalid
        # request must not leave the child waiting for a partial batch.
        payloads = list(_inputs(choices))
        out = self.out / f'batch{self.batches:03}'
        out.mkdir()
        with (out / 'trials.txt').open('xb') as f:
            f.writelines(payloads)
        with (out / 'run.txt').open('xb') as log:
            try:
                stream = self.process.stdin
                stream.write(f'{len(payloads)}\n'.encode('ascii'))
                for i, data in enumerate(payloads):
                    stream.write(data)
                    stream.flush()
                    self._receive(log, f'trial-ok {i}')
            except BaseException:
                self._close(abort=True)
                raise
        self.batches += 1
        return _results(self.prefix, choices, out, traces)

    def _close(self, abort):
        child, self.process = self.process, None
        if child is None:
            return
        try:
            if abort:
                child.kill()
            try:
                child.stdin.close()
            except BrokenPipeError:
                if not abort:
                    raise
            # The finally block already reaps a killed process. Under load,
            # a second timeout during error unwinding hid the route failure.
            code = child.wait(timeout=None if abort else 30)
            if code and not abort:
                raise subprocess.CalledProcessError(code, child.args)
        finally:
            if child.poll() is None:
                child.kill()
                child.wait()
            child.stdout.close()

    def __exit__(self, exc_type, exc, tb):
        self._close(abort=exc_type is not None)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ('image', 'story', 'prefix', 'out'):
        parser.add_argument(arg, type=Path)
    parser.add_argument('suffix', nargs='+', type=Path)
    parser.add_argument('--core', type=Path, default=TOOLS.parent / 'core/build/coop_test.exe')
    parser.add_argument('--start', type=int)
    parser.add_argument('--interval', type=int, default=15)
    a = parser.parse_args()
    prefix = read_trace(a.prefix)
    if a.start is not None and not 0 < a.start <= len(prefix):
        parser.error("Invalid prefix length")
    results = compare(a.core, a.image, a.story, prefix[:a.start],
                      [read_trace(path) for path in a.suffix], a.out, a.interval)
    for i, samples in enumerate(results):
        tick, state = samples[-1]
        live = [(p['slot'], p['x'] // 4096, -p['y'] // 4096)
                for p in state['players'] if p['plays']]
        print(i, tick, state['kind'], state.get('course'), live)


if __name__ == '__main__':
    main()
