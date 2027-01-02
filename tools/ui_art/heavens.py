"""The crystals and the soft light of the skill trees.

    pip install numpy scipy pillow
    python3 tools/ui_art/heavens.py <out folder>

Writes heavens_parts.png, a grey sheet with alpha, which ImageColor3 colours. Places on it: Art.luau.
"""
import math, sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

OUT = sys.argv[1]
rng = np.random.default_rng(11)


def cloud(n, slope, seed, low=1):
    """n x n noise that repeats, 0..1"""
    r = np.random.default_rng(seed)
    f = np.fft.fftfreq(n) * n
    k = np.hypot(f[:, None], f[None, :])
    k[0, 0] = 1
    v = np.fft.ifft2(np.fft.fft2(r.standard_normal((n, n))) * k ** -slope * (k >= low)).real
    return 1 / (1 + np.exp(-1.7 * (v - v.mean()) / v.std()))


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def save(rgb, a, name):
    Image.fromarray((np.dstack([np.clip(rgb, 0, 1), np.clip(a, 0, 1)]) * 255 + 0.5).astype(np.uint8), "RGBA").save(f"{OUT}/{name}.png", optimize=True)


def dot(img, x, y, r, power, wrap=True):
    """A star: a small hard middle and a soft skirt"""
    n = int(r * 7) + 2
    h, w = img.shape[:2]
    yy, xx = np.mgrid[-n : n + 1, -n : n + 1]
    fx, fy = x % 1, y % 1
    d2 = (xx - fx) ** 2 + (yy - fy) ** 2
    v = power * (np.exp(-d2 / (2 * (r * 0.55) ** 2)) + 0.16 * np.exp(-d2 / (2 * (r * 2.0) ** 2)))
    ys, xs = int(y) + yy, int(x) + xx
    if wrap:
        np.add.at(img, (ys % h, xs % w), v)
    else:
        ok = (ys >= 0) & (ys < h) & (xs >= 0) & (xs < w)
        np.add.at(img, (ys[ok], xs[ok]), v[ok])


SS = 4


def grid(w, h=None):
    h = h or w
    y, x = np.mgrid[0 : h * SS, 0 : w * SS].astype(float)
    return (x + 0.5) / SS - w / 2, (y + 0.5) / SS - h / 2


