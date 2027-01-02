"""The night heavens behind the skill trees: sky, stars, and the crystals and light the trees are made of.

    pip install numpy scipy pillow
    python3 tools/ui_art/heavens.py <out folder>

Writes heavens_sky.png (1024 x 512, no alpha), heavens_stars.png (1024, alpha, repeats on every side) and
heavens_parts.png (1024, grey with alpha, so ImageColor3 colours it). Places on the sheet: Art.luau.
"""
import math, sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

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


def sky():
    n = 1024
    a, b, c = cloud(n, 1.75, 21), cloud(n, 1.75, 22), cloud(n, 1.5, 23, 2)
    y, x = np.mgrid[0:512, 0:1024].astype(float)
    # the noise is pulled along by other noise: wisps
    wx, wy = (a[:512] - 0.5) * 190, (b[:512] - 0.5) * 190
    def at(f, k=1.0):
        return map_coordinates(f, [(y * k + wy) % n, (x * k + wx) % n], order=1, mode="wrap")
    gas, fine, veil = at(a, 1.3), at(c, 1.5), at(b, 0.9)
    # the river of light, from low left to high right, behind the tree
    u = (x - 600) / 512
    v = (y - 262) / 512 + u * 0.36 + (veil - 0.5) * 0.22
    river = np.exp(-(v / 0.17) ** 2)
    core = np.exp(-(v / 0.075) ** 2) * np.exp(-((u - 0.02) / 0.62) ** 2)
    lanes = step(0.50, 0.80, fine) * np.exp(-((v + 0.01) / 0.07) ** 2) # dust before it
    sky_ = np.array([0.020, 0.018, 0.062]) + np.array([0.030, 0.022, 0.105]) * (1 - y / 512)[..., None]
    violet, blue, rose, gold = (np.array(k) for k in ([0.30, 0.13, 0.62], [0.10, 0.22, 0.66], [0.72, 0.22, 0.56], [1.0, 0.80, 0.56]))
    out = sky_ + violet * (river * (0.18 + 0.72 * gas ** 1.6) * 0.72)[..., None]
    out += blue * ((0.10 + river * 0.55) * step(0.42, 0.95, veil) * 0.62)[..., None]
    out += violet * (step(0.55, 1.0, gas) * 0.13)[..., None]
    out += rose * (river * step(0.52, 0.95, fine) * gas * 0.50)[..., None]
    out += gold * (core * (0.16 + 0.5 * gas * fine) * 0.62)[..., None]
    out *= (1 - 0.62 * lanes)[..., None]
    # dust of stars, thick in the river
    stars = np.zeros((512, 1024, 3))
    for _ in range(5200):
        px, py = rng.uniform(0, 1024), rng.uniform(0, 512)
        if rng.random() < 0.16 + river[int(py), int(px)] * 0.84:
            one = np.zeros(3) + rng.choice([0.75, 0.9, 1.0]) * np.array([[0.8, 0.87, 1], [1, 0.9, 0.78], [1, 1, 1]][rng.integers(3)])
            g = rng.random() ** 5 * 0.55 + 0.05
            stars[int(py), int(px)] += one * g
    out = out + gaussian_filter(stars, (0.45, 0.45, 0)) * 1.6
    out = 1 - np.exp(-out * 1.25)
    out += rng.uniform(-0.5, 0.5, out.shape) * 1.6 / 255 # against bands
    Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8)).save(f"{OUT}/heavens_sky.png", optimize=True)


def stars():
    img = np.zeros((1024, 1024))
    for _ in range(330):
        p = rng.random() ** 4
        dot(img, rng.uniform(0, 1024), rng.uniform(0, 1024), 0.9 + 2.3 * p, 0.35 + 0.65 * p)
    save(np.ones((1024, 1024, 3)), img, "heavens_stars")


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
    R = 88.0
    def line(at, half, soft=0.7):
        return 1 - step(half - soft, half + soft, np.abs(d - at))
    inside = 1 - step(R - 0.6, R + 0.6, d)
    face = np.array([0.80, 0.66, 0.58, 0.72, 0.94, 1.0])[side] # lit from the upper left
    table = 1 - step(49.4, 50.6, d)
    r = np.hypot(x, y)
    turn = np.degrees(np.arctan2(y, x)) % 60
    ribs = (1 - step(0.6, 1.8, np.minimum(np.abs(turn - 30), 60) * np.pi / 180 * r)) * (d > 50) * inside
    glass = np.exp(-((x + y * 0.55 + 14) / 17) ** 2) * table # a sheen across it

    # lit: a crystal full of light
    l = np.where(table > 0.5, 0.86 + 0.14 * np.exp(-(r / 34) ** 2), face * 0.86)
    l = np.clip(l + 0.28 * ribs + 0.42 * line(50, 1.2) + 0.5 * line(R - 2.5, 2.6) + 0.10 * glass, 0, 1)
    put(0, 0, small(l * inside) / np.maximum(small(inside), 1e-3), small(inside))
    # unlit: the same one, clear and dark
    l = np.where(table > 0.5, 0.17 + 0.10 * (y / 50), face * 0.30)
    l = np.clip(l + 0.16 * ribs + 0.32 * line(50, 0.9) + 0.75 * line(R - 2.5, 2.4) + 0.13 * glass, 0, 1)
    put(256, 0, small(l * inside) / np.maximum(small(inside), 1e-3), small(inside) * 0.94)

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

    save(np.repeat(rgb[..., None], 3, 2), al, "heavens_parts")


sky()
stars()
parts()
