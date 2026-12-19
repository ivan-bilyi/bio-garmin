"""Generates the 1-bit icons into resources/drawables.

Steps, heart, sunrise and the cloud/moon were traced pixel for pixel from a
photo of the stock face; the other weather states are drawn in the same style
(solid shapes, at least 1 px between elements), enlarged to a 30 x 22 box.
The alert element (radar, symbols, red badges) is Ivan's own artwork, converted
from tools/src/alert.
"""
import math, os, sys
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "resources", "drawables")
W = (255, 255, 255, 255)   # main screen: white on black
K = (0, 0, 0, 255)         # subscreen: black on white
T = (0, 0, 0, 0)


def save(name, grid, col):
    im = Image.new("RGBA", (len(grid[0]), len(grid)), T)
    for y, row in enumerate(grid):
        for x, on in enumerate(row):
            if on:
                im.putpixel((x, y), col)
    im.save(os.path.join(OUT, name + ".png"))


def blank(w, h):
    return [[False] * w for _ in range(h)]


def spans(w, rows):
    """rows: list of lists of (first, last) column spans."""
    g = blank(w, len(rows))
    for y, row in enumerate(rows):
        for a, b in row:
            for x in range(a, b + 1):
                g[y][x] = True
    return g


def art(rows):
    return [[c == "#" for c in r] for r in rows]


def put(g, shape, ox, oy):
    for y, row in enumerate(shape):
        for x, on in enumerate(row):
            if on and 0 <= oy + y < len(g) and 0 <= ox + x < len(g[0]):
                g[oy + y][ox + x] = True
    return g


# ---- main screen ----
save("steps", spans(20, [
    [(7, 7)],
    [(6, 9), (15, 17)],
    [(5, 10), (13, 18)],
    [(4, 10), (13, 18)],
    [(4, 10), (12, 18)],
    [(3, 9), (12, 17)],
    [(4, 8), (12, 16)],
    [(4, 7), (12, 15)],
    [(5, 6), (14, 14)],
    [(1, 3), (9, 11)],
    [(0, 4), (8, 12)],
    [(0, 4), (9, 12)],
    [(0, 3), (9, 11)],
]), W)

save("heart", spans(15, [
    [(1, 6), (8, 13)],
    [(0, 14)], [(0, 14)], [(0, 14)], [(0, 14)],
    [(1, 13)], [(1, 13)],
    [(2, 12)], [(3, 11)], [(4, 10)], [(5, 9)], [(6, 8)],
]), W)

SUN_UP = [
    ".......##.......",
    "......####......",
    "......####......",
    ".....##..##.....",
    "................",
    ".......##.......",
    ".......##.......",
    "..##...##...##..",
    "...##########...",
    "....##....##....",
    "...##......##...",
    "...##......##...",
    "################",
]
save("sunrise", art(SUN_UP), W)
save("sunset", art([SUN_UP[3], SUN_UP[2], SUN_UP[1], SUN_UP[0]] + SUN_UP[4:]), W)

# 4-row night pattern for the day bar
save("hatch", [[(x + y) % 2 == 0 for x in range(100)] for y in range(4)], W)

# ---- weather, 30 x 22 on a 46 x 22 canvas, black on the white subscreen ----
# Drawn from discs and bars, in the manner of the stock face's small cloud and moon:
# solid shapes, a 1 px clear rim where one shape passes in front of another.
WX_W, WX_H = 30, 22


def wblank(): return np.zeros((WX_H, WX_W), bool)

def disc(cx, cy, r):
    y, x = np.mgrid[0:WX_H, 0:WX_W]
    return (x - cx) ** 2 + (y - cy) ** 2 <= r * r

def wrect(x0, y0, x1, y1):
    a = wblank(); a[max(0, y0):y1 + 1, max(0, x0):x1 + 1] = True; return a

def cloud(x, y, w, h):
    """Flat-bottomed cloud in the box (x, y, w, h): small left bump, tall middle, medium right."""
    bot = y + h - 1
    rl, rm, rr = h * 0.30, h * 0.46, h * 0.36
    cl, cm, cr = x + rl, x + w * 0.47, x + w - 1 - rr
    a = disc(cl, bot - rl, rl) | disc(cm, y + rm, rm) | disc(cr, bot - rr, rr)
    a |= wrect(int(round(cl)), int(round(bot - 2 * rl + 1)), int(round(cr)), bot)
    return a

def grow(a):
    b = a.copy()
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            b |= np.roll(np.roll(a, dy, 0), dx, 1)
    return b

