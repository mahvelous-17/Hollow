# Surface of the Bellwether kit: sculpted relief, colour, roughness and glow per vertex of
# the dense copy, baked with Cycles onto the game mesh (same method as myriad_surface.py).
#
# Palette: aged ivory horn and bone, verdigris muscle, petrol scales with bronze edges, and
# amber light deep in the clefts. Pale armour over dark flesh keeps it apart from the red
# and black kagunes at any distance.
import bpy, math, os
import numpy as np
from myriad_surface import sstep, mix, noise, cells, attr, coords, _color_attr, _emit, _pixels, _save, TAU

C = lambda *v: np.array(v, float)
IVORY, HORN, UMBER, PITCH = C(0.60, 0.47, 0.30), C(0.27, 0.165, 0.085), C(0.085, 0.043, 0.022), C(0.014, 0.010, 0.009)
MEAT, DEEP, SINEW = C(0.012, 0.085, 0.080), C(0.002, 0.016, 0.018), C(0.36, 0.42, 0.33)
SCALE, SCALE2, BRONZE = C(0.006, 0.027, 0.032), C(0.016, 0.055, 0.047), C(0.23, 0.135, 0.050)
BLOOD, AMBER = C(0.075, 0.006, 0.006), C(0.95, 0.36, 0.05)


def gauss(x, w):
    return np.exp(-(x / w) ** 2)


def done(h, col, rough, glow=None):
    return h, np.clip(col, 0, 1), np.clip(rough, 0.06, 1), np.zeros(len(h)) if glow is None else np.clip(glow, 0, 1)


def cracks(p, freq, seed, width):
    """Branching hairlines: the zero crossings of a noise, broken up by another."""
    n = np.abs(noise(p, freq, seed, 3))
    return (1 - sstep(0, width, n)) * sstep(-0.1, 0.5, noise(p, freq * 0.6, seed + 3, 2))


def keratin(p, along, seed, age):
    """Bone and horn. `along` runs down the grain, `age` 0 fresh ivory .. 1 dark old horn."""
    big, mid = noise(p, 1.6, seed, 3), noise(p, 6, seed + 1, 3)
    q = np.column_stack([p * 0.35, ]) + along[:, None] * C(0.2, 0.9, 0.3)
    fib = noise(p + along[:, None] * 0.05, (30, 7, 30), seed + 2, 2) * 0.6 + noise(q, 38, seed + 4) * 0.4
    pit_d, _, rv = cells(p, 900, seed + 5, (p.min(0) - 0.1, p.max(0) + 0.1))
    pit = np.clip(1 - pit_d / (0.010 + 0.020 * rv), 0, 1) * (rv > 0.55) * sstep(-0.1, 0.5, mid)
    crk = cracks(p, 3.2, seed + 7, 0.035)
    flake = noise(p, (7, 4, 7), seed + 11, 4)
    ledge = sstep(0.10, 0.14, flake) + 0.7 * sstep(0.42, 0.45, flake)                     # thin sheets lifting off
    lip = gauss(flake - 0.10, 0.035)
    h = 0.0042 * fib + 0.006 * mid - 0.014 * pit - 0.014 * crk + 0.0065 * ledge
    a = np.clip(age + 0.22 * big + 0.12 * mid, 0, 1)
    col = mix(IVORY, HORN, sstep(0.10, 0.55, a))
    col = mix(col, UMBER, sstep(0.50, 0.92, a))
    col = col * (1 + 0.30 * fib + 0.10 * (ledge - 0.6))[:, None]
    col = mix(col, UMBER, 0.38 * lip + 0.30 * sstep(0.1, 0.8, noise(p, 11, seed + 12, 2)) * sstep(-0.2, 0.5, big))
    col = mix(col, UMBER * 0.6, np.clip(0.75 * pit + 0.85 * crk, 0, 0.95))
    col = mix(col, C(0.10, 0.12, 0.075), 0.30 * sstep(0.2, 0.8, noise(p, 2.7, seed + 9, 3)))     # greenish stain
    rough = 0.44 + 0.10 * mid + 0.05 * fib + 0.25 * crk + 0.2 * pit - 0.10 * sstep(0.5, 1, a)
    return h, col, rough, crk


