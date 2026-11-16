#!/usr/bin/env python3
"""Sprites for the faces panel (an artifact page that draws every face live in the browser).

    python3 tools/panel/assets.py      -> local/panel/assets.json

Sources, all already in the repo or in git-ignored local folders:
  resources/fonts/*.fnt + .png      our fonts (hours, minutes, temp, hr)
  resources/drawables/*.png         icons, the alert element, the round alert set
  tools/src/thai_hot_digits.png     the big digits, for the 18 px temperature of Variant 1
                                    and the digits missing from bonoos
  local/panel/sysglyphs.png + .log  the system fonts FONT_GLANCE_NUMBER and FONT_SMALL, captured
                                    from the simulator (tools/panel/glyphs, see README.md)
  incoming/bonoos/best.png          bonoos, recovered by tools/trace/rescaled_render.py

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


def fnt_font(name):
    sheet = np.array(Image.open(R("resources", "fonts", name + ".png")).convert("L")) > 127
    glyphs = {}
    for line in open(R("resources", "fonts", name + ".fnt")):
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
    """Variant 1: the temperature at 18 px, made like the 21 px one (tools/make_fonts.py)."""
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

def bonoos():
    """The recovered stock Instinct 3 face with its changing parts cut out, and its big digits."""
    path = R("incoming", "bonoos", "best.png")
    if not os.path.exists(path):
        return None
    a = np.array(Image.open(path)) > 0
    base = a.copy()
    DIG_Y, DIG_H, DIG_W = 71, 52, 24
    cells = {"h0": 5, "h1": 35, "m0": 69, "m1": 99}
    # digits found in the picture: hours "08" solid, minutes "38" outlined
    zero = a[DIG_Y:DIG_Y + DIG_H, 5:5 + DIG_W].copy()
    zero[:, :12] = zero[:, 12:][:, ::-1][:, :12] | zero[:, :12]      # columns 0..6 are cut off: mirror
    zero[:, :2] = zero[:, -2:][:, ::-1]
    eight = a[DIG_Y:DIG_Y + DIG_H, 35:35 + DIG_W].copy()
    three_o = a[DIG_Y:DIG_Y + DIG_H, 69:69 + DIG_W].copy()
    # outlined -> solid: dark pixels in tiny 4-connected groups are the checker, big ones are holes
    dark = ~three_o; three = three_o.copy()
    seen = np.zeros_like(dark)
    for y in range(DIG_H):
        for x in range(DIG_W):
            if dark[y, x] and not seen[y, x]:
                st = [(y, x)]; seen[y, x] = True; comp = []
                while st:
                    cy, cx = st.pop(); comp.append((cy, cx))
                    for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                        if 0 <= ny < DIG_H and 0 <= nx < DIG_W and dark[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True; st.append((ny, nx))
                touches = any(cy in (0, DIG_H - 1) or cx in (0, DIG_W - 1) for cy, cx in comp)
                if len(comp) <= 3 and not touches:
                    for cy, cx in comp:
                        three[cy, cx] = True
    # the others from our big digits, scaled to the cell, at the threshold that best matches "8"
    ours8 = ink_cols(BIG[8])
    best = None
    for level in range(60, 200, 5):
        g = resample(ours8, DIG_W, DIG_H, level)
        err = int((g != eight).sum())
        if best is None or err < best[0]:
            best = (err, level)
    level = best[1]
    solid = {}
    for i in range(10):
        ink = ink_cols(BIG[i])
        w2 = min(DIG_W, max(1, round(ink.shape[1] * DIG_W / ours8.shape[1])))
        g = np.zeros((DIG_H, DIG_W), bool)
        x0 = (DIG_W - w2) // 2
        g[:, x0:x0 + w2] = resample(ink, w2, DIG_H, level)
        solid[i] = (g, False)
    solid[0] = (zero, True); solid[8] = (eight, True); solid[3] = (three, True)
    # cut the digits and the date out of the base; the disc's content too (white disc stays)
    for x in cells.values():
        base[DIG_Y:DIG_Y + DIG_H, x:x + DIG_W] = False
    base[33:47, 21:74] = False                                    # "TUE 14"
    yy, xx = np.mgrid[0:176, 0:176]
    base[(xx + 0.5 - 144.45) ** 2 + (yy + 0.5 - 30.68) ** 2 <= (38.4 - 0.8) ** 2] = True
    # the battery element moves to the bottom row in place of sunrise/sunset ("7:18 * 4:51")
    batt = bonoos_battery()
    if batt is not None:
        r0, r1 = 151, 164
        cols = np.where(base[r0:r1 + 1, 20:160].any(0))[0] + 20
        sx0, sx1 = cols.min(), cols.max()
        base[r0 - 1:r1 + 2, sx0 - 1:sx1 + 2] = False
        bx = int(round((sx0 + sx1) / 2 - (batt.shape[1] - 1) / 2))
        by = r1 - (batt.shape[0] - 1)                 # same baseline as the text it replaces
        base[by:by + batt.shape[0], bx:bx + batt.shape[1]] |= batt
    return {
        "base": sprite(base, np.ones_like(base)),
        "digits": {str(i): sprite(g) for i, (g, _) in solid.items()},
        "fromPicture": [str(i) for i, (_, real) in solid.items() if real],
        "cells": cells, "digitY": DIG_Y, "dateBox": [21, 33, 73, 46], "level": level,
    }


def bonoos_battery():
    """"battery + 15d" from the dark tile "8:38 / 51" of the same picture, resampled at the
    face's pitch with its own phase (programs/2026-11-bonoos/BRIEF.md)."""
    src = R("incoming", "Every-Instinct-3-Solar-Face-scaled.jpg.webp")
    if not os.path.exists(src):
        return None
    a = np.array(Image.open(src).convert("L")).astype(float)
    S, x0, y0, x1, y1, fx, fy, k = 0.916, 92, 240, 154, 266, 0.60, 0.0, 6
    nx, ny = int((x1 - x0) / S), int((y1 - y0) / S)
    sub = (np.arange(k) + 0.5) / k
    X = x0 + fx * S + (np.arange(nx)[:, None] + sub[None, :]).ravel() * S - 0.5
    Y = y0 + fy * S + (np.arange(ny)[:, None] + sub[None, :]).ravel() * S - 0.5
    Xg, Yg = np.meshgrid(X, Y)
    xi = np.floor(Xg).astype(int); yi = np.floor(Yg).astype(int); ax = Xg - xi; ay = Yg - yi
    g = (a[yi, xi] * (1 - ax) * (1 - ay) + a[yi, xi + 1] * ax * (1 - ay) + a[yi + 1, xi] * (1 - ax) * ay
         + a[yi + 1, xi + 1] * ax * ay).reshape(ny, k, nx, k).mean(axis=(1, 3))
    b = g >= 128
    r = np.where(b.any(1))[0]; c = np.where(b.any(0))[0]
    return b[r[0]:r[-1] + 1, c[0]:c[-1] + 1]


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
    for f in sorted(os.listdir(R("resources", "drawables"))):
        if f.endswith(".png") and f not in ("launcher.png", "hatch.png"):
            icons[f[:-4]] = png_sprite(R("resources", "drawables", f))
    icons.update(small_icons())
    fonts = {n: fnt_font(n) for n in ("hours", "minutes", "temp", "hr")}
    fonts["temp18"] = temp18()
    sysf = system_fonts()
    if sysf:
        fonts.update(sysf)
    out = {"icons": icons, "fonts": fonts, "bonoos": bonoos()}
    with open(os.path.join(OUT, "assets.json"), "w") as fh:
        json.dump(out, fh, separators=(",", ":"))
    print("assets: %d icons, fonts %s, bonoos %s, system fonts %s" % (
        len(icons), sorted(fonts), "yes" if out["bonoos"] else "missing", "yes" if sysf else "MISSING"))
    if out["bonoos"]:
        print("bonoos: digits from the picture", out["bonoos"]["fromPicture"], "threshold", out["bonoos"]["level"])


if __name__ == "__main__":
    main()