def over(back, front):
    """front drawn over back with a 1 px clear rim around it."""
    return (back & ~grow(front)) | front

def sun(cx, cy, r, ray, gap=2):
    a = disc(cx, cy, r)
    for k in range(8):
        ang = k * math.pi / 4
        for t in np.arange(r + gap, r + gap + ray + 0.01, 0.5):
            px, py = cx + t * math.cos(ang), cy + t * math.sin(ang)
            for ox in (0, 1):
                for oy in (0, 1):
                    xx, yy = int(math.floor(px - 0.5 + ox)), int(math.floor(py - 0.5 + oy))
                    if 0 <= xx < WX_W and 0 <= yy < WX_H: a[yy, xx] = True
    return a

def moon(cx, cy, r, cut=0.55):
    return disc(cx, cy, r) & ~disc(cx + r * cut, cy - r * cut * 0.6, r * 0.95)

def drops(xs, y0, n=5):
    a = wblank()
    for x in xs:
        for k in range(n):
            xx = x - k // 2
            a[y0 + k, xx:xx + 2] = True
    return a

def flake(cx, cy):
    a = wblank()
    for d in range(-3, 4):
        a[cy, cx + d] = True; a[cy + d, cx] = True
    for d in (-2, -1, 1, 2):
        a[cy + d, cx + d] = True; a[cy + d, cx - d] = True
    return a

def bolt(x, y):
    rows = [".....#####", "....#####.", "...#####..", "..#####...", ".#########", "....#####.", "...####...",
            "..####....", ".###......", "###......."]
    a = wblank()
    for j, r in enumerate(rows):
        for i, c in enumerate(r):
            if c == "#" and 0 <= y + j < WX_H: a[y + j, x + i] = True
    return a

def icons():
    d = {}
    d["w_clear_day"] = sun(14.5, 10.5, 6.2, 3)
    d["w_clear_night"] = moon(13.5, 10.5, 10.5)
    c = cloud(0, 9, 23, 13)
    d["w_partly_day"] = over(sun(21.5, 7.5, 4.6, 2), c)
    d["w_partly_night"] = over(moon(21.5, 6.5, 6.5, 0.5), cloud(0, 10, 22, 12))
    d["w_cloudy"] = over(cloud(10, 0, 20, 12), cloud(0, 7, 25, 15))
    top = cloud(2, 0, 26, 14)
    d["w_rain"] = top | drops((8, 14, 20, 26), 16)
    d["w_snow"] = top | flake(6, 18) | flake(15, 18) | flake(24, 18)
    b = bolt(9, 10)
    d["w_thunder"] = (top & ~grow(b)) | b
    f = cloud(5, 0, 20, 10)
    for y, (a_, b_) in zip((12, 16, 20), ((0, 24), (5, 29), (1, 21))):
        f[y:y + 2, a_:b_ + 1] = True
    d["w_fog"] = f
    return d

# Each icon is then shifted sideways until its ink is balanced on the round window's
# centre line: as many lit pixels left of it as right of it (as near as whole pixels
# allow). The canvas is WX_PAD wider on each side to leave room for the shift.
WX_PAD = 8


def balanced(g):
    best = None
    for shift in range(-WX_PAD, WX_PAD + 1):
        out = np.zeros((WX_H, WX_W + 2 * WX_PAD), bool)
        out[:, WX_PAD + shift:WX_PAD + shift + WX_W] = g
        mid = out.shape[1] // 2
        left, right = int(out[:, :mid].sum()), int(out[:, mid:].sum())
        if best is None or abs(left - right) < best[0]:
            best = (abs(left - right), shift, left, right, out)
    return best[1:]


for wx_name, wx_grid in icons().items():
    wx_shift, wx_left, wx_right, wx_out = balanced(wx_grid)
    print("%-15s shift %+d  left %3d  right %3d" % (wx_name, wx_shift, wx_left, wx_right))
    save(wx_name, [[bool(v) for v in row] for row in wx_out], K)
    # the same icon lit on the main screen (top block), cut to its ink: the face centres
    # icon and temperature together, so it needs the true ink width
    cols = np.where(wx_out.any(0))[0]
    save(wx_name.replace("w_", "wl_"), [[bool(v) for v in row] for row in wx_out[:, cols[0]:cols[-1] + 1]], W)

