"""Ritual art for the Skills page: the wheel, the seal, the moon in its phases, halos and mist.

    python3 tools/ui_art/occult.py <folder with YujiSyuku-Regular.ttf (Google Fonts, OFL)> <out folder>

Writes occult_wheel.png (1024), occult_parts.png (1024) and occult_mist.png (1024 x 512). Everything is white
or grey on nothing, so ImageColor3 colours it. Places on the sheets: Art.luau.
"""
import math, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

FONTS, OUT = sys.argv[1], sys.argv[2]
SS = 3
rng = np.random.default_rng(7)


def noise(w, h, base, octaves=5, fall=0.55, tile=False):
    total, amp, out = 0.0, 1.0, np.zeros((h, w))
    for o in range(octaves):
        cx, cy = base * 2 ** o, max(1, base * 2 ** o * h // w)
        g = rng.random((cy + 1, cx + 1))
        if tile:
            g[:, -1] = g[:, 0]
        im = Image.fromarray((g * 65535).astype(np.uint16).astype(np.int32), "I").convert("F")
        out += amp * np.asarray(im.resize((w, h), Image.BICUBIC)) / 65535
        total += amp
        amp *= fall
    return np.clip(out / total, 0, 1)


class Pen:
    """Draws alpha, in the pixels of the finished picture, from the middle."""

    def __init__(self, size):
        self.n = size
        self.im = Image.new("L", (size * SS, size * SS), 0)
        self.d = ImageDraw.Draw(self.im)

    def p(self, r, a):
        a = math.radians(a - 90)
        return ((self.n / 2 + r * math.cos(a)) * SS, (self.n / 2 + r * math.sin(a)) * SS)

    def ring(self, r, w, v=255, a=0, b=360):
        c, R = self.n / 2 * SS, (r + w / 2) * SS
        self.d.arc((c - R, c - R, c + R, c + R), a - 90, b - 90, fill=v, width=max(1, round(w * SS)))

    def line(self, r1, a1, r2, a2, w, v=255):
        self.d.line([self.p(r1, a1), self.p(r2, a2)], fill=v, width=max(1, round(w * SS)))

    def dot(self, r, a, s, v=255):
        x, y = self.p(r, a)
        self.d.ellipse((x - s * SS, y - s * SS, x + s * SS, y + s * SS), fill=v)

    def gem(self, r, a, long, wide, v=255, hollow=False):
        x, y = self.p(r, a)
        t = math.radians(a - 90)
        u, s = (math.cos(t), math.sin(t)), (-math.sin(t), math.cos(t))
        pts = [(x + u[0] * long * SS, y + u[1] * long * SS), (x + s[0] * wide * SS, y + s[1] * wide * SS),
               (x - u[0] * long * SS, y - u[1] * long * SS), (x - s[0] * wide * SS, y - s[1] * wide * SS)]
        if hollow:
            self.d.line(pts + pts[:2], fill=v, width=round(1.6 * SS), joint="curve")
        else:
            self.d.polygon(pts, fill=v)

    def moon(self, r, a, s, phase, v=255):
        """A small moon: phase 0 new .. 0.5 full .. 1 new"""
        x, y = self.p(r, a)
        R = s * SS
        m = Image.new("L", self.im.size, 0)
        d = ImageDraw.Draw(m)
        d.ellipse((x - R, y - R, x + R, y + R), fill=v)
        if phase != 0.5:
            off = (phase * 4 if phase < 0.5 else (1 - phase) * 4) * R * (1 if phase > 0.5 else -1)
            d.ellipse((x - R + off, y - R, x + R + off, y + R), fill=0)
        d.arc((x - R, y - R, x + R, y + R), 0, 360, fill=int(v * 0.7), width=round(1.2 * SS))
        self.im = Image.fromarray(np.maximum(np.asarray(self.im), np.asarray(m)))
        self.d = ImageDraw.Draw(self.im)

    def sign(self, ch, r, a, size, v=255):
        f = ImageFont.truetype(f"{FONTS}/YujiSyuku-Regular.ttf", size * SS)
        box = size * 2 * SS
        g = Image.new("L", (box, box), 0)
        ImageDraw.Draw(g).text((box / 2, box / 2), ch, fill=v, font=f, anchor="mm")
        g = g.rotate(-a, Image.BICUBIC)
        x, y = self.p(r, a)
        self.im.paste(255, (round(x - box / 2), round(y - box / 2)), g)

    def done(self, glow=5, strength=0.55, wear=0.5):
        a = np.asarray(self.im.resize((self.n, self.n), Image.LANCZOS)).astype(float) / 255
        # worn, as ink that has dried on stone
        n = noise(self.n, self.n, 14, 5, 0.75)
        a *= 1 - wear * np.clip((n - 0.5) * 6, 0, 1)
        im = Image.fromarray((a * 255).astype(np.uint8))
        soft = np.asarray(im.filter(ImageFilter.GaussianBlur(glow))).astype(float) / 255
        a = np.clip(np.maximum(a, soft * strength * 1.6), 0, 1)
        return rgba(np.ones_like(a), a)


def rgba(light, alpha):
    l = (np.clip(light, 0, 1) * 255).astype(np.uint8)
    return Image.fromarray(np.dstack([l, l, l, (np.clip(alpha, 0, 1) * 255).astype(np.uint8)]), "RGBA")


def wheel():
    p = Pen(1024)
    p.ring(500, 1.6, 200)
    p.ring(490, 4)
    for i in range(216):
        a = i * 360 / 216
        big = i % 9 == 0
        p.line(484, a, 466 if big else 476, a, 2.2 if big else 1.2, 255 if big else 170)
    p.ring(460, 1.4, 190)
    words = "月骨血影夜魂牙闇灯鬼羽眼根爪霧門死花声蛇鏡鴉火夢星雨刃"
    for i, ch in enumerate(words):
        p.sign(ch, 428, (i + 0.5) * 40 / 3, 38)
        if i % 3:
            p.dot(428, i * 40 / 3, 2.6, 210)
    p.ring(396, 1.4, 190)
    p.ring(388, 3.4)
    # nine points, one for each weapon
    for i in range(9):
        p.line(386, i * 40, 386, (i + 4) * 40, 1.6, 170)
        p.line(386, i * 40, 386, (i + 2) * 40, 1.2, 110)
    for i in range(9):
        p.gem(388, i * 40, 22, 9)
        p.gem(388, i * 40, 34, 16, 200, True)
        p.moon(330, i * 40 + 20, 15, (i + 0.5) / 9, 235)
    return p.done(5, 0.5, 0.55)


def inner():
    p = Pen(512)
    p.ring(248, 2.6)
    p.ring(238, 1.2, 180)
    for i in range(12):
        # petals: arcs from rim to rim
        a = math.radians(i * 30 - 90)
        cx, cy, R = (256 + 122 * math.cos(a)) * SS, (256 + 122 * math.sin(a)) * SS, 116 * SS
        p.d.ellipse((cx - R, cy - R, cx + R, cy + R), outline=130, width=round(1.3 * SS))
        p.gem(238, i * 30, 11, 4.5)
    for i in range(72):
        p.line(232, i * 5, 226, i * 5, 1.3, 190)
    p.ring(96, 1.4, 190)
    p.ring(86, 2.6)
    return p.done(4, 0.5, 0.45)


def seal():
    """Round the weapon's sign at the root."""
    p = Pen(512)
    for i in range(3):
        p.ring(246, 3.4, 255, i * 120 + 8, i * 120 + 112)
        p.gem(246, i * 120, 16, 7)
    p.ring(232, 1.3, 180)
    for i, ch in enumerate("髄百灯断鈴嵐貴凶歯"):
        p.sign(ch, 204, i * 40, 36)
        p.line(216, i * 40 + 20, 192, i * 40 + 20, 2, 200)
    p.ring(176, 1.3, 180)
    p.ring(168, 3)
    for i in range(8):
        a = i * 45 + 22.5
        p.gem(150, a, 14, 5)
        p.line(162, a, 120, a, 1.4, 150)
    for i in range(4):
        p.line(166, i * 90, 166, i * 90 + 90, 1.6, 200)
        p.line(166, i * 90 + 45, 166, i * 90 + 135, 1.6, 200)
    return p.done(5, 0.55, 0.4)


def halo():
    """Round a skill."""
    p = Pen(256)
    for i in range(4):
        p.ring(112, 2, 255, i * 90 + 14, i * 90 + 76)
        p.gem(113, i * 90, 11, 4)
        p.dot(113, i * 90 + 14, 2.4)
        p.dot(113, i * 90 - 14, 2.4)
    p.ring(101, 1.1, 170)
    for i in range(48):
        p.line(99, i * 7.5, 94 if i % 4 else 89, i * 7.5, 1.1, 190)
    return p.done(3, 0.5, 0.2)


def moon(phase):
    """phase 0..4: new to full."""
    n, R = 256, 92
    y, x = np.mgrid[0:n, 0:n] - (n - 1) / 2
    r = np.hypot(x, y)
    z = np.sqrt(np.clip(1 - (r / R) ** 2, 0, 1))
    # seas and craters, always the same
    global rng
    rng = np.random.default_rng(21)
    ground = 0.9 - 0.75 * np.clip((noise(n, n, 4, 5, 0.6) - 0.47) * 3.2, 0, 0.62)
    for _ in range(46):
        ang, d, s = rng.random() * 6.283, math.sqrt(rng.random()) * R * 0.95, 1.5 + rng.random() ** 4 * 10
        q = np.hypot(x - d * math.cos(ang), y - d * math.sin(ang)) / s
        ground += np.where(q < 1, -0.10 * (1 - q), 0) + 0.05 * np.exp(-((q - 1.05) / 0.2) ** 2)
    lon = phase / 4 * math.pi  # the sun goes round
    sun = np.array([math.sin(math.pi - lon), 0, math.cos(math.pi - lon)])
    lit = np.clip((x / R * sun[0] + z * sun[2]) * 3.2, 0, 1)
    if phase == 4:
        lit = np.ones_like(z)
    edge = np.clip(R - r + 0.5, 0, 1)
    light = np.where(r < R + 1, ground * (0.62 + 0.38 * z) * lit + 0.05, 1)
    rim = np.exp(-((r - R) / 1.5) ** 2) * (0.35 + 0.65 * np.clip(lit, 0, 1))
    glow = np.where(r > R, np.exp(-(r - R) / 9) * 0.34, 0) * (0.2 + 0.8 * phase / 4)
    glow *= np.clip((n / 2 - r) / 20, 0, 1)
    return rgba(np.maximum(light, rim), np.maximum(np.maximum(edge * (0.55 + 0.45 * lit), rim), glow))


def corona():
    """Fire round the moon, once a branch is finished."""
    n, R = 256, 80
    y, x = np.mgrid[0:n, 0:n] - (n - 1) / 2
    r, a = np.hypot(x, y), np.arctan2(y, x)
    ray = np.zeros_like(r)
    for k, w in ((5, 0.5), (9, 0.4), (17, 0.35), (31, 0.3), (53, 0.2)):
        ray += w * np.sin(a * k + rng.random() * 6.28 + 2.0 * np.sin(a * 3 + k))
    reach = 9 + 9 * np.clip(0.5 + ray * 0.6, 0, 1.6)
    v = np.where(r > R, np.exp(-(r - R) / reach), np.exp(-(R - r) / 3))
    return rgba(np.ones_like(r), v * np.clip((n / 2 - r) / 22, 0, 1))


def mist():
    w, h = 1024, 512
    n = noise(w, h, 3, 6, 0.55)
    m = noise(w, h, 5, 4, 0.5)
    y, x = np.mgrid[0:h, 0:w]
    fade = np.sin(np.pi * np.clip(x / w, 0, 1)) ** 0.8 * np.sin(np.pi * np.clip(y / h, 0, 1)) ** 1.3
    return rgba(np.ones((h, w)), np.clip((n - 0.38) * 2.6, 0, 1) * (0.5 + 0.8 * m) * fade * 0.8)


wheel().save(f"{OUT}/occult_wheel.png", optimize=True)
s = Image.new("RGBA", (1024, 1024))
for i in range(5):
    s.paste(moon(i), (i % 4 * 256, i // 4 * 256))
s.paste(corona(), (256, 256))
s.paste(halo(), (512, 256))
s.paste(inner(), (0, 512))
s.paste(seal(), (512, 512))
s.save(f"{OUT}/occult_parts.png", optimize=True)
mist().save(f"{OUT}/occult_mist.png", optimize=True)
