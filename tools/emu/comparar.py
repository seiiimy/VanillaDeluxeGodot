#!/usr/bin/env python3
"""Compara las trazas de tools/emu/trazar.py (original vs port) y da UNA línea por sprite:
recorrido en X/Y, velocidad típica (px por fotograma) y si coinciden.
  python3 tools/emu/comparar.py A02_1 [--todo]   (--todo: también los que coinciden)
Emparejado: objeto del original -> sprite de la zona con la misma clase (tabla de la ROM, /tmp/inv)
y más cercano a donde aparece (< 64 px)."""
import collections, json, sys
OUT = '/tmp/traza'


def sig(pts):
    """pts: [(f, x, y)] cada 2 f -> (rango x, rango y, |v| típica x, |v| típica y)"""
    if len(pts) < 4:
        return None
    xs = [p[1] for p in pts]; ys = [p[2] for p in pts]
    def vt(k):
        c = collections.Counter(round(abs(pts[i + 1][k] - pts[i][k]) / max(1, pts[i + 1][0] - pts[i][0]), 2)
                                for i in range(len(pts) - 1))
        c.pop(0.0, None)
        return c.most_common(1)[0][0] if c else 0.0
    return (max(xs) - min(xs), max(ys) - min(ys), vt(1), vt(2), per(pts))


def per(pts):
    """Fotogramas típicos entre cambios de sentido (0 si no hay): para ciclos (pirañas, Podoboo...)."""
    t = []
    for k in (1, 2):
        last = None
        for i in range(1, len(pts) - 1):
            if (pts[i][k] - pts[i - 1][k]) * (pts[i + 1][k] - pts[i][k]) < 0 or \
                    (pts[i][k] != pts[i - 1][k] and pts[i + 1][k] == pts[i][k]):
                if last is not None:
                    t.append(pts[i][0] - last)
                last = pts[i][0]
    c = collections.Counter(round(v / 4) * 4 for v in t)
    return c.most_common(1)[0][0] if c else 0


def main():
    zone = sys.argv[1]
    todo = '--todo' in sys.argv
    z = next(x for x in json.load(open('/tmp/inv/zones.json')) if x['zone'] == zone)
    cls = {a['id']: a['class'] for a in json.load(open('/tmp/inv/actors.json'))}
    names = json.load(open('data/spritedb_cache.json'))
    sprites = [(s['type'], s['x'], s['y']) for s in z['sprites']]
    # original
    o = collections.defaultdict(list); ocls = {}
    for l in open('%s/%s_orig.txt' % (OUT, zone)):
        p = l.split()
        if len(p) < 7:
            continue
        uid = int(p[2]); ocls[uid] = int(p[3])
        o[uid].append((int(p[1]), float(p[5]), float(p[6])))
    orig = {}
    for uid, pts in o.items():
        c = ocls[uid]; f, x, y = pts[0]
        best = None
        for t, sx, sy in sprites:
            if cls.get(t) == c:
                d = abs(x - (sx * 16 + 8)) + abs(y - (sy * 16 + 16))
                if d < 64 and (best is None or d < best[0]):
                    best = (d, (t, sx, sy))
        if best and best[1] not in orig:
            orig[best[1]] = pts
    port = collections.defaultdict(list)
    for l in open('%s/%s_port.txt' % (OUT, zone)):
        p = l.split()
        if len(p) == 7:
            port[(int(p[2]), int(p[3]), int(p[4]))].append((int(p[1]), float(p[5]), float(p[6])))
    ok = mal = solo = 0
    for key in sorted(set(orig) | set(port)):
        a, b = orig.get(key, []), port.get(key, [])
        if a and b:  # mismos fotogramas en los dos (el original crea y borra según la pantalla)
            b = [q for q in b if a[0][0] <= q[0] <= a[-1][0]]
        so, sp = sig(a), sig(b)
        name = names.get(str(key[0]), {}).get('name', '?')[:26]
        if so is None or sp is None:
            solo += 1
            if so is not None and (so[0] > 2 or so[1] > 2):
                print('%3d %-26s (%d,%d) solo en el original: rx %.0f ry %.0f v %.2f/%.2f T%d' % ((key[0], name, key[1], key[2]) + so))
            continue
        same = abs(so[0] - sp[0]) <= 8 and abs(so[1] - sp[1]) <= 8 and abs(so[2] - sp[2]) <= 0.07 and abs(so[3] - sp[3]) <= 0.07 and abs(so[4] - sp[4]) <= 8
        ok += same; mal += not same
        if todo or not same:
            print('%3d %-26s (%d,%d) %s orig rx %.0f ry %.0f v %.2f/%.2f T%d | port rx %.0f ry %.0f v %.2f/%.2f T%d' % (
                (key[0], name, key[1], key[2], 'OK ' if same else 'DIF') + so + sp))
    print('%s: %d coinciden, %d difieren, %d sin pareja (no aparecen en los dos)' % (zone, ok, mal, solo))


if __name__ == '__main__':
    main()