def muscle(p, u, v, seed):
    """Wet strands: v counts strands round the limb, u runs along it."""
    k = np.floor(v)
    f = v - k - 0.5
    prof = np.sqrt(np.clip(1 - (2 * f) ** 2, 0, 1))
    cleft = 1 - sstep(0, 0.42, prof)
    fine = noise(np.stack([v * 1.1, u, v * 0.3], 1), (5, 3, 3), seed, 3)
    web = (1 - sstep(0.02, 0.12, np.abs(noise(p, 5, seed + 1, 2)))) * sstep(0, 0.6, noise(p, 2.4, seed + 2))
    h = 0.045 * prof + 0.006 * fine + 0.012 * web
    col = mix(DEEP, MEAT, np.clip(prof * 0.95 + 0.25 * fine, 0, 1))
    col = mix(col, SINEW, 0.5 * web)
    glow = cleft * (1 - 0.8 * web)
    col = mix(col, AMBER * 0.7, 0.55 * glow)
    return h, col, 0.24 + 0.08 * fine + 0.12 * web, glow


# ------------------------------------------------------------------ pieces
def look_gaunt(p, ob, K):
    q = K.both(p)
    near = lambda d, w=0.035: sstep(w, 0.0, d)
    # flesh first: the forearm inside the plates, the palm and the wrist
    ang, _ = K.arm_shape(p)
    h, c, r, glow = muscle(p, p[:, 1] * 1.4, ang / TAU * 26 + 0.8 * noise(p, 1.8, 11, 2), 12)
    hollow = sstep(-0.84, -0.92, p[:, 1]) * sstep(0.86, 0.78, K.arm_shape(p)[1])
    c, glow = mix(c, 0.4 * DEEP + 0.6 * BLOOD, hollow), glow * (1 - hollow)
    layers = []                                              # (mask, height, colour, roughness, glow)

    # forearm plates: growth rings across, worn pale rims, dark where they slide under the next one
    for k in range(3):
        d, v = K.plate_dist(p, k)
        front, back, _, _ = K.PLATES[k]
        g = (v + 0.05 * noise(p, 4, 61 + k, 2)) * 4.0 + 0.6 * noise(p, 1.7, 64 + k, 2)
        f = g % 1
        groove = np.maximum(gauss(f, 0.09), gauss(f - 1, 0.09)) * sstep(-0.5, 0.4, noise(p, 1.9, 67 + k, 2))
        lat = np.abs(ang) / math.pi
        hk, ck, rk, crk = keratin(p, p[:, 1], 70 + 5 * k, 0.40 + 0.20 * lat - 0.30 * sstep(0.3, 0.9, v) + 0.06 * k)
        g2 = (v * 23 + 3 * noise(p, 2.5, 90 + k, 2)) % 1
        hk = hk + 0.012 * np.minimum(f / 0.75, (1 - f) / 0.25) - 0.014 * groove + 0.004 * np.minimum(g2, 1 - g2)
        ck = mix(ck, UMBER * 0.8, 0.55 * groove)
        rim = gauss(v - 0.96, 0.07)
        ck = mix(ck, IVORY * 1.2, 0.60 * rim + 0.45 * gauss(ang, 0.09) * (1 - groove))
        ck = mix(ck, UMBER * 0.45, 0.80 * sstep(0.34, 0.12, v) * (k > 0))
        inside = sstep(-0.02, -0.07, (K.arm_shape(p)[1] - (K.PLATES[k][2] + 0.10 + K.PLATES[k][3] * np.clip(v, 0, 1.2) ** 1.7)) * 0.5)
        ck = mix(ck, mix(DEEP, BLOOD, sstep(-0.4, 0.6, noise(p, 5, 93, 2))), inside)
        layers.append((near(d), hk * (1 - 0.7 * inside), ck, mix(rk, 0.35, inside), 0.7 * crk * sstep(0.2, 0.7, noise(p, 1.3, 94 + k, 2)) * (1 - inside)))

    # the fist: battered bone, a separate shade for every bone, amber deep in the seams
    front = sstep(1.05, 1.40, p[:, 1])
    bones = [b for f in K.FINGERS for b in f] + K.THUMB + [K.SHIELD]
    ds = np.stack([b(p) for b in bones])
    order = np.sort(ds, axis=0)
    hf, cf, rf, kf = keratin(p, p[:, 1], 31, 0.20 + 0.22 * sstep(0.7, 0.1, p[:, 1]) - 0.10 * front)
    shade = np.random.default_rng(32).uniform(0.86, 1.10, len(bones))[ds.argmin(0)]
    cf = cf * shade[:, None]
    joint = 0.6 * gauss(order[1] - order[0], 0.018) * near(order[0], 0.06)                   # dark lines between the bones
    parts = np.sort(np.stack([ds[i:i + 3].min(0) for i in range(0, 15, 3)]), axis=0)
    seam = gauss(parts[1] - parts[0], 0.026) * near(order[0], 0.06)                          # light only between two fingers
    dent_d, _, rv = cells(p, 34, 43, ((-1.4, 0.2, -1.2), (1.4, 1.8, 1.2)))
    dent = np.clip(1 - (dent_d / (0.07 + 0.08 * rv)) ** 2, 0, 1) * front
    big_crk = cracks(p, 1.8, 47, 0.026) * sstep(0.2, 0.9, p[:, 1])
    hf = hf - 0.034 * np.maximum(seam, joint * 0.6) - 0.026 * dent - 0.034 * big_crk
    cf = mix(cf, IVORY * 1.2, 0.5 * front * (1 - dent))
    cf = mix(cf, UMBER, 0.35 * dent)
    cf = mix(cf, UMBER * 0.5, 0.75 * np.maximum(seam, joint))
    lit = np.clip(seam * sstep(-0.3, 0.4, noise(p, 3, 49, 2)) * sstep(0.35, 0.9, p[:, 1]) + big_crk, 0, 1)
    cf = mix(cf, AMBER * 0.6, 0.85 * lit)
    cf = mix(cf, BLOOD, 0.50 * front * sstep(0.45, 0.8, noise(p, 3.1, 50, 3)))               # old blood on the face of it
    dome = K.knuckles(p)
    layers.append((np.maximum(near(order[0]), near(dome, 0.06)), hf, cf, rf, lit))

    # the spike over the elbow and the two coiled horns
    d, u, _ = K.ELBOW.at(p)
    he, ce, re, _ = keratin(p, u * 3, 111, 0.22 + 0.85 * u)
    layers.append((near(d - K.ELBOW.rad(u)) * sstep(0.10, 0.30, u), he, mix(ce, PITCH * 1.5, sstep(0.60, 0.95, u)), mix(re, 0.20, sstep(0.5, 0.9, u)), 0 * u))
    dh, u, _ = K.COIL.at(q)
    f = (u * K.COIL_RINGS) % 1
    groove = np.maximum(gauss(f, 0.09), gauss(f - 1, 0.09)) * (1 - sstep(0.74, 0.95, u))
    g2 = (u * K.COIL_RINGS * 5 + 0.9 * noise(p, 3, 5, 2)) % 1
    lines = np.minimum(g2, 1 - g2) * 2
    hc, cc, rc, _ = keratin(p, u * 6, 21, 0.30 + 0.72 * u ** 1.5)
    hc = hc + 0.009 * lines * (1 - sstep(0.7, 0.9, u)) - 0.018 * groove
    cc = mix(cc, UMBER * 0.7, 0.80 * groove + 0.22 * (1 - lines))
    cc = mix(cc, IVORY * 1.15, 0.45 * gauss(f - 0.68, 0.10) * (1 - u) * (1 - groove))        # worn ring crests
    cc = mix(cc, PITCH * 1.6, sstep(0.80, 0.98, u))
    rc = mix(rc + 0.2 * groove, 0.22, sstep(0.75, 0.95, u))
    layers.append((near(dh - K.coil_r(u), 0.03) * sstep(0.06, 0.16, u), hc, cc, rc, 0 * u))
    for on, h1, c1, r1, g1 in layers:
        h, c, r, glow = h * (1 - on) + h1 * on, mix(c, c1, on), mix(r, r1, on), glow * (1 - on) + g1 * on
    return done(h, c, r, glow)


