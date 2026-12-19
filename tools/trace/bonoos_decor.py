#!/usr/bin/env python3
"""bonoos without its content: the decoration alone, 1:1, and the window the time digits show in.

    python3 tools/trace/bonoos_decor.py      -> incoming/bonoos/decor/

Input: incoming/bonoos/best.png, the stock Instinct 3 face recovered by rescaled_render.py
(programs/2026-11-bonoos/BRIEF.md). Its outputs stay in incoming/ (third-party design, D1).

Content removed: weather, date, the disc's content (battery), the time, heart rate, sunrise/sunset.
Kept: the frames, the dotted bands, the bars, the white disc.

  decor-raw.png        the recovery with the content erased, nothing else changed
  decor.png            the same, corrected where the recovery is known to be wrong (below)
  digits-window.png    white where the time digits are visible, black where they are cut off
  decor-x6.png         decor.png at 6x with a pixel grid and coordinates
  layout-x6.png        decor.png at 6x with the content boxes, the digit cells, the digit window
                       and what the Instinct 2X hides
  corrections-x6.png   decor.png against decor-raw.png: green added, red removed

and bonoos/source/BonoosDecor.mc, decor.png as runs of lit pixels for the face (committed: it is
the face's source; numbers measured off the picture, as Tactical HR's coordinates are).

Corrections, each from a measurement printed by this script:
  - the two diagonals: rows the recovery lost get the pixel of the fitted line;
  - the dotted bands under the weather and on the right: two dotted rows like the band under the
    date, at the rows where the source's ink is centred (the recovery kept one row and part of another);
  - the white disc: the circle that fits its edge;
  - the lines and bars reach the left edge (the source picture cuts off screen columns 0..6).

The digit window: the minutes' last digit is cut along a line parallel to the right diagonal.
Found by comparing it with the hours' "8" (the same glyph, uncut): the line that explains the cut
rows is fitted here.
"""
import os
import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SRC = os.path.join(ROOT, "incoming", "bonoos", "best.png")
OUT = os.path.join(ROOT, "incoming", "bonoos", "decor")
N = 176
yy, xx = np.mgrid[0:N, 0:N]

# the white disc: centre and radius in pixel-edge coordinates (BRIEF.md)
DISC_C, DISC_R = (144.4, 30.5), 38.4
DISC_D = np.hypot(xx + 0.5 - DISC_C[0], yy + 0.5 - DISC_C[1])
# Instinct 2X round window as the face draws it: subscreen (113, 0, 62x62) moved 1 px right and down
WIN2X_C, WIN2X_R = (145.0, 32.0), 31.0

# where the content sits on the stock face (inclusive boxes x0, y0, x1, y1)
CONTENT = {
    "weather": (42, 6, 85, 19),
    "date": (21, 33, 72, 46),
    "heart": (140, 93, 159, 108),
    "hr": (144, 124, 155, 125),
    "sun": (40, 151, 134, 164),
}
DIGIT_Y0, DIGIT_Y1, DIGIT_W = 71, 122, 24
CELLS = {"h1": 5, "h2": 35, "m1": 69, "m2": 99}       # left column of each 24-px cell


def fit_diag(a, y0, y1, guess):
    """Least-squares x(y) through the lit pixels near a 1-px diagonal; also rows with none."""
    ys, xs, empty = [], [], []
    for y in range(y0, y1 + 1):
        g = int(round(guess(y)))
        hit = [x for x in range(g - 3, g + 4) if 0 <= x < N and a[y, x]]
        if not hit:
            empty.append(y)
        ys += [y] * len(hit)
        xs += hit
    b, c = np.polyfit(ys, xs, 1)
    return (lambda y, b=b, c=c: c + b * y), (c, b), empty


