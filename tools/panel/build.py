#!/usr/bin/env python3
"""Assemble the faces panel into local/panel/ (git-ignored: it carries Garmin's system font
glyphs and the recovered stock face), ready to publish as an artifact.

    python3 tools/panel/build.py [--no-snapshot]

Runs assets.py and snapshot.py (unless --no-snapshot keeps the last snapshot), then writes
  local/panel/index.html       the page with sprites and snapshot inlined
  local/panel/skin.png         the simulator skin cut to the watch
  local/panel/screens/recon-*  the bonoos recovery steps (incoming/bonoos, rescaled_render.py)
and, for checking the port, local/panel/render.mjs: `node local/panel/render.mjs <face> <epoch> <out.pgm>`
draws one face headless.
"""
import json, os, subprocess, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
OUT = os.path.join(ROOT, "local", "panel")


def main():
    subprocess.run([sys.executable, os.path.join(HERE, "assets.py")], check=True)
    if "--no-snapshot" not in sys.argv or not os.path.exists(os.path.join(OUT, "snapshot.json")):
        subprocess.run([sys.executable, os.path.join(HERE, "snapshot.py")], check=True)
    assets = open(os.path.join(OUT, "assets.json")).read().replace("</", "<\\/")
    snap = open(os.path.join(OUT, "snapshot.json")).read().replace("</", "<\\/")
    page = open(os.path.join(HERE, "page.html")).read()
    page = page.replace("__ASSETS__", assets).replace("__SNAPSHOT__", snap)
    with open(os.path.join(OUT, "index.html"), "w") as fh:
        fh.write(page)
    # skin: the full skin has the screen at (99, 164); the page wants it at (90, 138) in 361 x 463
    Image.open(os.path.join(ROOT, "bin", "skin", "instinct2x-tactical.png")).convert("RGBA") \
        .crop((9, 26, 9 + 361, 26 + 463)).save(os.path.join(OUT, "skin.png"))
    os.makedirs(os.path.join(OUT, "screens"), exist_ok=True)
    rec = os.path.join(ROOT, "incoming", "bonoos")
    for n in ("grey", "plain", "mask", "best"):
        p = os.path.join(rec, n + ".png")
        if os.path.exists(p):
            Image.open(p).save(os.path.join(OUT, "screens", "recon-%s.png" % n))
    src = os.path.join(ROOT, "incoming", "Every-Instinct-3-Solar-Face-scaled.jpg.webp")
    if os.path.exists(src):   # the face's square in the source: origin 868.25, 0.82, 161 source px
        Image.open(src).convert("L").crop((868, 1, 868 + 161, 1 + 161)).save(os.path.join(OUT, "screens", "recon-src.png"))
    # headless renderer for checking: the page's script without the DOM part
    script = page[page.index("<script>") + 8:page.index("const host = document")]
    script += r"""
import('node:fs').then(fs => {
  const [face, epoch, out] = process.argv.slice(2);
  const f = FACES.find(x => x.id === face);
  const s = new Screen();
  const st = { now: new Date(Number(epoch) * 1000), alert: REAL.alert, wx: REAL.wx, hr: 80, steps: 0 };
  const extra = process.argv[5] ? JSON.parse(process.argv[5]) : {};
  if (extra.noSun) SUN.length = 0;      // no sun data: the face treats it as day
  Object.assign(st, extra);
  if (f.bonoos) bonoos(s, st); else tactical(s, f.layout, st);
  const px = Buffer.from(s.p.map(v => v ? 255 : 0));
  fs.writeFileSync(out, Buffer.concat([Buffer.from('P5\n176 176\n255\n'), px]));
});
"""
    with open(os.path.join(OUT, "render.mjs"), "w") as fh:
        fh.write(script)
    print("panel: %s (%d KB)" % (os.path.join("local", "panel", "index.html"), len(page) // 1024))


if __name__ == "__main__":
    main()
