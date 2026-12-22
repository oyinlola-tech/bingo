#!/usr/bin/env python3
"""Track Godot inputs so CI detects stale checked-in web exports."""
import argparse
import hashlib
from pathlib import Path

root = Path(__file__).resolve().parent.parent
manifest = root / "deploy/web-source.sha256"
parser = argparse.ArgumentParser()
parser.add_argument("--check", action="store_true")
args = parser.parse_args()
paths = [root / "project.godot", root / "export_presets.cfg"]
for directory in ("assets", "pillowfort", "scenes", "scripts"):
    paths.extend(p for p in (root / directory).rglob("*") if p.is_file())
digest = hashlib.sha256()
for path in sorted(paths):
    digest.update(path.relative_to(root).as_posix().encode() + b"\0")
    digest.update(hashlib.sha256(path.read_bytes()).digest())
value = digest.hexdigest() + "\n"
if args.check:
    if not manifest.exists() or manifest.read_text() != value:
        raise SystemExit("Godot sources changed. Run deploy/export-web.sh and commit the export.")
else:
    manifest.write_text(value)
