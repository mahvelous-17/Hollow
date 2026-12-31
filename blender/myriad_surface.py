# Surface detail for the Myriad kit: UV layouts, the high-resolution sculpt and
# the bake to Roblox SurfaceAppearance maps. Used by myriad_kit.py.
#
# How it works: every piece is built twice from the same function, once as the
# game mesh and once very dense (about a million vertices). The dense copy is
# sculpted by moving its vertices along their normals (pits, horn fibres,
# growth lips, gouges, chipped edges, muscle strands) and painted per vertex.
# Cycles then bakes that sculpt onto the game mesh:
#   _color   sRGB, with ambient occlusion from the sculpt multiplied in
#   _normal  tangent space, OpenGL (+Y), what Roblox expects
#   _rough / _metal   greyscale
#   _glow    greyscale emissive mask: the light in the seams, grooves and edges
#
# Design rules learnt from playtests: hard edges stay hard (nothing here rounds
# the silhouette), no bright crack network over the armour (it read as lava
# rock), no wavy bands (folded metal), no noisy roughness on the blades
# (speckle), and no long parallel lines or round pits: they read as nailed
# planks from the gameplay camera, so the body is structured across its length.
# Large areas stay dark and calm; detail gathers at rims, roots,
# grooves and edges.
import bpy, math, os
import numpy as np
from scipy.ndimage import map_coordinates, spline_filter
from scipy.spatial import cKDTree

TAU = 2 * math.pi


# ------------------------------------------------------------------ helpers
def sstep(a, b, x):
    x = np.clip((x - a) / (b - a), 0, 1)
    return x * x * (3 - 2 * x)


def mix(a, b, f):
    f = np.asarray(f)[:, None] if np.ndim(a) > 1 or np.ndim(b) > 1 or np.shape(a) == (3,) else f
    return np.asarray(a) * (1 - f) + np.asarray(b) * f


_lattice = {}


def noise(p, freq, seed=0, octaves=1, gain=0.5, period_y=None):
    """Smooth value noise, about -1..1. freq: scalar or per-axis (stretching the
    noise along an axis makes fibres). period_y: whole number of cells after
    which the noise repeats along Y."""
    freq = np.broadcast_to(np.asarray(freq, float), (3,)).copy()
    out, amp, tot = 0.0, 1.0, 0.0
    for o in range(octaves):
        ny = int(period_y * 2 ** o) if period_y else 48
        key = (seed + 17 * o, ny)
        if key not in _lattice:
            g = np.random.default_rng(key[0]).uniform(-1, 1, (48, ny, 48))
            _lattice[key] = spline_filter(g, order=3, mode="grid-wrap").astype(np.float32)
        q = (p * freq * 2 ** o + (0.0 if period_y else 13.7 * o)).T
        out = out + amp * map_coordinates(_lattice[key], q, order=3, mode="grid-wrap", prefilter=False)
        tot += amp
        amp *= gain
    return out / tot * 1.7


def cells(p, density, seed, box):
    """Distances to the nearest and second nearest of random points, and a
    random value per nearest point (pits, tubercles, pores)."""
    lo, hi = np.asarray(box[0], float), np.asarray(box[1], float)
    rng = np.random.default_rng(seed)
    pts = rng.uniform(lo, hi, (int(density * np.prod(hi - lo)), 3))
    d, i = cKDTree(pts).query(p, k=2, workers=-1)
    return d[:, 0], d[:, 1], rng.uniform(0, 1, len(pts))[i[:, 0]]


def gouges(u, v, segs):
    """Cuts: a V-shaped trench with a raised burr on both sides. u, v are
    surface coordinates in studs; segs are (u0, v0, u1, v1, width, depth)."""
    h, cut = np.zeros(len(u)), np.zeros(len(u))
    for u0, v0, u1, v1, w, depth in segs:
        du, dv = u1 - u0, v1 - v0
        L2 = du * du + dv * dv
        t = ((u - u0) * du + (v - v0) * dv) / L2
        tc = np.clip(t, 0, 1)
        dist = np.hypot(u - u0 - tc * du, v - v0 - tc * dv)
        ww = w * np.clip(4 * tc * (1 - tc), 0.02, 1) ** 0.6  # pointed at both ends
        x = dist / ww
        trench = np.clip(1 - x, 0, 1)
        burr = np.exp(-((x - 1.25) / 0.3) ** 2)
        h = np.minimum(h, -depth * trench) + 0.25 * depth * burr * (ww / w)
        cut = np.maximum(cut, trench)
    return h, cut


def attr(ob, name):
    a = ob.data.attributes[name]
    out = np.empty(len(a.data), np.float32)
    a.data.foreach_get("value", out)
    return out.astype(float)


def coords(ob, what="vertices"):
    n = len(ob.data.vertices)
    out = np.empty(n * 3, np.float32)
    if what == "normals":
        ob.data.vertex_normals.foreach_get("vector", out)
    else:
        ob.data.vertices.foreach_get("co", out)
    return out.reshape(-1, 3).astype(float)