# ---- air-raid alert element (top-left of the main screen, 75 x 25) ----
# Ivan's artwork, black ink on white, in tools/src/alert (see README-uk.md there):
#   radar-<level>.png   25 x 25, drawn at x = 2
#   symbols/<name>.png  38 x 25, drawn at x = 33 (no alert, yellow level)
#   red/<name>.png      full 75 x 25 red frame; its badge with the symbol cut out
#                       is columns 30..70, drawn at x = 30
# On the watch the ink is lit and the paper is transparent.
SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "src", "alert")
# The order is the symbol index used by BioFaceView.alertSymbolId().
ALERT_SYMBOLS = ["offline", "clear", "partial", "air", "drone", "ballistic", "cruise",
                 "missile", "mig", "strategic", "tactical", "bomb", "aa", "shelling",
                 "street", "chemical", "nuclear"]
ALERT_FIRST_BADGE = 3   # offline, clear and partial have no level, so no red variant


def ink(path, x0=0, x1=None):
    im = Image.open(path).convert("L")
    x1 = im.width if x1 is None else x1
    return [[im.getpixel((x, y)) < 128 for x in range(x0, x1)] for y in range(im.height)]


for f in os.listdir(OUT):
    if f.startswith("a_"):
        os.remove(os.path.join(OUT, f))
xml = ["<!-- Generated by tools/make_icons.py. Do not edit. -->", "<drawables>"]
for lvl in ("neutral", "yellow", "red"):
    save("a_radar_" + lvl, ink(os.path.join(SRC, "radar-%s.png" % lvl)), W)
    xml.append('    <bitmap id="ARadar%s" filename="a_radar_%s.png"/>' % (lvl.capitalize(), lvl))
for i, name in enumerate(ALERT_SYMBOLS):
    save("a_s_" + name, ink(os.path.join(SRC, "symbols", name + ".png")), W)
    xml.append('    <bitmap id="AS%s" filename="a_s_%s.png"/>' % (name.capitalize(), name))
    if i >= ALERT_FIRST_BADGE:
        save("a_b_" + name, ink(os.path.join(SRC, "red", name + ".png"), 30, 71), W)
        xml.append('    <bitmap id="AB%s" filename="a_b_%s.png"/>' % (name.capitalize(), name))
# ---- round alert icons (the whole round window, 62 x 62) ----
# Shared by both faces: resources/round is in Tactical HR's resources and in bonoos's
# resource path (bonoos/monkey.jungle).
# Ivan's set in tools/src/alert-round (README-uk.txt there), in the inverse polarity:
# black ink on a white disc, like the weather disc. Outside the window's circle the
# icon is transparent. Each picture is a symbol at a level: r_<symbol>_<n|y|r>.
SRC_ROUND = os.path.join(os.path.dirname(os.path.abspath(__file__)), "src", "alert-round", "inverse")
ROUND_D = 62
ry, rx = np.mgrid[0:ROUND_D, 0:ROUND_D]
ROUND_IN = (rx + 0.5 - ROUND_D / 2) ** 2 + (ry + 0.5 - ROUND_D / 2) ** 2 <= (ROUND_D / 2) ** 2
OUT_ROUND = os.path.join(OUT, "..", "round")
os.makedirs(OUT_ROUND, exist_ok=True)
for d_ in (OUT, OUT_ROUND):
    for f in os.listdir(d_):
        if f.startswith("r_"):
            os.remove(os.path.join(d_, f))
xml.append("</drawables>")
with open(os.path.join(OUT, "alert.xml"), "w") as fh:
    fh.write("\n".join(xml) + "\n")
xml = ["<!-- Generated by tools/make_icons.py. Do not edit. -->", "<drawables>"]
round_set = [(n, "neutral") for n in ("offline", "clear", "partial", "aa")]
round_set += [(n, lvl) for n in ALERT_SYMBOLS[ALERT_FIRST_BADGE:] for lvl in ("yellow", "red")]
for name, lvl in round_set:
    src = Image.open(os.path.join(SRC_ROUND, "%s-%s.png" % (name, lvl))).convert("L")
    assert src.size == (ROUND_D, ROUND_D), (name, lvl, src.size)
    ink_ = np.array(src) < 128
    assert not (ink_ & ~ROUND_IN).any(), (name, lvl, "ink outside the window")
    im = Image.new("RGBA", (ROUND_D, ROUND_D), T)
    for y in range(ROUND_D):
        for x in range(ROUND_D):
            if ROUND_IN[y, x]:
                im.putpixel((x, y), K if ink_[y, x] else W)
    short = lvl[0]
    im.save(os.path.join(OUT_ROUND, "r_%s_%s.png" % (name, short)))
    xml.append('    <bitmap id="R%s%s" filename="r_%s_%s.png"/>' % (name.capitalize(), short.upper(), name, short))
