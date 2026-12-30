"""One four-process UDP/rollback check per forced course entry. This cannot certify clears."""
import argparse
import csv
import importlib.util
import json
import os
from pathlib import Path
import re
import socket
import subprocess
import time

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("matrix", HERE / "check_campaign_matrix.py")
matrix = importlib.util.module_from_spec(spec)
spec.loader.exec_module(matrix)


def exercise(args, course):
    world, node, group, flat, icon, area = course
    expected = [world-1, group-1, 0, flat]
    ports = []
    sockets = []
    try:
        for i in range(4):
            sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            sockets.append(sock)
            sock.bind(('127.0.0.1', 0))
            ports.append(sock.getsockname()[1])
    finally:
        for sock in sockets:
            sock.close()
    procs, logs = [], []
    hashes, problems, corrections = [], [], []
    try:
        for i, port in enumerate(ports):
            peer = [part for p in ports if p != port for part in ('--peer', str(p))]
            cmd = [args.core, args.image, '--coop', '--no-draw', '--players', '4', '--place', str(i),
                   '--port', str(port), *peer, '--level', *map(str,expected[:3]),
                   '--bad', '20,3,0.005', '--seconds', str(args.seconds)]
            path = args.out / f'{area}-p{i+1}.log'
            logs.append(path)
            with path.open("xb") as stream:
                procs.append(subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=stream,
                                              stderr=subprocess.STDOUT, creationflags=0x08004000))
        stop = time.monotonic() + args.seconds + 100
        for proc in procs:
            proc.wait(timeout=max(0.1, stop-time.monotonic()))
    except subprocess.TimeoutExpired:
        problems.append('timeout')
    finally:
        for proc in procs:
            if proc.poll() is None:
                proc.kill()
                proc.wait()
    for i, (proc, path) in enumerate(zip(procs, logs),1):
        data = path.read_text(errors='replace')
        end = re.search(r'final state after step (\d+): ok, checksum ([a-f0-9]+), complete ([a-f0-9]+)', data)
        stats = re.search(r'different (\d+), repaired (\d+), .*?went back (\d+) times', data)
        state = re.search(r'^confirmed (\{.*\})$', data, re.M)
        if proc.returncode or not end or not stats or not state:
            problems.append(f'p{i} missing result')
            continue
        try:
            frame = json.loads(state[1])
        except ValueError:
            problems.append(f'p{i} invalid JSON')
            continue
        if (frame.get('kind') != 3 or not frame.get('newer') or frame.get('course') != expected
                or sorted(p['slot'] for p in frame.get('players',[])) != [0,1,2,3]):
            problems.append(f'p{i} wrong course or slots')
        if int(stats[1]) or int(stats[2]) or int(end[1]) != args.seconds * 60:
            problems.append(f'p{i} differences, repairs or wrong final step')
        hashes.append(end[2] + '/' + end[3])
        corrections.append(int(stats[3]))
    if len(set(hashes)) != 1 or len(hashes) != 4:
        problems.append('no four-way state match')
    return [world, node, area, args.seconds * 60, sum(corrections), *hashes, *(['']*(4-len(hashes))),
            ', '.join(problems) or 'pass']


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('image', type=Path)
    ap.add_argument('out', type=Path)
    ap.add_argument('--core', type=Path, default=HERE.parent/'core/build/net_core_test.exe')
    ap.add_argument('--seconds', type=int, default=5)
    ap.add_argument('--only', nargs='+')
    args = ap.parse_args()
    with args.image.open('rb') as f:
        f.seek(0x1ac)
        if f.read(4) != b'VDN2':
            ap.error('Provide your private, mounted campaign image')
    if args.seconds < 4 or (args.only and set(args.only)-{c[-1] for c in matrix.COURSES}):
        ap.error('Choose at least 4 seconds and valid primary area names')
    args.out.mkdir(parents=True, exist_ok=False)
    count = failed = 0
    with (args.out/'online.csv').open('x', newline='') as stream:
        csvout = csv.writer(stream)
        csvout.writerow(['world','node','area','steps','corrections','peer1','peer2','peer3','peer4','result'])
        for course in matrix.COURSES:
            if args.only and course[-1] not in args.only:
                continue
            result = exercise(args, course)
            csvout.writerow(result)
            stream.flush()
            count += 1
            failed += result[-1] != 'pass'
            print(count, course[-1], result[-1], flush=True)
    print(f'Synchronized entries {count-failed}/{count}. No course completion inferred.')
    return int(failed != 0)


if __name__ == '__main__':
    raise SystemExit(main())