# ------------------------------------------------------------------ UVs
def unwrap(ob):
    """Purpose-made layouts: no wasted space, seams on the flanks or hidden."""
    me = ob.data
    uv = me.uv_layers.new(name="UVMap")
    out = np.zeros((len(me.loops), 2))
    co = coords(ob)
    G = 0.012  # gutter
    if ob.name == "MyriadPlate":
        # top half, bottom half, and a thin strip for the hidden inner wall
        pa, pt, inner = attr(ob, "pa"), attr(ob, "pt"), attr(ob, "inner")
        for p in me.polygons:
            vs = list(p.vertices)
            c = np.exp(1j * pa[vs]).mean()
            top = c.imag >= 0
            mid = math.pi / 2 if top else -math.pi / 2
            ins = inner[vs].min() > 0.5
            for li, vi in zip(p.loop_indices, vs):
                d = math.atan2(math.sin(pa[vi] - mid), math.cos(pa[vi] - mid)) / math.pi + 0.5
                if ins:
                    lo, hi = 0.94, 1 - G
                    x = G + (1 - 2 * G) * (d * 0.49 + (0 if top else 0.51))
                else:
                    lo, hi = (G, 0.455) if top else (0.475, 0.92)
                    x = G + (1 - 2 * G) * d
                    if inner[vi] > 0.5:  # the thin rim faces share the outer edge
                        x = min(max(x, G), 1 - G)
                t = pt[vi]
                if not ins and inner[vi] > 0.5:
                    t = t - 0.012 if t < 0.5 else t + 0.012
                out[li] = (x, lo + (hi - lo) * t)
    elif ob.name in ("MyriadBlade", "MyriadSpike"):
        # both faces drawn flat side by side
        mn, mx = co.min(0), co.max(0)
        sc = (1 - 2 * G) / max(mx[1] - mn[1], 2 * (mx[0] - mn[0]) + G)
        for p in me.polygons:
            top = co[list(p.vertices)][:, 2].mean() >= 0
            for li, vi in zip(p.loop_indices, p.vertices):
                x = (co[vi, 0] - mn[0]) * sc
                out[li] = (G + (x if top else 1 - 2 * G - x), G + (co[vi, 1] - mn[1]) * sc)
    elif ob.name == "MyriadSpear":
        # top and bottom side by side, tapering less than the shape does so the
        # tip keeps texture; the collar cap sits in the lower strip
        pa, pu = attr(ob, "pa"), attr(ob, "pu")
        centre = len(pa) - 2
        for p in me.polygons:
            vs = list(p.vertices)
            cap = centre in vs
            ring = [v for v in vs if v < centre]
            top = np.sin(pa[ring]).mean() >= 0
            mid = math.pi / 2 if top else -math.pi / 2
            for li, vi in zip(p.loop_indices, vs):
                if cap:
                    x = 0.12 + co[vi, 0] * 0.16
                    y = 0.09 + co[vi, 2] * 0.16
                    out[li] = (x, y)
                    continue
                d = math.atan2(math.sin(pa[vi] - mid), math.cos(pa[vi] - mid)) / math.pi
                if vi > centre:
                    d = 0.0
                u = pu[vi]
                w = 0.235 * (1 - 0.8 * u ** 1.3)
                out[li] = ((0.25 if top else 0.75) - d * 2 * w * (1 if top else -1), 0.2 + (0.985 - 0.2) * u)
    elif ob.name == "MyriadFlesh":
        pa, pt, cap = attr(ob, "pa"), attr(ob, "pt"), attr(ob, "cap")
        for p in me.polygons:
            vs = list(p.vertices)
            ring = [v for v in vs if cap[v] < 0.5]
            base = pa[ring[0]]
            ang = {v: base + math.atan2(math.sin(pa[v] - base), math.cos(pa[v] - base)) for v in ring}
            wrap = min(ang.values()) < -1e-4
            if max(ang.values()) > TAU - 1e-4 and min(ang.values()) < 0.1:
                wrap = False
            for li, vi in zip(p.loop_indices, vs):
                a = ang.get(vi, np.mean(list(ang.values()))) + (TAU if wrap else 0)
                t = pt[vi]
                out[li] = (a / TAU, 0.06 + 0.88 * t if cap[vi] < 0.5 else (0.0 if t < 0.5 else 1.0))
    uv.data.foreach_set("uv", out.astype(np.float32).ravel())


# ------------------------------------------------------------------ looks
# linear colours
INK = np.array((0.010, 0.004, 0.013))     # recesses
PLUM = np.array((0.034, 0.009, 0.040))    # armour
WINE = np.array((0.062, 0.006, 0.016))    # armour near living flesh
BONE = np.array((0.34, 0.25, 0.37))       # worn edges
JET = np.array((0.0085, 0.0045, 0.013))   # blades
STEEL = np.array((0.30, 0.24, 0.36))      # ground cutting edge
CLOT = np.array((0.070, 0.003, 0.006))    # dried blood
VENOM = np.array((0.80, 0.012, 0.30))     # the light inside: rose at the skirt of a seam
HOT = np.array((1.0, 0.36, 0.70))         # and nearly white where it is deepest


def lit(col, glow):
    """Roblox multiplies the glow by the colour map, so the light is painted in as well."""
    g = np.clip(glow, 0, 1)
    return mix(col, mix(VENOM, HOT, sstep(0.55, 1.0, g)), sstep(0.02, 0.35, g))


def horn(p, seed, along=(26, 1.6, 26)):
    """Fine fibres running along Y, the grain of horn and claws."""
    return 0.65 * noise(p, along, seed, 2) + 0.35 * noise(p, np.array(along) * 2.3, seed + 5)


