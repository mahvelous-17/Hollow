# Bellwether's fire, simulated: hot gas that rises, curls and burns out (a stable-fluids solver with
# combustion and vorticity confinement), shaded by temperature.
#
#   python tools/ui_art/bellwether_flames.py <out dir> [only]
#
#   strip   Flame1..14.png   1024 x 512, tiles left to right: burning gas streaming
#           up off a line; in the last six the fuel is gone and it lifts off and burns out. blender/bellwether_fx_kit.py's cuts, rings and pillars wear it.
#   ball    FireBall.png    8 x 8 frames: a burst that swells, rolls over and goes out
#   lick    FireLick.png    8 x 8 frames: one tongue of fire that catches, licks and lets go
#   char    Char.png + Char_glow.png    1024 x 1024: a burnt patch of road, embers still in its cracks
#           (and White.png, the flames' glow mask)
import os, sys
import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates, gaussian_filter
from scipy.spatial import cKDTree

OUT, ONLY = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else ""
os.makedirs(OUT, exist_ok=True)
sstep = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))


class Fluid:
    """y runs up; both axes wrap (keep the fire away from the top)."""

    def __init__(s, h, w, seed):
        s.h, s.w, s.rng = h, w, np.random.default_rng(seed)
        s.u, s.v, s.t = (np.zeros((h, w), np.float32) for _ in range(3))
        s.Y, s.X = np.mgrid[0:h, 0:w].astype(np.float32)
        kx, ky = np.fft.rfftfreq(w) * 2 * np.pi, np.fft.fftfreq(h)[:, None] * 2 * np.pi
        s.kx, s.ky, s.k2 = kx, ky, kx ** 2 + ky ** 2; s.k2[0, 0] = 1

    def noise(s, scale, k=1):
        n = gaussian_filter(s.rng.standard_normal((s.h, s.w)), scale, mode="wrap"); return (n / n.std() * k).astype(np.float32)

    def step(s, dt, lift, curl, cool, drag=0.0):
        back = [s.Y - dt * s.v, s.X - dt * s.u]
        s.u, s.v, s.t = (map_coordinates(f, back, order=1, mode="grid-wrap") for f in (s.u, s.v, s.t))
        s.t = np.clip(s.t - dt * cool * (0.25 + s.t ** 2), 0, None)
        s.v += dt * lift * s.t
        dx = lambda f: (np.roll(f, -1, 1) - np.roll(f, 1, 1)) / 2
        dy = lambda f: (np.roll(f, -1, 0) - np.roll(f, 1, 0)) / 2
        w = dx(s.v) - dy(s.u); a = np.abs(w); gx, gy = dx(a), dy(a); m = np.hypot(gx, gy) + 1e-4
        s.u += dt * curl * gy / m * w; s.v -= dt * curl * gx / m * w
        U, V = np.fft.rfft2(s.u), np.fft.rfft2(s.v); d = (s.kx * U + s.ky * V) / s.k2
        s.u = np.fft.irfft2(U - s.kx * d, (s.h, s.w)).astype(np.float32) * (1 - drag * dt)
        s.v = np.fft.irfft2(V - s.ky * d, (s.h, s.w)).astype(np.float32) * (1 - drag * dt)


STOPS = np.array([0, .16, .34, .55, .78, 1.0])
RAMP = np.array([(70, 6, 2), (168, 22, 4), (236, 66, 8), (255, 126, 20), (255, 188, 66), (255, 238, 176)], float)


def shade(t):
    """Temperature to colour and cover: dark red skin, orange body, a pale heart."""
    t = np.clip(t, 0, 1); return np.stack([np.interp(t, STOPS, RAMP[:, i]) for i in range(3)], -1), sstep(0.07, 0.26, t)


def rgba(t, alpha=1.0):
    c, a = shade(t); return Image.fromarray(np.dstack([c, a * alpha * 255]).clip(0, 255).astype(np.uint8)[::-1], "RGBA")


def strip():
    F = Fluid(320, 512, 5); base = sstep(26, 10, F.Y); n = 0
    fuel = [F.noise((3, k)) for k in (16, 11, 9, 13, 7)]
    for i in range(190 + 14 * 7):
        out = i >= 190 + 7 * 7                                                              # the fuel is cut: it lifts off and burns out
        g = sum(np.roll(f[8:9], int(i * v), 1) for f, v in zip(fuel, (0.9, -1.3, 2.1, -0.4, 0.2))) / 2.2
        F.t = F.t * (1 - 0.10 * base) if out else np.maximum(F.t, base * np.clip(0.62 + 0.75 * g, 0, 1.25)); F.v = np.where(F.Y < 22, F.v * 0.7 + 1.0 + 0.9 * g, F.v)
        F.v *= 1 - 0.25 * sstep(250, 300, F.Y); F.t *= 1 - 0.5 * sstep(235, 290, F.Y)
        F.step(1.0, 0.20, 0.30, 0.036 if out else 0.021, 0.012)
        if i >= 190 and (i - 190) % 7 == 0:
            n += 1; t = np.roll(F.t, -12, 0)[:256]
            t = np.pad(t, ((0, 0), (8, 8)), "wrap"); big = np.asarray(Image.fromarray(t).resize((1024 + 32, 512), Image.BICUBIC))[:, 16:-16]
            Y = np.linspace(0, 1, 512)[:, None]; big = np.clip(big * 1.02, 0, 1) * (1 - sstep(0.50, 0.97, Y)) 
            rgba(big).save(f"{OUT}/Flame{n}.png")


