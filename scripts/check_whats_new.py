#!/usr/bin/env python3
"""Require the tagged release notes and Welcome scene to contain identical bullets."""

from pathlib import Path
import json
import re
import sys

if len(sys.argv) != 2:
    raise SystemExit("Usage: python3 scripts/check_whats_new.py <version>")

version = sys.argv[1]
notes_file = Path("docs/release-notes") / f"v{version}.md"
scene_file = Path(
    "app/src/main/kotlin/com/nikhil/yt/ui/component/WelcomeScene.kt"
)

if not notes_file.is_file():
    raise SystemExit(f"Missing release notes: {notes_file}")

notes = notes_file.read_text(encoding="utf-8")
release_items = [
    line[2:].strip()
    for line in notes.splitlines()
    if line.startswith("- ")
]
if not release_items:
    raise SystemExit(f"No release-note bullets found in {notes_file}")

scene = scene_file.read_text(encoding="utf-8")
entry_pattern = re.compile(
    rf'(?ms)^\s*"{re.escape(version)}"\s+to\s+listOf\(\s*'
    rf'((?:\s*"(?:\\.|[^"\\])*"\s*,?\s*)*)\)'
)
match = entry_pattern.search(scene)
if not match:
    raise SystemExit(
        f"Missing or malformed WhatsNewContent entry for {version} in {scene_file}"
    )

scene_items = [
    json.loads('"' + value + '"')
    for value in re.findall(r'"((?:\\.|[^"\\])*)"', match.group(1))
]

if scene_items != release_items:
    print(f"Release notes ({notes_file}):")
    for item in release_items:
        print(f"  - {item}")
    print(f"Welcome scene ({scene_file}, {version}):")
    for item in scene_items:
        print(f"  - {item}")
    raise SystemExit(
        f"Release notes and Welcome scene differ for {version}. "
        "Keep their bullet lists identical and in the same order."
    )

print(f"Release notes and Welcome scene match for {version}.")