def look_plate(p, ob, K):
    x, y, z, ang, lat, d, rear = K.plate_parts(p)
    inner = sstep(-0.045, -0.065, d)
    g = (y + 0.10 * lat + 0.03 * noise(p, 4, 61, 2)) * 5.0 + 0.9 * noise(p, 1.7, 62, 2)
    f = g % 1
    ring = np.minimum(f / 0.75, (1 - f) / 0.25)
    groove = np.maximum(gauss(f, 0.10), gauss(f - 1, 0.10))
    h, c, r, crk = keratin(p, y, 63, 0.30 + 0.35 * lat ** 1.5 + 0.25 * sstep(0.1, 0.5, y) - 0.22 * rear)
    some = sstep(-0.5, 0.5, noise(p, 1.9, 64, 2))                                            # a line fades out along its length
    g2 = (y * 31 + 3 * noise(p, 2.5, 65, 2)) % 1
    h = h + 0.016 * ring * some - 0.012 * groove * some + 0.004 * np.minimum(g2, 1 - g2)
    c = mix(c, UMBER * 0.8, 0.50 * groove * some)
    c = mix(c, IVORY * 1.15, 0.5 * gauss(ang, 0.10) * (1 - groove) + 0.35 * rear * gauss(f - 0.7, 0.14))
    edge = sstep(0.62, 0.70, lat)
    c = mix(c, MEAT, 0.75 * edge * sstep(-0.5, 0.5, noise(p, 8, 66, 2)))
    glow = 0.0 * inner
    c = mix(c, mix(DEEP, BLOOD, sstep(-0.4, 0.6, noise(p, 5, 68, 2))), inner)
    return done(h * (1 - 0.8 * inner), c, mix(r, 0.35, inner), glow)


