# Surface of the Stormline kit: relief, colour, roughness, glow and metal per vertex of the dense
# copy (baked by bellwether_surface.sculpt_and_bake).
#
# Palette: burnt copper with verdigris in the hollows, porcelain gone yellow and crazed, and deep
# sea-green glass lit mint along its fractures.
import math
import numpy as np
from myriad_surface import sstep, mix, noise, cells, attr, TAU
from bellwether_surface import C, gauss, cracks

COPPER, BRIGHT, BURNT, SOOT = C(0.33, 0.105, 0.040), C(0.62, 0.26, 0.115), C(0.085, 0.024, 0.012), C(0.012, 0.008, 0.007)
VERDI = C(0.055, 0.225, 0.165)
GLAZE, CREAM, STAIN, CRAZE = C(0.70, 0.67, 0.58), C(0.52, 0.44, 0.31), C(0.20, 0.115, 0.050), C(0.055, 0.032, 0.018)
DEEP, SEA, PALE, MINT = C(0.002, 0.030, 0.028), C(0.008, 0.145, 0.115), C(0.14, 0.50, 0.38), C(0.42, 1.0, 0.74)


def copper(p, seed):
    """Flayed muscle turned to metal: long fibres, beaten dents, soot and green rust in the low places."""
    fib = 0.6 * noise(p, (26, 4, 26), seed, 3) + 0.4 * noise(p, (60, 9, 60), seed + 1, 2)
    big, mid = noise(p, 2.2, seed + 2, 3), noise(p, 8, seed + 3, 3)
    crk = cracks(p, 4.5, seed + 4, 0.030)
    d, _, rv = cells(p, 700, seed + 5, (p.min(0) - 0.1, p.max(0) + 0.1))
    pit = np.clip(1 - d / (0.012 + 0.024 * rv), 0, 1) * (rv > 0.6)
    h = 0.0075 * fib + 0.006 * mid - 0.012 * crk - 0.010 * pit
    lo = np.clip(-0.8 * fib - 0.5 * mid, 0, 1)
    c = mix(COPPER, BURNT, sstep(0.0, 0.55, big + 0.35 * mid))
    c = mix(c, BRIGHT, 0.65 * sstep(0.18, 0.70, fib) * sstep(-0.5, 0.4, -big))
    heat = gauss(big - 0.05, 0.10) * 0.35                                                    # blue-violet temper lines
    c = mix(c, C(0.11, 0.045, 0.13), heat)
    rust = sstep(0.12, 0.45, noise(p, 3.1, seed + 7, 4)) * np.clip(0.30 + lo, 0, 1)
    c = mix(c, VERDI, 0.75 * rust)
    c = mix(c, SOOT, np.clip(0.85 * crk + 0.6 * pit + 0.45 * lo, 0, 0.92))
    return h, c, 0.36 + 0.10 * mid + 0.30 * rust + 0.2 * crk - 0.10 * sstep(0.2, 0.7, fib), np.clip(1 - 0.85 * rust - 0.5 * crk, 0, 1)


def porcelain(p, seed, along=None):
    """Fired bone: a glassy glaze, crazed all over, chipped to the rough clay at the thin places."""
    big, mid = noise(p, 2.0, seed, 3), noise(p, 7, seed + 1, 3)
    box = (p.min(0) - 0.1, p.max(0) + 0.1)
    w = p + 0.035 * np.column_stack([noise(p, 5, seed + k, 2) for k in (2, 3, 4)])
    d1, d2, rv = cells(w, 75, seed + 5, box)
    craze = 1 - sstep(0.0, 0.020, d2 - d1)
    e1, e2, _ = cells(w, 700, seed + 6, box)
    fine = (1 - sstep(0.0, 0.010, e2 - e1)) * sstep(-0.1, 0.4, big)
    chip = sstep(0.42, 0.47, noise(p, 5.5, seed + 8, 4))
    h = 0.0050 * mid - 0.011 * craze - 0.004 * fine - 0.013 * chip + 0.003 * (rv - 0.5)
    c = mix(GLAZE, CREAM, sstep(-0.15, 0.65, big + 0.25 * mid) * 0.9)
    c = mix(c, c * 0.86, rv * 0.7)
    c = mix(c, STAIN, 0.55 * sstep(0.25, 0.75, noise(p, 3.4, seed + 9, 3)))
    c = mix(c, STAIN * 1.4, 0.55 * chip)
    c = mix(c, CRAZE, np.clip(0.80 * craze + 0.40 * fine, 0, 0.9))
    if along is not None:                                                                    # growth lines, like a nail
        g = (along * 9 + 0.6 * noise(p, 3, seed + 10, 2)) % 1
        line = np.maximum(gauss(g, 0.09), gauss(g - 1, 0.09))
        h = h - 0.006 * line; c = mix(c, STAIN, 0.38 * line)
    return h, c, 0.17 + 0.10 * mid + 0.42 * chip + 0.25 * craze, craze


