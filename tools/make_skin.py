"""Builds the simulator skin of the Instinct 2X Solar Tactical (Coyote Tan).

    python3 tools/make_skin.py <stock-skin.png> <out.png>
    python3 tools/make_skin.py --fit <stock-skin.png>     re-derive SCALE and OFFSET

The simulator draws the display (176 x 176 at DISPLAY in the skin) underneath
the skin and shows it through the skin's transparent window. The stock skin of
`instinct2x` is a drawing of the lime 2X Solar. This one keeps the stock
canvas and the stock window pixel for pixel, so the simulator's geometry
(simulator.json) stays valid, and replaces everything around the window with
Garmin's product render of 010-02805-02 (tools/src/skin, from
res.garmin.com/en/products/010-02805-02/v/pd-05-xl.jpg).

Placement: the render is scaled by SCALE and its top-left corner goes to
OFFSET. Both come from `--fit`, which matches edges of the bezel (ring line,
LIGHT/UP/DOWN/BACK, the ring of the round window) between the render and the
stock drawing. The render's LCD black is wider than the active pixels, so its
edges cannot be used for this.

The render's own screen content is covered by the window, except a few pixels
of it that reach past the window's straight edges; those are replaced by a
median along the edge.
"""
import os, sys
import numpy as np
from PIL import Image
from PIL.PngImagePlugin import PngInfo

MARK = "bio-garmin tools/make_skin.py"
SRC =os.path.join(os.path.dirname(os.path.abspath(__file__)), "src", "skin", "instinct2x-tactical-coyote.jpg")
DISPLAY = (99, 164)          # display origin in the skin (simulator.json display.location)
SIZE = 176
SCALE = 0.444
OFFSET = (-77, -5)
SUBSCREEN = (144.0, 31.0)    # centre of the round window, display coordinates
EDGE_BAND = 3                # px around the window cleaned of render screen content


def placed(scale, offset, mode):
    r = Image.open(SRC).convert(mode)
    r = r.resize((round(r.width * scale), round(r.height * scale)), Image.LANCZOS)
    return r, offset


def window(stock):
    return np.array(Image.open(stock).convert("RGBA"))[:, :, 3] == 0


def dilate(m, n):
    for _ in range(n):
        m = m | np.roll(m, 1, 0) | np.roll(m, -1, 0) | np.roll(m, 1, 1) | np.roll(m, -1, 1)
    return m


def build(stock, out):
    st = Image.open(stock)
    hole = window(stock)
    r, off = placed(SCALE, OFFSET, "RGB")
    canvas = Image.new("RGB", st.size, (255, 255, 255))
    canvas.paste(r, off)
    c = np.array(canvas)

    # Render screen content poking past the straight edges of the window.
    band = dilate(hole, EDGE_BAND) & ~hole
    H, W = hole.shape
    yy, xx = np.mgrid[:H, :W]
    dx, dy = xx - DISPLAY[0], yy - DISPLAY[1]
    far = np.hypot(dx - SUBSCREEN[0], dy - SUBSCREEN[1]) > 40
    src = c.copy()
    for y, x in zip(*np.where(band & far)):
        if dx[y, x] < 0 or dx[y, x] >= SIZE:       # side edge: median along the column
            win = src[max(0, y - 4):y + 5, x]
        else:                                     # top/bottom edge: median along the row
            win = src[y, max(0, x - 4):x + 5]
        c[y, x] = np.median(win, axis=0)

    rgba = np.dstack([c, np.where(hole, 0, 255).astype(np.uint8)])
    rgba[hole, :3] = 0
    info = PngInfo()
    info.add_text("Source", MARK)   # tools/skin.sh tells its own file from Garmin's by this
    Image.fromarray(rgba).save(out, optimize=True, pnginfo=info)


def grad(a):
    gx = np.zeros_like(a); gy = np.zeros_like(a)
    gx[:, 1:-1] = a[:, 2:] - a[:, :-2]; gy[1:-1] = a[2:] - a[:-2]
    return np.hypot(gx, gy)


def fit(stock):
    """Normalised correlation of edge strength in the bezel annulus, over scale and shift."""
    sk = np.array(Image.open(stock).convert("RGBA")).astype(float)
    hole = sk[:, :, 3] == 0
    Gs = grad(sk[:, :, :3].mean(2))
    H, W = hole.shape
    cx, cy = DISPLAY[0] + SIZE // 2, DISPLAY[1] + SIZE // 2
    yy, xx = np.mgrid[:H, :W]
    mask = (np.hypot(xx - cx, yy - cy) < 125) & ~dilate(hole, 6)
    y0, y1, x0, x1 = cy - 125, cy + 125, cx - 125, cx + 125
    M = mask[y0:y1, x0:x1]
    A = Gs[y0:y1, x0:x1][M]; A = (A - A.mean()) / np.linalg.norm(A - A.mean())
    best = None
    for s in np.arange(0.420, 0.470, 0.002):
        r, _ = placed(s, (0, 0), "L")
        Gr = grad(np.array(r).astype(float))
        # first guess: render screen centre ~ (600, 575) px
        tx0, ty0 = int(cx - 600 * s), int(cy - 575 * s)
        for ty in range(ty0 - 25, ty0 + 26):
            for tx in range(tx0 - 25, tx0 + 26):
                B = Gr[y0 - ty:y1 - ty, x0 - tx:x1 - tx]
                if B.shape != M.shape:
                    continue
                b = B[M]; b = b - b.mean()
                v = float(A @ b) / (np.linalg.norm(b) + 1e-9)
                if best is None or v > best[0]:
                    best = (v, round(float(s), 4), tx, ty)
    print("ncc %.4f  SCALE = %s  OFFSET = (%d, %d)" % best)


if __name__ == "__main__":
    if sys.argv[1:2] == ["--fit"]:
        fit(sys.argv[2])
    else:
        build(sys.argv[1], sys.argv[2])
