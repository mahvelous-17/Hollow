# Bellwether's fire in three dimensions, rendered to flipbooks: burning gas in a fast stream that
# licks, twists and tears apart. Original art for Hollow.
#
#   python tools/ui_art/bellwether_fire_volume.py <out dir> [name ...]        (numpy, pillow, scipy)
#
#   Tongue1..3   one flame, thrown upward from the bottom of the frame. Alive, then torn off and burning out
#
# Each is 4 x 4 frames of 256, played once. A flame is a block of gas, not a drawing: tongues of heat
# pushed about by turbulence that streams along them, thinned out from the tips down. Each frame is
# looked through from front to back: hot gas shines, cooling gas turns red and then to soot that hides
# what is behind it. That is what gives a flat particle its depth.
import os, sys
import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates, gaussian_filter

OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
F = np.float32
SIZE, DEEP = 256, 40
RAMP = np.array([  # heat, colour
    (0.00, 10, 4, 8), (0.16, 44, 7, 9), (0.32, 138, 17, 7), (0.48, 226, 58, 8), (0.64, 255, 122, 16),
    (0.78, 255, 188, 58), (0.90, 255, 234, 150), (1.00, 255, 250, 224)], float)

N = 64
_r = np.random.default_rng(1)
NOISE = []
for k in range(4):  # four blocks of smooth noise that repeat
    q = gaussian_filter(_r.standard_normal((N, N, N)).astype(F), 2.6, mode="wrap"); NOISE.append(q / q.std() * .5)


def noise(k, p, scale):
    """p: 3 x points. One lump of noise is about 6 / scale across."""
    return map_coordinates(NOISE[k % 4], p * scale, order=1, mode="grid-wrap")


def look(heat, soot):
    """Front to back through a block of gas: x, y up, z away from the eye."""
    nz = heat.shape[2]
    rgb = np.zeros((SIZE, SIZE, 3)); clear = np.ones((SIZE, SIZE))
    for k in range(nz):
        t = np.clip(heat[:, :, k].T[::-1], 0, 1); q = np.clip(soot[:, :, k].T[::-1], 0, 1)
        a = 1 - np.exp(-q * (9 + 16 * t ** 2) / nz)  # the cool skin is thin, so the hot middle glows through it
        bands = np.floor(t * 9) / 9 + np.clip((t * 9 % 1 - .3) / .7, 0, 1) / 9  # a little of the painted look
        col = np.stack([np.interp(bands, RAMP[:, 0], RAMP[:, i]) for i in (1, 2, 3)], -1) / 255
        rgb += (clear * a)[..., None] * col * (1 + 2.2 * t ** 2)[..., None]; clear *= 1 - a * (1 - .3 * t)
    return rgb, 1 - clear


def sheet(name, frames):
    size = 256; im = np.zeros((size * 4, size * 4, 4))
    edge = np.clip(np.minimum.outer(np.minimum(np.arange(size), np.arange(size)[::-1]), np.full(size, 999)) / 10, 0, 1); edge = edge * edge.T
    for i, (rgb, a) in enumerate(frames):
        a = np.clip((a - .04) * 1.12, 0, 1)
        col = rgb / np.maximum(a, .06)[..., None]; col = np.clip(col / np.maximum(col.max(-1, keepdims=True), 1), 0, 1)
        solid = a > .1  # colour runs on under the clear part, so that no dark fringe shows
        for _ in range(3):
            w = gaussian_filter(solid.astype(float), 5); b = np.stack([gaussian_filter(col[..., k] * solid, 5) for k in range(3)], -1) / np.maximum(w, 1e-4)[..., None]
            col = np.where(solid[..., None], col, b); solid = solid | (w > .01)
        y, x = divmod(i, 4); im[y * size:(y + 1) * size, x * size:(x + 1) * size] = np.dstack([col, a * edge])
    Image.fromarray((im * 255).clip(0, 255).astype(np.uint8)).save(f"{OUT}/{name}.png"); print(name, flush=True)


