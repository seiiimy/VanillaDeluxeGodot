#!/bin/bash
cd /home/claude/x/h/VanillaDeluxeGodot-Claude-Handoff
INPUTS=${INP:-/home/claude/test/inputs_full.txt} END=${1:-2300} FIXTURE=/mnt/user-data/uploads/New_Super_Mario_Bros___USA_.nds timeout 500 /home/claude/godot --headless --path . res://port_tests/replay.tscn > /tmp/rep.log 2>&1
grep -E "SCRIPT|ERROR" /tmp/rep.log | head -3
python3 /home/claude/test/cmp_full.py
