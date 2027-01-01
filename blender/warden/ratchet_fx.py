"""Ratchet's cuts: the light its golden ring throws.

  python blender/warden/ratchet_fx.py OUT_DIR [--preview]

Every cut is a solid crescent made from the path the blade really takes (measured in play, in the space of the
HumanoidRootPart), with hooks on its rim like those of the ring. Six steps of it growing, four of it burning away from
the old end, and a thin wake that leans the other way. Also the lance of Drive, the sun that opens where a blow lands,
the crown a heavy blow raises from the road, and the cracks under it. They share nine painted pictures.
Writes ratchet_fx.glb, fx_parts.json and the pictures. SHAPES in RatchetFX.luau has the same paths.
"""
import json, math, os, sys
import numpy as np

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
STEPS = [0.3, 0.44, 0.58, 0.72, 0.86, 1.0]

# tip, and a point 3.2 studs up the blade, from the old end to the new
PATHS = {
    "Notch": ([(3.72, 3.25, 8.13), (3.98, 5.96, 5.79), (3.23, 8.58, .36), (1.99, 7.47, -5.62), (.75, 3.87, -9.29), (-.72, -.6, -10.55), (-3.53, -2.4, -9.86), (-5.72, -2.5, -8.97), (-7.5, -2.4, -7.6)],
              [(1.83, 2.11, 3.31), (1.8, 3.12, 1.88), (1.24, 3.82, -.86), (.45, 2.87, -3.49), (-.22, 1.01, -4.94), (-.85, -1, -5.26), (-2.15, -1.8, -4.83), (-3.18, -1.8, -4.4), (-3.9, -1.7, -3.8)]),
    "Backspin": ([(-2.51, -1.25, 9.02), (3.52, -1.05, 8.73), (8.1, -.92, 5.08), (9.77, -.7, -1.01), (7.68, -.58, -6.64), (2.85, -.41, -10.03), (-5.09, -1.09, -9.29), (-9.3, -1.54, -4.55), (-9.98, -1.77, -.06)],
                 [(-.67, -.72, 4.08), (2.06, -.63, 3.65), (4, -.59, 1.75), (4.48, -.56, -1.21), (3.23, -.57, -3.76), (.82, -.54, -5.14), (-2.8, -.88, -4.52), (-4.57, -1.08, -2.2), (-4.72, -1.16, -.13)]),
    "Crank": ([(-7.81, -2.4, -3.56), (-7.07, -2.2, -5.11), (-5.55, -1.69, -7.01), (-2.62, -.25, -8.76), (1.61, 1.91, -8.84), (5.49, 5.21, -5.26), (7.05, 6.1, -1.05), (7.22, 5.92, 2.1), (6.96, 5.35, 4.23)],
              [(-3, -1.38, -2.24), (-2.56, -1.08, -2.78), (-1.8, -.69, -3.4), (-.47, -.09, -3.92), (1.37, .8, -3.66), (2.99, 2.04, -1.83), (3.55, 2.3, .13), (3.54, 2.15, 1.56), (3.36, 1.86, 2.51)]),
    "Deadfall": ([(.74, 2.53, 8.85), (.68, 5.29, 6.96), (.61, 8.08, 2.63), (.3, 7.96, -4.55), (.22, 5.27, -8.5), (.08, .91, -10.93), (0, -2.3, -11.21)],
                 [(.51, 1.82, 3.6), (.46, 2.74, 2.31), (.37, 3.5, -.02), (.18, 2.79, -3.37), (.1, 1.23, -5.06), (.02, -.9, -5.95), (-.05, -2.2, -5.92)]),
    "Overwind": ([(4.84, 1.53, 8.23), (5.18, 3.91, 6.42), (3.41, 7.13, 4.29), (2.55, 8.59, .44), (2.14, 7.88, -4.51), (1.23, 5.25, -8.29), (0, .9, -10.54), (-1.61, -2.1, -10.58), (-3.33, -2.4, -10.22), (-4.57, -2.4, -9.83)],
                 [(2.21, .63, 3.71), (2.82, 1.66, 2.24), (1.66, 3.4, .96), (1, 3.71, -.94), (.59, 2.98, -3.18), (.07, 1.5, -4.73), (-.48, -.59, -5.47), (-1.14, -1.8, -5.32), (-1.94, -1.9, -5.14), (-2.53, -1.9, -4.97)]),
    "DriveOut": ([(.21, -1.1, -10.78), (2.4, -.9, -10.1), (5.77, .24, -8.55), (8.45, 1.49, -5.63), (9.19, 1.94, -4.07), (9.3, 2.06, -3.5)],
                 [(.27, -1.03, -5.48), (1.3, -.8, -4.9), (3.08, -.31, -4.01), (4.3, .39, -2.51), (4.6, .68, -1.74), (4.63, .77, -1.57)]),
    "Jackup": ([(5.18, -2.4, -7.55), (4.66, -2.2, -7.92), (3.97, -1.31, -8.5), (2.95, .35, -8.97), (1.48, 2.35, -9.03), (.23, 5.87, -7.61), (-.26, 8.5, -5.01), (-.6, 9.72, -2.51), (-.85, 10.2, .55), (-1.03, 9.77, 3.45)],
               [(2.39, -1.15, -3.58), (2.12, -.78, -3.64), (1.81, -.18, -3.8), (1.35, .57, -3.92), (.69, 1.45, -3.86), (.09, 3.03, -3.14), (-.18, 4.2, -1.91), (-.35, 4.74, -.72), (-.46, 4.92, .71), (-.52, 4.69, 2.05)]),
    "Piledrive": ([(1.41, 3.76, 8.75), (1.82, 4.83, 7.91), (2.46, 6.47, 6.14), (3.19, 8.09, 2.81), (3.57, 8.33, -1.97), (2.8, 5.79, -7.21), (.51, -.25, -10.17), (-.26, -3.95, -9.56)],
                  [(.83, 2.08, 3.76), (.99, 2.57, 3.19), (1.22, 3.22, 2.14), (1.43, 3.72, .38), (1.53, 3.44, -1.79), (1.16, 1.95, -3.93), (.17, -.82, -4.91), (-.16, -2.37, -4.5)]),
}


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def spline(pts, n=200):
    """Centripetal Catmull-Rom through pts, then n points evenly spaced along it."""
    p = np.array(pts, float)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1:i + 3]
        for t in np.linspace(0, 1, 40, endpoint=False):
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out.append(p[-2])
    return np.array(out)


