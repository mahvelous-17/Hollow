# Only Lick is still in the game: the attacks use solid flames (blender/bellwether_fire_kit.py).
#
# Paints Bellwether's fire: brush-stroke flames with a white-hot edge, an orange and red body and
# charred black tips, each in four stages from fresh to burnt out. Original art for Hollow.
#
#   python tools/ui_art/bellwether_paint.py <out dir>        (numpy, pillow, scipy)
#
#   Slash_1..4  the crescent a fist leaves: its edge along the top, its head at the right (saved turned for a Beam)
#   Edge        only the light on that edge, laid over it
#   Wall_1..4   a strip of standing flames that repeats sideways, for rings on the ground
#   Bloom_1..4  flames thrown out of a hit, seen along the blow
#   Plume_1..4  a pillar of flame
#   Horn_1..4   a ram's horn of fire, curling
#   Lick        4 x 4 flipbook of one small flame, for what burns on the gauntlets
#
# One flame is a tongue: it is rooted on the edge, tapers to a point and leans with the wind.
# A pixel belongs to whichever tongue reaches furthest past it, and its colour is how far along
# that tongue it lies, cut into bands like paint and broken up by streaks that follow the tongue.
import os, sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
SS = 2  # drawn this much larger, then shrunk

RAMP = np.array([  # share of the way out, colour
    (0.00, 255, 250, 226), (0.07, 255, 236, 160), (0.15, 255, 190, 60), (0.30, 255, 122, 16),
    (0.50, 226, 58, 8), (0.68, 140, 18, 8), (0.84, 46, 8, 10), (1.00, 14, 6, 10)], float)


def lerp1(x, seed, n):
    """Smooth 1D noise, n cells over 0..1, repeating."""
    g = np.random.default_rng(seed).random(n).astype(np.float32)
    f = (x % 1.0) * n
    i = np.floor(f).astype(int)
    t = f - i
    t = t * t * (3 - 2 * t)
    return g[i % n] * (1 - t) + g[(i + 1) % n] * t


def lerp2(x, y, seed, nx, ny):
    g = np.random.default_rng(seed).random((ny + 1, nx)).astype(np.float32)
    fx, fy = (x % 1.0) * nx, np.clip(y, 0, 0.9999) * ny
    ix, iy = np.floor(fx).astype(int), np.floor(fy).astype(int)
    tx, ty = fx - ix, fy - iy
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
    a = g[iy, ix % nx] * (1 - tx) + g[iy, (ix + 1) % nx] * tx
    b = g[iy + 1, ix % nx] * (1 - tx) + g[iy + 1, (ix + 1) % nx] * tx
    return a * (1 - ty) + b * ty


def flames(u, v, stage, seed, count, profile, lean, bend=0.05, fat=1.6, wrap=False, inside=None, rim=1.0):
    """u: along the edge, 0..1 toward the head. v: out from the edge, 0..1. Returns premultiplied RGBA."""
    rng = np.random.default_rng(seed)
    s = stage - 1
    u, v = u.astype(np.float32), v.astype(np.float32)
    # where on the edge this pixel's tongue is rooted
    wave = bend * np.sin(v * 7 + 9 * lerp1(u, seed + 5, 9)) * v
    root = u + lean * np.maximum(v, 0) ** 1.35 + wave
    reach = np.zeros_like(u)
    for i in range(count):
        c = (i + rng.uniform(-0.35, 0.35) + 0.5) / count
        w = fat / count * rng.uniform(0.55, 1.35)
        h = profile(c) * (rng.uniform(0.42, 0.78) if i % 2 else rng.uniform(0.7, 1.0))
        d = np.abs(root - c)
        if wrap:
            d = np.abs((root - c + 0.5) % 1.0 - 0.5)
        reach = np.maximum(reach, h * np.clip(1 - d / w, 0, 1) ** 0.72)
    d = np.where(reach > 1e-3, v / np.maximum(reach, 1e-3), 9)
    fine = lerp2(root, v, seed + 1, count * 9, 3)
    wide = lerp2(root, v, seed + 2, count * 3, 2)
    streak = 0.6 * fine + 0.4 * wide
    # it cools: the hot bands shrink toward the edge, then the edge itself is eaten and the tips drift on
    cool = (-0.06, 0.05, 0.22, 0.46)[s]
    tone = np.clip(d * (0.92 + 0.25 * s * 0.5) + cool + (streak - 0.5) * 0.42 * np.clip(d * 4, 0, 1), 0, 1)
    step = np.array([0, 0.045, 0.11, 0.21, 0.33, 0.47, 0.62, 0.78, 0.92, 1.0])  # flat bands of paint
    flat = np.interp(tone, np.arange(10) / 9, step)
    k = tone * 9
    flat = np.interp(np.floor(k) / 9 + np.clip((k % 1 - 0.55) / 0.45, 0, 1) / 9, np.arange(10) / 9, step)
    rgb = np.stack([np.interp(flat, RAMP[:, 0], RAMP[:, c]) for c in (1, 2, 3)], -1) / 255
    soft = 0.05
    a = np.clip((1 - d) / soft, 0, 1)
    gap = (0.10, 0.34, 0.56, 0.74)[s]
    hole = streak - gap * np.clip(d * 1.7, 0.0, 1)  # gaps open between the streaks, widest at the tips
    a *= np.clip((hole + 0.10) / 0.05, 0, 1)
    if s:  # and the edge goes from the tail to the head
        eaten = (0, 0.05, 0.15, 0.3)[s] * (1.25 - 0.9 * np.clip(u, 0, 1)) * (0.5 + wide)
        a *= np.clip((d - eaten) / 0.05, 0, 1)
    if inside is not None:
        a *= inside
    a *= (v >= 0)
    return np.dstack([rgb * a[..., None], a])