def ink_centre(src, y0, y1, x0, x1):
    """Centre row of the source picture's ink over a band (screen coordinates)."""
    S, OX, OY = 0.916, 868.25, 0.82
    w = []
    for y in range(y0, y1 + 1):
        v = []
        for x in range(x0, x1 + 1):
            for sy in (0.25, 0.75):
                for sx in (0.25, 0.75):
                    X, Y = OX + (x + sx) * S - 0.5, OY + (y + sy) * S - 0.5
                    xi, yi = int(X), int(Y)
                    ax, ay = X - xi, Y - yi
                    v.append(src[yi, xi] * (1 - ax) * (1 - ay) + src[yi, xi + 1] * ax * (1 - ay)
                             + src[yi + 1, xi] * (1 - ax) * ay + src[yi + 1, xi + 1] * ax * ay)
        w.append(max(0.0, np.mean(v) - 6))          # 6: the black level of the source
    w = np.array(w)
    return float((np.arange(y0, y1 + 1) * w).sum() / w.sum())


def dots(a, rows, x0, x1):
    for y in rows:
        for x in range(x0, x1 + 1):
            if x % 2 == 1:
                a[y, x] = True


def enlarge(a, k, margin=28):
    """1-bit image at k x on a grey margin with a pixel grid and 10-px coordinates."""
    im = Image.new("RGB", (N * k + margin, N * k + margin), (60, 60, 60))
    face = Image.fromarray(np.where(a, 255, 0).astype(np.uint8)).resize((N * k, N * k), Image.NEAREST)
    im.paste(face.convert("RGB"), (margin, margin))
    d = ImageDraw.Draw(im)
    for i in range(N + 1):
        p = margin + i * k
        col = (200, 40, 40) if i % 10 == 0 else (45, 45, 45)
        d.line([(p, margin), (p, margin + N * k)], fill=col)
        d.line([(margin, p), (margin + N * k, p)], fill=col)
        if i % 10 == 0 and i < N:
            d.text((p + 2, 4), str(i), fill=(230, 230, 230))
            d.text((2, p + 2), str(i), fill=(230, 230, 230))
    return im, d


def runs_of(a):
    """Each row's lit pixels as runs (y, x0, x1, step): step 1 a solid span, step 2 every
    other pixel from x0 to x1 (the dotted bands; three dots at least)."""
    out = []
    for y in range(N):
        xs = list(np.where(a[y])[0])
        solid = []
        i = 0
        while i < len(xs):
            j = i
            while j + 1 < len(xs) and xs[j + 1] == xs[j] + 1:
                j += 1
            solid.append((int(xs[i]), int(xs[j])))
            i = j + 1
        k = 0
        while k < len(solid):
            m = k
            while (m + 1 < len(solid) and solid[m][0] == solid[m][1] and solid[m + 1][0] == solid[m + 1][1]
                   and solid[m + 1][0] == solid[m][0] + 2):
                m += 1
            if m - k >= 2:
                out.append((y, solid[k][0], solid[m][0], 2))
                k = m + 1
            else:
                out.append((y, solid[k][0], solid[k][1], 1))
                k += 1
    return out


def write_mc(a, path):
    runs = runs_of(a)
    back = np.zeros_like(a)
    for y, x0, x1, st in runs:
        back[y, x0:x1 + 1:st] = True
    assert (back == a).all()
    vals = ["0x%07x" % ((1 << 24 if st == 2 else 0) | y << 16 | x0 << 8 | x1) for y, x0, x1, st in runs]
    lines = ["        " + ", ".join(vals[i:i + 8]) + "," for i in range(0, len(vals), 8)]
    lines[-1] = lines[-1].rstrip(",")
    with open(path, "w") as fh:
        fh.write("""import Toybox.Lang;

// Generated by tools/trace/bonoos_decor.py from incoming/bonoos/decor/decor.png. Do not edit:
// change the generator (or the picture's recovery) and run it again.
//
// The face's decoration (frames, bars, dotted bands, the white disc) as runs of lit pixels.
// Each value is (step2 << 24) | (y << 16) | (x0 << 8) | x1: the pixels x0..x1 of row y, or
// every other one of them when step2 is 1.
module BonoosDecor {
    const RUNS = [
%s
    ] as Array<Number>;
}
""" % "\n".join(lines))
    return len(runs)


