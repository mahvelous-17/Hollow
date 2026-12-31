"""Procedural textures and anime VFX sprites for the Marrow Lash kagune.

Run: python3 tools/combat_textures.py  -> writes PNGs into assets/combat/
All textures are seamless where they tile (periodic functions only).
"""
import math, os, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "combat")
os.makedirs(OUT, exist_ok=True)
rng = random.Random(7)
SS = 4  # supersampling for clean anti-aliased cel edges


def periodic_noise(h, w, octaves, seed):
    """Sum of random integer-frequency sinusoids: tiles perfectly."""
    r = np.random.default_rng(seed)
    y, x = np.mgrid[0:h, 0:w]
    u, v = x / w * 2 * np.pi, y / h * 2 * np.pi
    out = np.zeros((h, w))
    for fu, fv, amp in octaves:
        for _ in range(3):
            a, b = r.integers(-fu, fu + 1), r.integers(-fv, fv + 1)
            out += amp * np.sin(a * u + b * v + r.uniform(0, 2 * np.pi))
    out -= out.min(); out /= out.max()
    return out


def muscle(size=512):
    h = w = size
    y, x = np.mgrid[0:h, 0:w]
    u = x / w * 2 * np.pi            # around the tendril
    v = y / h * 2 * np.pi            # along the tendril
    warp = periodic_noise(h, w, [(2, 2, 1.0), (3, 4, 0.5)], 1) * 2 - 1
    # fibres: many thin ridges around u, gently wandering along v
    fib = np.zeros((h, w))
    for k, amp in [(24, 1.0), (41, 0.6), (67, 0.35)]:
        fib += amp * (0.5 + 0.5 * np.sin(k * u + 2.2 * warp + 1.3 * np.sin(2 * v)))
    fib /= fib.max()
    fib = fib ** 1.6
    # bundles: broader muscle bellies
    bund = 0.5 + 0.5 * np.sin(6 * u + 1.5 * warp)
    shade = 0.35 + 0.45 * fib + 0.2 * bund
    base_dark = np.array([58, 6, 14]); base_lit = np.array([168, 30, 42])
    img = base_dark[None, None] + (base_lit - base_dark)[None, None] * shade[..., None]
    # tendon streaks (pale)
    ten = np.clip((np.sin(3 * u + 0.8 * warp + 0.6) - 0.93) * 14, 0, 1)
    img = img * (1 - ten[..., None] * 0.6) + np.array([214, 168, 156]) * (ten[..., None] * 0.6)
    # veins: bright thin meandering lines along v
    veins = np.zeros((h, w))
    for i in range(3):
        k = rng.randint(1, 2); ph = rng.uniform(0, 6.28); c0 = rng.uniform(0, 6.28)
        centre = c0 + 0.22 * np.sin(k * v + ph) + 0.1 * np.sin(5 * v + ph * 2) + 0.05 * np.sin(9 * v + ph * 3)
        d = np.angle(np.exp(1j * (u - centre)))  # wrapped distance
        veins = np.maximum(veins, np.exp(-(d / 0.022) ** 2))
        # small branches
        for j in range(3):
            bv = rng.uniform(0, 6.28)
            dv = np.angle(np.exp(1j * (v - bv)))
            branch = centre + np.clip(dv, 0, 0.6) * rng.choice([-1, 1]) * 0.8
            db = np.angle(np.exp(1j * (u - branch)))
            mask = (dv > 0) & (dv < 0.6)
            veins = np.maximum(veins, np.exp(-(db / 0.02) ** 2) * mask * (1 - dv / 0.6))
    vein_col = np.array([255, 60, 72])
    img = img * (1 - veins[..., None] * 0.6) + vein_col * (veins[..., None] * 0.6)
    Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).save(os.path.join(OUT, "kagune_muscle.png"))