def tapered(tube, rings, seed, root):
    def look(p, ob, K):
        q = p * C(1, 1, 1.9) if tube == "CREST" else p
        _, u, _ = getattr(K, tube).at(q)
        f = (u * rings) % 1
        groove = np.maximum(gauss(f, 0.10), gauss(f - 1, 0.10)) * (1 - sstep(0.45, 0.8, u))
        h, c, r, _ = keratin(p, u * 2, seed, 0.18 + 0.95 * u)
        h = h * (1 - 0.6 * u) - 0.010 * groove
        c = mix(mix(c, UMBER * 0.6, 0.7 * groove), PITCH * 1.5, sstep(0.60, 0.95, u))
        base = sstep(root, root * 0.35, u) * sstep(-0.8, 0.3, noise(p, 7, seed + 20, 2))
        c = mix(c, MEAT * 0.8, 0.8 * base)
        return done(h + 0.012 * base, c, mix(r, 0.20, sstep(0.5, 0.9, u)) - 0.1 * base)
    return look


def look_flesh(p, ob, K):
    a, t = attr(ob, "pa"), attr(ob, "pt")
    ring = np.stack([np.cos(a) * 0.5, t, np.sin(a) * 0.5], 1)
    pn = lambda fr, cy, seed, o=1: noise(ring, (fr, cy, fr), seed, o, period_y=cy)
    N = 11
    v = (a + 0.20 * pn(3, 2, 81) + 0.04 * pn(7, 3, 82)) / TAU * N + t
    k = np.floor(v); f = v - k - 0.5
    size = np.random.default_rng(83).uniform(0.6, 1.0, 4 * N)[(k % N).astype(int)]
    prof = np.sqrt(np.clip(1 - (2 * f) ** 2, 0, 1))
    cleft = 1 - sstep(0, 0.40, prof)
    fine = pn(26, 3, 84, 2)
    web = (1 - sstep(0.02, 0.11, np.abs(pn(6, 4, 85, 2)))) * sstep(-0.1, 0.5, pn(3, 2, 86))
    vein = gauss(np.abs(pn(3.5, 2, 87, 2)), 0.05) * prof
    h = 0.055 * prof * size + 0.006 * fine + 0.014 * web + 0.012 * vein
    col = mix(DEEP, MEAT * 1.2, np.clip(prof * size + 0.18 * fine, 0, 1))
    col = mix(col, SINEW, 0.60 * web)
    col = mix(col, C(0.10, 0.02, 0.05), 0.55 * vein)
    glow = cleft * (1 - 0.8 * web)
    col = mix(col, AMBER * 0.8, 0.75 * glow)
    return done(h, col, 0.23 + 0.06 * fine + 0.14 * web + 0.1 * cleft, glow)