def finish(col, rough, metal, glow=None):
    n = len(col)
    return (np.clip(col, 0, 1), np.clip(rough, 0.05, 1), np.clip(metal, 0, 1),
            np.clip(glow, 0, 1) if glow is not None else np.zeros(n))


def look_plate(p, ob):
    pa, t, hi, inner = attr(ob, "pa"), attr(ob, "pt"), attr(ob, "hi"), attr(ob, "inner")
    lat, under = attr(ob, "lat"), attr(ob, "under") * 2
    box = ((-0.62, -1.0, -0.35), (0.62, 0.55, 0.65))
    back = 1 - sstep(0.02, 0.3, under)                    # the hard back plate
    flank = sstep(0.1, 0.5, under) * (1 - sstep(1.1, 1.7, under))  # soft leathery side
    belly = sstep(1.1, 1.7, under)
    rear = 1 - sstep(0.0, 0.34, t)                        # thick, weathered lip
    front = sstep(0.72, 0.95, t)                          # slides under the next lip
    big = noise(p, 2.2, 1, 3)
    mid = noise(p, 7, 2, 3)
    fib = horn(p, 3)
    wob = 0.014 * noise(p, 3.5, 4, 2)
    lw = lat + wob * (1 - sstep(0.9, 1, lat))
    # the two long sutures every centipede back plate has, splaying toward the rear
    sut_c = 0.20 + 0.34 * np.abs(t - 0.62) ** 1.3 * 2
    x = (lw - sut_c) / 0.015
    suture = np.exp(-x ** 2) * sstep(0.12, 0.2, t) * (1 - sstep(0.60, 0.74, t))
    sut_lip = (np.exp(-((x - 2.0) / 0.9) ** 2) + np.exp(-((x + 2.0) / 0.9) ** 2)) * sstep(0.14, 0.24, t) * (1 - front)
    # raised margin along the side edge, with a gutter inside it
    x = (lw - 0.735) / 0.018
    gutter = 0.35 * np.exp(-(x / 2) ** 2) * sstep(0.14, 0.24, t) * (1 - front)
    margin = sstep(0.75, 0.80, lw) * (1 - front)
    # soft swelling of the three fields the sutures leave
    swell = (np.cos(np.clip(lw / sut_c, 0, 1) * math.pi / 2) * 0.5 +
             np.sin(np.clip((lw - sut_c) / (0.735 - sut_c), 0, 1) * math.pi)) * np.sin(np.clip((t - 0.2) / 0.62, 0, 1) * math.pi) ** 0.7
    # layered growth lips behind the rear lip
    # and, fainter, over the whole back: arcs that follow the pointed rear edge
    g = t * 8.5 + 0.9 * noise(p, 3.2, 6, 3) - 1.6 * lat ** 2
    frac = g - np.floor(g)
    growth = np.minimum((1 - frac) ** 1.5, frac * 10) * sstep(-0.45, 0.35, noise(p, 2.6, 25, 2)) * sstep(0.13, 0.2, t) * \
        (0.55 + 0.45 * np.maximum(1 - sstep(0.22, 0.34, t), front))
    # tubercles crowd the rear lip and the margin; pores fill between them
    spike = (lat < 0.17) * (t < 0.26) * back
    d1, d2, rv = cells(p, 16000, 7, box)
    tub_mask = sstep(0.3, 0.8, np.maximum(rear * 1.05, 0.8 * margin) + 0.35 * big - 0.12) * (1 - spike)
    tub = np.clip(1 - (d1 / (0.007 + 0.010 * rv)) ** 2, 0, 1) * (rv > 0.3) * tub_mask
    e1, e2, ev = cells(p, 26000, 8, box)
    # the fine cell pattern of real cuticle, plus wrinkles bunched up behind the lip
    cell = 1 - sstep(0.0, 0.007, e2 - e1)
    wr = 1 - np.abs(noise(p, (7, 34, 7), 27, 2)) * 2.4
    wr = np.clip(wr, 0, 1) ** 2 * np.maximum(rear * sstep(0.12, 0.2, t), 0.8 * front)
    pore = np.clip(1 - e1 / (0.004 + 0.008 * ev), 0, 1) * (ev > 0.6) * sstep(-0.2, 0.5, mid) * (1 - tub_mask * 0.6)
    # battle damage: mostly fine scores along the body, a few deep cuts
    rng = np.random.default_rng(11)
    segs = []
    for _ in range(20):
        u0, v0 = rng.uniform(0.1, 1.05), rng.uniform(-0.34, 0.34)
        a, L = rng.uniform(0.2, 2.9), rng.uniform(0.04, 0.15)
        deep = rng.random() < 0.14
        segs.append((u0, v0, u0 + math.cos(a) * L, v0 + math.sin(a) * L,
                     0.010 if deep else 0.0035, 0.013 if deep else 0.004))
    gh, cut = gouges(np.where(pa < math.pi, pa / math.pi * 1.15, 9), p[:, 1], segs)
    # chips bitten out of the hard edges only
    chip_n = noise(p, 21, 12, 2)
    edge = np.clip(hi, 0, 1)
    chip = sstep(0.45, 0.62, chip_n) * sstep(0.18, 0.5, edge) * (1 - spike)
    hard = (0.022 * swell - 0.016 * suture + 0.004 * sut_lip - 0.012 * gutter + 0.004 * margin - 0.012 * growth
            + 0.0065 * tub - 0.004 * pore - 0.0015 * cell - 0.006 * wr + 0.0006 * fib * (1 - 0.6 * tub_mask) + 0.003 * mid + gh - 0.010 * chip) * (1 - 0.75 * spike)
    # flank: folded hide with little hard islands in it
    w1 = noise(p, (9, 5, 26), 26, 3)
    fold = 1 - np.abs(w1) * 2.2
    isl = np.clip(1 - (cells(p, 5200, 29, box)[0] / (0.02 + 0.02 * rv)) ** 2, 0, 1) * (rv > 0.55)
    soft = 0.012 * np.clip(fold, 0, 1) ** 2 * -1 + 0.010 * isl + 0.003 * mid
    # belly: one smooth plate with a groove down each side
    bx = (lw - 0.36) / 0.03
    bg = 0.4 * np.exp(-(bx / 2) ** 2) * sstep(0.1, 0.2, t) * (1 - front)
    bel = -0.012 * bg - 0.012 * growth - 0.0015 * cell + 0.004 * mid
    h = back * hard + flank * soft + belly * bel
    h *= np.where(inner > 0.5, 0.2, 1)

    dark = np.clip(0.95 * suture + 0.9 * gutter + 0.45 * pore + 0.62 * growth + 0.35 * wr + 0.28 * cell, 0, 0.93)
    col = mix(PLUM * 0.55, PLUM * 1.35, sstep(-0.7, 0.8, big + 0.25 * mid))
    col = mix(col, np.array((0.018, 0.008, 0.042)), 0.45 * sstep(0.1, 0.9, noise(p, 1.7, 21, 2)))  # cold violet drift
    col = mix(col, WINE, 0.75 * np.maximum(front * 0.9, rear * 0.35) * sstep(-0.6, 0.5, mid + 0.2))
    col = mix(col, INK, dark)
    col = mix(col, PLUM * 2.2, 0.30 * sut_lip + 0.35 * tub)
    col = mix(col, CLOT, 0.7 * sstep(0.35, 0.75, noise(p, (5, 2, 5), 23, 3)) * np.maximum(rear, front) * (1 - tub))
    wear = sstep(0.42, 0.8, edge + 0.22 * chip_n + 0.10 * fib)
    col = mix(col, BONE, 0.72 * wear * (1 - chip))
    col = mix(col, WINE * 1.3, 0.8 * chip)
    col = mix(col, BONE * 0.22, 0.6 * sstep(0.3, 0.9, cut))
    hide = mix(np.array((0.110, 0.006, 0.012)), np.array((0.020, 0.002, 0.006)), np.clip(fold, 0, 1) ** 2)
    hide = mix(hide, PLUM * 1.2, 0.85 * sstep(0.1, 0.5, isl))
    col = mix(col, hide, flank)
    bcol = mix(mix(PLUM * 0.5, WINE, 0.35 + 0.35 * sstep(-0.5, 0.6, big)), INK, np.clip(0.9 * bg + 0.6 * growth + 0.25 * cell, 0, 0.9))
    col = mix(col, bcol, belly)
    col = np.where(inner[:, None] > 0.5, mix(INK, CLOT, sstep(-0.5, 0.6, mid)), col)

    rough = 0.31 + 0.08 * big + 0.03 * fib
    rough = rough + 0.35 * dark + 0.08 * rear - 0.07 * tub - 0.05 * sut_lip
    rough = mix(rough, 0.24, wear) + 0.25 * chip + 0.2 * cut
    rough = mix(rough, 0.16, 0.7 * front * sstep(-0.2, 0.6, mid))  # wet where it slides over flesh
    rough = mix(rough, 0.34 + 0.2 * np.clip(fold, 0, 1) ** 2, flank)
    # beetle sheen: violet, wine and steel blue drifting into each other
    drift = noise(p, 1.3, 81, 2)
    sheen = mix(np.array((0.085, 0.010, 0.120)), np.array((0.016, 0.022, 0.130)), sstep(-0.5, 0.6, drift))
    col = mix(col, sheen, 0.55 * back * (1 - dark) * (1 - wear) * (1 - chip) * (inner < 0.5))
    metal = np.maximum(0.10 + 0.35 * wear * (1 - chip), 0.55 * back * (1 - dark)) * (1 - flank)
    # light in the two sutures and the side gutter, swelling toward the front, and none in between
    seam = np.exp(-((lw - sut_c) / 0.011) ** 2) * sstep(0.12, 0.2, t) * (1 - sstep(0.60, 0.74, t))
    side = np.exp(-((lw - 0.735) / 0.012) ** 2) * sstep(0.16, 0.3, t) * (1 - sstep(0.62, 0.86, t))
    halo = np.exp(-np.abs(lw - sut_c) / 0.05) * sstep(0.12, 0.2, t) * (1 - sstep(0.60, 0.74, t))
    lip = 0.8 * np.exp(-((t - 0.05) / 0.018) ** 2) * sstep(0.12, 0.4, lat)
    glow = np.clip((seam + 0.75 * side + 0.10 * halo) * back + lip * back, 0, 1) * (1 - chip) * (inner < 0.5) * (1 - spike)
    return h, finish(lit(col, glow), rough, metal, glow)


