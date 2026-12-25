# Surface looks for the Marrow kit: the sculpted relief and the colour, roughness,
# metal and glow of every part. The bake itself is shared with the Myriad kit
# (myriad_surface.sculpt_and_bake).
#
# Every look gets the dense vertices `p` and reads the attributes the builders
# left on the mesh: `pa` angle round the part, `ps` 0..1 along it.
# What makes it read as flesh and not as plastic, in order of importance:
#   * muscle comes in bundles with dark clefts, and ends in pale tendon
#   * a wet skin: low roughness with dry, rough spots, never one even shine
#   * hue changes: arterial red, bruised purple, yellowish fat, black clots
import math
import numpy as np
from myriad_surface import sstep, mix, noise, cells, gouges, attr, finish, TAU

DEEP = np.array((0.030, 0.0008, 0.0026))    # clefts
MEAT = np.array((0.150, 0.0042, 0.0085))    # muscle
FRESH = np.array((0.270, 0.0090, 0.0125))   # crests of the bundles
BRUISE = np.array((0.066, 0.0030, 0.0190))  # purple drift
SINEW = np.array((0.270, 0.0620, 0.0520))   # tendon and fascia
CLOT = np.array((0.026, 0.0012, 0.0024))
VEIN = np.array((0.050, 0.0020, 0.0120))
JET = np.array((0.0075, 0.0050, 0.0075))    # hard hook
HORN = np.array((0.050, 0.0260, 0.0230))    # hook near the flesh
IVORY = np.array((0.400, 0.2900, 0.2050))   # bone spurs
EDGE = np.array((0.420, 0.3400, 0.3000))    # worn cutting edge


def bundles(a, y, r, count, twist, seed, wander=0.16):
    """Muscle bundles running along a tube. Returns the round profile across a
    bundle, the cleft mask, a random value per bundle and fine fibres."""
    q = np.stack([np.cos(a) * r, y, np.sin(a) * r], 1)
    warp = wander * noise(q, (1.6, 0.8, 1.6), seed, 2) + 0.03 * noise(q, 6, seed + 1)
    s = (a + warp + twist * y) / TAU * count
    k = np.floor(s)
    f = s - k - 0.5
    rnd = np.random.default_rng(seed + 2).uniform(0, 1, count)[(k % count).astype(int)]
    prof = np.sqrt(np.clip(1 - (2 * f) ** 2, 0, 1))
    cleft = 1 - sstep(0.0, 0.40, prof)
    ang = s * TAU / count
    w = np.stack([np.cos(ang) * r, y, np.sin(ang) * r], 1)
    fine = np.clip(0.5 + 0.6 * noise(w, (26, 1.1, 26), seed + 3, 2), 0, 1)
    return prof, cleft, rnd, fine, q


def veins(q, freq, seed, width=0.045):
    """Branching raised vessels: the zero lines of a warped noise."""
    w = q + 0.10 * np.stack([noise(q, 2.7, seed + 4), noise(q, 2.7, seed + 5), noise(q, 2.7, seed + 6)], 1)
    n = np.abs(noise(w, freq, seed, 2))
    keep = sstep(-0.05, 0.35, noise(q, 0.9, seed + 7, 2))
    return np.clip(1 - n / width, 0, 1) ** 0.7 * keep