def scales(a, t, rows, around, seed):
    """Overlapping keeled scales. a round the body 0..1, t along it. Returns height, edge, keel, id."""
    best = np.full(len(a), -1.0); edge = np.zeros(len(a)); keel = np.zeros(len(a)); ident = np.zeros(len(a))
    r0 = np.floor(t * rows)
    for dr in (0, 1, 2):                                                    # a scale reaches back over the next row
        r = r0 + dr
        s = a * around + 0.5 * (r % 2)
        c = np.floor(s)
        x = (s - c - 0.5) * 2                                                # -1..1 across
        y = (r + 1 - t * rows) / 1.75                                        # 0 at its root (front) .. 1 at its free tip
        outline = np.clip(1 - np.abs(x) ** 2.2, 0, 1) ** 0.55
        d = outline - y
        inside = (d > 0) & (y >= 0)
        hgt = 0.35 + 0.65 * y - 0.25 * x * x
        take = inside & (hgt > best)
        best = np.where(take, hgt, best)
        edge = np.where(take, 1 - sstep(0.0, 0.16, d), edge)
        keel = np.where(take, gauss(x, 0.13) * sstep(1, 0.6, y), keel)
        ident = np.where(take, ((c % around) * 7.13 + (r % rows) * 3.71 + seed) % 1, ident)
    return np.maximum(best, 0), edge, keel, ident


def look_scale(p, ob, K):
    a, t = attr(ob, "pa"), attr(ob, "pt")
    ring = np.stack([np.cos(a) * 0.5, t, np.sin(a) * 0.5], 1)
    pn = lambda fr, cy, seed, o=1: noise(ring, (fr, cy, fr), seed, o, period_y=cy)
    H, edge, keel, ident = scales(a / TAU, t, 6, 18, 0.2)
    bw = np.abs(np.arctan2(np.cos(a), -np.sin(a)))                           # angle from the middle of the belly
    belly = sstep(0.80, 0.70, bw + 0.02 * pn(5, 3, 91))
    # belly: broad plates, each lapping the next
    f = (t * 3 + 0.05 * np.cos(bw * 3)) % 1
    lap = 1 - f
    bgro = np.maximum(gauss(f, 0.05), gauss(f - 1, 0.05))
    fine, mott = pn(24, 6, 92, 2), pn(2.2, 1, 93, 2)
    gap = 1 - sstep(0.0, 0.22, H)
    h_s = 0.050 * H + 0.012 * keel - 0.010 * gap + 0.0015 * fine
    h_b = 0.022 * lap - 0.018 * bgro + 0.002 * fine
    back = gauss(np.arctan2(np.cos(a), np.sin(a)), 0.75)
    c_s = mix(SCALE, SCALE2, np.clip(0.5 * ident + 0.4 * mott + 0.2, 0, 1))
    c_s = mix(c_s, SCALE * 0.35, 0.75 * back * sstep(-0.1, 0.5, mott + 0.3 * ident))        # dark saddle
    c_s = mix(c_s, BRONZE, 0.75 * edge * (0.45 + 0.55 * ident) + 0.35 * keel)
    c_s = mix(c_s, DEEP * 0.6, 0.9 * gap)
    c_b = mix(IVORY * 0.62, HORN, np.clip(0.45 + 0.4 * mott - 0.4 * lap, 0, 1))
    c_b = mix(c_b, DEEP, 0.85 * bgro)
    line = gauss(bw - 0.76, 0.05)
    glow = np.clip(0.45 * gap * line + 0.25 * bgro * line, 0, 1)
    c_s = mix(c_s, AMBER * 0.6, 0.8 * glow)
    r_s = 0.30 + 0.12 * ident + 0.3 * gap - 0.06 * edge
    return done(h_b * belly + h_s * (1 - belly), mix(c_s, c_b, belly), mix(r_s, 0.36 + 0.2 * bgro, belly), glow)


def skin(p, seed, size):
    """Small irregular head scales."""
    lo, hi = p.min(0) - 0.1, p.max(0) + 0.1
    vol = float(np.prod(hi - lo))
    d1, d2, rv = cells(p, size, seed, (lo, hi))
    gap = 1 - sstep(0.003, 0.020, d2 - d1)
    dome = np.sqrt(np.clip((d2 - d1) / (d2 + d1 + 1e-6), 0, 1))
    return dome, gap, rv


