"""Private test itinerary for the verified 1.19 map graph. No input injection."""
import heapq
import itertools
from pathlib import Path
import struct


BUTTONS = {"Down": 128, "Right": 16, "Up": 64, "Left": 32, "A": 1}


def label_maps(root, rom, worlds):
    # Read filenames via the same flat-file index that the engine uses.
    table = (root / "core/game/src/main/course_table.cpp").read_text()
    ids = table.split("gCourseTableFileIds[185] = {", 1)[1].split("}", 1)[0]
    files = {v: k for k, v in rom.files.items()}
    names = [files[131 + (int(v.strip(), 0) & 65535)] for v in ids.split(",") if v.strip()][:176]
    for world in worlds:
        for node in world["nodes"]:
            for edge in node["neighbors"]:
                edge["button_mask"] = BUTTONS[edge["button"]]
                edge["gate_cost"] = world["paths"][edge["path"]]["cost"]
            if node["kind"] not in ("course", "cannon"):
                continue
            filename = names[node["flat"]]
            node["area"] = Path(filename).stem
            node["cell"] = (world["world"] - 1) * 25 + node["node"]
            if node["kind"] == "cannon":
                data = rom.get(filename)
                pos, size = struct.unpack_from("<II", data, 48)
                objects = struct.iter_unpack("<HHHxxI", data[pos:pos + size // 12 * 12])
                destination, = [flags >> 28 for kind, _, _, flags in objects if kind == 128]
                if not 1 <= destination <= 8:
                    raise ValueError("Invalid cannon transfer")
                node["transfer_to"] = destination
            elif node["icon"] in (14, 22):
                if world["world"] < 8:
                    node["transfer_to"] = world["castle_to"]
                else:
                    node["event"] = "bridge" if node["icon"] == 14 else "ending"


def route(nodes, opened, start, target):
    """Prefer free paths, then fewer traversals. Charge gated paths once."""
    queue = [(0, 0, 0, start, [])]
    tie = itertools.count(1)
    seen = set()
    while queue:
        spend, distance, _, here, steps = heapq.heappop(queue)
        if here == target:
            return steps
        if here in seen:
            continue
        seen.add(here)
        options = [e for e in nodes[here]["neighbors"] if e["path"] in opened or e["gate_cost"]]
        # AdvanceTravel auto-continues when only one option besides the way
        # back remains. Unpaid gates count as options even with zero coins.
        auto = nodes[here]["kind"] == "junction" and steps and len(options) == 2
        for edge in options:
            if edge["to"] in seen:
                continue
            charge = edge["gate_cost"] if edge["path"] not in opened else 0
            step = dict(origin=here, destination=edge["to"], path=edge["path"], pay=charge,
                        button=None if auto else edge["button"], mask=0 if auto else edge["button_mask"])
            heapq.heappush(queue, (spend + charge, distance + 1, next(tie), edge["to"], steps + [step]))
    raise ValueError(f"No legal route from {start} to {target} with paths {sorted(opened)}")


def make_guide(root, rom, worlds):
    label_maps(root, rom, worlds)
    opened = {w["world"]: {0, *w["nodes"][0]["normal_paths"]} for w in worlds}
    entries, order = [], []
    spent = 0
    current_world = 1
    for number in [1, 2, 3, 4, 5, 7, 5, 6, 8]:
        world, available = worlds[number - 1], opened[number]
        nodes, here = world["nodes"], 0
        if number != current_world:
            if (current_world, number) != (8, 5):
                raise ValueError(f"Unexpected world transition {current_world} -> {number}")
            entries.append(dict(action="select_world", world=5, expected_node=0))
        # Visit side courses before triggering the world-ending castle. Return
        # to the now-unlocked W5 cannon after opening W8 via the W7 castle.
        if number == 5 and current_world == 8:
            goals = [n for n in nodes if n.get("transfer_to") == 6 and n["kind"] == "cannon"]
        else:
            goals = sorted((n for n in nodes if n["kind"] == "course"),
                           key=lambda n: ("transfer_to" in n, n["node"]))
        current_world = number
        for goal in goals:
            area = goal["area"]
            cannon = goal["kind"] == "cannon"
            if not cannon:
                order.append(area)
            actions = ["cannon"] if cannon else ["normal", "secret"] if goal["secret_paths"] else ["normal"]
            for action in actions:
                steps = route(nodes, available, here, goal["node"])
                for step in steps:
                    if step["pay"]:
                        spent += step["pay"]
                        available.add(step["path"])
                here = goal["node"]
                # A reveal never unlocks a coin gate.
                unlocked = [p for p in goal.get(action + "_paths", []) if not world["paths"][p]["cost"]]
                available.update(unlocked)
                entry = dict(world=number, node=here, area=area, cell=goal["cell"], action=action,
                             travel=steps, total_coins_required=spent, unlock=unlocked)
                if "transfer_to" in goal:
                    current_world = entry["transfer_to"] = goal["transfer_to"]
                if "event" in goal:
                    entry["event"] = goal["event"]
                entries.append(entry)
    if len(set(order)) != 80 or len(order) != 80 or entries[-1].get("event") != "ending":
        raise ValueError("Incomplete course itinerary")
    if sum(e["action"] == "secret" for e in entries) != 16:
        raise ValueError("Incomplete secret route itinerary")
    by_area = {e.get("area"): e for e in entries}
    main = [(s["origin"], s["button"], s["pay"]) for s in by_area["A05_1"]["travel"]]
    if main != [(5, "Right", 0), (15, "Up", 0)]:
        raise ValueError("W1-4 to 1-5 must take the free right/up route")
    side = by_area["A06_1"]["travel"][-1]
    if (side["origin"], side["button"], side["pay"]) != (15, "Down", 5):
        raise ValueError("W1-A should cost five coins at junction 15")
    if by_area["E11_1"]["transfer_to"] != 6 or 21 not in by_area["E08_1"]["unlock"]:
        raise ValueError("Missing W5 secret cannon route to W6")
    return dict(format=1, campaign="Newer DS US 1.19", worlds=worlds, course_order=order, itinerary=entries,
                assumptions=["Graph plan only. No course completions or timing verified.",
                             "World numbers start at 1. Map nodes, flat area IDs and path IDs start at 0.",
                             "Start each world at node 0. Skip already-traversed steps on automatic entry.",
                             "A null button marks automatic travel. Pay a gate once, confirm and continue.",
                             "Collect enough distinct Star Coins to cover cumulative spend. Skip optional house gates.",
                             "Replay for secret rows. Optional cannons are listed on the maps.",
                             "If a cleared castle leaves you on its map, select the listed unlocked destination."])