def look_blade(p, ob):
    u, v, hi = attr(ob, "pu"), attr(ob, "pv"), attr(ob, "hi")
    small = ob.name.startswith("MyriadSpike")
    k = 0.62 if small else 1.0
    side = np.sign(p[:, 2])
    # coordinates that follow the curve: q runs along the blade
    L = 1.35 if small else 2.35
    q = np.stack([v * (1 - u) ** 0.8 * 0.7, u * L, 0.31 * side], 1)
    big = noise(p, 2.4, 31, 3)
    fib = horn(q, 33, (30, 1.3, 9))
    d = np.where(v <= 0.6, v / 0.6, (1 - v) / 0.4)     # 0 at an edge, 1 on the spine
    root = 1 - sstep(0.05, 0.30, u)
    # ground bevel: a crisp shoulder where the sharpened edge starts
    shoulder = np.exp(-((d - 0.125) / 0.018) ** 2) * sstep(0.10, 0.2, u)
    bevel = 1 - sstep(0.112, 0.128, d)
    # blood groove down the middle of the flat, ending before the tip
    fe = sstep(0.17, 0.24, u) * (1 - sstep(0.66, 0.78, u))
    fw = np.abs(v - 0.43) / (0.085 * (1 - 0.45 * u))
    fuller = np.clip(1 - fw ** 2, 0, 1) ** 0.6 * fe
    fl_lip = np.exp(-((fw - 1.12) / 0.16) ** 2) * fe
    # knuckled root: ridges and pores where the claw leaves the plate
    fl = noise(q, (6, 0.9, 5), 35)                  # deep flutes running out of the root
    ridges = sstep(0.05, 0.75, fl) * root * (1 - bevel)
    # small V notches knocked into the cutting edges
    nr = np.random.default_rng(37)
    nick = np.zeros(len(u))
    for _ in range(5 if small else 9):
        c, w, side_v = nr.uniform(0.25, 0.8), nr.uniform(0.006, 0.016), nr.random() < 0.7
        nick = np.maximum(nick, np.clip(1 - np.abs(u - c) * L / w - d / 0.13, 0, 1) * ((v < 0.6) == side_v))
    rng = np.random.default_rng(39)
    segs = []
    for _ in range(6 if small else 10):
        u0, v0 = rng.uniform(0.15, 0.85) * L, rng.uniform(0.05, 0.6) * k
        a, ln = rng.normal(0, 0.35), rng.uniform(0.1, 0.45) * k
        segs.append((u0, v0, u0 + math.cos(a) * ln, v0 + math.sin(a) * ln, 0.006 * k, 0.006 * k))
    gh, cut = gouges(u * L, np.where(side > 0, v * 0.7 * k, 5 - v * 0.7 * k), segs +
                     [(a, 5 - b, c, 5 - e, w, dp) for a, b, c, e, w, dp in
                      [(s[0] * 0.9 + 0.1, s[1] * 0.8 + 0.05, s[2] * 0.9 + 0.1, s[3] * 0.8 + 0.05, s[4], s[5]) for s in segs]])
    h = k * (0.002 * shoulder - 0.020 * fuller + 0.006 * fl_lip - 0.007 * ridges
             + 0.0005 * fib * (1 - bevel) - 0.016 * nick) + gh

    col = mix(JET * 0.8, JET * 2.1, sstep(-0.6, 0.8, big))
    col = mix(col, WINE * 0.8, 0.8 * root * sstep(-0.5, 0.6, big + 0.4 * (1 - u * 4)))
    col = mix(col, INK * 0.6, np.clip(0.7 * fuller + 0.35 * ridges, 0, 0.9))
    col = mix(col, CLOT, 0.55 * fuller * sstep(0.0, 0.6, noise(q, (6, 2, 6), 41, 2)))
    col = mix(col, PLUM * 1.5, 0.5 * fl_lip + 0.45 * shoulder)
    steel = np.clip(bevel * sstep(0.12, 0.24, u), 0, 1)
    edge = np.clip(hi, 0, 1)
    col = mix(col, STEEL * 0.20, 0.75 * steel)
    col = mix(col, STEEL * 1.9, sstep(0.25, 0.9, edge) * (1 - 0.8 * nick))
    col = mix(col, STEEL * 0.35, 0.6 * cut)
    rough = 0.27 + 0.035 * big + 0.02 * fib + 0.25 * fuller + 0.12 * ridges + 0.10 * root
    rough = mix(rough, 0.20, steel) + 0.12 * cut + 0.2 * nick
    metal = 0.15 + 0.5 * steel + 0.15 * sstep(0.3, 0.9, edge)
    # the groove is full of light at the root and thins to a thread; the cutting edge carries it to the point
    core = np.clip(1 - (fw / 0.42) ** 2, 0, 1) * fe * (1 - 0.35 * u)
    skirt = 0.16 * np.exp(-np.clip(fw - 0.4, 0, 9) / 0.5) * fe
    rim = sstep(0.055, 0.0, d) * (v < 0.6) * sstep(0.16, 0.5, u)
    glow = np.clip(core + skirt + 0.9 * rim, 0, 1) * (1 - nick)
    return h, finish(lit(col, glow), rough, metal, glow)