def look_head(p, ob, K):
    q = K.both(p)
    dome, gap, rv = skin(p * C(1, 0.62, 1), 101, 1100)
    mott = noise(p, 2.4, 102, 3)
    top = sstep(0.12, 0.34, p[:, 2])
    snout = sstep(1.2, 1.7, p[:, 1])
    h = 0.018 * dome - 0.007 * gap + 0.003 * mott + 0.001 * noise(p, 30, 103)
    c = mix(SCALE, SCALE2 * 1.1, np.clip(0.55 * rv + 0.35 * mott + 0.15, 0, 1))
    c = mix(c, SCALE * 0.4, 0.6 * top * sstep(-0.2, 0.5, mott))
    c = mix(c, BRONZE, 0.42 * dome ** 3 * rv + 0.25 * snout * rv)
    c = mix(c, DEEP * 0.6, 0.85 * gap)
    r = 0.32 + 0.12 * rv + 0.25 * gap
    lipz = gauss(p[:, 2] + 0.01, 0.06) * sstep(0.35, 0.6, p[:, 1])
    c = mix(c, IVORY * 0.55, 0.6 * lipz * (1 - gap))
    # bone: horns, cheek spines, brows
    glow = np.zeros(len(p))
    for t, w, seed in ((K.HORN, 0.05, 111), (K.CHEEK, 0.04, 121), (K.BROW, 0.012, 131)):
        d, u, _ = t.at(q)
        on = sstep(w, 0.0, d - t.rad(u)) * (sstep(0.0, 0.14, u) if t is not K.BROW else 0.42)
        if t is not K.BROW:                                  # not where it only passes over the skull
            on = on * sstep(-0.03, 0.01, K.skull(p) - (d - t.rad(u)))
        hb, cb, rb, _ = keratin(p, u * 2, seed, 0.20 + (0.9 * u if t is not K.BROW else 0.25))
        cb = mix(cb, PITCH * 1.5, sstep(0.6, 0.98, u) if t is not K.BROW else 0.0 * u)
        h, c, r = h * (1 - on) + hb * on, mix(c, cb, on), mix(r, rb, on)
    # wet mouth: everything under the gum line that faces in or down
    n = coords(ob, "normals")
    mouth = sstep(-0.028, -0.045, p[:, 2]) * sstep(0.28, 0.42, p[:, 1])
    inner = np.maximum(mouth, sstep(-0.25, -0.6, n[:, 2]) * sstep(0.33, 0.25, q[:, 0]) * sstep(0.3, 0.45, p[:, 1]) * (p[:, 2] < 0.10))
    ridge = np.sin(p[:, 1] * 60 + 3 * q[:, 0]) * 0.5 + 0.5
    c = mix(c, mix(C(0.19, 0.028, 0.032), C(0.05, 0.006, 0.012), ridge), inner)
    h, r = h * (1 - inner) + 0.007 * ridge * inner, mix(r, 0.16, inner)
    h, c, r = teeth(p, q, [K.FANG] + K.UPPER, h, c, r)
    # eyes: a slit in a burning iris
    e = (q - K.EYE) / K.K_EYE
    er = np.linalg.norm(e, axis=1)
    eye = sstep(1.09, 1.03, er) * (q[:, 0] > K.EYE[0] - 0.02)
    slit = gauss(e[:, 1], 0.12) * sstep(0.85, 0.5, np.abs(e[:, 2]))
    iris = sstep(0.86, 0.45, np.hypot(e[:, 1], e[:, 2]))
    c = mix(c, mix(mix(UMBER, AMBER, iris), PITCH * 0.4, slit), eye)
    h, r = h * (1 - eye), mix(r, 0.07, eye)
    rim = gauss(np.linalg.norm((q - K.EYE) / C(0.15, 0.18, 0.14), axis=1) - 1, 0.10) * (1 - eye)
    c = mix(c, PITCH, 0.6 * rim)
    pit = gauss(np.linalg.norm((q - C(0.375, 1.42, 0.09)) / C(0.05, 0.075, 0.035), axis=1), 0.9)
    c = mix(c, PITCH, 0.8 * pit)
    ray = noise(np.stack([np.arctan2(e[:, 2], e[:, 1]) * 2.5, er * 0.4, er * 0], 1), 3, 105, 2)
    c = c * (1 + 0.45 * ray * eye)[:, None]
    glow = np.clip(eye * iris * (1 - slit) * (0.65 + 0.35 * ray), 0, 1)
    return done(h, c, r, glow)


