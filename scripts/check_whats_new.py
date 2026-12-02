#!/usr/bin/env python3
"""Ensure the current release's notes are represented in the Welcome scene."""

from pathlib import Path
import re
import sys

if len(sys.argv) != 2:
    raise SystemExit("Usage: python3 scripts/check_whats_new.py <version>")

version = sys.argv[1]
notes_file = Path("docs/release-notes") / f"v{version}.md"

# Some development builds may use a version without published release notes.
# Release-tag builds separately require this file in android.yml.
if not notes_file.is_file():
    print(f"No release notes for {version}; skipping Welcome scene check.")
    raise SystemExit(0)

scene_file = Path(
    "app/src/main/kotlin/com/nikhil/yt/ui/component/WelcomeScene.kt"
)
scene = scene_file.read_text(encoding="utf-8")

match = re.search(
    r"private\\s+val\\s+WhatsNewContent\\s*:[\\s\\S]*?=\\s*"
    r"(?:mapOf\\(([\\s\\S]*?)\\)|emptyMap\\(\\))",
    scene,
)
if not match:
    raise SystemExit(f"Could not find WhatsNewContent map in {scene_file}")

map_body = match.group(1) or ""
versions = set(
    re.findall(r'^\\s*"([^"]+)"\\s+to\\s+listOf\\s*\\(', map_body, re.MULTILINE)
)

if version not in versions:
    raise SystemExit(
        f"Missing WhatsNewContent entry for {version}. "
        f"Add it to {scene_file} to match {notes_file}."
    )

print(f"Welcome scene contains release notes for {version}.")