def look_spear(p, ob):
    a, u, hi = attr(ob, "pa"), attr(ob, "pu"), attr(ob, "hi")
    ca, sa = np.cos(a), np.sin(a)
    dr = np.arctan2(np.sin(a - math.pi / 2), np.cos(a - math.pi / 2))   # 0 on the dorsal ridge
    db = np.arctan2(np.sin(a + math.pi / 2), np.cos(a + math.pi / 2))   # 0 on the belly
    away = np.minimum(np.abs(dr), np.abs(db))
    rad = np.hypot(p[:, 0], p[:, 2] + 0.24 * u ** 2.2) + 1e-6
    q = np.stack([a * 0.45 * (0.35 + rad), p[:, 1], 0 * a], 1)
    big = noise(p, 2.0, 51, 3)
    mid = noise(p, 6, 52, 3)
    q3 = np.stack([p[:, 0] / rad * 0.5, p[:, 1], (p[:, 2] + 0.24 * u ** 2.2) / rad * 0.5], 1)
    fib = horn(q3, 53, (24, 1.2, 24))
    fade = 1 - sstep(0.72, 0.95, u)
    # overlapping chevron plates sweeping back from the ridge, three a side
    chev = np.zeros(len(p)); step = np.zeros(len(p)); shade = np.zeros(len(p))
    for c0 in (0.13, 0.29, 0.47):
        s = u - (c0 + 0.13 * (away / 1.57) ** 1.2 * 1.0) + 0.006 * mid
        chev += 0.022 * sstep(-0.004, 0.004, -s) * np.exp(-np.clip(-s, 0, 1) / 0.09)
        step = np.maximum(step, np.exp(-((s + 0.008) / 0.007) ** 2))
        shade = np.maximum(shade, np.exp(-np.clip(s, 0, 1) / 0.02) * (s > -0.002))
    # two long channels beside the ridge, a second pair by the cutting edges
    def channel(c, w):
        x = np.abs(away - c) / w
        return np.clip(1 - x * x, 0, 1) ** 0.7, np.exp(-((x - 1.15) / 0.18) ** 2)
    m = sstep(0.17, 0.26, u) * fade
    c1, l1 = channel(0.34, 0.10)
    c2, l2 = channel(1.05, 0.085)
    ch, cl = np.maximum(c1, 0.3 * c2) * m, np.maximum(l1, 0.3 * l2) * m
    side = np.exp(-(np.arctan2(sa, np.abs(ca)) / 0.16) ** 2) * sstep(0.12, 0.25, u)
    collar = 1 - sstep(0.02, 0.17, u)
    box = ((-0.62, -0.4, -0.75), (0.62, 2.1, 0.6))
    d1, _, rv = cells(p, 9000, 57, box)
    tub = np.clip(1 - (d1 / (0.007 + 0.010 * rv)) ** 2, 0, 1) * (rv > 0.35) * sstep(0.3, 0.8, collar + 0.3 * big)
    e1, e2, ev = cells(p, 15000, 58, box)
    cell = (1 - sstep(0.0, 0.008, e2 - e1)) * (1 - sstep(0.35, 0.7, u))
    wr = np.clip(1 - np.abs(noise(q3, (7, 30, 7), 62, 2)) * 2.4, 0, 1) ** 2 * np.maximum(collar, 0.6 * shade)
    pore = np.clip(1 - e1 / (0.005 + 0.009 * ev), 0, 1) * (ev > 0.6) * sstep(0.0, 0.6, mid + 0.5 * collar) * (1 - sstep(0.4, 0.6, u))
    rng = np.random.default_rng(59)
    segs = []
    for _ in range(22):
        v0, u0 = rng.uniform(0.25, 1.7), rng.uniform(0, TAU * 0.4)
        an, ln = rng.normal(math.pi / 2, 0.4), rng.uniform(0.12, 0.55)
        deep = rng.random() < 0.3
        segs.append((u0, v0, u0 + math.cos(an) * ln, v0 + math.sin(an) * ln, 0.009 if deep else 0.0035, 0.012 if deep else 0.004))
    gh, cut = gouges(a * 0.4, p[:, 1], segs)
    edge = np.maximum(np.exp(-(dr / (0.028 + 0.05 * u)) ** 2), np.exp(-(np.arctan2(sa, np.abs(ca)) / 0.035) ** 2)) * sstep(0.1, 0.3, u)
    chip_n = noise(p, 15, 60, 2)
    nick = sstep(0.55, 0.72, chip_n) * sstep(0.3, 0.6, edge) * fade * (np.abs(sa) < 0.3)
    thin = np.clip(rad / 0.12, 0.05, 1)       # calm the relief toward the needle tip
    h = thin * (chev - 0.022 * ch + 0.007 * cl + 0.0065 * tub - 0.008 * pore - 0.0014 * cell - 0.006 * wr + 0.0007 * fib
                + 0.003 * mid * fade - 0.010 * nick + gh)

    col = mix(PLUM * 0.55, PLUM * 1.25, sstep(-0.7, 0.8, big + 0.25 * mid))
    col = mix(col, np.array((0.017, 0.007, 0.040)), 0.6 * sstep(0.0, 0.9, noise(p, 1.5, 61, 2)))
    col = mix(col, WINE, 0.7 * np.maximum(collar, 0.5 * shade))
    col = mix(col, INK, np.clip(0.85 * ch + 0.28 * cell + 0.35 * wr + 0.75 * pore + 0.85 * shade * (1 - collar * 0.4), 0, 0.93))
    col = mix(col, CLOT, 0.6 * ch * sstep(0, 0.6, mid))
    col = mix(col, JET * 1.5, 0.75 * sstep(0.45, 0.95, u))            # blackens to the point
    col = mix(col, PLUM * 2.2, 0.4 * cl + 0.3 * tub)
    col = mix(col, BONE * 0.45, 0.6 * step * sstep(-0.1, 0.7, chip_n + 0.5 * mid + 0.2))
    steel = side
    col = mix(col, STEEL * 0.35, 0.6 * steel)
    wear = sstep(0.45, 0.95, edge + 0.14 * chip_n)
    col = mix(col, STEEL * 1.0, (0.8 - 0.45 * (np.abs(sa) > 0.5)) * wear * (1 - nick))
    col = mix(col, BONE * 0.22, 0.6 * sstep(0.3, 0.9, cut))
    rough = 0.27 + 0.06 * big + 0.03 * fib + 0.3 * ch + 0.3 * pore + 0.2 * shade - 0.06 * step + 0.12 * collar
    rough = mix(rough, 0.2, np.maximum(steel * 0.8, wear)) + 0.18 * cut + 0.2 * nick
    metal = 0.12 + 0.4 * np.maximum(steel, wear)
    # light along the channels beside the ridge, under each overlapping plate, and down both edges
    vein = np.exp(-((away - 0.34) / 0.045) ** 2) * m
    under = np.clip(shade * (step < 0.4), 0, 1) ** 2 * sstep(0.12, 0.5, away) * fade * 0.75
    blade = np.exp(-(np.arctan2(sa, np.abs(ca)) / 0.05) ** 2) * sstep(0.2, 0.45, u)
    glow = np.clip(vein + under + 0.95 * blade, 0, 1) * (1 - nick)
    return h, finish(lit(col, glow), rough, metal, glow)