def sheet(frames, name):
    S = Image.new("RGBA", (1024, 1024))
    for i, f in enumerate(frames): S.paste(f.resize((128, 128), Image.LANCZOS), (i % 8 * 128, i // 8 * 128))
    # colour bleeds under the clear pixels, or the edges filter to black
    a = np.asarray(S).astype(np.float32); w = a[..., 3:] / 255; k = np.dstack([gaussian_filter(a[..., i] * w[..., 0], 4) for i in range(3)]) / (gaussian_filter(w[..., 0], 4)[..., None] + 1e-3)
    S = np.dstack([np.where(w > 0.02, a[..., :3], k), a[..., 3]]).clip(0, 255).astype(np.uint8); Image.fromarray(S, "RGBA").save(f"{OUT}/{name}.png")


def ball():
    F = Fluid(384, 384, 11); X, Y = F.X - 192, F.Y - 168; r = np.hypot(X, Y) + 1; th = np.arctan2(Y, X); out = []
    lobes = 1 + .10 * np.sin(3 * th + 1) + .09 * np.sin(7 * th + 2.2) + .07 * np.sin(12 * th + .4)
    F.t = 1.7 * sstep(44, 26, r / lobes) * (1 + 0.25 * F.noise(5))
    p = gaussian_filter(F.rng.standard_normal((384, 384)), 9, mode="wrap"); p /= p.std(); gy, gx = np.gradient(p); F.u, F.v = (24 * gy).astype(np.float32), (-24 * gx).astype(np.float32)
    for i in range(128):
        # the pressure solve allows no swelling, so the blast itself carries the gas outward
        k = 5.2 * np.exp(-i / 11.0) * np.clip(r / 60, 0, 1.2) * lobes
        F.t = map_coordinates(F.t, [F.Y - k * Y / r, F.X - k * X / r], order=1) * (1 + 0.045 * np.exp(-i / 11.0))
        F.step(1.0, 0.05, 0.36, 0.0105 + 0.012 * i / 128, 0.012)
        hollow = 1 - 0.55 * sstep(20, 100, i) * sstep(70, 10, r)                        # it burns out from the middle
        if i % 2 == 0: out.append(rgba(np.clip(F.t * hollow, 0, 1) * (1 - sstep(170, 189, np.maximum(abs(F.X - 192), abs(F.Y - 192)))), 1 - sstep(104, 127, i)))
    sheet(out, "FireBall")


def lick():
    F = Fluid(420, 256, 23); out = []
    for i in range(250):
        on = sstep(0, 16, i) * (1 - 0.35 * sstep(140, 175, i)) * (1 - sstep(185, 215, i)); x = 128 + 10 * np.sin(i * .09) + 6 * np.sin(i * .21 + 1)
        d = np.hypot((F.X - x) / 1.5, F.Y - 34); src = on * sstep(34, 12, d); F.t = np.maximum(F.t, 1.3 * src * (0.85 + 0.15 * np.sin(i * .7)))
        F.v += 0.55 * src; F.u += 0.10 * F.noise(13); F.u += -0.020 * (F.X - 128) / 40 * np.exp(-((F.X - 128) / 70) ** 2)
        F.step(1.0, 0.17, 0.30, 0.024, 0.012)
        if i >= 104 and i % 2 == 0 and len(out) < 64:
            t = np.pad(np.clip(F.t[:256], 0, 1), 0) * (1 - sstep(170, 250, F.Y[:256, :1])) * sstep(12, 48, F.Y[:256, :1]); out.append(rgba(t, sstep(98, 116, i) * (1 - sstep(212, 230, i))))
    sheet(out, "FireLick")


def char():
    N = 1024; Y, X = np.mgrid[0:N, 0:N] / N * 2 - 1; rng = np.random.default_rng(3)
    f = lambda s, k: (lambda n: n / n.std())(gaussian_filter(np.random.default_rng(k).standard_normal((N, N)), s))
    r = np.hypot(X, Y); th = np.arctan2(Y, X); edge = .70 + .05 * np.sin(5 * th + .6) + .05 * np.sin(9 * th + 2) + .04 * np.sin(17 * th) + .05 * f(24, 1)
    wx, wy = X + .018 * f(16, 2), Y + .018 * f(16, 4)
    P = rng.uniform(-1, 1, (300, 2)); d, _ = cKDTree(P).query(np.stack([wx, wy], -1).reshape(-1, 2), 2, workers=-1); gap = (d[:, 1] - d[:, 0]).reshape(N, N)
    crack = np.exp(-(gap / .010) ** 2); wide = np.exp(-(gap / .032) ** 2)
    heat = np.clip(1.25 - r / (edge * .92), 0, 1) ** .8 * sstep(-1.2, .8, f(40, 7) + .6 * (1 - r))
    soot = sstep(edge + .10, edge - .26, r) * (.86 + .10 * f(3, 8).clip(-1, 1)); ash = sstep(.7, 1.9, f(5, 9)) * .5
    c = np.array([16, 13, 12]) * (1 + .25 * f(2, 10)[..., None]) + ash[..., None] * np.array([70, 64, 60]) * sstep(.2, .7, r)[..., None]
    h = np.clip(crack + .30 * wide * heat, 0, 1) * heat; hc, _ = shade(.22 + .55 * h); c = c * (1 - h[..., None]) + hc * h[..., None]
    a = np.clip(soot + h, 0, 1) * (1 - sstep(.90, .99, r))
    Image.fromarray(np.dstack([c, a * 255]).clip(0, 255).astype(np.uint8), "RGBA").save(f"{OUT}/Char.png")
    Image.fromarray((h * 255).astype(np.uint8)).convert("RGB").save(f"{OUT}/Char_glow.png")
    Image.new("RGB", (64, 64), (255, 255, 255)).save(f"{OUT}/White.png")               # the flames glow all over


for fn in (strip, ball, lick, char):
    if not ONLY or fn.__name__ == ONLY: fn()
