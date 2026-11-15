#!/usr/bin/env python3
"""Recover the 1-bit LCD image from a sharp, roughly frontal photo of the watch.

    lcd_grid.py fit  <crop.png> <out_prefix> <px_per_lcd_pixel> [--size 176] [--pad 8]
    lcd_grid.py show <out_prefix> <x0> <y0> <x1> <y1> [--invert]
    lcd_grid.py box  <out_prefix> <x0> <y0> <x1> <y1>

fit   crops nothing itself: give it a crop that contains the whole LCD with a
      small margin, and a rough scale (photo pixels per LCD pixel, +-3 %).
      It fits where the LCD pixel grid lies in the photo (affine, then a
      quadratic warp for lens/perspective), samples every pixel centre and
      writes <out_prefix>_bits.png (padded canvas), <out_prefix>_x5.png (5x
      preview) and <out_prefix>.npy (the unpadded size x size bool array).
show  prints a region of the recovered screen as ASCII with coordinates.
box   prints the bounding box of lit pixels in a region.

How it finds the grid: when sample points sit on pixel centres the samples are
either lit or dark, so their variance is maximal; off-centre they blur toward
grey. The fit is a coordinate descent on that variance from several starts.

Limits worth knowing (see .claude/skills/lcd-photo-trace):
  - the origin is only known to a whole pixel from the content itself;
  - half-tone fills come out solid (their period still shows in the photo);
  - expect +-1 px near the edges of the screen.
"""
import argparse, json, sys
import numpy as np
from PIL import Image, ImageFilter


def load_gray(path):
    im = Image.open(path).convert("RGB")
    # the lit pixels of a MIP display photograph bluish-white: blue separates best
    return np.asarray(im.filter(ImageFilter.BoxBlur(1.2))).astype(float)[:, :, 2]


def make_sampler(g, size, pad):
    H, W = g.shape
    n = size + 2 * pad
    ys, xs = np.mgrid[0:n, 0:n]
    xs = xs - pad
    ys = ys - pad
    u = (xs - size / 2) / (size / 2)
    v = (ys - size / 2) / (size / 2)
    inner = (xs >= 2) & (xs < size - 2) & (ys >= 2) & (ys < size - 2)

    def sample(p):
        X = p[0] + p[2] * (xs + 0.5) + p[4] * ys + p[6] * u * u + p[7] * u * v + p[8] * v * v
        Y = p[1] + p[3] * (ys + 0.5) + p[5] * xs + p[9] * u * u + p[10] * u * v + p[11] * v * v
        ok = (X >= 2) & (X < W - 2) & (Y >= 2) & (Y < H - 2)
        Xi = np.clip(np.rint(X).astype(int), 0, W - 1)
        Yi = np.clip(np.rint(Y).astype(int), 0, H - 1)
        return g[Yi, Xi], ok

    def score(p):
        val, ok = sample(p)
        val = val[ok & inner]
        return float(((val - val.mean()) ** 2).mean()) if val.size else 0.0

    return sample, score, inner


def descend(score, p, steps, floor):
    p = np.array(p, dtype=float)
    steps = np.array(steps, dtype=float)
    best = score(p)
    for _ in range(300):
        improved = False
        for i in range(len(p)):
            if steps[i] == 0:
                continue
            for d in (-1, 1):
                q = p.copy()
                q[i] += d * steps[i]
                s = score(q)
                if s > best:
                    best, p, improved = s, q, True
        if not improved:
            steps /= 2
            if steps[0] < floor:
                break
    return p, best


def cmd_fit(a):
    g = load_gray(a.crop)
    H, W = g.shape
    sample, score, inner = make_sampler(g, a.size, a.pad)
    px = a.px
    # centre the LCD in the crop as the first guess, then try whole-pixel-ish shifts
    cx0 = (W - px * a.size) / 2
    cy0 = (H - px * a.size) / 2
    best = None
    for dx in (-px, 0, px):
        for dy in (-px, 0, px):
            for k in (0.985, 1.0, 1.015):
                p0 = [cx0 + dx, cy0 + dy, px * k, px * k, 0, 0, 0, 0, 0, 0, 0, 0]
                p, s = descend(score, p0, [2, 2, 0.02, 0.02, 0.004, 0.004, 0, 0, 0, 0, 0, 0], 0.05)
                if best is None or s > best[1]:
                    best = (p, s)
    p, s = descend(score, best[0], [1, 1, 0.01, 0.01, 0.004, 0.004, 1, 1, 1, 1, 1, 1], 0.03)
    val, ok = sample(p)
    lo, hi = np.percentile(val[ok & inner], 5), np.percentile(val[ok & inner], 97)
    bits = (val > (lo + hi) / 2) & ok
    n = bits.shape[0]
    Image.fromarray((bits * 255).astype(np.uint8)).save(a.out + "_bits.png")
    Image.fromarray((bits * 255).astype(np.uint8)).resize((n * 5, n * 5), Image.NEAREST).save(a.out + "_x5.png")
    np.save(a.out + ".npy", bits[a.pad:a.pad + a.size, a.pad:a.pad + a.size])
    json.dump({"params": [float(x) for x in p], "pad": a.pad, "size": a.size, "score": s},
              open(a.out + "_fit.json", "w"))
    print("fit score %.1f, scale %.3f x %.3f photo px per LCD px" % (s, p[2], p[3]))
    print("wrote %s_bits.png, %s_x5.png, %s.npy" % (a.out, a.out, a.out))
    print("check the origin: content must fit 0..%d; shift by whole pixels if the preview shows it cut" % (a.size - 1))


def cmd_show(a):
    b = np.load(a.out + ".npy")
    print("     " + "".join(str((x // 10) % 10) for x in range(a.x0, a.x1)))
    print("     " + "".join(str(x % 10) for x in range(a.x0, a.x1)))
    for y in range(a.y0, a.y1):
        print("%4d " % y + "".join("#" if (b[y, x] != a.invert) else "." for x in range(a.x0, a.x1)))


def cmd_box(a):
    b = np.load(a.out + ".npy")
    ys, xs = np.nonzero(b[a.y0:a.y1, a.x0:a.x1])
    if not len(xs):
        print("empty")
        return
    print("x %d..%d  y %d..%d" % (xs.min() + a.x0, xs.max() + a.x0, ys.min() + a.y0, ys.max() + a.y0))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    f = sub.add_parser("fit")
    f.add_argument("crop"); f.add_argument("out"); f.add_argument("px", type=float)
    f.add_argument("--size", type=int, default=176); f.add_argument("--pad", type=int, default=8)
    f.set_defaults(fn=cmd_fit)
    for name, fn in (("show", cmd_show), ("box", cmd_box)):
        s = sub.add_parser(name)
        s.add_argument("out")
        for k in ("x0", "y0", "x1", "y1"):
            s.add_argument(k, type=int)
        s.add_argument("--invert", action="store_true")
        s.set_defaults(fn=fn)
    a = ap.parse_args()
    a.fn(a)


if __name__ == "__main__":
    main()