def over(a, b):
    """b laid over a, both premultiplied."""
    return b + a * (1 - b[..., 3:4])


def save(name, px):
    if name.startswith(("Slash", "Edge", "Wall")):  # a Beam runs a picture from its bottom to its top, and its left side is up
        px = px.transpose(1, 0, 2)[::-1, ::-1]
    h, w = px.shape[0] // SS, px.shape[1] // SS
    px = px[:h * SS, :w * SS].reshape(h, SS, w, SS, 4).mean((1, 3))
    a = px[..., 3:4]
    rgb = np.where(a > 1e-4, px[..., :3] / np.maximum(a, 1e-4), 0)
    # colour runs on past the outline, or a dark fringe shows when it is scaled
    blur = np.dstack([gaussian_filter(px[..., c], 4) for c in range(4)])
    spill = blur[..., :3] / np.maximum(blur[..., 3:4], 1e-4)
    rgb = np.where(a > 0.02, rgb, spill)
    Image.fromarray((np.clip(np.dstack([rgb, a]), 0, 1) * 255 + 0.5).astype(np.uint8)).save(f"{OUT}/{name}.png")


def grid(w, h):
    x = (np.arange(w * SS) + 0.5) / (w * SS)
    y = (np.arange(h * SS) + 0.5) / (h * SS)
    return np.meshgrid(x, y)


def crescent(c):  # thin at the old end, full before the head, then a point
    return np.clip(c / 0.74, 0, 1) ** 1.25 * np.clip((1 - c) / 0.14, 0, 1) ** 0.6


def slash():
    x, y = grid(1024, 384)
    edge = 0.06
    v = (y - edge) / (1 - edge)
    for stage in range(1, 5):
        back = flames(x, v, stage, 31, 15, lambda c: 0.96 * crescent(c), 0.34, fat=1.9)
        front = flames(x, v, stage, 12, 22, lambda c: 0.62 * crescent(c), 0.24, fat=1.7)
        save(f"Slash_{stage}", over(back, front))
    w = np.clip(x / 0.7, 0, 1) ** 1.6 * np.clip((1 - x) / 0.05, 0, 1) ** 0.5
    d = np.abs(y - edge - 0.025)
    a = np.clip(np.exp(-(d / (0.016 * w + 1e-4)) ** 2) + 0.42 * np.exp(-(d / (0.07 * w + 1e-4)) ** 2), 0, 1) * np.clip(w * 3, 0, 1)
    rgb = np.stack([np.ones_like(a), 0.55 + 0.42 * np.exp(-(d / 0.018) ** 2), 0.12 + 0.72 * np.exp(-(d / 0.014) ** 2)], -1)
    save("Edge", np.dstack([rgb * a[..., None], a]))


def wall():
    x, y = grid(1024, 384)
    v = (0.97 - y) / 0.97
    for stage in range(1, 5):
        back = flames(x, v, stage, 51, 13, lambda c: 0.97, 0.10, fat=1.5, wrap=True)
        front = flames(x, v, stage, 72, 19, lambda c: 0.55, 0.07, fat=1.5, wrap=True)
        save(f"Wall_{stage}", over(back, front))


