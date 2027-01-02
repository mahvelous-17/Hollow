"""The frames of the skill tree: strands of the great tree of light that have grown round a crystal or a button.

    pip install numpy scipy pillow numba
    python3 tools/ui_art/strands.py <out folder>

Writes strands.png, the frames, and heart.png, the layers of the orb in the middle (1024 each, grey with alpha;
ImageColor3 colours them). Places on the sheets: Art.luau.
Every strand is a tube with a middle line, a width and a height, so that they pass over and under each other.
"""
import math, sys
import numpy as np
from numba import njit
from PIL import Image
from scipy.ndimage import gaussian_filter

OUT = sys.argv[1]
SS = 4
rng = np.random.default_rng(4)
TAU = math.tau


@njit(cache=False)
def tubes(pts, zb, li, sh):
    h, w = zb.shape
    for turn in range(2): # first what is on top, then the shadow it throws on what is under it
        for i in range(len(pts)):
            x, y, r, z = pts[i]
            reach = r if turn == 0 else r * 1.5 + 5
            for py in range(max(int(y - reach), 0), min(int(y + reach) + 2, h)):
                for px in range(max(int(x - reach), 0), min(int(x + reach) + 2, w)):
                    dx, dy = px - x, py - y
                    d = math.sqrt(dx * dx + dy * dy)
                    if d > reach:
                        continue
                    if turn == 0:
                        k = d / r
                        up = math.sqrt(max(1 - k * k, 0))
                        zz = z + up * r
                        if zz > zb[py, px]:
                            zb[py, px] = zz
                            lit = (-0.45 * dx - 0.75 * dy) / r * 0.5 + up * 0.5
                            li[py, px] = 0.84 + 0.3 * max(lit, -0.5) # it is light as much as a thing
                    elif zb[py, px] > -1e8 and zb[py, px] < z - 2.5:
                        sh[py, px] = min(sh[py, px], 0.34 + 0.66 * max(d - r, 0) / (reach - r))


class Sheet:
    def __init__(self, w, h):
        self.w, self.h, self.pts, self.leaves = w, h, [], []

    def strand(self, x, y, wide, z):
        """x, y, wide, z: arrays along the strand, in points of the sheet."""
        x, y = np.asarray(x, float), np.asarray(y, float)
        wide, z = np.broadcast_to(wide, x.shape), np.broadcast_to(z, x.shape)
        far = np.concatenate(([0], np.cumsum(np.hypot(np.diff(x), np.diff(y)))))
        t = np.linspace(0, far[-1], int(far[-1] * SS / 0.7) + 2)
        self.pts.append(np.stack([np.interp(t, far, a) * SS for a in (x, y, np.maximum(wide, 0.28), z)], 1))

    def twig(self, x, y, a, long, wide, turn, z=0.0, deep=2):
        """A shoot that leaves in direction a, bends by turn, gets thinner and divides."""
        n = 40
        t = np.linspace(0, 1, n)
        way = a + turn * t + 0.22 * np.sin(t * 4.5 + x)
        px = x + np.cumsum(np.cos(way)) * long / n
        py = y + np.cumsum(np.sin(way)) * long / n
        self.strand(np.r_[x, px], np.r_[y, py], np.r_[wide, wide * (1 - t) ** 0.7], z)
        if deep > 0:
            for at, side in ((0.3, 1), (0.55, -1)):
                i = int(at * n)
                s = side * (1 if turn <= 0 else -1)
                self.twig(px[i], py[i], way[i] + s * 0.3, long * 0.56, wide * 0.6, s * 0.55, z - 1, deep - 1)
        if deep == 0 or wide > 1.5:
            self.leaves.append((px[-1], py[-1]))

    def render(self, glow=0.6):
        H, W = self.h * SS, self.w * SS
        zb, li, sh = np.full((H, W), -1e9), np.zeros((H, W)), np.ones((H, W))
        tubes(np.concatenate(self.pts), zb, li, sh)
        cov = (zb > -1e8) * 1.0
        small = lambda a: a.reshape(self.h, SS, self.w, SS).mean((1, 3))
        c = small(cov)
        l = small(li * sh * cov) / np.maximum(c, 1e-4)
        y, x = np.mgrid[0:self.h, 0:self.w] + 0.5
        for lx, ly in self.leaves:
            d = np.hypot(x - lx, y - ly)
            b = np.clip(1.3 - d / 2.8, 0, 1)
            l = np.where(b > c, 1, np.maximum(l, b)); c = np.maximum(c, b)
            c = np.maximum(c, 0.5 * np.exp(-(d / 6) ** 2))
            l = np.where(c < 0.5, 1, l)
        soft = np.clip(gaussian_filter(c, 2.2) * 0.5 + gaussian_filter(c, 8) * 0.55, 0, 1) * glow
        a = c + (1 - c) * soft
        l = (l * c + (1 - c) * soft) / np.maximum(a, 1e-4)
        return np.clip(l, 0, 1), np.clip(a, 0, 1)


