"""The night heavens behind the skill trees: sky, stars, and the crystals and light the trees are made of.

    pip install numpy scipy pillow numba
    python3 tools/ui_art/heavens.py <out folder>

Writes heavens_sky1.png and heavens_sky2.png (1024 each, no alpha: the left and right half of one sky),
heavens_stars.png (1024, alpha, repeats on every side), and grey sheets with alpha, which ImageColor3 colours:
heavens_parts.png (light), heavens_frames.png (metal), heavens_links.png and heavens_map.png.
Places on the sheets: Art.luau.
"""
import math, sys
import numpy as np
from numba import njit, prange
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
    grain = cloud(n, 1.15, 24, 20)
    y, x = np.mgrid[0:1024, 0:2048] / 2.0
    # the noise is pulled along by other noise: wisps
    first = lambda f: map_coordinates(f, [y, x % n], order=1, mode="wrap")
    wx, wy = (first(a) - 0.5) * 190, (first(b) - 0.5) * 190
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
    tooth = map_coordinates(grain, [(y * 2 + wy) % n, (x * 2 + wx) % n], order=1, mode="wrap") - 0.5
    out *= (1 + 0.3 * tooth * (0.25 + river))[..., None] # fine threads in the gas
    # dust of stars, thick in the river
    stars = np.zeros((1024, 2048, 3))
    for _ in range(15000):
        px, py = rng.uniform(0, 2048), rng.uniform(0, 1024)
        if rng.random() < 0.16 + river[int(py), int(px)] * 0.84:
            one = np.zeros(3) + rng.choice([0.75, 0.9, 1.0]) * np.array([[0.8, 0.87, 1], [1, 0.9, 0.78], [1, 1, 1]][rng.integers(3)])
            g = rng.random() ** 5 * 0.55 + 0.05
            stars[int(py), int(px)] += one * g
    out = out + gaussian_filter(stars, (0.45, 0.45, 0)) * 1.6
    out = 1 - np.exp(-out * 1.25)
    out += rng.uniform(-0.5, 0.5, out.shape) * 1.6 / 255 # against bands
    im = Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8))
    for i in (0, 1):
        im.crop((i * 1024, 0, i * 1024 + 1024, 1024)).save(f"{OUT}/heavens_sky{i + 1}.png", optimize=True)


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


# ---------------------------------------------------------------- metal
# A shape is a height: round wires, cut stones, rings. Light falls on the height, and that is the metal.


@njit(parallel=True, fastmath=True)
def wire(h, pts, rad, cx, cy):
    """Lay a round wire through points; its thickness may change on the way"""
    n = len(pts)
    for j in prange(h.shape[0]):
        for i in range(h.shape[1]):
            x, y = (i + 0.5) / SS - cx, (j + 0.5) / SS - cy
            best = h[j, i]
            for k in range(n - 1):
                ax, ay, bx, by = pts[k, 0], pts[k, 1], pts[k + 1, 0], pts[k + 1, 1]
                r0, r1 = rad[k], rad[k + 1]
                m = max(r0, r1)
                if min(ax, bx) - m > x or max(ax, bx) + m < x or min(ay, by) - m > y or max(ay, by) + m < y:
                    continue
                dx, dy = bx - ax, by - ay
                t = min(max(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy + 1e-9), 0.0), 1.0)
                r = r0 + (r1 - r0) * t
                d2 = (x - ax - dx * t) ** 2 + (y - ay - dy * t) ** 2
                if d2 < r * r:
                    best = max(best, math.sqrt(r * r - d2))
            h[j, i] = best


def bend(*p, n=40):
    """A curve through a start, two pulls and an end"""
    t = np.linspace(0, 1, n)[:, None]
    a, b, c, d = (np.array(q, float) for q in p)
    return a * (1 - t) ** 3 + 3 * b * t * (1 - t) ** 2 + 3 * c * t * t * (1 - t) + d * t ** 3


def curl(x, y, r, start, turns, grow=0.15, n=60):
    """A spiral that closes on a middle"""
    a = np.radians(start) + np.linspace(0, turns * 2 * np.pi, n)
    k = np.linspace(r, r * grow, n)
    return np.stack([x + np.cos(a) * k, y + np.sin(a) * k], 1)