def meat(a, y, r, count, twist, seed, tendon, shade, scale=1.0, wander=0.16, groove=0.0):
    """Shared flesh. groove: 0..1 in the big grooves the builder cut between bundles. tendon: 0..1 where muscle turns into sinew. shade: 0..1
    darkening from neighbours the bake cannot see. scale: size of the relief."""
    prof, cleft, rnd, fine, q = bundles(a, y, r, count, twist, seed, wander)
    deep = sstep(0.35, 0.95, groove)
    big = noise(q, 1.3, seed + 8, 3)
    mid = noise(q, 5, seed + 9, 3)
    micro = noise(q, 24, seed + 10, 2)
    fascia = sstep(0.25, 0.75, noise(q, (1.8, 0.9, 1.8), seed + 11, 3) + 0.25 * mid) * (1 - tendon)
    web = (1 - sstep(0.02, 0.09, np.abs(noise(q, (4.5, 3.4, 4.5), seed + 12, 2)))) * sstep(0.0, 0.5, noise(q, 2.2, seed + 13)) * (1 - tendon)
    ves = veins(q, 2.1, seed + 14) * (1 - 0.7 * tendon)
    clot = sstep(0.35, 0.8, noise(q, 3.0, seed + 15, 3)) * (1 - tendon)
    # tendon: tight parallel cords with a satin sheen, no fat bundles
    cord = noise(np.stack([np.cos(a + twist * y) * r, y, np.sin(a + twist * y) * r], 1), (17, 0.7, 17), seed + 16, 2)
    # short creases across the fibres, where the muscle bunches up
    crease = np.clip(1 - np.abs(noise(q, (3, 13, 3), seed + 17, 2)) * 3, 0, 1) ** 2 * sstep(0.0, 0.6, big) * (1 - tendon)
    h = scale * ((0.052 * prof * (0.7 + 0.6 * rnd)) * (1 - 0.8 * tendon) + 0.013 * fine * (1 - cleft) * (1 - tendon)
                 + 0.010 * cord * tendon + 0.004 * micro * (1 - fascia) + 0.022 * ves
                 + 0.013 * web * (0.4 + cleft) + 0.006 * clot * (1 + mid) - 0.008 * crease + 0.012 * mid * (1 - tendon))
    col = mix(DEEP, MEAT, np.clip(prof * (0.6 + 0.5 * rnd) + 0.10 * micro, 0, 1))
    col = mix(col, FRESH, 0.75 * sstep(0.45, 1.0, prof) * sstep(0.40, 0.75, fine) * (1 - fascia))
    col = mix(col, BRUISE, 0.75 * sstep(0.1, 0.8, big))
    col = mix(col, SINEW * 0.45, 0.38 * fascia * (0.35 + 0.65 * prof))
    col = mix(col, SINEW * 0.8, 0.55 * web)
    pale = mix(SINEW * 0.42, SINEW * 1.05, sstep(-0.5, 0.6, cord))
    pale = mix(pale, MEAT * 1.1, 0.5 * sstep(-0.2, 0.7, mid + big))
    col = mix(col, pale, 0.78 * tendon)
    col = mix(col, VEIN, 0.85 * sstep(0.15, 0.7, ves))
    col = mix(col, CLOT, 0.8 * clot)
    col = mix(col, DEEP, 0.55 * crease)
    col = mix(col, DEEP, 0.70 * deep * (1 - 0.6 * web))
    cleft = np.clip(0.55 * cleft + deep, 0, 1)
    glow = np.clip(cleft * (1 - web) * (1 - tendon) * (1 - 0.6 * clot) * 0.8 + 0.12 * prof * (1 - clot) * (1 - tendon), 0, 1)
    col = col * (1 - 0.72 * shade)[:, None]
    rough = 0.26 + 0.09 * mid + 0.05 * micro - 0.08 * fascia + 0.13 * tendon + 0.28 * clot + 0.10 * cleft + 0.05 * (1 - fine)
    return h, col, rough, glow * (1 - 0.5 * shade), dict(q=q, big=big, mid=mid, micro=micro, prof=prof, cleft=cleft, cord=cord)


def centred(h):
    """Relief that goes in as much as out, so the bake cage can stay tight."""
    return h - np.median(h)


