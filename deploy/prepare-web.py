#!/usr/bin/env python3
"""Apply mobile browser settings to the generated Godot shell."""
from pathlib import Path

path = Path(__file__).resolve().parents[1] / "backend/public/index.html"
html = path.read_text()
html = html.replace("width=device-width, user-scalable=no, initial-scale=1.0",
                    "width=device-width, initial-scale=1.0, viewport-fit=cover")
html = html.replace("\ttouch-action: none;\n", "")
html = html.replace("#canvas {\n\tdisplay: block;", "#canvas {\n\tdisplay: block;\n\ttouch-action: none;")
path.write_text(html)
