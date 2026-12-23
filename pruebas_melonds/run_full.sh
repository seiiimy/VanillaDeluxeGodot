#!/bin/bash
cd "$(dirname "$(readlink -f "$0")")/.."
INPUTS=${INP:-/home/claude/test/inputs_full.txt} END=${1:-2300} FIXTURE="${FIXTURE:-/mnt/user-data/uploads/New Super Mario Bros. (USA)/0434 - New Super Mario Bros. (USA).nds}" timeout 500 ${GODOT:-/home/claude/godot} --headless --path . res://port_tests/replay.tscn > /tmp/rep.log 2>&1
grep -E "SCRIPT|ERROR" /tmp/rep.log | head -3
python3 /home/claude/test/cmp_full.py