def look_flesh(p, ob):
    """Wet muscle: strand bundles twisting along the tail, torn sinew across
    them, light in the clefts. Everything repeats along Y."""
    a, t = attr(ob, "pa"), attr(ob, "pt")
    y = t
    ring = np.stack([np.cos(a) * 0.5, y, np.sin(a) * 0.5], 1)

    def pn(freq, cy, seed, octv=1):
        return noise(ring, (freq, cy, freq), seed, octv, period_y=cy)
    warp = 0.16 * pn(3, 2, 71) + 0.03 * pn(7, 3, 72)
    N = 13
    s = (a + warp) / TAU * N + 1.0 * y              # one strand step per link: still periodic
    k = np.floor(s)
    f = s - k - 0.5                                 # -0.5..0.5 across a bundle
    rnd = np.random.default_rng(73).uniform(0, 1, 4 * N)[(k % N).astype(int)]
    prof = np.sqrt(np.clip(1 - (2 * f) ** 2, 0, 1))
    cleft = 1 - sstep(0.0, 0.42, prof)
    fib = np.stack([np.cos(s * TAU / N) * 0.5, y, np.sin(s * TAU / N) * 0.5], 1)
    fine = np.clip(0.5 + 0.6 * noise(fib, (30, 2, 30), 74, 2, period_y=2), 0, 1)
    micro = pn(34, 5, 75, 2)
    # sinew webs stretched across the clefts
    web_n = np.abs(pn(6, 5, 76, 2))
    web = (1 - sstep(0.02, 0.11, web_n)) * sstep(-0.1, 0.5, pn(3, 2, 77))
    clot = sstep(0.25, 0.7, pn(5, 4, 78, 3))
    h = 0.050 * prof * (0.75 + 0.5 * rnd) + 0.009 * fine * (1 - cleft) + 0.003 * micro + 0.016 * web * (0.4 + cleft) + 0.008 * clot
    deep, meat, fat = np.array((0.06, 0.0015, 0.004)), np.array((0.21, 0.006, 0.010)), np.array((0.60, 0.17, 0.13))
    col = mix(deep, meat, np.clip(prof * (0.55 + 0.6 * rnd) + 0.12 * micro, 0, 1))
    col = mix(col, meat * 1.45, 0.45 * (1 - fine) * prof)
    col = mix(col, fat, 0.55 * web)
    col = mix(col, CLOT, 0.65 * clot * (1 - web))
    glow = np.clip(cleft * (1 - 0.75 * web) * (1 - 0.6 * clot) + 0.10 * prof * (1 - clot), 0, 1)
    col = mix(col, np.array((0.90, 0.03, 0.26)), 0.80 * cleft * (1 - web) * (1 - 0.6 * clot))
    rough = 0.24 + 0.08 * micro + 0.12 * web + 0.15 * clot + 0.1 * cleft
    return h, finish(col, rough, np.zeros(len(p)), glow)