class Metal:
    def __init__(self, w, h=None, cx=None, cy=None):
        self.w, self.hh = w, h or w
        self.h = np.zeros((self.hh * SS, self.w * SS))
        self.cx, self.cy = self.w / 2 if cx is None else cx, self.hh / 2 if cy is None else cy
        y, x = np.mgrid[0 : self.hh * SS, 0 : self.w * SS]
        self.x, self.y = (x + 0.5) / SS - self.cx, (y + 0.5) / SS - self.cy

    def wire(self, pts, r0, r1=None, belly=0.0):
        pts = np.asarray(pts, float)
        t = np.linspace(0, 1, len(pts))
        wire(self.h, pts, r0 + ((r0 if r1 is None else r1) - r0) * t + belly * np.sin(np.pi * t), self.cx, self.cy)

    def mirror(self, pts, *a, **k):
        for sx in (1, -1):
            self.wire(np.asarray(pts) * (sx, 1), *a, **k)

    def four(self, pts, *a, **k):
        for sy in (1, -1):
            self.mirror(np.asarray(pts) * (1, sy), *a, **k)

    def turn(self, pts, times, *a, start=0.0, **k):
        for i in range(times):
            t = math.radians(start + 360 * i / times)
            self.wire(np.asarray(pts, float) @ np.array([[math.cos(t), math.sin(t)], [-math.sin(t), math.cos(t)]]), *a, **k)

    def band(self, d, at, half, tall, flat=0.0):
        """A ring that follows a distance: round, or with a flat top"""
        e = np.clip((half - np.abs(d - at)) / (half * (1 - flat)), 0, 1)
        self.h = np.maximum(self.h, tall * np.sqrt(1 - (1 - e) ** 2) * (e > 0))

    def stone(self, x, y, rx, ry, tall):
        """A small cut stone, four sides"""
        e = 1 - np.abs(self.x - x) / rx - np.abs(self.y - y) / ry
        self.h = np.maximum(self.h, np.clip(e, 0, 1) * tall)

    def cut(self, where, deep=1.0):
        self.h = np.where(where, self.h * (1 - deep), self.h)

    def light(self, power=1.0):
        """Grey and alpha"""
        h = self.h
        a = small((h > 0.02).astype(float))
        soft = gaussian_filter(h, 0.7)
        gy, gx = np.gradient(soft * SS)
        gx, gy = gx * power, gy * power
        n = 1 / np.sqrt(gx * gx + gy * gy + 1)
        nx, ny, nz = -gx * n, -gy * n, n
        key = np.clip(nx * -0.48 + ny * -0.66 + nz * 0.58, 0, 1)
        back = np.clip(nx * 0.55 + ny * 0.62 + nz * 0.25, 0, 1)
        sky_ = 0.5 + 0.5 * np.sin(6.0 * ny + 2.2 * nx + 0.6) # what metal mirrors
        l = 0.10 + 0.46 * key ** 1.3 + 0.95 * key ** 14 + 0.20 * back ** 2 + 0.17 * sky_ * nz
        l = np.clip(l * np.clip(0.55 + h / max(h.max(), 1) * 0.6, 0, 1.1), 0, 1) * (h > 0.02)
        l = np.clip(l * 1.75, 0, 1)
        l = 0.3 * l + 0.7 * l * l * (3 - 2 * l) # polished
        return np.clip(small(l) / np.maximum(a, 1e-3), 0, 1), a


def hexes(m):
    d, _ = hexagon(m.x, m.y)
    return d


def shadow(a, r, k):
    """A soft dark bed under metal"""
    return np.clip(gaussian_filter(a, r) * k, 0, 1)


def over(rgb, al, x, y, light, a, bed=None):
    h, w = a.shape
    if bed is not None: # black under the metal
        out = a + bed * (1 - a)
        light, a = light * a / np.maximum(out, 1e-3), out
    rgb[y : y + h, x : x + w], al[y : y + h, x : x + w] = light, a