def star(draw, cx, cy, n, r_in, r_out_fn, col, rot=0.0):
    pts = []
    for i in range(n * 2):
        a = rot + i * math.pi / n
        r = r_out_fn(i // 2) if i % 2 == 0 else r_in
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    draw.polygon(pts, fill=col)


def hitburst(size=512):
    S = size * SS
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    c = S / 2
    lens = [rng.uniform(0.62, 1.0) for _ in range(14)]
    star(d, c, c, 14, S * 0.11, lambda i: S * 0.48 * lens[i], (255, 40, 58, 255), 0.1)
    star(d, c, c, 14, S * 0.08, lambda i: S * 0.36 * lens[i], (255, 140, 150, 255), 0.1)
    star(d, c, c, 10, S * 0.06, lambda i: S * 0.24 * rng.uniform(0.7, 1), (255, 255, 255, 255), 0.4)
    d.ellipse([c - S * 0.09, c - S * 0.09, c + S * 0.09, c + S * 0.09], fill=(255, 255, 255, 255))
    im.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, "vfx_hitburst.png"))


def wisp(size=512):
    S = size * SS
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    def prof(t):  # round bottom, long licking point at the top
        return math.sqrt(max(0.0, 1 - ((0.28 - t) / 0.28) ** 2)) if t < 0.28 else (1 - (t - 0.28) / 0.72) ** 1.4

    def flame(scale, col, sway):
        pts = []
        for i in range(60):
            t = i / 59
            y = S * (0.92 - 0.84 * t)
            wdt = S * 0.26 * scale * prof(t)
            xc = S / 2 + S * sway * math.sin(t * 5.0) * t
            pts.append((xc - wdt, y))
        for i in range(59, -1, -1):
            t = i / 59
            y = S * (0.92 - 0.84 * t)
            wdt = S * 0.26 * scale * prof(t)
            xc = S / 2 + S * sway * math.sin(t * 5.0 + 0.4) * t
            pts.append((xc + wdt * 0.8, y))
        d.polygon(pts, fill=col)
    flame(1.0, (120, 6, 20, 255), 0.10)
    flame(0.72, (235, 36, 56, 255), 0.09)
    flame(0.38, (255, 170, 176, 255), 0.07)
    im.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, "vfx_wisp.png"))


def shockring(size=512):
    S = size * SS
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    c = S / 2
    def jagged(r0, r1, col, n=48):
        outer = [(c + math.cos(a) * r1 * rng.uniform(0.9, 1.05), c + math.sin(a) * r1 * rng.uniform(0.9, 1.05))
                 for a in [i * 2 * math.pi / n for i in range(n)]]
        d.polygon(outer, fill=col)
        d.ellipse([c - r0, c - r0, c + r0, c + r0], fill=(0, 0, 0, 0))
    jagged(S * 0.36, S * 0.47, (255, 40, 58, 255))
    jagged(S * 0.39, S * 0.43, (255, 236, 236, 255), 64)
    for i in range(28):
        a = rng.uniform(0, 2 * math.pi); r0 = S * rng.uniform(0.2, 0.3); r1 = S * rng.uniform(0.33, 0.4)
        wdt = S * 0.006
        p = [(c + math.cos(a) * r0, c + math.sin(a) * r0),
             (c + math.cos(a + 0.02) * r1, c + math.sin(a + 0.02) * r1),
             (c + math.cos(a - 0.02) * r1, c + math.sin(a - 0.02) * r1)]
        d.polygon(p, fill=(255, 255, 255, 230))
    im.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, "vfx_shockring.png"))


def speedlines(w=512, h=256):
    S = SS
    im = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    for i in range(26):
        y = rng.uniform(0.08, 0.92) * h * S
        x0 = rng.uniform(0, 0.45) * w * S; x1 = x0 + rng.uniform(0.35, 0.6) * w * S
        th = rng.uniform(1.5, 5) * S
        col = (255, 255, 255, 255) if i % 3 else (255, 60, 76, 255)
        d.polygon([(x0, y), (x1, y - th), (x1, y + th)], fill=col)
    im.resize((w, h), Image.LANCZOS).save(os.path.join(OUT, "vfx_speedlines.png"))


if __name__ == "__main__":
    muscle(); hitburst(); wisp(); shockring(); speedlines()
    print("written to", os.path.abspath(OUT))
