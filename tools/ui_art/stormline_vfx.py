"""Paints the effect textures of the Stormline kagune: python tools/ui_art/stormline_vfx.py <out dir>

Everything is drawn as light: thin white-hot lines, blurred at several sizes for the glow, then
coloured by how bright it is (deep teal, mint, white). Shown with LightEmission 1, so black is
nothing. Needs numpy, scipy and Pillow.
"""
import math, sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter as blur

RAMP = [(0, (0, 40, 52)), (.22, (6, 150, 122)), (.5, (70, 255, 176)), (.78, (196, 255, 230)), (1, (255, 255, 255))]


def save(light, path):
    """Light (0..1+) to a coloured picture whose alpha is the light itself."""
    light = np.clip(light, 0, 1)
    rgb = np.stack([np.interp(light, [s for s, _ in RAMP], [c[i] for _, c in RAMP]) for i in range(3)], -1)
    alpha = np.clip(light * 1.35, 0, 1) * 255
    Image.fromarray(np.dstack([rgb, alpha]).astype(np.uint8)).save(path)


def crooked(rng, a, b, stray, depth):
    """A line broken again and again at its middle, each time by half as much."""
    if depth == 0:
        return [a, b]
    dx, dy = b[0] - a[0], b[1] - a[1]
    n = rng.normal(0, 1) * stray
    k = rng.uniform(.38, .62)
    m = (a[0] + dx * k - dy * n, a[1] + dy * k + dx * n)
    return crooked(rng, a, m, stray * .92, depth - 1)[:-1] + crooked(rng, m, b, stray * .92, depth - 1)


