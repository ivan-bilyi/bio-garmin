#!/usr/bin/env python3
"""Recover a 1-bit 176x176 screen from a shrunk, compressed render of a face
(a picture of stock faces from the web), as opposed to a photo of the watch.

    rescaled_render.py scale  <src> <x0,y0,x1,y1>
    rescaled_render.py render <src> <out_dir> --scale S --origin OX,OY --tile x0,y0,x1,y1

scale   prints the coherence of clean edge positions against the pitch, for a
        face's box in the source. Pixel boundaries repeat with the screen pitch;
        the peak at exactly 1.0 is the source's own grid and is to be ignored.
render  resamples the face onto the screen grid and writes, into out_dir:
        grey.png  area average of the source over each screen pixel
        plain.png threshold at half
        mask.png  what was taken for dither (orange over grey)
        best.png  threshold for text, brightness ridges for 1-px lines, and the
                  dither plateaus refilled with a real pattern
        and prints the RMS error of plain and best rendered back at the source scale.
        OX,OY are source coordinates of the screen's top-left corner (a source
        pixel i spans [i, i+1]); --tile is the part of the source that shows the
        face (outside it the screen is unknown and left black).

Dither: a pattern finer than the source pitch aliases into an even grey
plateau. Plateaus at least 3 px thick that are neither the edge of a glyph nor a
1-px line are refilled: a checker (1x1) where the plateau is at least 100/255,
else a 25 % dot grid. One phase per pattern for the whole screen, chosen by
correlation with the source, as a device anchors its dither to the screen.
See .claude/skills/lcd-photo-trace, section 5.
"""
import argparse, os
import numpy as np
from PIL import Image

N = 176


def load(path):
    return np.array(Image.open(path).convert("L")).astype(float)


def bil(a, x, y):
    H, W = a.shape
    x = np.clip(x, 0, W - 1.001); y = np.clip(y, 0, H - 1.001)
    x0 = np.floor(x).astype(int); y0 = np.floor(y).astype(int); fx = x - x0; fy = y - y0
    return (a[y0, x0] * (1 - fx) * (1 - fy) + a[y0, x0 + 1] * fx * (1 - fy)
            + a[y0 + 1, x0] * (1 - fx) * fy + a[y0 + 1, x0 + 1] * fx * fy)


# ------------------------------------------------------------------ scale

def edge_positions(a, box):
    """Sub-pixel positions of clean black/white steps along rows and columns."""
    x0, y0, x1, y1 = box
    def steps(lines, origin):
        out = []
        for line in lines:
            for i in range(1, len(line) - 2):
                p, q = line[i], line[i + 1]
                if (p < 128 <= q or p >= 128 > q) and abs(p - q) > 60 \
                        and abs(line[i - 1] - p) < 60 and abs(line[i + 2] - q) < 60 \
                        and min(line[i - 1], line[i + 2]) < 60 and max(line[i - 1], line[i + 2]) > 195:
                    out.append(origin + i + 0.5 + (p - 128) / (p - q))
        return out
    ex = steps([a[y, x0:x1] for y in range(y0, y1)], x0)
    ey = steps([a[y0:y1, x] for x in range(x0, x1)], y0)
    return np.array(ex), np.array(ey)


def cmd_scale(args):
    a = load(args.src)
    ex, ey = edge_positions(a, [int(v) for v in args.box.split(",")])
    print("edges: %d along rows, %d along columns" % (len(ex), len(ey)))
    best = []
    for s in np.arange(0.70, 1.40, 0.0005):
        if abs(s - 1.0) < 0.02:
            continue
        cx = abs(np.exp(2j * np.pi * ex / s).mean()); cy = abs(np.exp(2j * np.pi * ey / s).mean())
        best.append(((cx + cy) / 2, s, cx, cy))
    best.sort(reverse=True)
    print("strongest pitches (source px per screen px), 0.98..1.02 left out:")
    for c, s, cx, cy in best[:12]:
        print("  %.4f  coherence %.3f (rows %.3f, columns %.3f)" % (s, c, cx, cy))


