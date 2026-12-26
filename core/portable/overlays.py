"""Split LLD's startup function by source overlay, preserving init order.

The game unloads and re-initializes C++ globals between scenes. Calling all
initializers on startup would leave some overlays in the wrong state.
"""
from collections import defaultdict
from io import BytesIO
import re


def uleb(f):
    n = 0
    for shift in range(0, 35, 7):
        b = f.read(1)[0]
        n |= (b & 127) << shift
        if b < 128:
            return n
    raise ValueError("invalid Wasm uint32")


def leb(n, signed=False):
    if -64 <= n < (64 if signed else 128):
        return bytes([n & 127])
    return bytes([128 | (n & 127)]) + leb(n >> 7, signed)


def blob(data):
    return leb(len(data)) + data


def split(raw, symbols):
    files = re.findall(r"^\s*-\s+[0-9a-f]+\s+[0-9a-f]+\s+(.+?):\((.+)\)$", symbols, re.M)
    stream = BytesIO(raw)
    out = bytearray(stream.read(8))
    while tag := stream.read(1):
        chunk = stream.read(uleb(stream))
        if tag == b"\x07":
            exports = BytesIO(chunk)
            indexes = {}
            for _ in range(uleb(exports)):
                name = exports.read(uleb(exports)).decode()
                kind = exports.read(1)
                index = uleb(exports)
                if kind == b"\0":
                    indexes[name] = index
        if tag == b"\x0a":
            code = BytesIO(chunk)
            count = uleb(code)
            if count != len(files) or files[0][1] != "__wasm_call_ctors":
                raise ValueError("unexpected linker map")
            first = indexes["__wasm_call_ctors"]
            dest = indexes["overlay_run_constructors"] - first
            if files[dest][1] != "overlay_run_constructors":
                raise ValueError("constructor dispatcher missing from map")
            bodies = [code.read(uleb(code)) for _ in range(count)]
            calls = BytesIO(bodies[0])
            if uleb(calls):
                raise ValueError("unexpected constructor locals")
            groups = defaultdict(bytearray)
            while calls.read(1) == b"\x10":
                i = uleb(calls)
                file, fn = files[i-first]
                match = re.search(r"/ov(\d{3})_", file)
                group = int(match[1]) if match else -1
                groups[group] += b"\x10" + leb(i)
            if calls.tell() != len(bodies[0]) or not groups:
                raise ValueError("unexpected constructor instructions")
            # if (id == group) { ...original calls... }
            body = bytearray(b"\x00")
            for group, ops in groups.items():
                body += b"\x20\x00\x41" + leb(group, True) + b"\x46\x04\x40" + ops + b"\x0b"
            bodies[dest] = body + b"\x0b"
            bodies[0] = b"\0\x0b"
            chunk = leb(count) + b"".join(map(blob, bodies))
            print("Initialized constructor dispatch for", len(groups), "groups")
        out += tag + blob(chunk)
    return out