def even(tip, inner, n=241):
    t, i = spline(tip), spline(inner)
    far = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(t, axis=0), axis=1))])
    want = np.linspace(0, far[-1], n)
    f = lambda a: np.stack([np.interp(want, far, a[:, k]) for k in range(3)], 1)
    return f(t), f(i)


# ------------------------------------------------------------------ meshes: lists of verts, uvs, faces
class Mesh:
    def __init__(s):
        s.v, s.uv, s.f = [], [], []

    def grid(s, pts, uvs, flip=False):
        """pts: rows x cols x 3"""
        r, c = pts.shape[:2]
        o = len(s.v)
        s.v += [tuple(p) for p in pts.reshape(-1, 3)]
        s.uv += [tuple(p) for p in uvs.reshape(-1, 2)]
        for i in range(r - 1):
            for j in range(c - 1):
                q = [o + i * c + j, o + i * c + j + 1, o + (i + 1) * c + j + 1, o + (i + 1) * c + j]
                s.f.append(q[::-1] if flip else q)

    def lens(s, mid, nrm, fat, uvs):
        """A sheet with a belly on both sides: closed, so it shows from anywhere."""
        s.grid(mid + nrm * fat[..., None], uvs)
        s.grid(mid - nrm * fat[..., None], uvs, True)


