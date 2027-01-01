# Bellwether's fire: burning gas simulated in three dimensions and rendered to flipbooks. Original art for Hollow.
#
#   python tools/ui_art/bellwether_fire_sim.py <out dir> [name ...]        (numpy, scipy, numba, pillow)
#
#   Billow1..3   fire thrown from a point: it rolls, breaks up, rises, and goes out through red to smoke
#   Lick1..3     a ragged bed of fire that climbs and lets go of its root
#
# Each is 4 x 4 frames of 256, played once. Fuel burns to heat, heat expands and rises, the swirls it makes
# are kept alive, and the gas cools through white-yellow, orange and red to soot, as real fire does.
import os, sys
import numpy as np
from numba import njit, prange
from PIL import Image
from scipy import fft
from scipy.ndimage import gaussian_filter, zoom

OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
Q = float(os.environ.get("Q", "1"))  # below 1 is a quick draft
NX, NY, NZ = (int(round(n * Q / 8)) * 8 for n in (160, 72, 216))  # across, deep, up
H = 1 / NX  # the picture is one unit wide and high; the gas has room above it
F = np.float32


@njit(parallel=True, fastmath=True, cache=True)
def back(f, u, v, w, dt, h):
    """Carry f along with the wind. Sharp (Catmull-Rom) but never above or below what was there."""
    nx, ny, nz = f.shape; out = np.empty_like(f)
    for i in prange(nx):
        c = np.empty((3, 4), np.float32)
        for j in range(ny):
            for k in range(nz):
                x = min(max(i - dt * u[i, j, k] / h, 0.), nx - 1.001); y = j - dt * v[i, j, k] / h; z = min(max(k - dt * w[i, j, k] / h, 0.), nz - 1.001)
                x0 = int(x); y0 = int(np.floor(y)); z0 = int(z)
                for a, t in ((0, x - x0), (1, y - y0), (2, z - z0)):
                    c[a, 0] = -.5 * t + t * t - .5 * t ** 3; c[a, 1] = 1 - 2.5 * t * t + 1.5 * t ** 3
                    c[a, 2] = .5 * t + 2 * t * t - 1.5 * t ** 3; c[a, 3] = -.5 * t * t + .5 * t ** 3
                s = 0.; lo = 1e9; hi = -1e9
                for a in range(4):
                    ia = min(max(x0 + a - 1, 0), nx - 1)
                    for b in range(4):
                        jb = (y0 + b - 1) % ny; wa = c[0, a] * c[1, b]
                        for d in range(4):
                            q = f[ia, jb, min(max(z0 + d - 1, 0), nz - 1)]; s += wa * c[2, d] * q
                            if 0 < a < 3 and 0 < b < 3 and 0 < d < 3:
                                lo = min(lo, q); hi = max(hi, q)
                out[i, j, k] = min(max(s, lo), hi)
    return out


def d(f, a):
    return (np.roll(f, -1, a) - np.roll(f, 1, a)) / (2 * H)