def teeth(p, q, tubes, h, c, r):
    for t in tubes:
        d, u, _ = t.at(q)
        on = sstep(0.010, 0.0, d - t.rad(u)) * sstep(0.10, 0.22, u)
        cb = mix(mix(IVORY * 0.75, C(0.74, 0.66, 0.50), sstep(0.1, 0.5, u)), HORN, 0.5 * gauss(u, 0.28))
        gum = gauss(u - 0.12, 0.10) * sstep(0.03, 0.0, d - t.rad(u))
        c = mix(mix(c, C(0.17, 0.02, 0.03), 0.8 * gum), cb, on)
        h, r = h * (1 - on) + 0.006 * gum, mix(r, 0.17, on)
    return h, c, r


def look_jaw(p, ob, K):
    p = p + K.HINGE
    q = K.both(p)
    dome, gap, rv = skin(p * C(1, 0.62, 1), 141, 1100)
    mott = noise(p, 2.4, 142, 3)
    h = 0.015 * dome - 0.006 * gap
    c = mix(SCALE, SCALE2 * 1.1, np.clip(0.5 * rv + 0.4 * mott + 0.1, 0, 1))
    c = mix(c, IVORY * 0.55, 0.75 * sstep(-0.20, -0.29, p[:, 2]))                            # pale throat
    c = mix(c, BRONZE, 0.35 * dome ** 3 * rv)
    c = mix(c, DEEP * 0.6, 0.85 * gap)
    r = 0.33 + 0.12 * rv + 0.25 * gap
    n = coords(ob, "normals")
    inner = sstep(0.15, 0.5, n[:, 2]) * sstep(-0.19, -0.13, p[:, 2])
    inner = np.maximum(inner, sstep(0.04, 0.0, K.ell(p, (0, 0.98, -0.05), (0.225, 0.71, 0.14))))
    wob = noise(p, 14, 143, 2)
    c = mix(c, mix(C(0.18, 0.026, 0.030), C(0.06, 0.008, 0.013), 0.5 + 0.5 * wob), inner)
    h, r = h * (1 - inner) + 0.004 * wob * inner, mix(r, 0.16, inner)
    tg = np.minimum(K.TONGUE(p * C(0.62, 1, 1)), K.FORK(q))
    on = sstep(0.012, 0.0, tg) * (p[:, 2] > -0.12)
    c = mix(c, mix(C(0.045, 0.012, 0.030), C(0.012, 0.006, 0.014), sstep(1.2, 1.7, p[:, 1])), on)
    h, r = h * (1 - on) + 0.004 * noise(p, 24, 144) * on, mix(r, 0.18, on)
    h, c, r = teeth(p, q, [K.LFANG] + K.LOWER, h, c, r)
    glow = 0.28 * inner * (1 - on) * sstep(0.75, 0.45, p[:, 1]) * sstep(0.0, 0.5, wob)         # light far back in the throat
    return done(h, c, r, glow)


def look_root(p, ob, K):
    a = np.arctan2(p[:, 2], p[:, 0])
    rad = np.hypot(p[:, 0], p[:, 2])
    v = a / TAU * 34 + 1.2 * noise(p, 2.2, 151, 2)
    h, c, r, glow = muscle(p, p[:, 1], v, 152)
    torn = sstep(0.10, 0.30, p[:, 1])
    c = mix(c, C(0.16, 0.05, 0.05), 0.5 * torn * sstep(-0.3, 0.5, noise(p, 6, 153, 2)))
    c = mix(c, BLOOD * 1.3, 0.6 * sstep(-0.05, -0.25, p[:, 1]))
    for k, t in enumerate(K.CLAWS):
        d, u, _ = t.at(p)
        on = sstep(0.035, 0.0, d - t.rad(u)) * sstep(0.10, 0.30, u)
        hb, cb, rb, _ = keratin(p, u * 2, 160 + k, 0.15 + 0.9 * u)
        cb = mix(cb, PITCH * 1.5, sstep(0.7, 1, u))
        h, c, r, glow = h * (1 - on) + hb * on, mix(c, cb, on), mix(r, rb, on), glow * (1 - on)
    return done(h, c, r, glow)