class Sheet:
    def __init__(self, w, h, ss=2):
        self.w, self.h, self.ss = w, h, ss
        self.layers = {}

    def line(self, pts, width, power, taper=True):
        """Drawn in short pieces, thinner and dimmer toward the end."""
        n = len(pts) - 1
        for i in range(n):
            t = i / n
            f = (1 - t) ** .7 if taper else 1
            key = round(max(power * (f * .8 + .2), .06), 1)
            im = self.layers.get(key)
            if im is None:
                im = Image.new('L', (self.w * self.ss, self.h * self.ss))
                self.layers[key] = im
            w = max(1, round(width * (f * .75 + .25) * self.ss))
            p, q = [(x * self.ss, y * self.ss) for x, y in (pts[i], pts[i + 1])]
            d = ImageDraw.Draw(im)
            d.line([p, q], fill=255, width=w)
            if w > 2:
                r = w / 2
                d.ellipse([q[0] - r, q[1] - r, q[0] + r, q[1] + r], fill=255)

    def fork(self, rng, pts, width, power, kids, reach, spread=.55, deep=0):
        """Side branches that leave a line forward and to one side, with twigs of their own."""
        n = len(pts)
        for _ in range(kids):
            i = int(rng.integers(n // 12, n - n // 6))
            j = min(i + max(n // 24, 1), n - 1)
            ang = math.atan2(pts[j][1] - pts[i][1], pts[j][0] - pts[i][0]) + rng.choice([-1, 1]) * rng.uniform(.35, .35 + spread)
            ln = reach * rng.uniform(.35, 1)
            end = (pts[i][0] + math.cos(ang) * ln, pts[i][1] + math.sin(ang) * ln)
            kid = crooked(rng, pts[i], end, .17, 5)
            self.line(kid, width, power)
            if deep:
                self.fork(rng, kid, width * .65, power * .7, 2, ln * .5, spread, deep - 1)

    def light(self, glow=(2, 7, 20), gain=(.9, .75, .7)):
        core = np.zeros((self.h, self.w), np.float32)
        for power, im in self.layers.items():
            small = np.asarray(im.resize((self.w, self.h), Image.BOX), np.float32) / 255
            core = np.maximum(core, small * power)
        out = core.copy()
        for s, g in zip(glow, gain):
            b = blur(core, s)
            out += b * g * (1 + s * .16)
        return out


def ends(light, soft):
    """Fade the borders so nothing is cut off square."""
    h, w = light.shape
    y = np.minimum(np.arange(h), np.arange(h)[::-1]) / (h * soft)
    return light * np.clip(y, 0, 1)[:, None] ** 1.5


def bolt(seed, path):
    rng = np.random.default_rng(seed)
    w, h = 1024, 256
    s = Sheet(w, h)
    main = crooked(rng, (0, h / 2), (w, h / 2), .13, 7)
    most = max(abs(y - h / 2) for _, y in main)
    main = [(x, h / 2 + (y - h / 2) * h * .24 / most) for x, y in main]  # room left for the branches
    s.line(main, 3.4, 1, taper=False)
    # a second, thinner line that leaves the first and joins it again
    i, j = sorted(rng.choice(np.arange(8, len(main) - 8), 2, replace=False))
    s.line(crooked(rng, main[i], main[max(j, i + 6)], .22, 5), 2.4, .7, taper=False)
    s.fork(rng, main, 2.2, .7, 10, 130, deep=1)
    light = ends(s.light((2.5, 8, 24), (.75, .75, .9)), .16)
    save(light, path)


def noise(rng, h, w, sy, sx):
    n = blur(rng.standard_normal((h, w)).astype(np.float32), (sy, sx), mode='wrap')
    n -= n.min()
    return n / n.max()


def slash(seed, path):
    """The picture a swing leaves: u runs along the arc (its head at the right), v across it, the
    outer edge at the top."""
    rng = np.random.default_rng(seed)
    w, h = 1024, 256
    u = np.linspace(0, 1, w)[None, :]
    v = np.linspace(0, 1, h)[:, None]
    # a crescent: a long tail, fullest past the middle, and a head drawn out to a point. It is
    # shown on arcs about twice as long as they are wide, so the point has to be a long one
    body = np.clip(u / .62, 0, 1) ** 1.25 * np.clip((1 - u) / .3, 0, 1) ** .6
    thick = .03 + .82 * (np.clip(u / .6, 0, 1) ** 1.5 * np.clip((1 - u) / .4, 0, 1) ** 1.25)
    edge = .09
    x = (v - edge) / thick
    inside = np.clip(1 - x, 0, 1) ** 2.1 * (x > 0)
    streaks = noise(rng, h, w, 1.6, 90) ** 1.5 * 1.5 * (.4 + .6 * noise(rng, h, w, 7, 50))
    sheet = inside * (.2 + 1.15 * streaks) * body
    rim = np.exp(-((v - edge) / .016) ** 2) * 1.1 + np.exp(-((v - edge) / .05) ** 2) * .3
    light = sheet * .95 + rim * body ** .75
    s = Sheet(w, h)  # and current running along it
    for k in range(3):
        a = (w * rng.uniform(.1, .35), h * rng.uniform(.12, .3))
        b = (w * rng.uniform(.78, .9), h * rng.uniform(.1, .16))
        line = crooked(rng, a, b, .07, 6)[::-1]
        s.line(line, 3 if k == 0 else 2, .85)
        s.fork(rng, line, 1.7, .6, 4, 120, deep=0)
    light = light + s.light((2, 6), (.7, .45)) * .8
    save(ends(light, .05), path)


def radial(rng, size, arms, r0, r1, width, power, kids, stray=.11, jag=6):
    s = Sheet(size, size)
    c = size / 2
    for k in range(arms):
        a = (k + rng.uniform(-.32, .32)) / arms * 2 * math.pi
        far = r1 * rng.uniform(.6, 1)
        pts = crooked(rng, (c + math.cos(a) * r0, c + math.sin(a) * r0), (c + math.cos(a) * far, c + math.sin(a) * far), stray, jag)
        s.line(pts, width, power)
        s.fork(rng, pts, width * .55, power * .75, kids, far * .42, deep=1)
    return s


def disc(size, r, p=2.0):
    y, x = np.mgrid[0:size, 0:size] - (size - 1) / 2
    return np.clip(1 - np.hypot(x, y) / r, 0, 1) ** p


def ground(seed, path):
    rng = np.random.default_rng(seed)
    s = radial(rng, 1024, 11, 20, 480, 4.2, .95, 6)
    light = s.light((2.5, 9, 30), (.7, .55, .55)) + disc(1024, 170, 2.4) * .4
    save(light * np.clip(disc(1024, 512, .5) * 2.2, 0, 1), path)


def flip(frame):
    kind, i, seed = frame
    n = 256
    t = i / 15
    if kind == 'burst':  # a star of spikes that opens, thins and breaks into current
        rng = np.random.default_rng(seed)
        size = 512
        y, x = np.mgrid[0:size, 0:size] - (size - 1) / 2
        r, a = np.hypot(x, y) / (size / 2), np.arctan2(y, x)
        grow = 1 - (1 - min(t * 1.5, 1)) ** 3
        spikes = np.zeros_like(r)
        for k in range(17):
            at, ln, wd = rng.uniform(-math.pi, math.pi), rng.uniform(.4, .97), rng.uniform(.05, .15)
            d = np.abs((a - at + math.pi) % (2 * math.pi) - math.pi)
            reach = ln * (.35 + .62 * grow)
            hollow = np.clip((r - t * .85 * reach) / .1, 0, 1)
            spikes = np.maximum(spikes, np.clip(1 - d / (wd * np.clip(1 - r / reach, 0, 1) + 1e-4), 0, 1) ** .8 * hollow)
        light = spikes * (1 - t) ** .5 * 1.1
        light += disc(size, 110 + 130 * grow, 2) * max(0, 1 - t * 1.9) * 1.6
        ring = np.exp(-((r - .15 - .72 * grow) / (.02 + .05 * t)) ** 2) * (1 - t) ** 1.6
        light += ring * np.clip(np.sin(a * 3 + seed) + np.sin(a * 7) * .6, 0, 1) * .8
        rj = np.random.default_rng(seed * 100 + i // 2)
        s = radial(rj, size, 7, 30 + 130 * t, 110 + 130 * grow, 5, 1, 3, .16, 5)
        light += s.light((3, 9), (.7, .5)) * math.sin(math.pi * min(t * .85 + .12, 1)) * .9
        light = np.asarray(Image.fromarray(light.astype(np.float32)).resize((n, n), Image.BOX))
    else:  # current crawling over something: every frame its own, joined round a rough ball
        rng = np.random.default_rng(seed * 1000 + i)
        s = Sheet(n * 2, n * 2)
        for _ in range(6):
            a0 = rng.uniform(0, 2 * math.pi)
            a1 = a0 + rng.uniform(.8, 2.2)
            r0, r1 = rng.uniform(70, 185, 2)
            bend = [(n + math.cos(a0 + (a1 - a0) * q) * (r0 + (r1 - r0) * q), n + math.sin(a0 + (a1 - a0) * q) * (r0 + (r1 - r0) * q)) for q in np.linspace(0, 1, 5)]
            pts = []
            for p, q in zip(bend, bend[1:]):
                pts += crooked(rng, p, q, .2, 4)[:-1]
            s.line(pts, 5, rng.uniform(.6, 1))
            s.fork(rng, pts, 2.6, .6, 3, 80)
        light = s.light((3, 9, 20), (.7, .5, .4))
        light = np.asarray(Image.fromarray(light.astype(np.float32)).resize((n, n), Image.BOX))
    return light * np.clip(disc(n, n / 2, .5) * 2.5, 0, 1)


def sheet(kind, seed, path):
    big = np.zeros((1024, 1024), np.float32)
    for i in range(16):
        y, x = i // 4 * 256, i % 4 * 256
        big[y:y + 256, x:x + 256] = flip((kind, i, seed))
    save(big, path)


def spark(path):
    """A streak, longer than wide, hot at the top."""
    n = 256
    y, x = np.mgrid[0:n, 0:n] / (n - 1)
    along = np.clip(y / .16, 0, 1) ** 1.5 * np.clip((1 - y) / .8, 0, 1) ** 1.6
    wide = .012 + .03 * along
    save((np.exp(-((x - .5) / wide) ** 2) * 1.2 + np.exp(-((x - .5) / .09) ** 2) * .35) * along * 1.3, path)


def glow(path):
    save(disc(256, 128, 2.6) * .75, path)


if __name__ == '__main__':
    out = sys.argv[1]
    jobs = [(bolt, 3, f'{out}/bolt1.png'), (bolt, 8, f'{out}/bolt2.png'), (bolt, 21, f'{out}/bolt3.png'), (bolt, 34, f'{out}/bolt4.png'),
            (slash, 5, f'{out}/slash.png'), (ground, 12, f'{out}/ground.png'),
            (sheet, 'burst', 7, f'{out}/burst.png'), (sheet, 'crawl', 9, f'{out}/crawl.png'),
            (spark, f'{out}/spark.png'), (glow, f'{out}/glow.png')]
    with ProcessPoolExecutor(4) as pool:
        for f in [pool.submit(*j) for j in jobs]:
            f.result()