def main():
    os.makedirs(OUT, exist_ok=True)
    best = np.array(Image.open(SRC)) > 0
    assert best.shape == (N, N)

    top, top_p, top_empty = fit_diag(best, 0, 56, lambda y: 104 - y * 21 / 57)
    rgt, rgt_p, rgt_empty = fit_diag(best, 84, 129, lambda y: 135 - (y - 84) * 18 / 45)
    print("top diagonal   x = %.2f %+.4f*y, %.2f rows per column, rows lost: %s"
          % (top_p[0], top_p[1], -1 / top_p[1], top_empty))
    print("right diagonal x = %.2f %+.4f*y, %.2f rows per column, rows lost: %s"
          % (rgt_p[0], rgt_p[1], -1 / rgt_p[1], rgt_empty))

    # ---- the cut of the minutes' last digit, against the hours' "8" (same glyph, uncut)
    h8 = best[DIGIT_Y0:DIGIT_Y1 + 1, CELLS["h2"]:CELLS["h2"] + DIGIT_W]
    shift = CELLS["m2"] - CELLS["h2"]
    bounds = []                                  # (y, first dark column: low, high)
    for i, y in enumerate(range(DIGIT_Y0, DIGIT_Y1 + 1)):
        if y < 100:
            continue                            # above: the glyph is far from the line
        hr = np.where(h8[i])[0][-1] + CELLS["m2"]
        lit = [x for x in range(CELLS["m2"], CELLS["m2"] + DIGIT_W) if best[y, x] and x < rgt(y) - 2.5]
        mr = max(lit)
        bounds.append((y, mr + 1, hr if mr < hr else 10 ** 6))
    ks = []
    for k in np.arange(3, 10.001, 0.05):
        ok = sum(lo <= int(np.ceil(rgt(y) - k)) <= hi for y, lo, hi in bounds)
        ks.append((ok, k))
    okmax = max(o for o, _ in ks)
    kk = [k for o, k in ks if o == okmax]
    CUT = round((min(kk) + max(kk)) / 2, 2)
    print("digit cut: parallel to the right diagonal, %.2f px left of it (fits %d of %d rows, k %.2f..%.2f)"
          % (CUT, okmax, len(bounds), min(kk), max(kk)))

    # ---- decor-raw: erase the content
    raw = best.copy()
    for x0, y0, x1, y1 in CONTENT.values():
        raw[y0:y1 + 1, x0:x1 + 1] = False
    band = (yy >= DIGIT_Y0) & (yy <= DIGIT_Y1) & (xx < rgt(yy) - 2.5)
    raw[band] = False                           # the four digits; the diagonal stays
    raw[DISC_D <= DISC_R - 0.8] = True          # the disc's content
    raw[N - 1, :] = False                       # a stray pixel on the bezel-hidden last row
    Image.fromarray(np.where(raw, 255, 0).astype(np.uint8)).save(os.path.join(OUT, "decor-raw.png"))

    # ---- decor: corrections
    dec = raw.copy()
    for fn, rows in ((top, top_empty), (rgt, rgt_empty)):
        for y in rows:
            dec[y, int(round(fn(y)))] = True
    srcpic = os.path.join(ROOT, "incoming", "Every-Instinct-3-Solar-Face-scaled.jpg.webp")
    src = np.array(Image.open(srcpic).convert("L")).astype(float)
    # windows of 9 rows around each band; the date band is no reference, its line at row 57 bleeds in
    c_top = ink_centre(src, 22, 30, 40, 89)
    c_rgt = ink_centre(src, 138, 146, 140, 173)
    print("dotted bands, centre row of the source's ink: top %.2f, right %.2f" % (c_top, c_rgt))
    rt, rr = int(round(c_top)), int(round(c_rgt))
    dec[22:30, 30:93] = False
    dots(dec, (rt - 1, rt + 1), 35, 91)
    dec[138:147, 125:N] = False
    dots(dec, (rr - 1, rr + 1), 129, N - 1)
    ring = (DISC_D < DISC_R + 3)
    dec[ring] = DISC_D[ring] <= DISC_R
    for y in range(N):                          # lines and bars run to the screen's left edge
        if raw[y, 7] and raw[y, 7:20].all():
            dec[y, 0:7] = True
    Image.fromarray(np.where(dec, 255, 0).astype(np.uint8)).save(os.path.join(OUT, "decor.png"))

    # ---- the digit window
    win = (yy >= 58) & (yy <= 129) & (xx < rgt(yy) - CUT) & (DISC_D > DISC_R)
    Image.fromarray(np.where(win, 255, 0).astype(np.uint8)).save(os.path.join(OUT, "digits-window.png"))
    digits = best & band
    print("digit pixels outside the window: %d (of %d)" % (int((digits & ~win).sum()), int(digits.sum())))
    full8 = np.zeros_like(best)
    full8[DIGIT_Y0:DIGIT_Y1 + 1, CELLS["m2"]:CELLS["m2"] + DIGIT_W] = h8
    cut = full8 & ~win
    print("an uncut 8 in the last cell loses %d pixels to the window, in rows %d..%d"
          % (int(cut.sum()), yy[cut].min(), yy[cut].max()))

    # ---- pictures
    k = 6
    im, d = enlarge(dec, k)
    im.save(os.path.join(OUT, "decor-x6.png"))

    im, d = enlarge(dec, k)
    over = Image.new("RGBA", im.size, (0, 0, 0, 0))
    o = ImageDraw.Draw(over)
    M = 28
    P = lambda x, y: (M + x * k, M + y * k)
    for y in range(N):
        for x in range(N):
            if win[y, x]:
                o.rectangle([P(x, y), (P(x + 1, y + 1)[0] - 1, P(x + 1, y + 1)[1] - 1)], fill=(0, 200, 80, 70))
    o.rectangle([P(0, 0), (P(7, N)[0] - 1, P(7, N)[1] - 1)], fill=(120, 120, 255, 60))
    o.rectangle([P(0, N - 1), (P(N, N)[0] - 1, P(N, N)[1] - 1)], fill=(255, 80, 80, 90))
    im = Image.alpha_composite(im.convert("RGBA"), over)
    d = ImageDraw.Draw(im)
    for name, (x0, y0, x1, y1) in CONTENT.items():
        d.rectangle([P(x0, y0), (P(x1 + 1, y1 + 1)[0] - 1, P(x1 + 1, y1 + 1)[1] - 1)], outline=(255, 150, 0), width=2)
        d.text((P(x0, y0)[0] + 3, P(x0, y0)[1] + 3), name, fill=(255, 150, 0))
    for name, x0 in CELLS.items():
        d.rectangle([P(x0, DIGIT_Y0), (P(x0 + DIGIT_W, DIGIT_Y1 + 1)[0] - 1, P(x0 + DIGIT_W, DIGIT_Y1 + 1)[1] - 1)],
                    outline=(80, 160, 255), width=2)
        d.text((P(x0, DIGIT_Y0)[0] + 3, P(x0, DIGIT_Y0)[1] - 14), name, fill=(80, 160, 255))
    cx, cy = P(*WIN2X_C)
    d.ellipse([cx - WIN2X_R * k, cy - WIN2X_R * k, cx + WIN2X_R * k, cy + WIN2X_R * k], outline=(255, 40, 40), width=3)
    d.text((P(118, 64)[0], P(118, 64)[1]), "2X round window", fill=(255, 40, 40))
    d.text((P(1, 168)[0], P(1, 168)[1] - 2), "x<7: not in source", fill=(170, 170, 255))
    im.convert("RGB").save(os.path.join(OUT, "layout-x6.png"))

    diff = Image.fromarray(np.where(dec, 255, 0).astype(np.uint8)).convert("RGB")
    dd = np.array(diff)
    dd[dec & ~raw] = (0, 220, 0)
    dd[raw & ~dec] = (255, 0, 0)
    face = Image.fromarray(dd).resize((N * k, N * k), Image.NEAREST)
    im, d = enlarge(dec, k)
    im.paste(face, (28, 28))
    im.save(os.path.join(OUT, "corrections-x6.png"))
    print("added %d pixels, removed %d" % (int((dec & ~raw).sum()), int((raw & ~dec).sum())))
    mc = os.path.join(ROOT, "bonoos", "source", "BonoosDecor.mc")
    print("written to", os.path.relpath(OUT, ROOT), "and", os.path.relpath(mc, ROOT),
          "(%d runs)" % write_mc(dec, mc))


if __name__ == "__main__":
    main()