def hexagon(t, apothem, hard):
    """How far out a hexagon that stands on a point is in direction t; hard 0 is a circle."""
    k = t % (TAU / 6)
    k = np.minimum(k, TAU / 6 - k) # from the middle of a side
    return apothem * (1 - hard + hard / np.cos(np.minimum(k, math.pi / 6 * 0.93)))


def ringlet(s, c, apothem, amp, wides, hard=0.92):
    t = np.linspace(0, TAU, 900)
    for i, w in enumerate(wides):
        k = (3, 5, 4, 7, 6, 8, 5, 9, 4)[i % 9]
        p = i * 2.4
        r = hexagon(t, apothem, hard) + amp * np.sin(k * t + p) * (0.75 + 0.25 * np.sin(2 * t + i))
        s.strand(c + r * np.cos(t), c + r * np.sin(t), w * (0.85 + 0.25 * np.sin(3 * t + p)), 7 * np.cos(k * t + p + i))


def step():
    c = 192
    s = Sheet(384, 384)
    ringlet(s, c, 122, 10, (6.4, 5.2, 4.2, 3.0, 2.2))
    for up in (-1, 1): # strands that come loose at the top and go on, and roots below
        for side in (-1, 1):
            a = up * math.pi / 2
            s.twig(c - side * 30, c + up * 120, a + side * up, 62, 4.2, side * up * -0.9, 3, 1)
            s.twig(c - side * 12, c + up * 128, a + side * up * 0.5, 40, 3.2, side * up * -0.9, 2, 0)
    return s.render()


def first():
    c = 256
    s = Sheet(512, 512)
    ringlet(s, c, 150, 14, (8.0, 6.6, 5.4, 4.0, 3.0, 2.2))
    for side in (-1, 1):
        # from, by the angle from the top; where to, by that from straight up; how long, how wide, and its bend
        for a, way, long, wide, turn in ((0.05, 0.75, 76, 3.2, -0.5), (0.3, 1.15, 104, 3.4, -1.3), (0.34, 0.6, 70, 2.4, 0.3), (0.98, 1.15, 104, 3.0, -1.25), (1.1, 1.7, 78, 2.2, -0.7), (1.5, 1.5, 70, 2.0, -0.9)):
            r = float(hexagon(np.array(-math.pi / 2 + side * a), 150, 0.92))
            at, to = -math.pi / 2 + side * a, -math.pi / 2 + side * way
            s.twig(c + r * math.cos(at), c + r * math.sin(at), to, long, wide * 1.5, side * turn, 3, 2)
        for a, way, long, wide, turn in ((0.05, 0.6, 68, 3.0, -0.2), (0.3, 0.95, 82, 2.8, -0.9), (0.95, 1.1, 82, 2.3, -0.5)):
            r = float(hexagon(np.array(math.pi / 2 - side * a), 150, 0.92))
            at, to = math.pi / 2 - side * a, math.pi / 2 - side * way
            s.twig(c + r * math.cos(at), c + r * math.sin(at), to, long, wide * 1.5, side * -turn, 3, 1)
    return s.render()