def look_root(p, ob):
    a, s, lobe, inner = attr(ob, "pa"), attr(ob, "ps"), attr(ob, "lobe"), attr(ob, "inner")
    y = p[:, 2]
    q0 = np.stack([np.cos(a), y, np.sin(a)], 1)
    ragged = 0.10 * noise(q0, (2.2, 1.0, 2.2), 5, 3)
    # tendon: a ring of sinew where it anchors in the back, and the sheath the cords leave by
    tendon = np.maximum(0.55 * (1 - sstep(0.05, 0.22, s + ragged)), 0.9 * sstep(0.83, 0.95, s + ragged))
    groove = 1 - sstep(0.0, 0.55, lobe)          # between the three heads
    shade = np.clip(0.75 * (1 - sstep(0.0, 0.16, s)) + 0.6 * groove * sstep(0.2, 0.6, s), 0, 1)
    h, col, rough, glow, m = meat(a, y, 0.5, 27, 0, 101, tendon, shade, scale=0.62, wander=0.20, groove=attr(ob, "groove"))
    glow = np.maximum(glow, 0.55 * groove * sstep(0.25, 0.7, s) * (1 - tendon))
    # bone spurs: torn flesh round the foot, stained old bone, worn pale at the point
    up = attr(ob, "spur")
    pn = noise(p, 9, 111, 3)
    pit = noise(p, (34, 34, 9), 112, 2)
    bone = sstep(0.30, 0.38, up + 0.07 * pn)
    torn = np.exp(-((up + 0.07 * pn - 0.24) / 0.09) ** 2) * (up > 0.01)
    bcol = mix(HORN * 1.5, IVORY, sstep(0.40, 0.90, up + 0.10 * pn))
    bcol = mix(bcol, HORN * 0.6, 0.55 * sstep(0.15, 0.7, pit))
    bcol = mix(bcol, CLOT * 2, 0.75 * sstep(0.05, 0.55, noise(p, 5, 113, 3)) * (1 - sstep(0.6, 0.95, up)))
    col = mix(mix(col, FRESH * 0.8, 0.6 * torn), bcol, bone)
    h = mix(h + 0.022 * torn, 0.010 + 0.007 * pn - 0.006 * sstep(0.2, 0.7, pit), bone)
    rough, glow = mix(rough, 0.42 + 0.12 * pit + 0.05 * pn, bone), glow * (1 - bone)
    # inside of the sheath: dark and wet
    col = mix(col, DEEP, 0.9 * inner)
    h, rough, glow = h * (1 - 0.7 * inner), mix(rough, 0.2, inner), glow * (1 - inner) + 0.25 * inner
    return centred(h), finish(col, rough, np.zeros(len(p)), glow)


def look_strand(p, ob):
    a, s = attr(ob, "pa"), attr(ob, "ps")
    y = p[:, 2]
    q0 = np.stack([np.cos(a), y, np.sin(a)], 1)
    ragged = 0.055 * noise(q0, (1.8, 0.7, 1.8), 7, 3) + 0.02 * np.cos(a)
    t = s + ragged
    tendon = np.zeros(len(p))
    for c, w in ((0.37, 0.035), (0.70, 0.045)):
        tendon = np.maximum(tendon, 0.8 * (1 - sstep(w, w + 0.05, np.abs(t - c))))
    tendon = np.maximum(tendon, sstep(0.88, 0.97, t))
    # +X looks away from the braid's axis: the far side sits in its neighbours' shadow
    shade = sstep(0.15, 1.0, -attr(ob, "ta"))
    h, col, rough, glow, _ = meat(a, y, 0.24, 12, 0, 131, tendon, shade, scale=0.45, groove=attr(ob, "groove"))
    glow = np.maximum(glow, 0.45 * shade * (1 - tendon))
    return centred(h), finish(col, rough, np.zeros(len(p)), glow)