# ----------------------------------------------------------------- render

def grow(m):
    P = np.pad(m, 1); out = np.zeros_like(m)
    for dy in range(3):
        for dx in range(3):
            out |= P[dy:dy + N, dx:dx + N]
    return out


def shrink(m):
    P = np.pad(m, 1); out = np.ones_like(m)
    for dy in range(3):
        for dx in range(3):
            out &= P[dy:dy + N, dx:dx + N]
    return out


def ridge(G, prom):
    """Pixels brighter than both neighbours along some direction, by `prom` over the lower one."""
    r = np.zeros((N, N), bool)
    P = np.pad(G, 1, mode="edge")
    for (ay, ax), (by, bx) in (((0, 1), (2, 1)), ((1, 0), (1, 2)), ((0, 0), (2, 2)), ((0, 2), (2, 0))):
        A = P[ay:ay + N, ax:ax + N]; B = P[by:by + N, bx:bx + N]
        r |= (G >= np.maximum(A, B)) & (G - np.minimum(A, B) >= prom)
    return r


def components(m):
    lab = np.zeros((N, N), int); n = 0
    for y in range(N):
        for x in range(N):
            if m[y, x] and not lab[y, x]:
                n += 1; st = [(y, x)]; lab[y, x] = n
                while st:
                    cy, cx = st.pop()
                    for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                        if 0 <= ny < N and 0 <= nx < N and m[ny, nx] and not lab[ny, nx]:
                            lab[ny, nx] = n; st.append((ny, nx))
    return [lab == k for k in range(1, n + 1)]


def render(a, S, OX, OY, tile, k=6):
    sub = (np.arange(k) + 0.5) / k
    i = np.arange(N)
    X = OX + (i[:, None] + sub[None, :]).ravel() * S - 0.5
    Y = OY + (i[:, None] + sub[None, :]).ravel() * S - 0.5
    G = bil(a, X[None, :], Y[:, None]).reshape(N, k, N, k).mean(axis=(1, 3))
    c = np.arange(N) + 0.5
    xs = OX + c * S; ys = OY + c * S
    kx = (xs > tile[0] + 0.3) & (xs < tile[2] - 0.25)
    ky = (ys > tile[1] + 0.3) & (ys < tile[3] - 0.25)
    # a crop through the last pixel on the right or bottom: repeat the one before it
    for k_, axis in ((kx, 1), (ky, 0)):
        idx = np.where(k_)[0]
        if len(idx) and idx[-1] < N - 1 and idx[-1] >= N - 3:
            for j in range(idx[-1] + 1, N):
                if axis == 1: G[:, j] = G[:, idx[-1]]
                else: G[j, :] = G[idx[-1], :]
                k_[j] = True
    known = kx[None, :] & ky[:, None]
    G[~known] = 0
    # point samples keep more of an aliased dither's phase than the area average
    GP = bil(a, (OX + c * S - 0.5)[None, :], (OY + c * S - 0.5)[:, None])

    plain = G >= 128
    lit_near = grow(G > 215) & grow(G < 25)          # a glyph's anti-aliased edge
    lines = (G >= 100) & ridge(G, 50)
    cand = (G > 38) & (G < 178) & ~lit_near & ~lines
    plateau = grow(shrink(cand)) & cand               # at least 3 px thick
    yy, xx = np.mgrid[0:N, 0:N]
    pats = {
        "checker": [((xx + yy) % 2 == p) for p in (0, 1)],
        "dots": [((xx % 2 == px) & (yy % 2 == py)) for py in (0, 1) for px in (0, 1)],
    }
    comps = []
    for m in components(plateau):
        if m.sum() < 12:
            continue
        ring = grow(grow(grow(m))) & ~grow(m)
        if (G[ring] > 215).mean() > 0.3:              # dark detail on a white area
            continue
        comps.append((m, "checker" if G[m].mean() >= 100 else "dots"))
    hatch = np.zeros((N, N), bool); fill = np.zeros((N, N), bool); report = {}
    for fam, options in pats.items():
        ms = [m for m, f in comps if f == fam]
        if not ms:
            continue
        score = []
        for p in options:
            score.append(sum(((GP[m] - GP[m].mean()) * (p[m] * 2 - 1)).sum() for m in ms))
        p = options[int(np.argmax(score))]
        report[fam] = (int(np.argmax(score)), len(ms))
        for m in ms:
            hatch |= m; fill |= m & p
    best = np.where(hatch, fill, plain | (lines & ~hatch))
    best &= known
    return G, plain, hatch, best, known, report