def point(r0, r1, w):
    """One ray of metal that points up from r0 to r1"""
    return [(0, -r0), (0, -(r0 + r1) / 2), (0, -r1)], w


def frames():
    rgb, al = np.zeros((1024, 1024)), np.zeros((1024, 1024))
    R = 80.0

    # a step: a bevelled frame with a stone on each corner
    m = Metal(256)
    d = hexes(m)
    m.band(d, R + 3, 8.5, 7, 0.25)
    m.cut(np.abs(d - R - 3) < 0.8, 0.45)
    m.band(d, R - 8, 2.2, 3.5)
    for i in range(6):
        t = math.radians(60 * i + 30)
        m.stone(math.cos(t) * (R + 7) / 0.866, math.sin(t) * (R + 7) / 0.866, 8, 13, 12)
    l, a = m.light()
    over(rgb, al, 0, 0, l, a, shadow(a, 4, 0.9))

    # a first skill: the same with leaves at its sides and a point over and under it
    m = Metal(256)
    d = hexes(m)
    m.band(d, R - 4, 7.5, 7, 0.25)
    m.band(d, R + 8, 2.0, 3.2)
    m.band(d, R - 14, 1.8, 3.0)
    for s in (1, -1):
        m.mirror(np.array(bend((84, 4), (104, 2), (118, -18), (112, -46))) * (1, s), 5.5, 0.6)
        m.mirror(np.array(bend((88, 8), (100, 14), (106, 28), (100, 44))) * (1, s), 3.4, 0.5)
        m.wire([(0, s * 96), (0, s * 110), (0, s * 124)], 6, 0.4)
        m.stone(0, s * 101, 9, 15, 13)
    m.stone(100, 0, 14, 9, 13)
    m.stone(-100, 0, 14, 9, 13)
    l, a = m.light()
    over(rgb, al, 256, 0, l, a, shadow(a, 4, 0.9))

    # a last skill: two frames, twelve rays, and leaves that run round it
    m = Metal(512)
    d, r = hexes(m), np.hypot(m.x, m.y)
    m.band(r, 168, 3.2, 4)
    m.band(r, 178, 1.5, 2.5)
    for i in range(12):
        p, w = point(166, 246 if i % 3 == 0 else 214 if i % 3 == 1 else 214, 0)
        m.turn([p[0], p[1], p[2]], 1, 9 if i % 3 == 0 else 5, 0.4, start=30 * i)
    for i in range(4): # leaves between the great points
        for s in (1, -1):
            leaf = np.array(bend((6, -186), (44, -226), (84, -206), (104, -176))) * (s, 1)
            m.turn(leaf, 1, 4.6, 0.6, start=90 * i)
            m.turn(curl(s * 50, -198, 11, -90, 1.1 * s), 1, 2.6, 0.8, start=90 * i)
        t = math.radians(90 * i - 90)
        m.stone(math.cos(t) * 192, math.sin(t) * 192, 14, 14, 16)
    m.band(d, 128, 13, 11, 0.3)
    m.cut(np.abs(d - 128) < 1.1, 0.5)
    m.cut((np.abs(d - 128) < 7) & (np.abs(np.degrees(np.arctan2(m.y, m.x)) % 15 - 7.5) < 0.45), 0.4)
    m.band(d, 110, 3.0, 5)
    m.band(d, 146, 2.2, 4)
    for i in range(6):
        t = math.radians(60 * i + 30)
        m.stone(math.cos(t) * 153, math.sin(t) * 153, 12, 18, 17)
    l, a = m.light()
    over(rgb, al, 512, 0, l, a, shadow(a, 6, 0.9))

    # the sign's ring: a heavy ring with marks cut in it, and eight points
    m = Metal(512)
    r, t = np.hypot(m.x, m.y), np.degrees(np.arctan2(m.y, m.x)) % 360
    for i in range(8):
        m.turn([(0, -186), (0, -214), (0, -252 if i % 2 == 0 else -232)], 1, 10 if i % 2 == 0 else 6, 0.4, start=45 * i)
        for s in (1, -1):
            m.turn(np.array(bend((8, -200), (34, -232), (62, -222), (72, -198))) * (s, 1), 1, 4.2, 0.6, start=45 * i)
    m.band(r, 180, 15, 11, 0.55)
    marks = (np.abs((t % 7.5) - 3.75) * np.pi / 180 * r < 1.1) & (np.abs(r - 180) < np.where(np.round(t / 7.5 - 0.5) % 4 == 0, 9, 5))
    m.cut(marks, 0.55)
    m.band(r, 158, 2.4, 4)
    m.band(r, 150, 1.2, 2.4)
    for i in range(8):
        a_ = math.radians(45 * i)
        m.stone(math.cos(a_) * 180, math.sin(a_) * 180, 13, 13, 21)
    l, a = m.light()
    over(rgb, al, 0, 256, l, a, shadow(a, 6, 0.9))

    # a corner of the card (top left) and the middle of its edge
    m = Metal(256, cx=0, cy=0)
    m.wire([(16, 256), (16, 60)], 2.4)
    m.wire([(256, 16), (60, 16)], 2.4)
    m.wire([(25, 256), (25, 72)], 1.0)
    m.wire([(256, 25), (72, 25)], 1.0)
    for flip in (False, True):
        f = (lambda p: np.asarray(p, float)[:, ::-1]) if flip else (lambda p: np.asarray(p, float))
        m.wire(f(bend((16, 78), (16, 44), (30, 26), (62, 16))), 2.6, 4.0)
        m.wire(f(bend((22, 92), (40, 84), (62, 62), (48, 40))), 4.4, 1.2)
        m.wire(f(curl(40, 48, 11, -60, 1.2)), 2.8, 0.9)
        m.wire(f(bend((20, 120), (34, 112), (46, 98), (44, 84))), 3.4, 0.6)
        m.wire(f(bend((18, 150), (28, 142), (34, 132), (32, 120))), 2.6, 0.5)
    m.stone(24, 24, 17, 17, 19)
    l, a = m.light()
    over(rgb, al, 512, 512, l, a, shadow(a, 4, 0.8))

    # a line between two parts of the card
    m = Metal(512, 64)
    m.mirror([(26, 0), (150, 0), (250, 0)], 2.2, 0.3)
    for s in (1, -1):
        m.mirror(np.array(bend((20, 0), (40, -16), (64, -14), (86, -2))) * (1, s), 3.2, 0.5)
        m.mirror(np.array(bend((60, 0), (76, -9), (96, -8), (116, -1))) * (1, s), 2.0, 0.4)
    m.stone(0, 0, 20, 14, 15)
    m.stone(30, 0, 8, 6, 8)
    m.stone(-30, 0, 8, 6, 8)
    l, a = m.light()
    over(rgb, al, 0, 768, l, a, shadow(a, 3, 0.8))

    # the button: a long plate with pointed ends; first its frame, then what fills it
    m = Metal(512, 112)
    W, H = 226.0, 38.0
    def plate(x, y): # how far out of the long hexagon
        return np.maximum(np.abs(y) / H, (np.abs(x) + np.abs(y) * 0.62) / W)
    q = plate(m.x, m.y)
    dist = np.minimum(H - np.abs(m.y), (W - np.abs(m.x) - np.abs(m.y) * 0.62) / 1.18)
    m.band(dist, 3, 4.2, 6, 0.2)
    m.band(dist, 10.5, 1.1, 2.2)
    for s in (1, -1):
        m.stone(s * 226, 0, 20, 15, 16)
        for v in (1, -1):
            m.wire(np.array(bend((s * 206, v * 36), (s * 224, v * 40), (s * 240, v * 30), (s * 246, v * 14))), 3.6, 0.5)
            m.wire([(s * 44, v * 38), (s * 20, v * 39), (0, v * 40)], 1.0, 4.4)
    for v in (1, -1):
        m.stone(0, v * 41, 13, 9, 12)
    l, a = m.light()
    over(rgb, al, 0, 832, l, a, shadow(a, 4, 0.8))
    f = np.clip(dist / 1.0, 0, 1)
    g = 0.34 + 0.40 * np.exp(-((m.y - 30) / 26) ** 2) + 0.22 * np.exp(-(m.x / 190) ** 2) + 0.12 * (m.y < -2) * np.exp(-((m.y + 20) / 18) ** 2)
    over(rgb, al, 512, 832, small(np.clip(g, 0, 1)), small(f))

    save(np.repeat(rgb[..., None], 3, 2), al, "heavens_frames")