def look_hook(p, ob):
    a, s, bl = attr(ob, "pa"), attr(ob, "ps"), attr(ob, "blade")   # blade: <0 on the neck, 0..1 along the hook
    y = p[:, 2]
    ca, sa = np.cos(a), np.sin(a)
    q0 = np.stack([ca * 0.4, y, sa * 0.4], 1)
    rag = noise(q0, (2.4, 0.9, 2.4), 11, 3)
    # black tongues of horn grip the flesh: seven, of uneven length
    ton = 0.5 + 0.5 * np.cos(7 * a + 0.8 * rag + 1.0)
    reach = 0.13 - 0.30 * ton ** 1.5 * (0.75 + 0.25 * np.cos(2 * a + 1)) + 0.02 * rag
    solid = attr(ob, "solid")                     # the fork's claws are horn all the way
    horn = np.maximum(sstep(-0.006, 0.010, bl - reach), solid)
    lip = np.exp(-((bl - reach - 0.008) / 0.012) ** 2) * (1 - solid)
    under = np.exp(-np.clip(reach - bl, 0, 1) / 0.02) * (1 - horn)   # flesh swollen against the horn

    tendon = np.clip(0.75 * (1 - sstep(-0.42, -0.30, bl + 0.05 * rag)) + 0.35 * sstep(-0.16, -0.02, bl), 0, 1)
    fh, fcol, frough, fglow, _ = meat(a, y, 0.32, 18, 0, 161, tendon, 0.45 * under, scale=0.6, groove=attr(ob, "groove"))
    fh = fh + 0.020 * under

    u = np.clip(bl, 0, 1)
    side = np.sign(sa)
    big, mid = noise(p, 1.9, 171, 3), noise(p, 7, 172, 3)
    grain = noise(np.stack([ca * 0.45, y, side * 0.3], 1), (24, 0.9, 6), 173, 2)
    chip_n = noise(p, 15, 174, 2)
    # +X is the inner, cutting edge
    d_in = np.clip((1 - ca) / 2, 0, 1)
    bevel = 1 - sstep(0.085, 0.10, d_in)
    shoulder = np.exp(-((d_in - 0.097) / 0.010) ** 2)
    m = sstep(0.10, 0.20, u)
    # growth rings of horn, crowded at the root
    g = 15 * u ** 0.72 + 0.35 * noise(q0, 2.0, 175, 2) + 0.55 * d_in
    fr = g - np.floor(g)
    ring = np.minimum((1 - fr) ** 1.6, fr * 9) * (1 - sstep(0.30, 0.62, u)) * (1 - bevel)
    # two long grooves on the flat, the lower one short
    def groove(c, w, u0, u1):
        x = np.abs(d_in - c) / w
        return np.clip(1 - x * x, 0, 1) ** 0.7 * sstep(u0, u0 + 0.08, u) * (1 - sstep(u1 - 0.14, u1, u))
    gr = np.maximum(groove(0.30, 0.085, 0.16, 0.86), 0.8 * groove(0.60, 0.075, 0.12, 0.52))
    pore = np.clip(1 - cells(p, 5200, 177, ((-0.8, -0.5, 0.8), (0.8, 0.5, 5.2)))[0] / 0.013, 0, 1) * sstep(0.0, 0.5, mid) * (1 - sstep(0.25, 0.5, u))
    rng = np.random.default_rng(178)
    segs = []
    for _ in range(26):
        v0, x0 = rng.uniform(1.8, 4.3), rng.uniform(0.15, 2.9) + (0 if rng.random() < 0.5 else math.pi)
        an, ln = rng.normal(1.2, 0.5), rng.uniform(0.10, 0.5)
        deep = rng.random() < 0.25
        segs.append((x0 * 0.35, v0, x0 * 0.35 + math.cos(an) * ln, v0 + math.sin(an) * ln, 0.010 if deep else 0.004, 0.011 if deep else 0.004))
    gh, cut = gouges(a * 0.35, y, segs)
    edge_in = np.exp(-(d_in / 0.012) ** 2) * m
    edge_out = np.exp(-((1 - d_in) / 0.010) ** 2) * m * 0.55
    nick = sstep(0.50, 0.68, chip_n) * sstep(0.2, 0.6, np.maximum(edge_in, bevel * m)) * (1 - sstep(0.8, 0.95, u))
    thin = np.clip(1.15 - u, 0.12, 1)
    hh = thin * (0.030 * lip - 0.016 * ring - 0.010 * gr - 0.009 * pore + 0.0012 * grain + 0.004 * mid + 0.004 * shoulder * m - 0.014 * nick + gh) + 0.018
    hcol = mix(JET * 0.8, JET * 2.0, sstep(-0.7, 0.8, big + 0.3 * grain))
    hcol = mix(hcol, HORN, 0.85 * (1 - sstep(0.02, 0.36, u + 0.10 * big)) * sstep(-0.5, 0.5, grain + 0.3))
    hcol = mix(hcol, MEAT * 0.35, 0.55 * (1 - sstep(0.0, 0.16, bl - reach)))
    hcol = mix(hcol, JET * 0.35, np.clip(0.75 * gr + 0.6 * ring + 0.6 * pore, 0, 0.9))
    hcol = mix(hcol, CLOT * 1.6, 0.6 * gr * sstep(0.0, 0.6, mid))
    hcol = mix(hcol, EDGE * 0.13, 0.7 * bevel * m)
    hcol = mix(hcol, EDGE * 0.9, np.clip(edge_in + edge_out, 0, 1) * (1 - 0.8 * nick) * (0.75 + 0.25 * sstep(-0.3, 0.5, chip_n)))
    hcol = mix(hcol, EDGE * 0.25, 0.55 * cut)
    # dried blood toward the point
    blood = sstep(0.15, 0.65, noise(q0, (3.0, 1.0, 3.0), 179, 3) + 0.6 * sstep(0.45, 0.95, u) - 0.25)
    hcol = mix(hcol, np.array((0.060, 0.0015, 0.0035)), 0.6 * blood * (1 - edge_in))
    hrough = 0.34 + 0.07 * big + 0.05 * grain + 0.2 * gr + 0.18 * ring + 0.2 * pore - 0.10 * bevel * m + 0.1 * cut + 0.15 * nick - 0.08 * lip - 0.10 * blood
    hmetal = 0.06 + 0.35 * np.clip(bevel * m + edge_in, 0, 1)

    inner = attr(ob, "inner")
    fcol, fh = mix(fcol, DEEP, 0.9 * inner), fh * (1 - 0.7 * inner)
    h = fh * (1 - horn) + hh * horn
    col = mix(fcol, hcol, horn)
    rough = mix(frough, hrough, horn)
    glow = fglow * (1 - horn) + horn * (0.16 + 0.35 * gr + 0.2 * ring)
    return centred(h), finish(col, rough, hmetal * horn, glow)