LOOKS = {"MyriadPlate": look_plate, "MyriadBlade": look_blade, "MyriadSpike": look_blade,
         "MyriadSpear": look_spear, "MyriadFlesh": look_flesh}
CAGE = {"MyriadPlate": 0.032, "MyriadFlesh": 0.09, "MyriadSpear": 0.05, "MyriadBlade": 0.03, "MyriadSpike": 0.025}
# which greyscale maps a piece gets besides roughness (default: ARMOUR_MAPS)
MAPS = {"MyriadFlesh": ("glow",)}
ARMOUR_MAPS = ("metal", "glow")


# ------------------------------------------------------------------ bake
def _color_attr(me, name, rgb):
    a = me.color_attributes.new(name, "FLOAT_COLOR", "POINT")
    a.data.foreach_set("color", np.concatenate([rgb, np.ones((len(rgb), 1))], 1).astype(np.float32).ravel())


def _emit(name, attribute):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    N, L = m.node_tree.nodes, m.node_tree.links
    N.clear()
    at = N.new("ShaderNodeAttribute"); at.attribute_name = attribute
    em = N.new("ShaderNodeEmission")
    out = N.new("ShaderNodeOutputMaterial")
    L.new(at.outputs["Color"], em.inputs["Color"])
    L.new(em.outputs["Emission"], out.inputs["Surface"])
    return m


