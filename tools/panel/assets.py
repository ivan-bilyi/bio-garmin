#!/usr/bin/env python3
"""Sprites for the faces panel (an artifact page that draws every face live in the browser).

    python3 tools/panel/assets.py      -> local/panel/assets.json

Sources, all already in the repo or in git-ignored local folders:
  resources/fonts/*.fnt + .png      our fonts (hours, minutes, hr)
  resources/drawables/*.png         icons, the alert element
  resources/round/*.png             the round alert set (both faces)
  bonoos/resources/fonts, drawables bonoos's fonts and icons
  bonoos/source/BonoosDecor.mc      bonoos's decoration as runs of lit pixels
  tools/src/thai_hot_digits.png     the big digits, for the 18 px temperature of Variant 1
  local/panel/sysglyphs.png + .log  the system fonts FONT_GLANCE_NUMBER and FONT_SMALL, captured
                                    from the simulator (tools/panel/glyphs, see README.md)

A sprite is {"w", "h", "d"}; d has one character per pixel, row by row:
"." transparent, "1" lit (white), "0" dark (black). Glyphs add "adv" (advance).
"""
import json, os, re
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.join(ROOT, "local", "panel")
R = lambda *p: os.path.join(ROOT, *p)


def sprite(lit, opaque=None):
    """lit: bool array; opaque: bool array (default: lit only, the rest transparent)."""
    lit = np.asarray(lit, bool)
    op = lit if opaque is None else np.asarray(opaque, bool)
    d = "".join("1" if l else ("0" if o else ".") for l, o in zip(lit.ravel(), op.ravel()))
    return {"w": int(lit.shape[1]), "h": int(lit.shape[0]), "d": d}


def png_sprite(path):
    im = Image.open(path).convert("RGBA")
    a = np.array(im)
    op = a[:, :, 3] >= 128
    lum = a[:, :, :3].mean(axis=2)
    return sprite(op & (lum >= 128), op)


def fnt_font(name, folder=("resources", "fonts")):
    sheet = np.array(Image.open(R(*folder, name + ".png")).convert("L")) > 127
    glyphs = {}
    for line in open(R(*folder, name + ".fnt")):
        if not line.startswith("char "):
            continue
        f = dict((k, int(v)) for k, v in re.findall(r"(\w+)=(-?\d+)", line))
        g = sheet[f["y"]:f["y"] + f["height"], f["x"]:f["x"] + f["width"]]
        s = sprite(g); s["adv"] = f["xadvance"]; s["yo"] = f["yoffset"]
        glyphs[chr(f["id"])] = s
    # the device draws these one row below the y it is given (simulator capture vs port)
    return {"h": int(sheet.shape[0]), "g": glyphs, "dy": 1}


# ------------------------------------------------------------ big digits

