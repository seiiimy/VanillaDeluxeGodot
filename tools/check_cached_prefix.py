"""Compare two fresh four-pad batches with the same batches in one cached process.

Use a mounted image, a private guest save, a full trace and a fresh output
directory. This checks continuation samples and traces without awarding exits.
"""
import argparse
from pathlib import Path
from time import perf_counter

if __package__:
    from .compare_routes import CachedPrefix, compare, read_trace
else:
    from compare_routes import CachedPrefix, compare, read_trace


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('image', 'story', 'trace', 'out'):
        parser.add_argument(name, type=Path)
    parser.add_argument('--core', type=Path, default=Path(__file__).resolve().parents[1]/'core/build/coop_test.exe')
    parser.add_argument('--start', type=int, required=True, help='Number of prefix ticks')
    parser.add_argument('--span', type=int, default=100, help='Maximum length of each continuation')
    args = parser.parse_args()
    rows = read_trace(args.trace)
    if not 0 < args.start < len(rows) - 1 or not 2 <= args.span <= 3600:
        parser.error('Supply a prefix with at least two remaining ticks and a span of 2 to 3600 ticks')
    inputs = (args.core, args.image, args.story, rows[:args.start])
    suffix = rows[args.start:args.start + args.span]
    batches = [[suffix, [[18] * 4] * len(suffix)], [[[0] * 4] * max(1, len(suffix) // 2), suffix]]
    args.out.mkdir(parents=True)
    start = perf_counter()
    fresh = [compare(*inputs, choices, args.out / f'fresh{i}') for i, choices in enumerate(batches)]
    elapsed = perf_counter() - start
    start = perf_counter()
    with CachedPrefix(*inputs, args.out / 'cached') as session:
        cached = [session.compare(choices, traces=True) for choices in batches]
        duration = perf_counter() - start
        # Compare a split continuation against the uninterrupted first
        # trial. The last sample is always emitted, whatever the interval.
        split = len(suffix) // 2
        if session.advance(suffix[:split]) != args.start + split:
            raise RuntimeError('Wrong checkpoint position')
        resumed = session.compare([suffix[split:]], traces=True)
        if resumed[0][-1] != fresh[0][0][-1]:
            raise RuntimeError('Different final state after advancing the checkpoint')
        if read_trace(args.out / 'cached/batch002/trace0.txt') != rows[:args.start + len(suffix)]:
            raise RuntimeError('Advanced trace lost part of the prefix')
    if cached != fresh or cached[0][0] != cached[1][1]:
        raise RuntimeError('Different samples after checkpoint reuse')
    for i, choices in enumerate(batches):
        for j in range(len(choices)):
            trace = f'trace{j}.txt'
            before = args.out / f'fresh{i}' / trace
            after = args.out / 'cached' / f'batch{i:03}' / trace
            if before.read_bytes() != after.read_bytes():
                raise RuntimeError(f'Input trace differs in {after}')
    samples = sum(len(trial) for batch in cached for trial in batch)
    print(f'{samples} identical samples and four identical traces. Fresh {elapsed:.3f}s, cached {duration:.3f}s.')
    print('Advancing through part of a trial preserved the final state sample and full controller trace.')


if __name__ == '__main__':
    main()