def rms_back(a, b, S, OX, OY, tile, sigma=0.4):
    """Render a screen bitmap back at the source scale, blur, and compare with the source."""
    img = b.astype(float) * 255
    x0, y0, x1, y1 = int(np.ceil(tile[0])) + 1, int(np.ceil(tile[1])) + 1, int(tile[2]) - 1, int(tile[3]) - 1
    k = 8; sub = (np.arange(k) + 0.5) / k
    xs = np.arange(x0, x1); ys = np.arange(y0, y1)
    X = ((xs[:, None] + sub[None, :]).ravel() - OX) / S; Y = ((ys[:, None] + sub[None, :]).ravel() - OY) / S
    Xi = np.clip(np.floor(X).astype(int), 0, N - 1); Yi = np.clip(np.floor(Y).astype(int), 0, N - 1)
    v = img[Yi[:, None], Xi[None, :]].reshape(len(ys), k, len(xs), k).mean(axis=(1, 3))
    r = int(3 * sigma) + 1; t = np.arange(-r, r + 1); w = np.exp(-t * t / (2 * sigma * sigma)); w /= w.sum()
    for axis in (1, 0):
        v = np.apply_along_axis(lambda q: np.convolve(np.pad(q, r, mode="edge"), w, "valid"), axis, v)
    return float(np.sqrt(((v - a[y0:y1, x0:x1]) ** 2).mean()))


def cmd_render(args):
    a = load(args.src)
    S = args.scale
    OX, OY = [float(v) for v in args.origin.split(",")]
    tile = [float(v) for v in args.tile.split(",")]
    G, plain, hatch, best, known, report = render(a, S, OX, OY, tile)
    os.makedirs(args.out, exist_ok=True)
    save = lambda m, n: Image.fromarray((m * 255).astype(np.uint8)).convert("1").save(os.path.join(args.out, n))
    Image.fromarray(G.clip(0, 255).astype(np.uint8)).save(os.path.join(args.out, "grey.png"))
    save(plain & known, "plain.png")
    save(best, "best.png")
    ov = np.stack([G] * 3, -1).clip(0, 255)
    ov[hatch] = ov[hatch] * 0.45 + np.array([255, 60, 0]) * 0.55
    Image.fromarray(ov.astype(np.uint8)).save(os.path.join(args.out, "mask.png"))
    unknown = np.where(~known.any(axis=0))[0].tolist()
    print("unknown columns:", unknown, "| dither:", report)
    print("RMS back at source scale: plain %.1f, best %.1f" % (
        rms_back(a, plain & known, S, OX, OY, tile), rms_back(a, best, S, OX, OY, tile)))


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    sp = ap.add_subparsers(dest="cmd", required=True)
    p = sp.add_parser("scale"); p.add_argument("src"); p.add_argument("box")
    p = sp.add_parser("render"); p.add_argument("src"); p.add_argument("out")
    p.add_argument("--scale", type=float, required=True); p.add_argument("--origin", required=True)
    p.add_argument("--tile", required=True)
    args = ap.parse_args()
    {"scale": cmd_scale, "render": cmd_render}[args.cmd](args)