def crescent(tip, inner, reach, wake=False, hooks=9, n=46, w=7, long=0.1, deep=0.74):
    m = Mesh()
    N = len(tip) - 1
    at = lambda a, x: np.stack([np.interp(x * N, np.arange(N + 1), a[:, k]) for k in range(3)], -1)
    u = np.linspace(0, 1, n)
    x = u * reach
    T, I = at(tip, x), at(inner, x)
    way = unit(at(tip, np.minimum(x + .01, 1)) - at(tip, np.maximum(x - .01, 0)))
    out = unit(T - I)
    nrm = unit(np.cross(way, out))
    size = np.linalg.norm(T - I, axis=1)
    # a thread at the old end, widest at two thirds, a horn at the new one
    body = np.clip(np.sin(np.pi * np.clip(u, 0, 1) ** 1.25 * 0.93), 0, 1) ** 0.8
    swell = np.sin(np.pi * u) ** 0.7
    v = np.linspace(0, 1, w)
    edge = T + out * (long * size * swell)[:, None]
    depth = (0.03 + deep * body) * size * (0.55 + 0.45 * reach)
    if wake:
        edge = T - out * (0.05 * size)[:, None]
        depth *= 1.12
    bow = (-1.5 if wake else 1.0) * body * (0.5 + 0.5 * reach)
    mid = edge[:, None] - out[:, None] * (depth[:, None] * v[None])[..., None] + nrm[:, None] * (bow[:, None] * v[None] ** 1.7)[..., None]
    fat = (0.02 if wake else 0.24) * body[:, None] * np.sin(np.pi * np.clip(v[None] * 0.92 + 0.04, 0, 1)) + 0.006
    uv = np.stack(np.broadcast_arrays(u[:, None], v[None]), -1)
    m.lens(mid, np.broadcast_to(nrm[:, None], mid.shape), fat, uv)
    if wake:
        return m
    # the hooks: they stay where the blade left them, swept back along the rim
    for k in range(hooks):
        s = 0.16 + 0.78 * (k + 0.5) / hooks
        if s > reach - 0.04:
            continue
        here = s / reach
        i = here * (n - 1)
        g = lambda a: np.array([np.interp(i, np.arange(n), a[:, c]) for c in range(3)])
        e, o_, w_, n_ = g(edge), unit(g(out)), unit(g(way)), unit(g(nrm))
        big = (1.9 + 1.2 * math.sin(math.pi * here)) * (1 if k % 2 else 0.62) * (0.6 + 0.4 * reach)
        q = np.linspace(0, 1, 6)
        spine = e[None] - o_[None] * 0.16 + o_[None] * (big * 0.62 * np.sin(q * 1.5))[:, None] - w_[None] * (big * (0.15 * q + 1.05 * q ** 2))[:, None]
        half = big * 0.24 * (1 - q) ** 0.8
        cols = np.array([-1, 0, 1.0])
        mid = spine[:, None] + (w_[None, None] * (half[:, None] * cols[None])[..., None])
        fat = 0.1 * (1 - q)[:, None] * np.array([0, 1, 0])[None] + 0.004
        uv = np.stack(np.broadcast_arrays(np.clip(here + 0.03 * cols[None] - 0.05 * q[:, None], 0.01, .99), 0.02 + 0.3 * q[:, None]), -1)
        m.lens(mid, np.broadcast_to(n_, mid.shape), fat, uv)
    return m


def lance(reach, wake=False):
    """Three sheets wound about the line of a thrust, drawn to one point."""
    m = Mesh()
    n, w = 40, 5
    u, v = np.linspace(0, 1, n), np.linspace(0, 1, w)
    z = -2.2 - 13.2 * reach * u
    wide = (2.5 if not wake else 3.1) * np.sin(np.pi * np.clip(u, 0, 1) ** 0.55) ** 0.9 * (1 - u) ** 0.35 * (0.5 + 0.5 * reach) + 0.02
    for k in range(3):
        a = 2 * np.pi * k / 3 + (4.6 * reach * u if not wake else 0.6 - 3 * u)
        turn = a[:, None] + 0.75 * v[None]
        r = wide[:, None] * (1 - 0.86 * v[None])
        mid = np.stack([r * np.cos(turn), 0.1 + r * np.sin(turn), np.broadcast_to(z[:, None], r.shape)], -1)
        nr = np.gradient(mid, axis=0)
        nc = np.gradient(mid, axis=1)
        nrm = unit(np.cross(nr, nc))
        fat = (0.012 if wake else 0.1) * (wide / wide.max())[:, None] * np.sin(np.pi * (0.04 + 0.92 * v[None])) + 0.005
        m.lens(mid, nrm, fat, np.stack(np.broadcast_arrays(u[:, None], v[None]), -1))
    return m