W, H, X0, X1, Y = 1024, 224, 86, 132, 72 # a button: half pointed at its ends
def outline(t):
    """A point on the edge of a button, t from 0 to 1, clockwise from the left end."""
    p = [(X0 - 20, H / 2), (X1, H / 2 - Y), (W - X1, H / 2 - Y), (W - X0 + 20, H / 2), (W - X1, H / 2 + Y), (X1, H / 2 + Y), (X0 - 20, H / 2)]
    p = np.array(p, float)
    far = np.concatenate(([0], np.cumsum(np.hypot(*np.diff(p, axis=0).T))))
    u = np.linspace(0, far[-1], 2400, endpoint=False)
    x, y = np.interp(u, far, p[:, 0]), np.interp(u, far, p[:, 1])
    x, y = gaussian_filter(x, 14, mode="wrap"), gaussian_filter(y, 14, mode="wrap")
    return np.interp(t % 1, u / far[-1], x), np.interp(t % 1, u / far[-1], y)


def button():
    s = Sheet(W, H)
    t = np.linspace(0, 1, 2600)
    x, y = outline(t)
    nx, ny = np.gradient(y), -np.gradient(x)
    n = np.maximum(np.hypot(nx, ny), 1e-6)
    nx, ny = nx / n, ny / n
    for i, w in enumerate((5.6, 4.6, 3.6, 2.8, 2.0)):
        k, p = (9, 13, 11, 17, 7)[i], i * 2.1
        o = (8 if i < 3 else 10) * np.sin(TAU * k * t + p) * (0.7 + 0.3 * np.sin(TAU * 3 * t + i))
        s.strand(x + nx * o, y + ny * o, w * (0.9 + 0.25 * np.sin(TAU * 5 * t + p)), 7 * np.cos(TAU * k * t + p + i))
    for side in (-1, 1):
        cx = W / 2 + side * (W / 2 - X0 + 14)
        out = 0 if side > 0 else math.pi
        for v in (-1, 1): # strands that run past the ends
            s.twig(cx - side * 4, H / 2 + v * 4, out + side * v * 0.5, 54, 4.2, side * v * -0.75, 3, 1)
            s.twig(cx - side * 22, H / 2 + v * 32, out + side * v * 0.2, 58, 3.8, side * v * 0.5, 3, 1)
            s.twig(cx - side * 74, H / 2 + v * 72, out + side * v * 0.05, 66, 3.8, side * v * 0.45, 3, 1)
    return s.render()


def fill():
    """What is in a button: dark glass with the light of its edge in it."""
    y, x = np.mgrid[0:H, 0:W] + 0.5
    dy = Y - np.abs(y - H / 2)
    ends = W / 2 - X0 + 14 - np.abs(x - W / 2) - np.abs(y - H / 2) * (X1 - X0 + 14) / Y
    d = np.minimum(dy, ends * 0.86)
    a = np.clip(d + 0.5, 0, 1)
    l = 0.44 + 0.42 * np.exp(-np.maximum(d, 0) / 15) + 0.2 * np.clip((y - H / 2) / Y, 0, 1) ** 1.5 + 0.14 * np.exp(-((x - W / 2) / 260) ** 2)
    return np.clip(l, 0, 1), a


def nest():
    """What holds the heart of the tree: a thick wreath of strands, with shoots on every side."""
    c = 256
    s = Sheet(512, 512)
    t = np.linspace(0, TAU, 1600)
    for i, w in enumerate((8.5, 7.6, 6.6, 5.6, 4.6, 3.8, 3.0, 2.4, 1.8)):
        k, p = (5, 7, 6, 9, 8, 11, 7, 13, 10)[i], i * 2.4
        r = 178 + (13 if i < 6 else 17) * np.sin(k * t + p) * (0.8 + 0.2 * np.sin(2 * t + i))
        s.strand(c + r * np.cos(t), c + r * np.sin(t), w * (0.85 + 0.25 * np.sin(3 * t + p)), 10 * np.cos(k * t + p + i))
    for i in range(18):
        a = (i + rng.uniform(-0.25, 0.25)) / 18 * TAU
        side = 1 if i % 2 else -1
        s.twig(c + 180 * math.cos(a), c + 180 * math.sin(a), a + side * 0.95, rng.uniform(46, 58), 4.4, -side * 1.0, -4, 1)
    return s.render(0.7)