EDGE = 16 # clear points round every link
# from, two pulls, to; in points of the tree, y down. The page has the same numbers.
WAYS = {
    "side": ((280, 118), (150, 122), (120, 0), (0, 0)), # the sign to a first skill at its left
    "up": ((0, 118), (0, 80), (0, 40), (0, 0)),
    "split": ((68, 96), (66, 62), (0, 74), (0, 0)), # a first skill to a path at its left
    "step": ((0, 96), (0, 64), (0, 32), (0, 0)),
}


def links():
    """Each link twice: the wire it is made of, and the light in it. Two pixels for a point."""
    rgb, al = np.ones((1024, 1024)), np.zeros((1024, 1024))
    at = {"side": (0, 0), "up": (628, 0), "split": (696, 0), "step": (900, 0)}
    for name, way in WAYS.items():
        w, h = int(max(p[0] for p in way) + EDGE * 2) * 2, int(max(p[1] for p in way) + EDGE * 2) * 2
        pts = (bend(*way, n=90) + EDGE) * 2
        m = Metal(w, h, 0, 0)
        v = np.gradient(pts, axis=0)
        nrm = np.stack([-v[:, 1], v[:, 0]], 1) / np.linalg.norm(v, axis=1)[:, None]
        wave = np.sin(np.linspace(0, np.pi, 90))[:, None]
        k = 9 if name == "side" else 6.5
        for s in (1, -1): # two thin wires that part and meet again
            m.wire(pts + nrm * wave * s * k, 1.5)
        m.wire(pts, 1.7)
        mid = pts[45]
        m.stone(mid[0], mid[1], 9, 9, 10)
        for i in ((22, 68) if name == "side" else ()):
            m.stone(pts[i][0], pts[i][1], 6, 6, 7)
        if name == "side":
            for i, s in ((26, 1), (40, -1), (52, 1), (64, -1)): # leaves
                d = v[i] / np.linalg.norm(v[i])
                p = pts[i] + nrm[i] * s * 7
                m.wire(bend(p, p + d * 14 + nrm[i] * s * 3, p + d * 24 + nrm[i] * s * 12, p + d * 26 + nrm[i] * s * 20), 2.6, 0.4)
        l, a = m.light()
        x, y = at[name]
        over(rgb, al, x, y, l, a, shadow(a, 3, 0.7))
        g = Metal(w, h, 0, 0)
        g.wire(pts, 1.6)
        for s in (1, -1):
            g.wire(pts + nrm * wave * s * k, 0.7)
        g.stone(mid[0], mid[1], 8, 8, 5)
        a = small((g.h > 0.02).astype(float))
        a = np.clip(a + gaussian_filter(a, 3) * 1.1 + gaussian_filter(a, 9) * 1.5, 0, 1)
        yy, xx = np.mgrid[0:h, 0:w]
        rim = np.minimum(np.minimum(xx, w - xx), np.minimum(yy, h - yy))
        over(rgb, al, x, y + 360, 1.0, a * step(0, 14, rim))
    # under a name: a soft dark plate
    x, y = grid(256, 64)
    over(rgb, al, 256, 720, 0.0, small(np.exp(-(np.abs(x) / 92) ** 3) * np.exp(-(np.abs(y) / 19) ** 2.4)))
    # the edge of a planet, with its air lit from behind
    x, y = grid(1024, 224)
    r = np.hypot(x, y - 1460) - 1500
    sun = np.exp(-(x / 210) ** 2)
    body = step(1.0, -1.0, r)
    air = np.exp(-np.clip(r, 0, None) / (7 + 20 * sun)) * (0.30 + 0.9 * sun) * (r > 0)
    line = np.exp(-(r / 1.7) ** 2) * (0.35 + 0.75 * sun)
    inner = np.exp(np.clip(r, None, 0) / 13) * (0.12 + 0.55 * sun) * body
    l = np.clip(air + line + inner, 0, 1)
    side_ = step(512, 300, np.abs(x))
    a = np.clip(l + body * 0.94, 0, 1) * side_ * step(0, 40, y + 112)
    over(rgb, al, 0, 800, small(l / np.maximum(np.clip(l + body * 0.94, 0, 1), 1e-3)), small(a))
    save(np.repeat(rgb[..., None], 3, 2), al, "heavens_links")


