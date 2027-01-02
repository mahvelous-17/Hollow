"""The effects of the skill tree screen: light that moves, in white, so that the game gives it any colour.

  python3 tools/ui_art/fx.py assets/ui

  fx_burst.png  1024 x 1024  a skill is taken: a burst that tears itself apart, 4 x 4 frames of 256
  fx_bits.png   1024 x 1024  Ring (a torn shock ring), Swirl (light running round), Glint, Streak, Mote, Shards
"""
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/ui"
TAU = np.pi * 2


def noise(n, slope, seed):
    """Soft noise, 0 to 1, that repeats at its sides."""
    f = np.fft.rfft2(np.random.default_rng(seed).normal(size=(n, n)))
    k = np.hypot(np.fft.fftfreq(n)[:, None], np.fft.rfftfreq(n)[None]) * n
    k[0, 0] = 1
    a = np.fft.irfft2(f * np.where(k < 2, 0, k ** -slope), (n, n))
    return np.clip(0.5 + a / a.std() * 0.2, 0, 1)


N = 512
FLOW, FINE, BIG = gaussian_filter(noise(N, 2.9, 3), 2.5, mode="wrap"), noise(N, 1.35, 5), noise(N, 1.8, 6)


def at(tex, x, y):
    return map_coordinates(tex, [y * N, x * N], order=1, mode="grid-wrap")


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def grid(n, k=2):
    y, x = np.mgrid[0:n * k, 0:n * k] / (n * k) * 2 - 1 + 1 / (n * k)
    return x, y