def _pixels(img):
    w, h = img.size
    a = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(h, w, 4)


def _save(arr, path, srgb=False):
    """arr: h x w x 3 (or h x w) floats, bottom row first."""
    if arr.ndim == 2:
        arr = np.repeat(arr[:, :, None], 3, 2)
    arr = np.clip(arr, 0, 1)
    if srgb:
        arr = np.where(arr <= 0.0031308, arr * 12.92, 1.055 * arr ** (1 / 2.4) - 0.055)
    h, w, _ = arr.shape
    img = bpy.data.images.new("save", w, h, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(np.concatenate([arr, np.ones((h, w, 1))], 2).astype(np.float32).ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    print("BAKED", path, flush=True)


def sculpt_and_bake(low, high, size, out_dir):
    scene = bpy.context.scene
    name = low.name
    # one smoothing subdivision: about a million vertices, creases a hair wide
    for o in scene.objects:
        o.select_set(False)
    high.select_set(True)
    bpy.context.view_layer.objects.active = high
    for poly_smooth in (high.data,):
        poly_smooth.polygons.foreach_set("use_smooth", np.ones(len(poly_smooth.polygons), bool))
    # angles wrap at 2 pi, so carry them through the subdivision as sin / cos
    if "pa" in high.data.attributes:
        ang = attr(high, "pa")
        for nm, val in (("_c", np.cos(ang)), ("_s", np.sin(ang))):
            high.data.attributes.new(nm, "FLOAT", "POINT").data.foreach_set("value", val.astype(np.float32))
    mod = high.modifiers.new("sub", "SUBSURF")
    mod.levels = mod.render_levels = 1
    bpy.ops.object.modifier_apply(modifier="sub")
    if "sharp_edge" in high.data.attributes:
        high.data.attributes.remove(high.data.attributes["sharp_edge"])
    if "_c" in high.data.attributes:
        ang = np.arctan2(attr(high, "_s"), attr(high, "_c")) % TAU
        high.data.attributes["pa"].data.foreach_set("value", ang.astype(np.float32))
    p, nrm = coords(high), coords(high, "normals")
    h, (col, rough, metal, glow) = LOOKS[name](p, high)
    print("SCULPT", name, "verts", len(p), "relief", round(float(h.min()), 4), round(float(h.max()), 4), flush=True)
    high.data.vertices.foreach_set("co", (p + nrm * h[:, None]).astype(np.float32).ravel())
    high.data.update()
    _color_attr(high.data, "c_col", col)
    _color_attr(high.data, "c_rmg", np.stack([rough, metal, glow], 1))

    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    if scene.world is None:
        scene.world = bpy.data.worlds.new("bake")
    scene.world.light_settings.distance = 0.22
    bk = scene.render.bake
    bk.use_selected_to_active = True
    bk.use_cage = True
    bk.cage_extrusion = CAGE.get(name, 0.035)
    bk.max_ray_distance = 0.0
    bk.margin = 12
    lm = bpy.data.materials.new(name + "Bake")
    lm.use_nodes = True
    low.data.materials.clear()
    low.data.materials.append(lm)
    node = lm.node_tree.nodes.new("ShaderNodeTexImage")
    lm.node_tree.nodes.active = node
    mats = {"col": _emit("col", "c_col"), "rmg": _emit("rmg", "c_rmg")}
    high.select_set(True)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low

    def bake(kind, mat, samples):
        img = bpy.data.images.new(f"{name}_{kind}_raw", size, size, float_buffer=True)
        img.colorspace_settings.name = "Non-Color"
        node.image = img
        high.data.materials.clear()
        high.data.materials.append(mats[mat])
        scene.cycles.samples = samples
        bpy.ops.object.bake(type=kind)
        return _pixels(img)[:, :, :3].copy()

    nor = bake("NORMAL", "col", 8)
    colr = bake("EMIT", "col", 8)
    rmg = bake("EMIT", "rmg", 8)
    ao = bake("AO", "col", 48)[:, :, 0]
    path = lambda k: os.path.join(out_dir, f"{name}_{k}.png")
    _save(colr * (0.30 + 0.70 * np.clip(ao, 0, 1))[:, :, None], path("color"), srgb=True)
    _save(nor, path("normal"))
    _save(rmg[:, :, 0] + 0.12 * (1 - np.clip(ao, 0, 1)), path("rough"))
    for kind, channel in (("glow", 2), ("metal", 1)):
        if kind in MAPS.get(name, ARMOUR_MAPS):
            _save(rmg[:, :, channel], path(kind))