CELL_X0, CELL_DX, ROW_Y0, ROW_DY, ADV, FONT_H = 4, 34, 10, 80, 22, 56   # as tools/make_fonts.py
_src = np.array(Image.open(R("tools", "src", "thai_hot_digits.png")).convert("L")) > 127
_cells = [_src[ROW_Y0 + (i // 5) * ROW_DY:ROW_Y0 + (i // 5) * ROW_DY + FONT_H,
               CELL_X0 + (i % 5) * CELL_DX:CELL_X0 + (i % 5) * CELL_DX + ADV] for i in range(10)]
_rows = np.where(np.any([c.any(1) for c in _cells], axis=0))[0]
BIG = [c[_rows[0]:_rows[-1] + 1] for c in _cells]          # 38 rows each


def ink_cols(g):
    c = np.where(g.any(0))[0]
    return g[:, c[0]:c[-1] + 1]


def resample(g, w2, h2, level):
    im = Image.fromarray((g * 255).astype(np.uint8))
    filt = Image.BOX if h2 <= g.shape[0] else Image.BILINEAR
    return np.array(im.resize((w2, h2), filt)) > level


def temp18():
    """Variant 1: the temperature at 18 px, the big digits reduced as tools/make_fonts.py reduces them."""
    H = 18
    font = {"h": H, "g": {}, "dy": 1}
    for i, g in enumerate(BIG):
        ink = ink_cols(g)
        w2 = max(1, round(ink.shape[1] * H / ink.shape[0]))
        r = np.zeros((H, w2 + 2), bool); r[:, :w2] = resample(ink, w2, H, 150)
        s = sprite(r); s["adv"] = w2 + 2; s["yo"] = 0
        font["g"][str(i)] = s
    deg = np.array([[c == "#" for c in row] for row in
                    ["..###....", ".#####...", "##...##..", "##...##..", "##...##..", ".#####...", "..###...."]])
    d = np.zeros((21, 9), bool); d[:7] = deg
    d2 = resample(d, round(9 * H / 21), H, 110)
    s = sprite(d2); s["adv"] = d2.shape[1]; s["yo"] = 0; font["g"]["°"] = s
    m = np.zeros((H, 8), bool); m[8:10, 0:6] = True
    s = sprite(m); s["adv"] = 8; s["yo"] = 0; font["g"]["-"] = s
    return font


def small_icons():
    """Variant 1: the window's weather icons lit and reduced to 18 rows."""
    out = {}
    for n in ("clear_day", "clear_night", "partly_day", "partly_night", "cloudy", "rain", "snow", "thunder", "fog"):
        a = np.array(Image.open(R("resources", "drawables", "w_%s.png" % n)).convert("RGBA"))[:, :, 3] >= 128
        ink = ink_cols(a)
        w2 = round(ink.shape[1] * 18 / ink.shape[0])
        out["w18_" + n] = sprite(resample(ink, w2, 18, 110))
    return out


# ---------------------------------------------------------------- bonoos

def bonoos_runs():
    """bonoos's decoration: the packed runs of bonoos/source/BonoosDecor.mc."""
    src = open(R("bonoos", "source", "BonoosDecor.mc")).read()
    body = src[src.index("RUNS = [") + 8:src.index("] as Array")]
    return [int(v, 16) for v in re.findall(r"0x[0-9a-f]+", body)]


# ---------------------------------------------------------- system fonts

def system_fonts():
    """Glyphs of FONT_GLANCE_NUMBER and FONT_SMALL from the glyph app's capture and log."""
    png, log = os.path.join(OUT, "sysglyphs.png"), os.path.join(OUT, "sysglyphs.log")
    if not (os.path.exists(png) and os.path.exists(log)):
        return None
    a = np.array(Image.open(png).convert("L")) > 128
    fonts = {}
    heights = {}
    for line in open(log):
        m = re.match(r"(\w+) height (\d+)", line)
        if m:
            heights[m.group(1)] = int(m.group(2))
            continue
        m = re.match(r"(\w+) (.) x (\d+) y (\d+) adv (\d+)", line.rstrip("\n"))
        if not m:
            continue
        name, ch, x, y, adv = m.group(1), m.group(2), int(m.group(3)), int(m.group(4)), int(m.group(5))
        h = heights[name]
        g = a[y:y + h, x:x + adv + 2]           # ink may sit right of the origin; advance stays adv
        s = sprite(g); s["adv"] = adv; s["yo"] = 0
        fonts.setdefault(name, {"h": h, "g": {}})["g"][ch] = s
    return fonts


def main():
    os.makedirs(OUT, exist_ok=True)
    icons = {}
    for folder in (("resources", "drawables"), ("resources", "round"), ("bonoos", "resources", "drawables")):
        for f in sorted(os.listdir(R(*folder))):
            if f.endswith(".png") and f not in ("launcher.png", "hatch.png"):
                icons[f[:-4]] = png_sprite(R(*folder, f))
    icons.update(small_icons())
    fonts = {n: fnt_font(n) for n in ("hours", "minutes", "hr")}
    for n in ("bon_hours", "bon_minutes", "bon_minutes_cut", "bon_small"):
        fonts[n] = fnt_font(n, ("bonoos", "resources", "fonts"))
    fonts["temp18"] = temp18()
    sysf = system_fonts()
    if sysf:
        fonts.update(sysf)
    out = {"icons": icons, "fonts": fonts, "bonoosRuns": bonoos_runs()}
    with open(os.path.join(OUT, "assets.json"), "w") as fh:
        json.dump(out, fh, separators=(",", ":"))
    print("assets: %d icons, fonts %s, bonoos decor %d runs, system fonts %s" % (
        len(icons), sorted(fonts), len(out["bonoosRuns"]), "yes" if sysf else "MISSING"))


if __name__ == "__main__":
    main()