def disc(r0, r1, dish=0.0, k=48):
    """A flat picture, seen from both sides; u, v across the whole square. Lies in XY."""
    m = Mesh()
    a = np.linspace(0, 2 * np.pi, k + 1)
    r = np.linspace(r0, r1, 3)
    R, A = np.meshgrid(r, a, indexing="ij")
    mid = np.stack([R * np.cos(A), R * np.sin(A), dish * (R / r1) ** 2], -1)
    uv = np.stack([0.5 + 0.49 * R / r1 * np.cos(A), 0.5 + 0.49 * R / r1 * np.sin(A)], -1)
    m.lens(mid, np.broadcast_to(np.array([0, 0, 1.0]), mid.shape), np.full(R.shape, 0.012), uv)
    return m


def crown(seed=3, count=13):
    """Hooked spikes thrown up in a ring out of the road, 4 studs out and up to 6 high."""
    rng = np.random.default_rng(seed)
    m = Mesh()
    for k in range(count):
        a = 2 * np.pi * (k + rng.uniform(-.25, .25)) / count
        tall = (3.0 if k % 2 else 5.6) * rng.uniform(.8, 1.15)
        out, side = np.array([math.cos(a), 0, math.sin(a)]), np.array([-math.sin(a), 0, math.cos(a)])
        q = np.linspace(0, 1, 9)
        spine = out[None] * (1.5 + tall * (0.2 * q + 0.52 * q ** 2.4))[:, None] + np.array([0, 1.0, 0])[None] * (-0.3 + tall * np.sin(q * 1.35))[:, None] + side[None] * (tall * 0.22 * q ** 2)[:, None]
        half = tall * 0.15 * (1 - q) ** 0.75 + 0.01
        cols = np.array([-1, -.4, .4, 1.0])
        mid = spine[:, None] + side[None, None] * (half[:, None] * cols[None])[..., None]
        fat = tall * 0.05 * (1 - q)[:, None] * np.array([0, 1, 1, 0])[None] + 0.006
        uv = np.stack(np.broadcast_arrays(0.1 + 0.85 * q[:, None] + 0 * cols[None], 0.06 + 0.3 * (cols[None] + 1) + 0 * q[:, None]), -1)
        m.lens(mid, np.broadcast_to(out * .8 + np.array([0, -.6, 0]), mid.shape), fat, uv)
    return m


# ------------------------------------------------------------------ pictures
rng = np.random.default_rng(11)


def noise(h, w, sy, sx, wrap=True):
    """Smooth noise, 0 to 1; sy, sx: the size of a blot in pixels."""
    f = np.fft.rfft2(rng.standard_normal((h, w)))
    fy, fx = np.fft.fftfreq(h)[:, None], np.fft.rfftfreq(w)[None]
    f *= np.exp(-2 * (np.pi ** 2) * ((fy * sy) ** 2 + (fx * sx) ** 2))
    a = np.fft.irfft2(f, (h, w))
    a = (a - a.mean()) / a.std()
    return 0.5 + 0.5 * np.tanh(a * 0.8)


def ramp(x, stops):
    xs = [s[0] for s in stops]
    return np.stack([np.interp(x, xs, [s[1][k] for s in stops]) for k in range(3)], -1) / 255


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def save(name, rgb, a=None):
    from PIL import Image
    x = (np.clip(rgb, 0, 1) * 255).astype(np.uint8)
    if a is not None:
        x = np.dstack([x, (np.clip(a, 0, 1) * 255).astype(np.uint8)])
    Image.fromarray(x).save(os.path.join(OUT, name + ".png"))


HEAT = [(0, (44, 16, 4)), (.2, (112, 48, 8)), (.4, (206, 112, 18)), (.58, (255, 180, 50)), (.76, (255, 226, 142)), (1, (255, 252, 240))]