xml.append("</drawables>")
with open(os.path.join(OUT_ROUND, "round.xml"), "w") as fh:
    fh.write("\n".join(xml) + "\n")

# launcher icon
im = Image.new("RGBA", (62, 62), (0, 0, 0, 255))
big = Image.open(os.path.join(OUT, "heart.png")).resize((45, 36), Image.NEAREST)
im.alpha_composite(big, (8, 13))
im.save(os.path.join(OUT, "launcher.png"))

# ---- bonoos (the second face, bonoos/) ----
BON_OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "bonoos", "resources", "drawables")
os.makedirs(BON_OUT, exist_ok=True)
bon_xml = ["<!-- Generated by tools/make_icons.py. Do not edit. -->", "<drawables>"]
# Weather, lit, 13 rows like the stock face's cloud in its top-left block: our main-screen
# icons (wl_*) area-averaged down. Temporary: hand-drawn ones replace them file for file.
for n in ("clear_day", "clear_night", "partly_day", "partly_night", "cloudy", "rain", "snow", "thunder", "fog"):
    g = (np.array(Image.open(os.path.join(OUT, "wl_%s.png" % n)).convert("RGBA"))[:, :, 3] >= 128)
    im = Image.fromarray((g * 255).astype(np.uint8))
    w2 = round(g.shape[1] * 13 / g.shape[0])
    small = np.array(im.resize((w2, 13), Image.BOX)) > 90
    cols = np.where(small.any(0))[0]
    save_to = os.path.join(BON_OUT, "ws_%s" % n)
    im2 = Image.new("RGBA", (int(cols[-1] - cols[0] + 1), 13), T)
    for y in range(13):
        for x in range(im2.width):
            if small[y, cols[0] + x]:
                im2.putpixel((x, y), W)
    im2.save(save_to + ".png")
    rid = "WS" + "".join(p_.capitalize() for p_ in n.split("_"))
    bon_xml.append('    <bitmap id="%s" filename="ws_%s.png"/>' % (rid, n))
# heart, traced from the picture of the stock face (20 x 16)
bon_heart = spans(20, [
    [(3, 5), (14, 16)], [(1, 7), (12, 18)], [(0, 8), (11, 19)],
    [(0, 19)], [(0, 19)], [(0, 19)], [(0, 19)],
    [(1, 18)], [(2, 17)], [(3, 16)], [(4, 15)], [(5, 14)], [(6, 13)], [(7, 12)], [(8, 11)], [(9, 10)],
])
im = Image.new("RGBA", (20, 16), T)
for y, row in enumerate(bon_heart):
    for x, on in enumerate(row):
        if on:
            im.putpixel((x, y), W)
im.save(os.path.join(BON_OUT, "bon_heart.png"))
bon_xml.append('    <bitmap id="BonHeart" filename="bon_heart.png"/>')
# launcher: the face's white disc and its diagonals, in miniature
lim = Image.new("RGBA", (62, 62), (0, 0, 0, 255))
for y in range(62):
    for x in range(62):
        if (x + 0.5 - 44) ** 2 + (y + 0.5 - 16) ** 2 <= 15 ** 2:
            lim.putpixel((x, y), W)
for y in range(62):
    for x0, y0, y1 in ((27, 0, 22), (50, 30, 50)):
        if y0 <= y <= y1:
            lim.putpixel((int(round(x0 - (y - y0) * 0.4)), y), W)
for x in range(4, 27 - 9 + 1):
    lim.putpixel((x, 22), W)
for x in range(4, 42):
    for y in (50, 51, 52):
        lim.putpixel((x, y), W)
lim.save(os.path.join(BON_OUT, "launcher.png"))
bon_xml.append('    <bitmap id="LauncherIcon" filename="launcher.png"/>')
bon_xml.append("</drawables>")
with open(os.path.join(BON_OUT, "drawables.xml"), "w") as fh:
    fh.write("\n".join(bon_xml) + "\n")

if len(sys.argv) > 1:   # contact sheet for eyeballing
    names = sorted(f for f in os.listdir(OUT) if f.endswith(".png") and f not in ("launcher.png", "hatch.png"))
    sheet = Image.new("RGBA", (len(names) * 80, 28), (120, 120, 200, 255))
    for i, n in enumerate(names):
        sheet.alpha_composite(Image.open(os.path.join(OUT, n)).convert("RGBA"), (i * 80 + 2, 2))
    sheet.resize((sheet.width * 6, sheet.height * 6), Image.NEAREST).save(sys.argv[1])
    print(names)