def bloom():
    x, y = grid(768, 768)
    X, Y = (x - 0.5) * 2, (y - 0.5) * 2
    r, ang = np.hypot(X, Y), np.arctan2(Y, X) / (2 * np.pi) + 0.5
    for stage in range(1, 5):
        r0 = (0.07, 0.16, 0.27, 0.36)[stage - 1]  # it opens: a hole grows in the middle
        far = (0.92, 0.99, 0.99, 0.99)[stage - 1]
        v = (r - r0) / (far - r0)
        rng = np.random.default_rng(3)
        big = lerp1(np.linspace(0, 1, 200), 8, 9)
        big = (big - big.min()) / (big.max() - big.min())
        prof = lambda c: 0.30 + 0.70 * big[int(c * 199) % 200] ** 1.3
        back = flames(ang, v, stage, 91, 15, prof, 0.03, bend=0.012, fat=1.0, wrap=True)
        front = flames(ang, v, stage, 64, 25, lambda c: 0.66 * prof(c), 0.02, bend=0.01, fat=1.0, wrap=True)
        px = over(back, front)
        if stage == 1:
            core = np.clip((r0 * 1.9 - r) / 0.05, 0, 1)
            px = over(px, np.dstack([core, core * 0.97, core * 0.86, core]))
        save(f"Bloom_{stage}", px)


def plume():
    x, y = grid(512, 1024)
    for stage in range(1, 5):
        v = (0.985 - y) / 0.985
        # it narrows as it climbs, and snakes
        mid = 0.5 + 0.07 * np.sin(v * 8 + stage * 0.8) * v
        u = (x - mid) / (0.94 - 0.34 * np.clip(v, 0, 1)) + 0.5
        peak = lambda c: np.clip(1 - abs(c - 0.5) * 2.15, 0, 1) ** 0.85
        back = flames(u, v, stage, 21, 9, peak, 0.0, bend=0.10, fat=1.7)
        front = flames(u, v, stage, 44, 12, lambda c: 0.66 * peak(c), 0.0, bend=0.08, fat=1.5)
        save(f"Plume_{stage}", over(back, front))


def horn():
    x, y = grid(768, 768)
    X, Y = (x - 0.50) * 2, (y - 0.43) * 2
    r, th = np.hypot(X, Y), np.arctan2(Y, X)
    turns, a, b = 1.45, 0.115, 0.222  # a log spiral, from the eye out to the root
    for stage in range(1, 5):
        out = np.zeros(x.shape + (4,))
        for k in range(-1, 3):  # inner turns first
            t = th + 2 * np.pi * k
            u = t / (2 * np.pi * turns)
            R = a * np.exp(b * np.clip(t, 0, 2 * np.pi * turns))
            wide = R * 0.98
            v = (R - r) / wide
            on = ((u > 0) & (u < 1)).astype(np.float32)
            prof = lambda c: np.clip(c / 0.25, 0, 1) ** 0.5 * np.clip((1 - c) / 0.3, 0, 1) ** 0.7
            back = flames(1 - u, v, stage, 17, 24, lambda c: 0.98 * prof(1 - c), 0.10, fat=2.0, inside=on)
            front = flames(1 - u, v, stage, 29, 34, lambda c: 0.6 * prof(1 - c), 0.07, fat=1.8, inside=on)
            out = over(out, over(back, front))
        save(f"Horn_{stage}", out)


def lick():
    n, cell = 4, 256
    sheet = np.zeros((n * cell * SS, n * cell * SS, 4))
    x, y = grid(cell, cell)
    for f in range(n * n):
        t = f / (n * n - 1)
        size = np.interp(t, [0, 0.25, 0.6, 1], [0.45, 0.95, 1.0, 0.8])
        v = (0.90 - y) / (0.82 * size)
        mid = 0.5 + 0.10 * np.sin(v * 5 - t * 7) * np.clip(v, 0, 1)
        wide = 0.50 * size * (1 - 0.15 * t)
        u = (x - mid) / wide
        body = np.sqrt(np.clip(v, 0, 1)) * np.exp(-2.1 * np.clip(v, 0, 1)) * 1.5  # a drop: round foot, long point
        edge = np.abs(u) / np.maximum(body, 1e-3)
        n2 = lerp2(u * 0.5 + 0.5, np.clip(v * 0.5 + 0.5 - t * 0.5, 0, 1), 7, 7, 7)
        tone = np.clip(0.55 * edge + 0.42 * np.clip(v, 0, 1) + (n2 - 0.5) * 0.5 + 0.42 * t - 0.16, 0, 1)
        k = tone * 7
        tone = (np.floor(k) + np.clip((k % 1 - 0.6) / 0.4, 0, 1)) / 7
        rgb = np.stack([np.interp(tone, RAMP[:, 0], RAMP[:, c]) for c in (1, 2, 3)], -1) / 255
        a = np.clip((1 - edge) / 0.12, 0, 1) * (v > 0) * (v < 1)
        a *= np.clip((n2 - (1.15 * t - 0.45) * (0.4 + np.clip(v, 0, 1))) / 0.06, 0, 1)
        i, j = divmod(f, n)
        c = cell * SS
        sheet[i * c:(i + 1) * c, j * c:(j + 1) * c] = np.dstack([rgb * a[..., None], a])
    save("Lick", sheet)


for job in (slash, wall, bloom, plume, horn, lick):
    job()