def grid(x0, x1, y0, y1, z0, z1):
    f = lambda a, b, n: np.linspace(a, b, n, dtype=F)
    return np.stack(np.meshgrid(f(x0, x1, SIZE), f(y0, y1, SIZE), f(z0, z1, DEEP), indexing="ij"))


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def burn(along, off, tear, age):
    """Heat and soot. along: 0 root to 1 tip; off: how far out of the tongue, 1 at its skin; tear: noise."""
    thin = smooth(.38, 1.12, age)  # it burns out: the turbulence eats it, and it lets go of its root
    body = 1 - off - tear * (.25 + .75 * np.clip(along, 0, 1.2)) * (.9 + .9 * thin) - .55 * thin ** 1.5 - .9 * thin * smooth(.45 * thin + .05, 0, along)
    heat = np.clip(body * 1.35, 0, 1) ** 1.15 * (1.22 - .58 * np.clip(along, 0, 1)) * (1 - .5 * thin) + .14
    soot = smooth(0, .4, body)
    return np.where(soot > 0, heat, 0), soot


def tongue(name, seed):
    rng = np.random.default_rng(seed); P = grid(-.62, .62, -.04, 1.2, -.4, .4); frames = []
    tongues = [(0, 0, 1.0, .25, rng.uniform(0, 9))] + [(rng.uniform(.10, .2) * sx, rng.uniform(-.14, .14), rng.uniform(.5, .78), rng.uniform(.13, .18), rng.uniform(0, 9)) for sx in (-1, 1, rng.choice([-1, 1]))]
    o = rng.uniform(0, 60, 3)[:, None, None, None].astype(F)
    for i in range(16):
        age = i / 15; t = i * .085
        flow = np.stack([P[0], P[1] * .62 - t * 1.25, P[2]]) + o
        w = smooth(0, .55, P[1])
        q = P.copy()
        for a, k in ((0, 0), (2, 1)):  # pushed aside by big slow swirls, then by small quick ones
            q[a] += w * (.17 * noise(k, flow, 9) + .075 * noise(k + 2, flow * 1.0, 22))
        q[1] += .10 * noise(2, flow, 12) * w
        tear = .5 + .8 * noise(3, flow * np.array([1, .45, 1], F)[:, None, None, None], 20) + .42 * noise(1, flow * np.array([1, .5, 1], F)[:, None, None, None], 42)
        heat, soot = np.zeros(P.shape[1:], F), np.zeros(P.shape[1:], F)
        grow = smooth(-.18, .3, age)
        for x, z, tall, fat, ph in tongues:
            h = tall * grow * 1.12; al = q[1] / h
            sway = .09 * np.sin(al * 3.2 - t * 7 + ph) * np.clip(al, 0, 1)
            wide = fat * (.62 + .6 * np.sin(np.clip(al / .5, 0, 1) * np.pi / 2)) * np.clip(1.03 - al, .001, 1) ** .75
            off = np.sqrt((q[0] - x * (1 + .5 * al) - sway) ** 2 + (q[2] - z) ** 2) / wide + 4 * np.clip(-al, 0, 1) + 9 * np.clip(al - 1, 0, 1)
            hh, ss = burn(al, off, tear, age); heat, soot = (heat ** 3 + hh ** 3) ** (1 / 3), 1 - (1 - soot) * (1 - ss)
        root = smooth(0, .16, P[1] - .5 * P[0] ** 2 - .5 * P[2] ** 2 + .05 * noise(0, flow, 14))
        frames.append(look(heat, soot * root))
    sheet(name, frames)


JOBS = {"Tongue1": (tongue, 3), "Tongue2": (tongue, 11), "Tongue3": (tongue, 29)}
for n in sys.argv[2:] or JOBS: JOBS[n][0](n, JOBS[n][1])