def look_wound(p, ob):
    a, s = attr(ob, "pa"), attr(ob, "ps")        # s: 0 at the hole, 1 at the outer edge
    r = np.hypot(p[:, 0], p[:, 1])
    q = np.stack([p[:, 0], p[:, 1], p[:, 2] * 0.5], 1)
    big, mid, micro = noise(q, 2.2, 201, 3), noise(q, 7, 202, 3), noise(q, 26, 203, 2)
    # fibres torn outward from the hole
    count = 21
    x = (a + 0.55 * noise(q, 2.2, 204, 3)) / TAU * count
    k = np.floor(x)
    f = x - k - 0.5
    rnd = np.random.default_rng(205).uniform(0, 1, count)[(k % count).astype(int)]
    prof = np.sqrt(np.clip(1 - (2 * f) ** 2, 0, 1))
    cleft = 1 - sstep(0, 0.45, prof)
    raw = 1 - sstep(0.42, 0.72, s + 0.12 * big)       # open flesh near the root
    rim = np.exp(-((s + 0.12 * big - 0.58) / 0.10) ** 2)   # swollen torn skin
    ves = veins(np.stack([p[:, 0], p[:, 1], 0 * r], 1), 3.1, 207, 0.07) * sstep(0.35, 0.6, s)
    # the outer fingers are vessels running under the skin
    h = raw * (0.030 * prof * (0.6 + 0.8 * rnd) + 0.006 * micro) + 0.020 * rim + 0.024 * ves + 0.012 * mid * (1 - 0.5 * raw)
    col = mix(DEEP, MEAT * 1.15, np.clip(prof * (0.55 + 0.6 * rnd), 0, 1))
    col = mix(col, FRESH, 0.5 * sstep(0.6, 1, prof) * sstep(0, 0.6, mid))
    col = mix(col, SINEW * 0.7, 0.6 * (rnd > 0.78) * prof * raw)
    skin = mix(BRUISE * 1.1, MEAT * 0.55, sstep(-0.5, 0.6, big + 0.4 * mid))
    col = mix(skin, col, raw)
    col = mix(col, MEAT * 0.9, 0.55 * rim)
    col = mix(col, VEIN * 0.7, 0.8 * ves)
    col = mix(col, CLOT, 0.75 * sstep(0.3, 0.8, noise(q, 4.5, 209, 3)))
    col = mix(col, CLOT * 0.8, 0.8 * sstep(0.80, 1.0, s))
    col = mix(col, DEEP, 0.85 * (1 - sstep(0.02, 0.22, s)))
    rough = 0.25 + 0.10 * mid + 0.05 * micro + 0.12 * (1 - raw) - 0.06 * rim
    glow = np.clip(raw * (0.75 * cleft + 0.12) + 0.8 * (1 - sstep(0.0, 0.2, s)), 0, 1)
    return centred(h), finish(col, rough, np.zeros(len(p)), glow)
