"""Builds the custom fonts from a simulator capture of the system
FONT_NUMBER_THAI_HOT digits (tools/src/thai_hot_digits.png, 5 digits per row):

  hours   - the digits as they are (the watch clips the system glyphs' last column)
  minutes - 1 px contour + half-tone fill
  hr      - the same face reduced to 14 px for the heart rate number

Every glyph's advance equals its bitmap width so nothing can be clipped.
"""
import os
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "resources", "fonts")
CELL_X0, CELL_DX, ROW_Y0, ROW_DY = 4, 34, 10, 80   # where the capture app drew each digit
ADV, FONT_H = 22, 56                               # advance / height reported by the device

src = Image.open(os.path.join(HERE, "src", "thai_hot_digits.png")).convert("L")
cells = []
for i in range(10):
    x0 = CELL_X0 + (i % 5) * CELL_DX
    y0 = ROW_Y0 + (i // 5) * ROW_DY
    cells.append([[src.getpixel((x0 + x, y0 + y)) > 127 for x in range(ADV)] for y in range(FONT_H)])
rows = [y for y in range(FONT_H) if any(any(g[y]) for g in cells)]
TOP, H = rows[0], rows[-1] - rows[0] + 1
glyphs = [[g[TOP + y] for y in range(H)] for g in cells]      # H x ADV booleans


def write_font(name, bitmaps, chars):
    """bitmaps: list of 2D bool arrays (same height); chars: matching characters."""
    h = len(bitmaps[0])
    w = sum(len(b[0]) for b in bitmaps)
    sheet = Image.new("L", (w, h), 0)
    lines = []
    x = 0
    for b, ch in zip(bitmaps, chars):
        bw = len(b[0])
        for yy in range(h):
            for xx in range(bw):
                if b[yy][xx]:
                    sheet.putpixel((x + xx, yy), 255)
        lines.append('char id=%d x=%d y=0 width=%d height=%d xoffset=0 yoffset=0 xadvance=%d page=0 chnl=15\n'
                     % (ord(ch), x, bw, h, bw))
        x += bw
    sheet.save(os.path.join(OUT, name + ".png"))
    with open(os.path.join(OUT, name + ".fnt"), "w") as f:
        f.write('info face="%s" size=%d bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=0,0\n' % (name, h))
        f.write('common lineHeight=%d base=%d scaleW=%d scaleH=%d pages=1 packed=0\n' % (h, h, w, h))
        f.write('page id=0 file="%s.png"\n' % name)
        f.write('chars count=%d\n' % len(chars))
        f.writelines(lines)
    return sheet


def at(g, x, y):
    return 0 <= y < len(g) and 0 <= x < len(g[0]) and g[y][x]


def outlined(g):
    out = []
    for y in range(len(g)):
        row = []
        for x in range(len(g[0])):
            if not g[y][x]:
                row.append(False)
            else:
                edge = not all(at(g, x + dx, y + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1))
                row.append(edge or (x - y) % 3 == 0)      # light diagonal half-tone
        out.append(row)
    return out


def reduced(g, h2, level=150, gap=2):
    """Area-average the glyph down to h2 rows, keep pixels that are mostly lit."""
    h, w = len(g), len(g[0])
    xs = [x for x in range(w) if any(g[y][x] for y in range(h))]
    im = Image.new("L", (xs[-1] - xs[0] + 1, h), 0)
    for y in range(h):
        for x in range(xs[0], xs[-1] + 1):
            if g[y][x]:
                im.putpixel((x - xs[0], y), 255)
    w2 = max(1, round(im.width * h2 / h))
    small = im.resize((w2, h2), Image.BOX)
    res = [[small.getpixel((x, y)) > level for x in range(w2)] + [False] * gap for y in range(h2)]
    return res


write_font("hours", glyphs, "0123456789")
write_font("minutes", [outlined(g) for g in glyphs], "0123456789")

print("glyph", ADV, "x", H)

HR_H = 14
hr = [reduced(g, HR_H, level=120, gap=2) for g in glyphs]
dash = [[False] * 7 for _ in range(HR_H)]
for y in (6, 7):
    for x in range(0, 5):
        dash[y][x] = True
sheet = write_font("hr", hr + [dash], "0123456789-")
print("hr sheet", sheet.size)

# ---------------------------------------------------------------- bonoos
# The second face (bonoos/, programs/2026-11-bonoos). Its time digits are the same typeface
# as ours, larger: the picture of the stock Instinct 3 face has "0", "3" and "8", and our
# glyphs stretched to its 24 x 52 cell match them to a pixel at the edges. Every digit but "1"
# fills the cell's width, as those three do; "1" keeps our proportions. The threshold sets the
# stroke weight: 140 fits the picture's three digits best (tools/trace/bonoos_decor.py has the
# picture; the fit was made against it once).
BON_OUT = os.path.join(HERE, "..", "bonoos", "resources", "fonts")
BON_W, BON_H, BON_LEVEL = 24, 52, 140
BON_CELLS_X = {"m1": 69, "m2": 99}     # the minutes' cells; hours at 5 and 35 are solid
BON_DIGIT_Y = 71
# The minutes' last digit is cut along a line parallel to the face's right diagonal,
# 5.17 px left of it: a pixel shows if x < 162.15 - 0.387 * y (screen coordinates, measured
# by tools/trace/bonoos_decor.py against the picture's cut "8").
BON_CUT_C, BON_CUT_B = 162.15, -0.387


def bon_digit(g, i):
    xs = [x for x in range(len(g[0])) if any(r[x] for r in g)]
    ink = Image.new("L", (xs[-1] - xs[0] + 1, len(g)), 0)
    for y in range(len(g)):
        for x in range(xs[0], xs[-1] + 1):
            if g[y][x]:
                ink.putpixel((x - xs[0], y), 255)
    w2 = BON_W if i != 1 else round(ink.width * BON_W / 18)     # 18: the usual ink width
    x0 = (BON_W - w2) // 2
    big = ink.resize((w2, BON_H), Image.BILINEAR)
    return [[x0 <= x < x0 + w2 and big.getpixel((x - x0, y)) > BON_LEVEL for x in range(BON_W)]
            for y in range(BON_H)]


def bon_hatched(g):
    """1 px contour, the inside a 1 x 1 checker lit where the screen's x + y is odd.
    Both minute cells start at an odd column and the odd row 71, so the glyph's own
    i + j odd is the screen's x + y odd."""
    return [[g[y][x] and (not all(at(g, x + dx, y + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1))
                          or (x + y) % 2 == 1) for x in range(BON_W)] for y in range(BON_H)]


def bon_cut(g, cell_x):
    return [[g[y][x] and cell_x + x < BON_CUT_C + BON_CUT_B * (BON_DIGIT_Y + y) for x in range(BON_W)]
            for y in range(BON_H)]


OUT_MAIN = OUT
OUT = BON_OUT
os.makedirs(OUT, exist_ok=True)
bon = [bon_digit(g, i) for i, g in enumerate(glyphs)]
write_font("bon_hours", bon, "0123456789")
write_font("bon_minutes", [bon_hatched(g) for g in bon], "0123456789")
write_font("bon_minutes_cut", [bon_cut(bon_hatched(g), BON_CELLS_X["m2"]) for g in bon], "0123456789")
# The small numbers (temperature, heart rate, battery days): our 14 px digits one row down in
# a 15 px font, so that the "d" of the stock face (traced from the picture) rises a row above
# them, as it does there.
D_GLYPH = [
    ".....###", ".....###", ".....###", ".....###", "..######", ".#######", "########", "###..###",
    "###..###", "###..###", "###..###", "###..###", "########", ".#######", "..######",
]
small = [[[False] * len(g[0])] + g for g in hr + [dash]]
small.append([[c == "#" for c in r] for r in D_GLYPH])
write_font("bon_small", small, "0123456789-d")
OUT = OUT_MAIN
print("bonoos fonts", BON_W, "x", BON_H)
