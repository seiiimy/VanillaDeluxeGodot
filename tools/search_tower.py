"""Search four-controller tower boss inputs. No exit credit or save writes.

Use a natural trace ending near the first playable tick in the boss room.
Replay the resulting candidate from the original guest save with search_course.py.
"""
import argparse
from pathlib import Path
import random
import runpy

TOOLS = Path(__file__).resolve().parent
routes = runpy.run_path(str(TOOLS / "compare_routes.py"))


def buttons(tick, slot, pattern, stage):
    jump = (tick + 13 * slot + 5 * pattern) % 45 < 29
    if pattern <= 1:
        direction = (16, 32)[pattern]
    elif (pattern + 2 * slot) % 9 >= 7:
        direction = 0
    elif pattern <= 3:
        direction = 32 if pattern == 2 else 16
    else:
        direction = (16, 32)[(tick // (47 + pattern * 3) + slot + pattern + stage) % 2]
    return 2048 | direction | int(jump)


def random_pattern(seed, stage, pattern, horizon):
    """Vary jump phases, holds and turns independently of the search order."""
    pads = []
    for slot in range(4):
        rng = random.Random(seed + 1000 * stage + pattern + slot)
        jump = rng.randrange(110)
        direction = rng.choice((16, 32, 0))
        hold = rng.choice((5, 12, 41, 65))
        phase = pattern % 6
        if phase < 3:
            jump = (0, slot * 10, 70)[phase]
        turn = rng.randrange(15, 65)
        after = direction ^ 48 if direction else 0
        run = 0 if pattern % 4 == 2 else 2048
        pads.append([run | (direction if t < turn else after) | int((t - jump) % 124 < hold)
                     for t in range(horizon)])
    return list(zip(*pads))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ("image", "guest", "trace", "out"):
        parser.add_argument(key, type=Path)
    parser.add_argument("--core", type=Path, default=TOOLS.parent / "core/build/coop_test.exe")
    parser.add_argument("--start", type=int, required=True)
    parser.add_argument("--stages", type=int, default=12)
    parser.add_argument("--horizon", type=int, default=168, help="Ticks to test per pattern")
    parser.add_argument("--advance", type=int, help="Commit only this many ticks before replanning")
    parser.add_argument("--patterns", type=int, default=10)
    parser.add_argument("--seed", type=int, help="Use a repeatable randomized search for guarded bosses")
    parser.add_argument("--arena-center", type=int, help="Prefer survivors near this horizontal pixel")
    parser.add_argument("--baseline", type=int, help="Original pre-fight score when resuming an injured boss")
    args = parser.parse_args()
    if args.advance is None:
        args.advance = args.horizon
    if not 1 <= args.advance <= args.horizon <= 3600 or not 1 <= args.patterns <= 128:
        parser.error("Invalid advance, horizon or pattern count")
    source = routes["read_trace"](args.trace)
    if not 0 < args.start <= len(source) or not 1 <= args.stages <= 100:
        parser.error("Invalid start or stage count")
    with routes["CachedPrefix"](args.core, args.image, args.guest, source[:args.start], args.out, 10) as session:
        for stage in range(args.stages):
            if args.seed is None:
                choices = [[[buttons(t, i, pattern, stage) for i in range(4)]
                            for t in range(args.horizon)] for pattern in range(args.patterns)]
            else:
                choices = [random_pattern(args.seed, stage, pattern, args.horizon)
                           for pattern in range(args.patterns)]
            samples = session.compare(choices)
            if stage == 0:
                initial = samples[0][0][1]
                if initial["kind"] != 3 or not initial.get("newer"):
                    parser.error("Start inside the active Newer boss room")
                room, baseline = initial["course"], initial["score"]
                if args.baseline is not None:
                    baseline = args.baseline

            def rank(index):
                state = samples[index][-1][1]
                alive = [p for p in state.get("players", []) if p["plays"]]
                if not alive or state["kind"] != 3 or state["course"] != room:
                    return -1
                value = state["score"] - baseline
                if args.arena_center is None:
                    return value + 180 * len(alive)
                return value + sum(max(1, 190 + 100 * int(bool(p["power"])) -
                                       abs(args.arena_center - p["x"] / 4096)) for p in alive)

            best = max(range(len(choices)), key=rank)
            if rank(best) < 0:
                raise RuntimeError("No surviving continuation. Try a different start tick.")
            score = samples[best][-1][1]["score"] - baseline
            count = args.horizon if score >= 7000 else args.advance
            moves = choices[best][:count]
            if score >= 7000 and args.arena_center is not None:
                # A low-gravity rebound retains enough momentum to carry every
                # survivor past the ledge after the final hit. Brake at the
                # first observed score change, while the pads still respond.
                observations = samples[best]
                i = next(i for i, (_, s) in enumerate(observations) if s["score"] - baseline >= 7000)
                tick, current = observations[i]
                previous = {p["slot"]: p["x"] for p in observations[max(0, i-1)][1]["players"]}
                brake = [0] * 4
                for p in current["players"]:
                    slot = p["slot"]
                    dx = p["x"] - previous.get(slot, p["x"])
                    if p["plays"] and abs(dx) >= 4096:
                        brake[slot] = 2080 if dx > 0 else 2064
                moves = moves[:tick + 1 - len(session.prefix)]
                moves.extend([brake] * min(51, 3600 - len(moves)))
            end = session.advance(moves)
            pending = args.out / "prefix.tmp"
            with pending.open("w", encoding="ascii") as saved:
                for row in session.prefix:
                    print(*row, file=saved)
            pending.replace(args.out / "prefix.txt")
            print("Tick", end, "pattern", best, "projected score gain", score, flush=True)
            # Three successive stomps are a search hint. Only a full replay
            # can establish a real defeat, map return and earned exit.
            if score >= 7000:
                break
        with (args.out / "candidate.txt").open("x", encoding="ascii") as out:
            for row in session.prefix:
                print(*row, file=out)
            for _ in range(1600):
                print(0, 0, 0, 0, file=out)
    print("Candidate only. Replay before counting any progress.")


if __name__ == "__main__":
    main()