def pictures():
    H, W = 512, 1024
    U, V = np.meshgrid((np.arange(W) + .5) / W, (np.arange(H) + .5) / H)
    # strokes along the cut, coarse and fine, that drift towards the rim
    strokes = 0.5 * noise(H, W, 9, 150) + 0.32 * noise(H, W, 3.2, 90) + 0.18 * noise(H, W, 1.3, 40)
    strokes = (strokes - strokes.min()) / np.ptp(strokes)
    lick = noise(H, W, 26, 70)
    heat = 1.04 - 0.98 * V ** 0.72 + 0.62 * (strokes - 0.5) + 0.16 * (U - 0.6)
    heat += 0.5 * np.exp(-(V / 0.055) ** 2)
    # two rails and the ticks of a dial between them
    for at, wide in ((0.2, 0.006), (0.34, 0.004)):
        heat += 0.55 * np.exp(-((V - at) / wide) ** 2) * sstep(.1, .5, U)
    tick = (np.abs((U * 64) % 1 - .5) < 0.09) & (V > .215) & (V < np.where(np.floor(U * 64) % 4 == 0, .32, .26))
    heat += 0.4 * tick * sstep(.15, .5, U)
    heat = np.clip(heat, 0, 1)
    rgb = ramp(heat, HEAT)
    fray = strokes * 0.55 + lick * 0.45
    whole = sstep(0.0, 0.16, 1.06 - V - 0.55 * fray * sstep(.25, 1, V) * 1.1) * sstep(0, .1, U + .25 * (fray - .45)) * sstep(0, .03, V + .03)
    save("cut", rgb, whole)
    # burnt away from the old end and the inside, along the strokes, with a hot lip
    eat = 0.42 * (1 - fray) + 0.34 * (1 - U) + 0.24 * V
    lo, hi = np.percentile(eat, 2), np.percentile(eat, 99)
    eat = (eat - lo) / (hi - lo)
    for i, k in enumerate((0.74, 0.54, 0.36, 0.2)):
        left = sstep(0.0, 0.045, k - eat)
        lip = np.exp(-((k - eat - 0.03) / 0.045) ** 2)
        hot = np.clip(heat * (0.96 - 0.1 * i) + 0.55 * lip, 0, 1)
        save(f"cut{i + 2}", ramp(hot, HEAT), whole * left)
    save("glow", np.repeat(np.clip(0.2 + 0.95 * heat ** 1.1, 0, 1)[..., None], 3, -1))
    wisp = noise(H, W, 14, 120) * 0.6 + noise(H, W, 5, 60) * 0.4
    a = sstep(.46, .74, wisp) * np.sin(np.pi * np.clip(V, 0, 1)) ** .7 * sstep(0, .3, U) * sstep(0, .12, 1 - U) * 0.75
    save("wake", ramp(np.clip(0.3 + 0.6 * wisp - .25 * V, 0, 1), HEAT), a)

    # the sun: the ring of the sword as light. Outer: rim, hooks, five stones; inner: dial and rays
    S = 1024
    y, x = np.meshgrid((np.arange(S) + .5) / S * 2 - 1, (np.arange(S) + .5) / S * 2 - 1, indexing="ij")
    r, a = np.hypot(x, y) / 0.98, np.arctan2(y, x)
    line = lambda at, wide: np.exp(-((r - at) / wide) ** 2)
    hooks = 20
    lean = a * hooks / (2 * np.pi) + 2.4 * np.clip(r - 0.7, 0, 1) * 2.1
    saw = lean % 1
    height = 0.7 + 0.28 * (1 - saw) ** 1.6 * np.where(np.floor(lean) % 2 == 0, 1, .62)
    tooth = sstep(0, .015, height - r) * (r > .68)
    grit = noise(S, S, 5, 5)
    sun = 0.95 * tooth * (1 - 0.55 * sstep(.7, .98, r)) + line(.7, .012) + .9 * line(.57, .008) + .22 * ((r > .57) & (r < .7)) * (0.5 + grit)
    t5 = (a / (2 * np.pi) * 5) % 1 - .5
    gem = np.hypot(r - .635, t5 * 2 * np.pi / 5 * r)
    sun = np.maximum(sun * (gem > .062), np.exp(-(gem / .034) ** 4) * 1.2) + np.exp(-((gem - .066) / .007) ** 2)
    sun *= (r < .99)
    sun = np.clip(sun * (.8 + .4 * grit), 0, 1)
    save("sun", ramp(.35 + .65 * sun, HEAT), np.clip(sun * 1.15, 0, 1))
    save("sun2", ramp(.35 + .65 * sun, HEAT), np.clip(sun * 1.15, 0, 1) * sstep(.47, .6, noise(S, S, 16, 16) + .1 * grit))
    tick = (np.abs((a / (2 * np.pi) * 60) % 1 - .5) < .1) & (r > .62) & (r < np.where(np.floor(a / (2 * np.pi) * 60) % 5 == 0, .8, .7))
    ray = np.clip(1 - np.abs(((a / (2 * np.pi) * 10) % 1) - .5) * 2 / np.clip(1 - r / np.where(np.floor(a / (2 * np.pi) * 10) % 2 == 0, .98, .6), .001, 1) / .55, 0, 1)
    dial = .9 * line(.84, .008) + .7 * line(.6, .006) + .8 * tick + ray ** .7 + .9 * np.exp(-(r / .16) ** 2)
    dial = np.clip(dial * (r < .99), 0, 1)
    save("dial", ramp(.35 + .65 * dial, HEAT), dial)

    # the flash of a hit, lying along x: a thread of white in a gold sheath, drawn out to two points, with a few strays
    FH, FW = 256, 1024
    fy, fx = np.meshgrid((np.arange(FH) + .5) / FH * 2 - 1, (np.arange(FW) + .5) / FW * 2 - 1, indexing="ij")
    body = np.clip(1 - np.abs(fx), 0, 1) ** 1.6
    grain = noise(FH, FW, 2.5, 120)
    flash = np.exp(-(np.abs(fy) / (.02 + .1 * body)) ** 1.3) * sstep(0, .25, body) + .75 * np.exp(-(np.abs(fy) / (.03 + .42 * body)) ** 1.6) * sstep(.35, .8, grain) * sstep(0, .2, body)
    flash = np.clip(flash, 0, 1) * sstep(0, .2, 1 - np.abs(fy))
    save("flash", ramp(.3 + .72 * flash, HEAT), flash)

    # cracks: a few that run out from the middle and fork, glowing inside, black beside
    from PIL import Image, ImageDraw, ImageFilter
    img, soot = Image.new("L", (S, S)), Image.new("L", (S, S))
    d, d2 = ImageDraw.Draw(img), ImageDraw.Draw(soot)

    def run(px, py, way, left, wide, depth):
        while left > 0:
            step = rng.uniform(12, 34)
            way += rng.normal(0, .2)
            nx, ny = px + math.cos(way) * step, py + math.sin(way) * step
            d.line([px, py, nx, ny], fill=255, width=max(1, round(wide)))
            d2.line([px, py, nx, ny], fill=255, width=max(3, round(wide * 2.6 + 4)))
            px, py, left = nx, ny, left - step
            wide *= .94
            if depth and rng.random() < .22:
                run(px, py, way + rng.choice([-1, 1]) * rng.uniform(.5, 1.1), left * rng.uniform(.35, .7), wide * .7, depth - 1)

    for k in range(11):
        w0 = 2 * math.pi * (k + rng.uniform(-.3, .3)) / 11
        run(S / 2 + 20 * math.cos(w0), S / 2 + 20 * math.sin(w0), w0, rng.uniform(300, 480), rng.uniform(9, 15), 2)
    b = lambda im, k: np.asarray(im.filter(ImageFilter.GaussianBlur(k)), float) / 255
    hot, halo, dark = b(img, 1), b(img, 12), b(soot, 3)
    fall = sstep(0, .5, 1 - r)
    heat = np.clip(hot * (1.15 - .55 * r) + .35 * halo, 0, 1) * (.3 + .7 * fall)
    save("crack", ramp(heat, HEAT) * (heat > .02)[..., None], np.clip(.85 * dark + 1.4 * halo * fall, 0, 1) * sstep(0, .06, .98 - r))
    save("crack_glow", np.repeat(heat[..., None], 3, -1))