def small(a, k=2):
    return a.reshape(a.shape[0] // k, k, a.shape[1] // k, k).mean((1, 3))


def curl(x, y, scale, seed=0.0):
    """A flow without sources: what drifts in it winds into strands and never heaps up."""
    u, v, e = x * scale + seed, y * scale + seed * 1.7, 1.5 / N
    return (at(FLOW, u, v + e) - at(FLOW, u, v - e)) * N / 24, (at(FLOW, u - e, v) - at(FLOW, u + e, v)) * N / 24


def splat(x, y, w, n):
    """Specks of light on a picture from -1 to 1, each shared between the four pixels it lies on."""
    fx, fy = (x + 1) * n / 2 - 0.5, (y + 1) * n / 2 - 0.5
    ix, iy = np.floor(fx).astype(int), np.floor(fy).astype(int)
    fx, fy, out = fx - ix, fy - iy, np.zeros(n * n)
    for dx, dy, k in ((0, 0, (1 - fx) * (1 - fy)), (1, 0, fx * (1 - fy)), (0, 1, (1 - fx) * fy), (1, 1, fx * fy)):
        ok = (ix + dx >= 0) & (ix + dx < n) & (iy + dy >= 0) & (iy + dy < n)
        out += np.bincount((iy + dy)[ok] * n + (ix + dx)[ok], (w * k)[ok], n * n)
    return out.reshape(n, n)


def burst():
    sheet, n, count = np.zeros((1024, 1024)), 512, 420000
    rng = np.random.default_rng(2)
    a = rng.uniform(0, TAU, count)
    reach = at(BIG, 0.5 + np.cos(a) * 0.9, 0.5 + np.sin(a) * 0.9)  # some directions are flung further
    fine = at(FINE, 0.5 + np.cos(a) * 1.3, 0.5 + np.sin(a) * 1.3)
    go = (0.35 + 0.9 * np.clip(reach * 1.5 - 0.25, 0, 1)) * (0.55 + 0.45 * rng.uniform(size=count) ** 0.35)
    x, y = np.cos(a) * 0.05, np.sin(a) * 0.05
    weight = 0.25 + 2.2 * np.clip(fine * 2 - 0.7, 0, 1) ** 2
    life = rng.uniform(0.6, 1.3, count)
    gy, gx = np.mgrid[0:n, 0:n] / n * 2 - 1 + 1 / n
    r = np.hypot(gx, gy)
    steps = 5
    for i in range(16):
        light = np.zeros((n, n))
        for j in range(steps):
            t = (i + j / steps) / 16
            push = 4.1 * (np.exp(-4.6 * t) + 0.045) / 16 / steps
            cu, cv = curl(x, y, 0.9, 0.2)
            turn = (0.55 + 1.1 * t) / 16 / steps
            x, y = x + np.cos(a) * go * push + cu * turn, y + np.sin(a) * go * push + cv * turn
            light += splat(x, y, weight * np.clip((life - t) / 0.35, 0, 1), n) / steps
        t = (i + 0.5) / 16
        light *= n * n / count * 0.05
        f = 1 - np.exp(-(light * 1.5 + gaussian_filter(light, 2.5) * 1.1 + gaussian_filter(light, 12) * 1.2))
        f = 1 - (1 - f) * (1 - np.clip(np.exp(-(r / (0.07 + 0.32 * (1 - t) ** 3)) ** 2) * (1 - t) ** 3, 0, 1))
        f = small(f * smooth(1.0, 0.84, r) * (1 - smooth(0.8, 1.04, t)))
        sheet[i // 4 * 256:i // 4 * 256 + 256, i % 4 * 256:i % 4 * 256 + 256] = f
    save(sheet, "fx_burst")


def silk(x, y, w, time, scale, seed, n=1024, gain=0.05):
    """Specks that drift in the flow for a while and leave their trails."""
    light = np.zeros((n, n))
    for _ in range(26):
        cu, cv = curl(x, y, scale, seed)
        x, y = x + cu * time / 26, y + cv * time / 26
        light += splat(x, y, w, n) / 26
    light *= n * n / len(x) * gain
    return 1 - np.exp(-(light * 1.3 + gaussian_filter(light, 4) * 0.9 + gaussian_filter(light, 18) * 0.9))


def bits():
    sheet, count = np.zeros((1024, 1024)), 500000
    rng = np.random.default_rng(5)
    # a shock ring: a clean edge, with silk drawn out behind it
    x, y = grid(512)
    r = np.hypot(x, y)
    a = rng.uniform(0, TAU, count)
    behind = rng.exponential(0.055, count)
    w = np.exp(-behind / 0.12) * (0.3 + 1.8 * np.clip(at(BIG, 0.5 + np.cos(a), 0.5 + np.sin(a)) * 2 - 0.6, 0, 1))
    f = silk(np.cos(a) * (0.84 - behind), np.sin(a) * (0.84 - behind), w, 0.3, 1.1, 0.4, gain=0.045)
    f = 1 - (1 - f) * (1 - 0.75 * np.exp(-((r - 0.855) / 0.006) ** 2) - 0.2 * np.exp(-((r - 0.855) / 0.035) ** 2))
    sheet[:512, :512] = small(f * smooth(1, 0.94, r))
    # light that runs round: two heads with long tails of silk
    back = rng.uniform(0, 1, count) ** 1.5
    first = np.arange(count) % 3 > 0
    a = np.where(first, 0.5, 3.7) - back * np.where(first, 3.0, 2.2)
    rad = 0.8 + rng.normal(size=count) * (0.006 + 0.05 * back) - 0.03 * back
    nose = smooth(0, 0.03, back)
    f = silk(np.cos(a) * rad, np.sin(a) * rad, (1 - back) ** 1.4 * nose * np.where(first, 1, 1.3), 0.16, 1.0, 0.1, gain=0.03)
    sheet[:512, 512:] = small(f * smooth(1, 0.95, r))
    # a glint: what a lens makes of a point of light
    x, y = grid(256)
    r = np.hypot(x, y)
    f = np.exp(-(r / 0.06) ** 2) * 1.5 + 0.35 * np.exp(-r / 0.13)
    for u, v, long in ((x, y, 0.24), (y, x, 0.17)):
        f += np.exp(-np.abs(u) / long) * np.exp(-(v / (0.016 * np.exp(-np.abs(u) * 1.5) + 0.003)) ** 2)
    for u, v in ((x + y, x - y), (x - y, x + y)):
        f += 0.3 * np.exp(-np.abs(u) / 0.11) * np.exp(-(v / 0.018) ** 2)
    sheet[512:768, :256] = small(np.clip(f, 0, 1) * smooth(1, 0.7, r))
    # a mote: soft, with a bright heart
    f = np.exp(-(r / 0.16) ** 2) + 0.42 * np.exp(-(r / 0.42) ** 2)
    sheet[512:768, 256:512] = small(np.clip(f, 0, 1) * smooth(1, 0.75, r))
    # a spark in flight, its head at the right
    yy, xx = np.mgrid[0:128, 0:1024]
    u, v = (xx + 0.5) / 1024, (yy + 0.5) / 64 - 1
    wide = 0.02 + 0.2 * smooth(0, 0.9, u) * np.sqrt(np.clip(1 - ((u - 0.86) / 0.1) ** 2, 0, 1) * (u > 0.86) + (u <= 0.86))
    f = np.exp(-(v / wide) ** 2) * u ** 1.6 * smooth(0.97, 0.9, u) + 0.35 * np.exp(-(v / 0.38) ** 2) * u ** 2.5 * smooth(1, 0.85, u)
    sheet[512:576, 512:] = small(np.clip(f, 0, 1) * smooth(1, 0.7, np.abs(v)))
    # four shards of crystal, lit from one side
    rng = np.random.default_rng(8)
    for i in range(4):
        x, y = grid(128, 4)
        angle = np.sort(rng.uniform(0, TAU / 5, 5) * 0.8 + np.arange(5) * TAU / 5)
        p = np.stack([np.cos(angle) * 0.42, np.sin(angle) * 0.9], 1) * rng.uniform(0.75, 1, (5, 1))
        mid, body, rims = np.array([rng.uniform(-0.1, 0.1), rng.uniform(-0.25, 0.25)]), np.zeros_like(x), np.zeros_like(x)
        for k in range(5):
            a0, b0 = p[k], p[(k + 1) % 5]
            side = lambda m, n: (n[0] - m[0]) * (y - m[1]) - (n[1] - m[1]) * (x - m[0])
            inside = (side(a0, b0) >= 0) & (side(b0, mid) >= 0) & (side(mid, a0) >= 0)
            far = side(a0, b0) / np.hypot(*(b0 - a0))
            body[inside] = (0.28 + 0.6 * rng.uniform()) + 0.0 * far[inside]
            rims[inside] = np.exp(-far[inside] / 0.03)
        sheet[576 + 64:576 + 192, 512 + i * 128:640 + i * 128] = small(np.clip(body + rims * 0.7, 0, 1), 4)
    save(sheet, "fx_bits")


def save(a, name):
    a = np.clip(a, 0, 1)
    rgba = np.dstack([np.full(a.shape + (3,), 255, np.uint8), (a * 255 + 0.5).astype(np.uint8)])
    Image.fromarray(rgba, "RGBA").save(f"{OUT}/{name}.png", optimize=True)


if __name__ == "__main__":
    burst()
    bits()