kx, ky, kz = (2 * np.pi * fft.fftfreq(n, H) for n in (NX, NY, NZ)); kz = kz[:NZ // 2 + 1]
sx, sy, sz = (np.sin(k * H) / H for k in (kx, ky, kz))
K2 = (sx[:, None, None] ** 2 + sy[None, :, None] ** 2 + sz[None, None, :] ** 2).astype(F); K2[K2 < 1e-3] = 1e9


def project(u, v, w, swell):
    """Take out whatever would squeeze the gas, but let burning gas swell."""
    div = d(u, 0) + d(v, 1) + d(w, 2) - swell
    p = fft.irfftn(-fft.rfftn(div, workers=4) / K2, s=div.shape, workers=4).astype(F)
    return u - d(p, 0), v - d(p, 1), w - d(p, 2)


def swirl_noise(rng, size):
    """A random wind without sources, its lumps `size` across."""
    a = [gaussian_filter(rng.standard_normal((NX, NY, NZ)).astype(F), size / H / 3, mode="wrap") for _ in range(3)]
    c = [d(a[2], 1) - d(a[1], 2), d(a[0], 2) - d(a[2], 0), d(a[1], 0) - d(a[0], 1)]
    s = np.sqrt(sum((q ** 2).mean() for q in c)); return [q / s for q in c]


X, Y, Z = np.meshgrid((np.arange(NX) + .5) * H - .5, (np.arange(NY) + .5) * H - NY * H / 2, (np.arange(NZ) + .5) * H, indexing="ij")
X, Y, Z = X.astype(F), Y.astype(F), Z.astype(F)
WALL = np.clip(np.minimum(np.minimum(X + .5, .5 - X), np.minimum(NZ * H - Z, Z + .03)) / .05, 0, 1)

RAMP = np.array([  # heat, colour: soot, dull red, orange, yellow, and only the hottest is pale
    (0.00, 16, 10, 12), (0.14, 40, 12, 10), (0.27, 120, 20, 6), (0.42, 214, 62, 6), (0.58, 250, 118, 12),
    (0.76, 255, 164, 30), (0.93, 255, 202, 74), (1.10, 255, 232, 150)], float)


def look(T, S, thick):
    """Through the block of gas from front to back: hot gas shines, cold soot only hides."""
    T, S = T[:, :, :NX], S[:, :, :NX]; rgb = np.zeros((NX, NX, 3)); clear = np.ones((NX, NX))
    for j in range(NY):
        t = np.clip(T[:, j].T[::-1], 0, 1.1); s = np.clip(S[:, j].T[::-1], 0, 2)
        a = 1 - np.exp(-(s * .9 + 26 * np.clip(t - .1, 0, 1) ** 1.3) * thick / NY)
        col = np.stack([np.interp(t, RAMP[:, 0], RAMP[:, i]) for i in (1, 2, 3)], -1) / 255
        rgb += (clear * a)[..., None] * col; clear *= 1 - a
    return rgb, 1 - clear


def burn(name, seed, kind):
    rng = np.random.default_rng(seed)
    u, v, w, T, Y_, S = (np.zeros((NX, NY, NZ), F) for _ in range(6))
    clumps = []
    if kind == "billow":
        for i in range(9):
            a = rng.uniform(0, 2 * np.pi); r = rng.uniform(.02, .13); go = rng.uniform(.8, 3.2)
            clumps.append((r * np.cos(a), rng.uniform(-.05, .05), .36 + r * np.sin(a), rng.uniform(.035, .085), go * np.cos(a), rng.uniform(-.7, .7), go * np.sin(a) + .35, 0, rng.uniform(.03, .10)))
        thick, swell, draft, first, total = 1.1, 1.2, 0, .03, .47
    else:
        for i in range(46):  # it has been burning for a while when the first picture is taken, and then the fuel stops
            t0 = rng.uniform(-.1, .60)
            clumps.append((rng.uniform(-.17, .17), rng.uniform(-.09, .09), rng.uniform(.06, .12), rng.uniform(.018, .045), rng.uniform(-.3, .3), rng.uniform(-.2, .2), rng.uniform(.8, 2.0), t0, t0 + rng.uniform(.06, .2)))
        thick, swell, draft, first, total = .85, .2, 11, .55, 1.02
    grain = gaussian_filter(rng.standard_normal((NX, NY, NZ)).astype(F), .012 / H, mode="wrap"); grain /= grain.std()
    wind = [swirl_noise(rng, s) for s in (.16, .07, .035)]
    dt, shots, frames = .009, 16, []
    steps = int(total / dt); when = [int(round((first + (total - first) * i / (shots - 1)) / dt)) for i in range(shots)]
    for n in range(steps + 2):
        t = n * dt
        for cx, cy, cz, r, vx, vy, vz, t0, t1 in clumps:
            if t0 <= t <= t1:
                q = np.sqrt((X - cx) ** 2 + (Y - cy) ** 2 + (Z - cz) ** 2) / r + .45 * grain
                m = np.clip(1.5 - q, 0, 1); Y_ = np.maximum(Y_, m); T = np.maximum(T, m * .7)
                u += (vx - u) * m * .6; v += (vy - v) * m * .6; w += (vz - w) * m * .6
        rate = np.clip(Y_ * 14, 0, 1.0) * (.35 + .65 * np.clip(T * 2, 0, 1)) * 9 * dt  # fuel burns from its edge inward, quickest where hot
        used = np.minimum(Y_, rate); Y_ -= used
        T = T + used * 2.3; S += used * 1.1
        T -= dt * (1.3 * T + 6.2 * T ** 3); T = np.clip(T - dt * .22, 0, 1.25)  # the hottest gas shines its heat away first
        S *= 1 - dt * 2.4
        w += dt * (9.5 + draft) * T - dt * .4 * S
        hot = np.clip(T * 2.5, 0, 1)
        for g, (amp, rate_) in zip(wind, ((5.5, 1.), (7.5, 1.7), (6.5, 2.5))):
            sgn = np.cos(rate_ * 9 * t); r2 = np.roll(g[0], int(40 * t), 2)
            u += dt * amp * 2.2 * r2 * hot * (.6 + .4 * sgn); v += dt * amp * 2.2 * g[1] * hot; w += dt * amp * 2.2 * np.roll(g[2], int(55 * t), 2) * hot
        ox, oy, oz = d(w, 1) - d(v, 2), d(u, 2) - d(w, 0), d(v, 0) - d(u, 1)
        o = np.sqrt(ox ** 2 + oy ** 2 + oz ** 2); gx, gy, gz = d(o, 0), d(o, 1), d(o, 2); g = np.sqrt(gx ** 2 + gy ** 2 + gz ** 2) + 1e-3
        e = dt * .55 * H * 10
        u += e * (gy * oz - gz * oy) / g; v += e * (gz * ox - gx * oz) / g; w += e * (gx * oy - gy * ox) / g
        u, v, w = project(u, v, w, gaussian_filter(used / dt, 1) * swell)
        u *= WALL; v *= WALL; w *= WALL
        vel = (u.astype(F), v.astype(F), w.astype(F))
        u, v, w, T, Y_, S = (back(q.astype(F), *vel, dt, H) for q in (*vel, T, Y_, S)); T *= WALL; S *= WALL
        while len(frames) < shots and when[len(frames)] == n:
            frames.append(look(T, S * .5, thick))
    sheet(name, frames, kind == "lick")


def soften(col, a, root):
    """Real fire has no outline: toward its edge it gets thin, and thin fire is see-through and orange."""
    deep = np.clip((gaussian_filter(a, 15) * .6 + gaussian_filter(a, 5) * .4 - .14) / .72, 0, 1); deep = deep * deep * (3 - 2 * deep)
    light = col.max(-1); light = np.clip(light + .8 * (light - gaussian_filter(light, 7)), 0, 1)  # its folds show
    grain = col.mean(-1); grain = np.clip(.5 + 3.2 * (grain - gaussian_filter(grain, 8)), 0, 1)
    warm = np.clip(deep * (.55 + .6 * grain), 0, 1)[..., None]
    if root:  # a flame has no flat foot
        foot = np.clip(((255.5 - np.arange(256)) / 256 - .03) / .2, 0, 1)[:, None]; a = a * foot ** 1.3; warm = warm * foot[..., None]
    col = light[..., None] * (col * [1, .93, .7] * warm + np.array([1., .36, .03]) * (1 - warm))
    return col.clip(0, 1), a * (.06 + .84 * deep)


def sheet(name, frames, root):
    im = np.zeros((1024, 1024, 4)); c = (np.arange(256) + .5) / 256
    edge = np.clip(np.minimum(c, 1 - c) / .07, 0, 1); edge = edge * edge * (3 - 2 * edge); edge = edge[:, None] * edge  # nothing is cut off straight
    for i, (rgb, a) in enumerate(frames):
        k = 256 / NX; rgb = np.stack([zoom(rgb[..., c], k, order=3) for c in range(3)], -1); a = zoom(a, k, order=3).clip(0, 1)
        col = (rgb / np.maximum(a, .05)[..., None]).clip(0, 1); a = np.clip((a - .03) * 1.15, 0, 1)
        solid = a > .08  # colour runs on under the clear part, so that no dark fringe shows
        for _ in range(3):
            s = gaussian_filter(solid.astype(float), 5); b = np.stack([gaussian_filter(col[..., c] * solid, 5) for c in range(3)], -1) / np.maximum(s, 1e-4)[..., None]
            col = np.where(solid[..., None], col, b); solid = solid | (s > .01)
        col, a = soften(col, a, root); y, x = divmod(i, 4); im[y * 256:(y + 1) * 256, x * 256:(x + 1) * 256] = np.dstack([col, a * edge])
    Image.fromarray((im * 255).clip(0, 255).astype(np.uint8)).save(f"{OUT}/{name}.png"); print(name, flush=True)


JOBS = {"Billow1": (3, "billow"), "Billow2": (8, "billow"), "Billow3": (21, "billow"), "Lick1": (5, "lick"), "Lick2": (14, "lick"), "Lick3": (33, "lick")}
for n in sys.argv[2:] or JOBS: burn(n, *JOBS[n])