# ------------------------------------------------------------------ all of it
def build():
    parts = {}
    for name, (tip, inner) in PATHS.items():
        t, i = even(tip, inner)
        for k, reach in enumerate(STEPS):
            parts[f"{name}_Cut{k + 1}"] = (crescent(t, i, reach), "cut")
        for k in range(2, 6):
            parts[f"{name}_Cut6_{k}"] = (crescent(t, i, 1), f"cut{k}")
        parts[f"{name}_Wake"] = (crescent(t, i, 1, wake=True), "wake")
    for k, reach in enumerate(STEPS):
        parts[f"Drive_Cut{k + 1}"] = (lance(reach), "cut")
    for k in range(2, 6):
        parts[f"Drive_Cut6_{k}"] = (lance(1), f"cut{k}")
    parts["Drive_Wake"] = (lance(1, True), "wake")
    parts["Sun"] = (disc(2.1, 4, .5), "sun")
    parts["Sun_2"] = (disc(2.1, 4, .5), "sun2")
    parts["Dial"] = (disc(0, 3, -.3), "dial")
    parts["Crack"] = (disc(0, 6), "crack")
    for k in range(5):
        parts["Crown" + (f"_{k + 1}" if k else "")] = (crown(), f"cut{k + 1}" if k else "cut")
    return parts