def iris(seed, count, inner, wide):
    """Fibres of light that run in from the edge of the orb, as in an eye, and leave the middle dark."""
    r_ = np.random.default_rng(seed)
    c = 256
    s = Sheet(512, 512)
    for i in range(count):
        a = (i + r_.uniform(-0.4, 0.4)) / count * TAU
        end = inner * r_.uniform(0.85, 1.35)
        u = np.linspace(0, 1, 70)
        r = 246 + (end - 246) * u
        b = a + r_.uniform(0.25, 0.6) * u ** 1.4 + 0.07 * np.sin(u * r_.uniform(5, 9) + i)
        s.strand(c + r * np.cos(b), c + r * np.sin(b), wide * r_.uniform(0.5, 1.2) * (1 - u) ** 0.6 + 0.3, r_.uniform(-4, 4))
        if i % 3 == 0:
            s.leaves.append((c + r[-1] * math.cos(b[-1]), c + r[-1] * math.sin(b[-1])))
    l, a = s.render(0.75)
    y, x = np.mgrid[0:512, 0:512] + 0.5
    r = np.hypot(x - c, y - c)
    return l, a * np.clip((250 - r) / 10, 0, 1) * (0.35 + 0.65 * np.clip((r - inner * 0.8) / 90, 0, 1))


def orb():
    """A ball of dark glass: deep in the middle, light caught along its edge, more of it below."""
    y, x = np.mgrid[0:512, 0:512] + 0.5
    x, y = (x - 256) / 248, (y - 256) / 248
    r = np.hypot(x, y)
    z = np.sqrt(np.clip(1 - r * r, 0, 1))
    edge = (1 - z) ** 2.2
    low = np.clip(y * 0.75 + 0.25, 0, 1) * np.exp(-((r - 0.8) / 0.2) ** 2)
    cloud = gaussian_filter(rng.standard_normal((512, 512)), 26) * 60 + gaussian_filter(rng.standard_normal((512, 512)), 11) * 14
    l = 0.1 + 0.55 * edge + 0.42 * low + 0.14 * np.clip(cloud, 0, 1.4) * np.clip(r * 1.5 - 0.3, 0, 1)
    return np.clip(l, 0, 1), np.clip((1 - r) * 248 + 0.5, 0, 1)


def gloss():
    """What the glass mirrors: the sky above, and a thin line of it below."""
    y, x = np.mgrid[0:512, 0:512] + 0.5
    x, y = (x - 256) / 248, (y - 256) / 248
    r = np.hypot(x, y)
    top = np.clip((0.9 - np.hypot(x / 1.0, (y + 0.08) / 0.98)) * 14, 0, 1) * np.clip((np.hypot(x / 1.12, (y - 0.42) / 1.12) - 0.86) * 5, 0, 1) * np.clip(-y * 1.6, 0, 1)
    line = np.exp(-((r - 0.93) / 0.018) ** 2) * np.clip(y * 1.5 - 0.5, 0, 1)
    spot = np.exp(-(((x + 0.42) / 0.09) ** 2 + ((y + 0.55) / 0.05) ** 2))
    return np.ones((512, 512)), np.clip(gaussian_filter(top, 1.5) * 0.5 + line * 0.7 + spot * 0.8, 0, 1)


def sheet(name, *things):
    L, A = np.ones((1024, 1024)), np.zeros((1024, 1024))
    for (l, a), x, y in things:
        h, w = l.shape
        L[y:y + h, x:x + w], A[y:y + h, x:x + w] = l, a
    g = (L * 255).astype(np.uint8)
    Image.fromarray(np.dstack([g, g, g, (A * 255).astype(np.uint8)]), "RGBA").save(f"{OUT}/{name}.png", optimize=True)


sheet("strands", (step(), 0, 64), (first(), 448, 0), (button(), 0, 528), (fill(), 0, 776))
sheet("heart", (nest(), 0, 0), (iris(3, 64, 120, 3.4), 512, 0), (orb(), 0, 512), (gloss(), 512, 512))
