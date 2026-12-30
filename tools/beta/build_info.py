"""Shared Windows beta identity, separate from the stable version file."""
import re
from pathlib import Path

notes = Path(__file__).with_name("release_notes.md").read_text(encoding="utf-8")
match = re.search(r"^Build ([1-9][0-9]*)\b", notes, flags=re.MULTILINE)
if not match or int(match[1]) > 65535:
    raise ValueError("Start the latest beta release note with Build and a valid Windows revision")
revision = int(match[1])
title = f"Vanilla Deluxe | 1.1 Beta 1 (Build {revision})"
version = f"1.1.0.{revision}"
