#!/usr/bin/env python3
"""Builds Resources/panel.html, the page with the three large widgets, from Agent
Terrarium's own files. Run it again when a widget has changed there:

  /usr/bin/python3 panel/build.py [folder of agent-terrarium]

The built page is kept in this repository, so building the app does not need the other one.
"""

import base64
import hashlib
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
WEB = os.path.join(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(ROOT), "agent-terrarium"), "web")


def read(*path):
    with open(os.path.join(*path), encoding="utf-8") as f:
        return f.read()


def cut(text, start, end):
    """The text from start up to end; stops the build when either has moved."""
    if text.count(start) != 1 or end not in text[text.index(start):]:
        sys.exit("can't find this part of Agent Terrarium any more: %s" % start.strip())
    i = text.index(start)
    return text[i:text.index(end, i + len(start))]


css = "".join(read(WEB, "css", f) for f in ("05-gauges.css", "08-usage.css", "08-mac.css"))
css += cut(read(WEB, "css", "07-widgets.css"), "  .tile {", "  #widgets.narrow .tile .lab")
css += cut(read(WEB, "css", "04-moods.css"), "  @keyframes pulse", "\n") + "\n"

render = read(WEB, "js", "02-render.js")
js = "".join((
    "let data = null, lastHeard = 0;\n",
    "const widgets = {}, Terrarium = { widget(w) { widgets[w.id] = w; } };\n",
    'const settings = { gauges: "cpu gpu mem heat swap", fans: "on" };\n',
    cut(read(WEB, "js", "01-settings.js"), "  function lostMac()", "  const WEATHER ="),
    cut(read(WEB, "js", "10-pages.js"), "  function svgEl(", "\n  }\n") + "\n  }\n",
    cut(read(WEB, "js", "05-baby.js"), "  function reducedMotion()", "\n  }\n") + "\n  }\n",
    cut(render, "  function addSvg", "  // the chat's name, cut"),
    read(WEB, "js", "widgets", "usage.js"),
    read(WEB, "js", "widgets", "mac.js"),
))

page = read(HERE, "page.html")
for marker, text in (("/*TERRARIUM_CSS*/", css), ("/*TERRARIUM_JS*/", js)):
    if page.count(marker) != 1:
        sys.exit("panel/page.html needs exactly one: " + marker)
    page = page.replace(marker, text)
# only the page's own script may run, and nothing loads from anywhere
script = re.findall(r"<script>(.*?)</script>", page, re.S)
if len(script) != 1:
    sys.exit("panel/page.html needs exactly one script")
page = page.replace("SCRIPT_HASH", "sha256-" + base64.b64encode(hashlib.sha256(script[0].encode("utf-8")).digest()).decode())

os.makedirs(os.path.join(ROOT, "Resources"), exist_ok=True)
with open(os.path.join(ROOT, "Resources", "panel.html"), "w", encoding="utf-8") as f:
    f.write(page)
print("Resources/panel.html built, %d characters" % len(page))
