#!/usr/bin/env python3
"""Apply mobile browser settings and sharing metadata to the Godot shell."""
from pathlib import Path

path = Path(__file__).resolve().parents[1] / "backend/public/index.html"
html = path.read_text()
html = html.replace("width=device-width, user-scalable=no, initial-scale=1.0",
                    "width=device-width, initial-scale=1.0, viewport-fit=cover")
html = html.replace("\ttouch-action: none;\n", "")
html = html.replace("#canvas {\n\tdisplay: block;", "#canvas {\n\tdisplay: block;\n\ttouch-action: none;")
if 'property="og:title"' not in html:
    metadata = """
<meta name="description" content="Play Bingo Grid Duel with a friend, online or pass-and-play.">
<meta property="og:type" content="website">
<meta property="og:title" content="Bingo Grid Duel">
<meta property="og:description" content="Play number bingo with a friend, online or pass-and-play.">
<meta property="og:url" content="https://bingo.telente.site/">
<meta property="og:image" content="https://bingo.telente.site/social-preview.png">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="Bingo Grid Duel game logo and title">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="Bingo Grid Duel">
<meta name="twitter:description" content="Play number bingo with a friend.">
<meta name="twitter:image" content="https://bingo.telente.site/social-preview.png">
<link rel="icon" href="favicon.ico" sizes="any">
<link rel="apple-touch-icon" href="apple-touch-icon.png">
"""
    html = html.replace("\t</head>", metadata + "\t</head>")
path.write_text(html)

# Godot's generated stream tracker must propagate interrupted downloads.
# Otherwise a failed network read leaves the preload promise pending forever.
loader = path.with_suffix(".js")
javascript = loader.read_text()
old = """onloadprogress(reader, controller).then(function () {
					controller.close();
				});"""
new = """onloadprogress(reader, controller).then(function () {
					controller.close();
				}).catch(function (error) {
					controller.error(error);
				});"""
if old in javascript:
    javascript = javascript.replace(old, new)
elif "controller.error(error);" not in javascript:
    raise SystemExit("Godot download tracker changed; review web loader")
loader.write_text(javascript)