def small(a):
    h, w = a.shape
    return a.reshape(h // SS, SS, w // SS, SS).mean((1, 3))


def hexagon(x, y):
    """How far out, as a hexagon that stands on its point, and which of its six sides"""
    ang = [math.radians(60 * i) for i in range(6)]
    d = np.stack([x * math.cos(t) + y * math.sin(t) for t in ang])
    return d.max(0), d.argmax(0)


def parts():
    rgb, al = np.ones((1024, 1024)), np.zeros((1024, 1024))

    def put(x, y, light, a):
        h, w = a.shape
        rgb[y : y + h, x : x + w], al[y : y + h, x : x + w] = light, a

    x, y = grid(256)
    d, side = hexagon(x, y)
    r = np.hypot(x, y)
    # its light: round, with a breath of the six corners
    soft = np.exp(-(r / 30) ** 2) * 0.55 + np.exp(-(r / 62) ** 1.5) * 0.62
    soft *= step(128, 84, r)
    put(512, 0, 1.0, small(soft))
    # a star's four points
    def spike(u, v, long, thin):
        return np.exp(-np.abs(v) / (thin * np.clip(1 - np.abs(u) / long, 1e-3, 1))) * np.clip(1 - np.abs(u) / long, 0, 1) ** 1.6
    f = spike(x, y, 120, 2.0) + spike(y, x, 126, 2.0) + 0.45 * (spike((x + y) * 0.7071, (x - y) * 0.7071, 52, 1.5) + spike((x - y) * 0.7071, (x + y) * 0.7071, 52, 1.5))
    put(768, 0, 1.0, small(np.clip(f + 0.9 * np.exp(-(r / 9) ** 2) + 0.2 * np.exp(-(r / 30) ** 2), 0, 1)))

    # a halo: fine rings of light, brighter in places, and rays that leave it
    x, y = grid(512)
    r, t = np.hypot(x, y), np.arctan2(y, x)
    ring = lambda at, w: np.exp(-((r - at) / w) ** 2)
    shine = 0.62 + 0.38 * np.cos(t * 2 + 0.9) * np.cos(t * 3 - 0.4)
    h = ring(188, 1.9) * (0.55 + 0.45 * shine) + ring(188, 11) * 0.30 * shine + ring(174, 1.0) * 0.55 + ring(214, 0.9) * 0.26
    k = (np.degrees(t) % 15 - 7.5) * np.pi / 180 * r # every fifteen degrees
    big = np.round(np.degrees(t) % 360 / 15 - 0.5).astype(int) % 2 == 0
    top = np.where(big, 250.0, 222.0)
    grow = np.clip((top - r) / (top - 190), 0, 1) * (r > 190)
    h += np.exp(-np.abs(k) / (0.25 + 2.1 * grow)) * grow ** 1.1 * 0.75
    bead = np.hypot(k, r - 181)
    h += (1 - step(1.5, 2.9, bead)) * 0.7
    put(0, 256, 1.0, small(np.clip(h, 0, 1)))

    # a link: a thread of light, soft on both sides and at its ends
    x, y = grid(512, 64)
    e = step(0, 26, 256 - np.abs(x))
    put(512, 256, 1.0, small(np.clip(np.exp(-(y / 2.1) ** 2) + 0.34 * np.exp(-(np.abs(y) / 9) ** 1.4), 0, 1) * e * step(32, 22, np.abs(y))))
    # a falling star, its head at the right
    u = (x + 256) / 512
    put(512, 320, 1.0, small(np.clip(np.exp(-np.abs(y) / (0.5 + 3.2 * u ** 2)) * u ** 2.2 * step(0.985, 0.95, u) + np.exp(-((x - 226) ** 2 + y ** 2) / 50), 0, 1) * step(32, 20, np.abs(y))))

    # light from above, as through a gap
    x, y = grid(512, 384)
    px, py = x, y + 192 + 150 # the gap is above the picture
    t = np.degrees(np.arctan2(px, py))
    beams = sum(w * np.exp(-((t - c) / s) ** 2) for c, s, w in ((-31, 3.2, 0.5), (-22, 4.5, 0.8), (-12, 2.2, 0.55), (-4, 5, 1.0), (6, 2.0, 0.5), (13, 4.2, 0.85), (23, 2.6, 0.55), (31, 3.6, 0.55)))
    fade = step(192, -150, y) ** 1.25 * step(0, 40, 256 - np.abs(x)) * step(0, 26, y + 192)
    put(512, 384, 1.0, small(np.clip(beams * 0.72 * fade, 0, 1)))

    # what a crystal lies on: black glass, lit from under by its own colour
    x, y = grid(256)
    d, side = hexagon(x, y)
    r = np.hypot(x, y)
    inside = small(1 - step(79.4, 80.6, d))
    face = np.array([0.30, 0.44, 0.38, 0.22, 0.14, 0.16])[side]
    low = np.exp(-((y - 70) / 58) ** 2)
    l = np.where(d > 62, face * 0.8 + 0.12, 0.05 + 0.26 * low) + 0.30 * (1 - step(0.5, 1.9, np.abs(d - 62))) + 0.05 * (y < -4) * (d < 62)
    put(0, 768, small(np.clip(l, 0, 1)), inside)
    # and the same one awake
    rays = np.maximum(0, np.cos(np.arctan2(y, x) * 12)) ** 6
    l = np.where(d > 62, face * 1.3 + 0.44, 0.30 + 0.62 * np.exp(-(r / 46) ** 2) + 0.16 * rays * (1 - np.exp(-(r / 30) ** 2)) + 0.22 * low) + 0.5 * (1 - step(0.5, 2.1, np.abs(d - 62)))
    put(256, 768, small(np.clip(l, 0, 1)), inside)
    save(np.repeat(rgb[..., None], 3, 2), al, "heavens_parts")


parts()