LOOKS = {
    "BellGauntR": look_gaunt, "BellPlate": look_plate, "BellSpur": tapered("SPUR", 13, 171, 0.22), "BellCrest": tapered("CREST", 9, 181, 0.25),
    "BellFlesh": look_flesh, "BellScale": look_scale, "BellHead": look_head, "BellJaw": look_jaw, "BellRoot": look_root,
}
CAGE = {"BellGauntR": 0.05, "BellFlesh": 0.09, "BellScale": 0.09, "BellPlate": 0.04, "BellRoot": 0.08, "BellHead": 0.05, "BellJaw": 0.04}


def unwrap_ring(ob):
    me = ob.data
    pa, pt, cap = attr(ob, "pa"), attr(ob, "pt"), attr(ob, "cap")
    out = np.zeros((len(me.loops), 2))
    for poly in me.polygons:
        vs = list(poly.vertices)
        ring = [v for v in vs if cap[v] < 0.5]
        ang = {v: pa[v] for v in ring}
        if max(ang.values()) - min(ang.values()) > math.pi:
            ang = {v: a + (TAU if a < math.pi else 0) for v, a in ang.items()}
        for li, vi in zip(poly.loop_indices, vs):
            t = pt[vi]
            out[li] = (ang.get(vi, np.mean(list(ang.values()))) / TAU, 0.04 + 0.92 * t if cap[vi] < 0.5 else t)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", out.astype(np.float32).ravel())


def sculpt_and_bake(low, high, size, out_dir, K, draft=False):
    scene, name = bpy.context.scene, low.name
    for o in scene.objects:
        o.select_set(False)
    high.select_set(True)
    bpy.context.view_layer.objects.active = high
    p, nrm = coords(high), coords(high, "normals")
    h, col, rough, glow, *metal = LOOKS[name](p, high, K)                                  # metal is optional
    print("SCULPT", name, len(p), "relief", h.min().round(4), h.max().round(4), "glow", glow.mean().round(3), flush=True)
    high.data.vertices.foreach_set("co", (p + nrm * h[:, None]).astype(np.float32).ravel())
    high.data.update()
    _color_attr(high.data, "c_col", col)
    _color_attr(high.data, "c_rg", np.stack([rough, glow, metal[0] if metal else glow], 1))
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    if scene.world is None:
        scene.world = bpy.data.worlds.new("bake")
    scene.world.light_settings.distance = 0.30
    bk = scene.render.bake
    bk.use_selected_to_active, bk.use_cage = True, True
    bk.cage_extrusion, bk.max_ray_distance, bk.margin = CAGE.get(name, 0.04), 0.0, 10
    lm = bpy.data.materials.new(name + "Bake")
    lm.use_nodes = True
    low.data.materials.clear(); low.data.materials.append(lm)
    node = lm.node_tree.nodes.new("ShaderNodeTexImage")
    lm.node_tree.nodes.active = node
    mats = {"col": _emit("col", "c_col"), "rg": _emit("rg", "c_rg")}
    high.select_set(True); low.select_set(True)
    bpy.context.view_layer.objects.active = low

    def bake(kind, mat, samples):
        img = bpy.data.images.new(f"{name}_{kind}", size, size, float_buffer=True)
        img.colorspace_settings.name = "Non-Color"
        node.image = img
        high.data.materials.clear(); high.data.materials.append(mats[mat])
        scene.cycles.samples = samples
        bpy.ops.object.bake(type=kind)
        return _pixels(img)[:, :, :3].copy()

    nor, colr, rg = bake("NORMAL", "col", 4), bake("EMIT", "col", 4), bake("EMIT", "rg", 4)
    ao = np.clip(bake("AO", "col", 8 if draft else 32)[:, :, 0], 0, 1)
    path = lambda k: os.path.join(out_dir, f"{name}_{k}.png")
    _save(colr * (0.28 + 0.72 * ao)[:, :, None], path("color"), srgb=True)
    _save(nor, path("normal"))
    _save(rg[:, :, 0] + 0.12 * (1 - ao), path("rough"))
    _save(rg[:, :, 1], path("glow"))
    if metal:
        _save(rg[:, :, 2], path("metal"))