def glass(p, seed, density=26, edge=None):
    """Fractured glass: every shard tilts its own way and light leaks along the breaks."""
    box = (p.min(0) - 0.2, p.max(0) + 0.2)
    w = p * C(0.35, 1, 1) + 0.05 * np.column_stack([noise(p, 3.5, seed + k, 2) for k in (1, 2, 3)])
    d1, d2, rv = cells(w, density, seed + 4, box)
    gap = d2 - d1
    crack = 1 - sstep(0.0, 0.026, gap)
    halo = np.exp(-gap / 0.055)
    vein = (1 - sstep(0.0, 0.07, np.abs(noise(p, 6, seed + 6, 3)))) * sstep(0, 0.5, noise(p, 2.2, seed + 7, 2))
    tilt = noise(p + rv[:, None] * 7, 2.6, seed + 5)
    h = 0.014 * (rv - 0.5) + 0.010 * tilt - 0.014 * crack + 0.0025 * noise(p, 20, seed + 8, 2)
    c = mix(DEEP, SEA, np.clip(0.25 + 0.6 * rv + 0.35 * tilt, 0, 1))
    c = mix(c, PALE, 0.35 * halo + 0.25 * vein)
    glow = np.clip(0.95 * crack + 0.28 * halo * (0.5 + rv) + 0.30 * vein, 0, 1)
    if edge is not None:
        c = mix(c, PALE, 0.6 * edge); glow = np.clip(glow + 0.55 * edge, 0, 1)
    c = mix(c, MINT, 0.75 * crack)
    return h, c, 0.07 + 0.10 * crack + 0.05 * np.abs(tilt), glow


def three(p, parts, seed, along=None, edge=None, density=26):
    """Blend the three materials by which of the piece's fields a point lies on."""
    a, b, g = parts
    soft = 0.012
    on_g = sstep(soft, -soft, g - np.minimum(a, b))
    on_b = sstep(soft, -soft, b - a) * (1 - on_g)
    on_a = 1 - on_b - on_g
    ha, ca, ra, ma = copper(p, seed)
    hb, cb, rb, _ = porcelain(p, seed + 30, along)
    hg, cg, rg, glow = glass(p, seed + 60, density, edge)
    # the current warms the copper beside the glass, and dirt gathers where plates meet flesh
    seam = np.exp(-np.abs(b - a) / 0.030) * (1 - on_g)
    near = np.exp(-np.maximum(g, 0) / 0.05) * (1 - on_g)
    h = ha * on_a + hb * on_b + hg * on_g - 0.006 * seam
    W = lambda x, y, z: x * on_a[:, None] + y * on_b[:, None] + z * on_g[:, None]
    c = W(ca, cb, cg)
    c = mix(c, SOOT, 0.55 * seam)
    c = mix(c, PALE, 0.20 * near)
    return (h, np.clip(c, 0, 1), np.clip(ra * on_a + rb * on_b + rg * on_g + 0.12 * seam, 0.05, 1),
            np.clip(glow * on_g + 0.10 * near, 0, 1), np.clip(ma * on_a * (1 - 0.6 * seam), 0, 1))


def look_blade(which, seed):
    def look(p, ob, K):
        b = getattr(K, which)
        _, u, w = b.frame(p)
        W = np.maximum(b.edge(u), 1e-3)
        lip = sstep(0.80, 0.97, w / W) * (w > 0.03)
        return three(p, b.parts(p), seed, None, lip, 34)
    return look


def look_part(name, seed, axis=1):
    def look(p, ob, K):
        return three(p, K.PARTS[name](p), seed, p[:, axis])
    return look


def look_sinew(p, ob, K):
    a, t = attr(ob, "pa"), attr(ob, "pt")
    q = np.stack([np.cos(a) * 0.5, t, np.sin(a) * 0.5], 1)
    v = a / TAU * 5 + t                                                                     # one whole strand of twist: the ends meet
    f = v % 1 - 0.5
    prof = np.sqrt(np.clip(1 - (2 * f) ** 2, 0, 1))
    n = lambda fr, s, o=2: noise(q, (fr, round(fr), fr), s, o, period_y=round(fr))
    fine, big = n(14, 901, 3), n(3, 902, 3)
    c = mix(BURNT, COPPER, np.clip(prof * 0.9 + 0.3 * fine, 0, 1))
    c = mix(c, BRIGHT, 0.5 * sstep(0.2, 0.7, fine) * prof)
    rust = sstep(0.1, 0.5, big) * (1 - prof * 0.6)
    c = mix(c, VERDI, 0.6 * rust)
    cleft = 1 - sstep(0.0, 0.40, prof)
    glow = cleft * sstep(-0.3, 0.4, n(2, 903))
    c = mix(c, MINT * 0.6, 0.7 * glow)
    return 0.05 * prof + 0.007 * fine, np.clip(c, 0, 1), np.clip(0.36 + 0.1 * fine + 0.3 * rust, 0.05, 1), glow, np.clip(1 - rust - glow, 0, 1)


LOOKS = {
    "StormFang": look_blade("FANG", 210), "StormSickle": look_blade("SICKLE", 310), "StormCuff": look_part("StormCuff", 410),
    "StormGreave": look_part("StormGreave", 510), "StormCap": look_part("StormCap", 610), "StormSpine": look_part("StormSpine", 710),
    "StormSinew": look_sinew,
}
CAGE = {"StormFang": 0.045, "StormSickle": 0.045, "StormCuff": 0.06, "StormGreave": 0.06, "StormCap": 0.075, "StormSpine": 0.06, "StormSinew": 0.09}