def chart():
    """A star map: rings with their marks, the paths of planets, and figures of stars"""
    m = np.zeros((1024, 1024))
    global SS
    was, SS = SS, 3
    x, y = grid(1024)
    r, t = np.hypot(x, y), np.degrees(np.arctan2(y, x)) % 360
    ring = lambda at, w, k: k * (1 - step(w * 0.5, w * 0.5 + 0.8, np.abs(r - at)))
    a = ring(500, 1.6, 0.9) + ring(470, 0.8, 0.7) + ring(392, 1.4, 0.8) + ring(384, 0.6, 0.5) + ring(300, 0.8, 0.6) + ring(214, 1.4, 0.8)
    def ticks(every, r0, r1, w, k):
        d = np.abs((t + every / 2) % every - every / 2) * np.pi / 180 * r
        return k * (1 - step(w * 0.5, w * 0.5 + 0.8, d)) * (r > r0) * (r < r1)
    a += ticks(1, 486, 499, 0.5, 0.45) + ticks(5, 478, 499, 0.9, 0.7) + ticks(30, 392, 499, 1.0, 0.7) + ticks(2.5, 376, 384, 0.6, 0.5) + ticks(90, 214, 392, 0.7, 0.45)
    # paths that lean
    for cx, cy, q in ((40, 0, 340), (-52, 20, 250), (10, -44, 430)):
        d = np.hypot(x - cx, y - cy)
        dash = (np.degrees(np.arctan2(y - cy, x - cx)) % 3) < 2
        a += 0.45 * (1 - step(0.4, 1.2, np.abs(d - q))) * dash
    for k, (at, ang, size) in enumerate(((392, 205, 11), (392, 322, 7), (300, 262, 9), (214, 300, 6), (300, 40, 8), (392, 100, 10), (214, 140, 7))): # planets
        px, py = math.cos(math.radians(ang)) * at, math.sin(math.radians(ang)) * at
        d = np.hypot(x - px, y - py)
        a = np.where(d < size + 6, 0, a) + 0.95 * (1 - step(size - 0.5, size + 0.5, d)) * (0.35 + 0.65 * step(-size, size, (px - x) + (py - y))) + 0.6 * (1 - step(0.4, 1.2, np.abs(d - size - 5)))
    r_ = np.random.default_rng(4)
    for sector in range(12): # a figure in each twelfth
        mid = math.radians(sector * 30 + 15)
        pts = [(rr * math.cos(mid + o), rr * math.sin(mid + o)) for rr, o in zip(r_.uniform(408, 462, 5), np.linspace(-0.19, 0.19, 5))]
        for p, q in zip(pts, pts[1:]):
            dx, dy = q[0] - p[0], q[1] - p[1]
            u = np.clip(((x - p[0]) * dx + (y - p[1]) * dy) / (dx * dx + dy * dy), 0, 1)
            a += 0.5 * (1 - step(0.3, 1.1, np.hypot(x - p[0] - u * dx, y - p[1] - u * dy)))
        for p in pts:
            d = np.hypot(x - p[0], y - p[1])
            a += 0.95 * (1 - step(1.6, 2.8, d)) + 0.25 * np.exp(-(d / 7) ** 2)
    a = small(np.clip(a, 0, 1))
    SS = was
    save(np.ones((1024, 1024, 3)), np.clip(a + gaussian_filter(a, 2.5) * 0.55, 0, 1), "heavens_map")


sky()
stars()
parts()
frames()
links()
chart()