def main():
    import bpy
    pictures()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    info = {}
    mats = {}
    for name, (m, pic) in build().items():
        v = np.array(m.v)
        me = bpy.data.meshes.new(name)
        me.from_pydata([(p[0], -p[2], p[1]) for p in v], [], m.f)
        uv = me.uv_layers.new(name="UV")
        for loop in me.loops:
            a = m.uv[loop.vertex_index]
            uv.data[loop.index].uv = (a[0], 1 - a[1])
        for p in me.polygons:
            p.use_smooth = True
        me.validate()
        if pic not in mats:
            mt = bpy.data.materials.new(pic)
            mt.use_nodes = True
            nt = mt.node_tree
            nt.nodes.clear()
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = bpy.data.images.load(os.path.join(OUT, pic + ".png"))
            em, tr, mx, o = (nt.nodes.new("ShaderNode" + k) for k in ("Emission", "BsdfTransparent", "MixShader", "OutputMaterial"))
            em.inputs[1].default_value = 1.3
            nt.links.new(tex.outputs[0], em.inputs[0])
            nt.links.new(tex.outputs[1], mx.inputs[0])
            nt.links.new(tr.outputs[0], mx.inputs[1])
            nt.links.new(em.outputs[0], mx.inputs[2])
            nt.links.new(mx.outputs[0], o.inputs[0])
            mats[pic] = mt
        me.materials.append(mats[pic])
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        lo, hi = v.min(0), v.max(0)
        info[name] = {"center": [round(float(c), 4) for c in (lo + hi) / 2], "size": [round(float(c), 4) for c in hi - lo], "pic": pic, "tris": 2 * len(m.f)}
        o["pic"] = pic
    json.dump(info, open(os.path.join(OUT, "fx_parts.json"), "w"), indent=1)
    print(len(info), "parts,", sum(p["tris"] for p in info.values()), "triangles, most", max(p["tris"] for p in info.values()))
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "ratchet_fx.glb"), export_format="GLB", export_materials="NONE", export_yup=True)
    if "--preview" in sys.argv:
        sc = bpy.context.scene
        sc.render.engine = "CYCLES"
        sc.cycles.samples, sc.cycles.use_denoising, sc.cycles.transparent_max_bounces = 8, False, 24
        sc.render.resolution_x, sc.render.resolution_y = 480, 360
        sc.view_settings.view_transform = "Standard"
        w = bpy.data.worlds.new("w")
        sc.world = w
        w.use_nodes = True
        w.node_tree.nodes["Background"].inputs[0].default_value = (.01, .012, .02, 1)
        from mathutils import Vector
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        sc.collection.objects.link(cam)
        sc.camera = cam
        cam.data.lens = 26
        for name in info:
            pick = [n for n in ("Cut3", "Cut6", "Cut6_3", "Wake") if name.endswith("_" + n)] or "_" not in name
            if not pick:
                continue
            for o in sc.objects:
                if o.type == "MESH":
                    o.hide_render = o.name != name
            if name.startswith(("Sun", "Dial")):
                e, t = Vector((0, -9, 1)), Vector((0, 0, 0))
            elif name == "Crack":
                e, t = Vector((0, -2, 11)), Vector((0, 0, 0))
                bpy.data.objects[name].rotation_euler = (math.pi / 2, 0, 0)
            elif name == "Crown":
                e, t = Vector((0, -11, 4)), Vector((0, 0, 1.5))
            else:
                e, t = Vector((6, -15, 7)), Vector((0, 3, 0))
            cam.location = e
            cam.rotation_euler = (t - e).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = os.path.join(OUT, "pv_" + name + ".png")
            bpy.ops.render.render(write_still=True)


main()
