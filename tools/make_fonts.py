"""Builds the custom fonts from a simulator capture of the system
FONT_NUMBER_THAI_HOT digits (tools/src/thai_hot_digits.png, 5 digits per row):

  hours   - the digits as they are (the watch clips the system glyphs' last column)
  minutes - 1 px contour + half-tone fill
  temp    - the same face reduced to 21 px for the temperature, plus "°" and "-"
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


def art(rows_, h):
    pad = h - len(rows_)
    return [[c == "#" for c in r] for r in rows_] + [[False] * len(rows_[0])] * pad


write_font("hours", glyphs, "0123456789")
write_font("minutes", [outlined(g) for g in glyphs], "0123456789")

TEMP_H = 21     # 10 % smaller than the stock 23 px: the room goes to the weather icon
temp = [reduced(g, TEMP_H) for g in glyphs]
degree = art([
    "..###....",
    ".#####...",
    "##...##..",
    "##...##..",
    "##...##..",
    ".#####...",
    "..###....",
], TEMP_H)
minus = [[False] * 9 for _ in range(TEMP_H)]
for y in (9, 10, 11):
    for x in range(0, 7):
        minus[y][x] = True
sheet = write_font("temp", temp + [degree, minus], "0123456789°-")
print("glyph", ADV, "x", H, "temp sheet", sheet.size)

HR_H = 14
hr = [reduced(g, HR_H, level=120, gap=2) for g in glyphs]
dash = [[False] * 7 for _ in range(HR_H)]
for y in (6, 7):
    for x in range(0, 5):
        dash[y][x] = True
sheet = write_font("hr", hr + [dash], "0123456789-")
print("hr sheet", sheet.size)
