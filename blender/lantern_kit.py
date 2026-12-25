# Lantern Moth kit: Hollow's winged kagune, modelled, textured and skinned.
#   python blender/lantern_kit.py <outdir> [--only=LanternFore,...] [--draft]
# (needs bpy, numpy, scipy, Pillow). 1 unit = 1 stud.
#
#   LanternFore   the forewing: a tall, hooked blade of scaled, scorched membrane on black lacquer ribs
#   LanternHind   the hindwing, drawn out into one long streamer
#   LanternFlame.png        a strip of fire that tiles along its length (Beams)
# The flipbook for the ParticleEmitters comes from blender/flame_sim.py.
#
# Each wing is a flat fan built around its hinge at the origin: +Z (Roblox +Y) runs
# along the leading rib, +X toward the trailing edge. A point is (angle from +Z, radius).
# The bones sit on that polar grid: one hub, then one per rib and station, and weights
# are linear between neighbours. The game poses them (LanternWings.luau), so it can fold
# the fan, stretch a rib into a blade or wrap a wing round the body.
# Front and back are the same, so the left wing is the same mesh turned over.
import bpy, math, os, sys
import numpy as np
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt
from PIL import Image, ImageDraw
from scipy import ndimage

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]

# ---- the contract with LanternWings.luau: rib angles in degrees, station radii in studs
WINGS = {
    "LanternFore": dict(
        ribs=(0, 14, 29, 45, 62), stations=(1.3, 2.6, 3.9, 5.2, 6.6),
        reach=(6.45, 5.75, 5.25, 4.5, 3.6),            # how far each rib runs
        outline=((-20, 0.42), (-9, 1.1), (-6.5, 2.2), (-5.4, 3.6), (-4.2, 5.0), (-1.5, 6.2), (4.0, 6.85), (6.6, 6.45), (9, 6.0),
                 (13, 5.8), (17.5, 5.95), (20, 5.55), (24, 5.3), (29, 5.42), (33.5, 5.5), (35.5, 5.0), (39, 4.65), (44, 4.72), (49, 4.72),
                 (51, 4.2), (54.5, 3.85), (60, 3.9), (66, 3.8), (69, 3.2), (75, 2.6), (83, 1.9), (92, 1.2), (106, 0.45)),
        holes=((25, 4.72, 0.10), (27.5, 4.45, 0.055), (54.5, 3.05, 0.10), (52.5, 3.32, 0.05), (8.5, 5.35, 0.07)),
        eye=(21.5, 3.45, 0.46), cords=(0.95, 1.7, 2.45, 3.2, 3.95, 4.7, 5.45)),
    "LanternHind": dict(
        ribs=(-18, 0, 16, 40), stations=(1.2, 2.4, 3.6, 5.0, 6.6),
        reach=(3.35, 3.7, 6.4, 3.35),
        outline=((-52, 0.4), (-42, 1.2), (-36, 2.2), (-29, 3.1), (-22, 3.55), (-16, 3.42), (-11, 3.3), (-4, 3.72), (2, 3.95), (6, 3.7),
                 (9.5, 3.75), (12, 4.2), (12.8, 4.9), (12.4, 5.6), (12.0, 6.1), (13.8, 6.6), (18.5, 7.0), (20.4, 6.4), (18.8, 5.7), (18.4, 4.9),
                 (20.5, 4.1), (25, 3.5), (32, 3.42), (40, 3.6), (46, 3.35), (50, 2.75), (57, 2.45), (66, 1.9), (76, 1.1), (92, 0.4)),
        holes=((-12, 2.85, 0.07), (29, 2.75, 0.09), (31.5, 3.0, 0.045)),
        eye=(7.5, 2.45, 0.36), cords=(0.85, 1.5, 2.15, 2.8, 3.5, 4.3, 5.1, 5.9)),
}
PALETTE = dict(soot=(17, 12, 19), wine=(52, 9, 30), crimson=(112, 17, 40), rose=(158, 66, 84), violet=(70, 24, 92),
               cobalt=(52, 66, 168), scorch=(38, 9, 24), lacquer=(13, 11, 17), ash=(98, 94, 112), ember=(255, 58, 104))


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def polar(deg, r):
    return np.array((r * math.sin(math.radians(deg)), r * math.cos(math.radians(deg))))


def smooth_loop(pts, step=0.07):
    """Closed centripetal Catmull-Rom through the points, so tongues stay pointed but not kinked."""
    p = np.array(pts)
    n, out = len(p), []
    for i in range(n):
        a, b, c, d = p[i - 1], p[i], p[(i + 1) % n], p[(i + 2) % n]
        t0 = 0.0
        t1 = t0 + max(np.linalg.norm(b - a), 1e-6) ** 0.5
        t2 = t1 + max(np.linalg.norm(c - b), 1e-6) ** 0.5
        t3 = t2 + max(np.linalg.norm(d - c), 1e-6) ** 0.5
        for t in np.linspace(t1, t2, max(2, int(np.linalg.norm(c - b) / step)), endpoint=False):
            A1 = (t1 - t) / (t1 - t0) * a + (t - t0) / (t1 - t0) * b
            A2 = (t2 - t) / (t2 - t1) * b + (t - t1) / (t2 - t1) * c
            A3 = (t3 - t) / (t3 - t2) * c + (t - t2) / (t3 - t2) * d
            B1 = (t2 - t) / (t2 - t0) * A1 + (t - t0) / (t2 - t0) * A2
            B2 = (t3 - t) / (t3 - t1) * A2 + (t - t1) / (t3 - t1) * A3
            out.append((t2 - t) / (t2 - t1) * B1 + (t - t1) / (t2 - t1) * B2)
    return np.array(out)


def shapes(spec, seed):
    rng = np.random.default_rng(seed)
    loop = smooth_loop([polar(*q) for q in spec["outline"]], 0.055)
    # torn, not cut: small nicks and tatters along the free edge
    tan = np.roll(loop, -1, 0) - np.roll(loop, 1, 0)
    nor = np.stack((tan[:, 1], -tan[:, 0]), 1) / np.linalg.norm(tan, axis=1)[:, None]
    t = np.arange(len(loop))
    tear = ndimage.gaussian_filter1d(rng.normal(0, 1, len(loop)), 1.1, mode="wrap") * 0.030
    tear += ndimage.gaussian_filter1d(rng.normal(0, 1, len(loop)), 4, mode="wrap") * 0.10
    free = sstep(1.2, 2.2, np.hypot(*loop.T))
    loop = loop + nor * (tear * free)[:, None]
    holes = []
    for deg, r, size in spec["holes"]:
        a = np.linspace(0, 2 * math.pi, 14, endpoint=False)
        k = 1 + 0.28 * np.sin(2 * a + rng.uniform(0, 6)) + 0.16 * np.sin(3 * a + rng.uniform(0, 6))
        holes.append(polar(deg, r) + size * np.stack((k * np.sin(a), 1.25 * k * np.cos(a)), 1))
    return loop, holes


def rib_line(spec, i, n=40):
    """A rib bows a little toward the leading edge, like split bamboo under tension."""
    s = np.linspace(0, 1, n)
    r = s * spec["reach"][i]
    deg = spec["ribs"][i] - 2.2 * np.sin(math.pi * s)
    a = np.radians(deg)
    return np.stack((r * np.sin(a), r * np.cos(a)), 1)


def rib_width(spec, i, r):
    """Half width of a rib at radius r: stout at the hinge, a point at the tip."""
    return (0.125 if i == 0 else 0.070) * (1 - 0.76 * np.clip(r / spec["reach"][i], 0, 1)) + 0.012


def tiled_noise(shape, cells, rng):
    """Smooth noise that repeats at the border; cells = (rows, cols)."""
    g = rng.random(cells)
    y = np.linspace(0, cells[0], shape[0], endpoint=False)
    x = np.linspace(0, cells[1], shape[1], endpoint=False)
    return ndimage.map_coordinates(g, np.meshgrid(y, x, indexing="ij"), order=3, mode="grid-wrap")


def fbm(shape, cells, rng, octaves=5):
    out, amp, tot = np.zeros(shape), 1.0, 0.0
    for o in range(octaves):
        out += amp * tiled_noise(shape, (cells[0] << o, cells[1] << o), rng)
        tot += amp
        amp *= 0.5
    return np.clip(out / tot, 0, 1)


def grow_veins(seeds, inside, lo, side, rng, count=5200, step=0.045, reach=0.55):
    """Space colonisation: vessels bud from the ribs and branch until they feed the whole
    membrane. Returns points, parent index and radius (thicker the more it feeds)."""
    from scipy.spatial import cKDTree
    size = inside.shape[0]
    food = rng.uniform(0, side, (count * 4, 2))
    px = np.clip((food / side * size).astype(int), 0, size - 1)
    food = (food[inside[px[:, 1], px[:, 0]]] + lo)[:count]
    pts, par = [tuple(p) for p in seeds], [-1] * len(seeds)
    for _ in range(90):
        tree = cKDTree(np.array(pts))
        d, near = tree.query(food)
        food, near, d = food[d > step * 1.3], near[d > step * 1.3], d[d > step * 1.3]
        ok = d < reach
        if not ok.any():
            break
        arr = np.array(pts)
        pull = np.zeros_like(arr)
        v = food[ok] - arr[near[ok]]
        np.add.at(pull, near[ok], v / np.linalg.norm(v, axis=1)[:, None])
        who = np.unique(near[ok])
        dirs = pull[who] + rng.normal(0, 0.28, (len(who), 2))
        dirs /= np.maximum(np.linalg.norm(dirs, axis=1), 1e-6)[:, None]
        new = arr[who] + dirs * step
        far = tree.query(new)[0] > step * 0.45
        if not far.any():
            break
        pts += [tuple(p) for p in new[far]]
        par += who[far].tolist()
    feed = np.ones(len(pts))
    for i in range(len(pts) - 1, -1, -1):
        if par[i] >= 0:
            feed[par[i]] += feed[i]
    return np.array(pts), np.array(par), np.clip(0.0040 * feed ** 0.36, 0.0042, 0.032)


class Sheet:
    """The sculpted relief of one wing over its bounding square, and the maps read off it.
    Colour, gloss and shadow all follow the same height field, so nothing is just painted on."""

    def __init__(self, name, size):
        spec = self.spec = WINGS[name]
        seed = sum(map(ord, name))
        rng = np.random.default_rng(seed)
        self.loop, self.holes = shapes(spec, seed)
        lo, hi = self.loop.min(0) - 0.12, self.loop.max(0) + 0.12
        self.side = float((hi - lo).max())
        self.lo = (lo + hi) / 2 - self.side / 2
        self.size = size
        px = self.side / size
        blur = lambda f, studs: ndimage.gaussian_filter(f, studs / px)
        X, Z = np.meshgrid(self.lo[0] + (np.arange(size) + 0.5) * px, self.lo[1] + (np.arange(size) + 0.5) * px)
        X, Z = X.astype(np.float32), Z.astype(np.float32)
        noise = lambda n, o=4: fbm((size, size), (n, n), rng, o).astype(np.float32)
        to = lambda p, k=1: [tuple(q) for q in (p - self.lo) / self.side * size * k]
        im = Image.new("L", (size * 2, size * 2), 0)
        dr = ImageDraw.Draw(im)
        dr.polygon(to(self.loop, 2), fill=255)
        for h in self.holes:
            dr.polygon(to(h, 2), fill=0)
        inside = np.array(im.resize((size, size), Image.BOX)) > 127
        edge = (ndimage.distance_transform_edt(inside) * px).astype(np.float32)
        R, TH = np.hypot(X, Z), np.degrees(np.arctan2(X, Z))

        # ribs: distance to the nearest and its half width
        rib_d, rib_w, rib_s = np.full(X.shape, 9.0, np.float32), np.zeros(X.shape, np.float32), np.zeros(X.shape, np.float32)
        lines = [rib_line(spec, i, 220) for i in range(len(spec["ribs"]))]
        for i, line in enumerate(lines):
            m = Image.new("L", (size, size), 0)
            ImageDraw.Draw(m).line(to(line), fill=255, width=1)
            d = ndimage.distance_transform_edt(np.array(m) == 0) * px
            w = rib_width(spec, i, R)
            closer = d - w < rib_d - rib_w
            rib_d, rib_w = np.where(closer, d, rib_d), np.where(closer, w, rib_w)
            rib_s = np.where(closer, i, rib_s)
        rt = np.clip(rib_d / np.maximum(rib_w, 1e-4), 0, 4)
        rib = 1 - sstep(0.86, 1.06, rt)
        hub = 1 - sstep(0.28, 0.60, R)

        ribs = np.array(spec["ribs"], float)
        k = np.clip(np.searchsorted(ribs, TH) - 1, 0, len(ribs) - 2)
        u = np.clip((TH - ribs[k]) / (ribs[k + 1] - ribs[k]), 0, 1)
        belly = 4 * u * (1 - u)

        n1, n2, n3, fine, grit = noise(5, 5), noise(16), noise(44), noise(150, 3), noise(420, 2)

        # ---- the membrane: slack skin between the ribs
        # long folds run out from the hinge, short ones pull square off each rib
        def polar_noise(along, across, seed_cells, warp):
            f = fbm((1024, 1024), seed_cells, rng, 4)
            return ndimage.map_coordinates(f, ((R * along + 40 * warp * (n1 - 0.5)) % 1023, ((TH + 60) * across + 60 * warp * (n2 - 0.5)) % 1023), order=1).astype(np.float32)
        ridge = lambda f, p: (1 - np.abs(2 * f - 1)) ** p
        long_fold = ridge(polar_noise(22, 5.2, (4, 34), 0.55), 5)
        fine_fold = ridge(polar_noise(44, 5.2, (6, 110), 0.7), 4)
        cross = ridge(polar_noise(120, 2.6, (64, 6), 1.8), 6) * np.exp(-np.clip(rib_d - rib_w, 0, 9) / 0.16)
        crepe = ridge(noise(70, 3), 3)
        # vessels
        seeds = np.concatenate([line[14::7] for line in lines])
        vp, vq, vr = grow_veins(seeds, inside, self.lo, self.side, rng)
        rad = Image.new("F", (size, size), 0)
        vd = ImageDraw.Draw(rad)
        vx = (vp - self.lo) / self.side * size
        order = np.argsort(vr)
        for i in order:
            j = vq[i]
            if j >= 0:
                vd.line([tuple(vx[j]), tuple(vx[i])], fill=float(vr[i]), width=1)
        rad = np.array(rad)
        vein_h, vein_m, trunk = np.zeros(X.shape, np.float32), np.zeros(X.shape, np.float32), np.zeros(X.shape, np.float32)
        for a, b in ((0.0, 0.0065), (0.0065, 0.011), (0.011, 0.02), (0.02, 1.0)):
            m = (rad > a) & (rad <= b)
            if not m.any():
                continue
            d, at = ndimage.distance_transform_edt(~m, return_indices=True)
            r = rad[tuple(at)]
            d = d * px
            vein_h = np.maximum(vein_h, r * np.sqrt(np.clip(1 - (d / (1.35 * r)) ** 2, 0, 1)))
            vein_m = np.maximum(vein_m, np.clip(1.25 - d / (1.5 * r), 0, 1) * sstep(0.003, 0.016, r))
            trunk = np.maximum(trunk, np.exp(-(d / (0.02 + 3.5 * r)) ** 2) * sstep(0.004, 0.02, r))

        # ---- the torn rim: skin dried hard, curled and split
        deep = 0.13 + 0.20 * sstep(-4, 24, TH)
        dry = edge - deep * (0.25 + 1.5 * (n1 - 0.30)) - 0.16 * (n2 - 0.5) - 0.07 * (n3 - 0.5)
        crust = 1 - sstep(-0.01, 0.10, dry)
        near = 1 - sstep(0.02, 0.60, dry)
        split = ridge(np.clip(0.55 * n3 + 0.45 * noise(26, 4), 0, 1), 16) * crust           # fissures, irregular, not cells
        flake = np.abs(noise(60, 4) - 0.5) * 2

        # ---- the eye: a wet blister set in a puckered socket
        ec, er = polar(*spec["eye"][:2]), spec["eye"][2]
        ex, ez = (X - ec[0]) / er, (Z - ec[1]) * 0.84 / er
        ed = np.hypot(ex, ez) + 0.09 * (n2 - 0.5) + 0.05 * (n3 - 0.5)
        spin = np.arctan2(ex, ez)
        dome = np.sqrt(np.clip(1 - (ed / 0.50) ** 2, 0, 1)) * (1 - rib)
        lid = np.exp(-((ed - 0.62) / 0.11) ** 2)
        pucker = sstep(0.55, 0.75, ed) * (1 - sstep(0.85, 1.7, ed)) * (0.5 + 0.5 * np.sin(23 * spin + 9 * n2 + 5 * n1)) * (0.4 + n3)
        eye = 1 - sstep(0.46, 0.53, ed)

        # ---- ribs: horn, grown in rings and split along the grain
        side = np.sign(TH - ribs[k]) * rt
        grain = 0.5 + 0.5 * np.sin(17 * side + 10 * polar_noise(30, 5.2, (5, 60), 0.5))
        rings = ridge(np.clip(0.5 + 0.5 * np.sin(R * 21 + 2.4 * np.sin(3.1 * R + rib_s) + 3 * n2 + 0.9 * rt ** 2), 0, 1), 5)
        knuckle = np.exp(-((((R / 0.93 + 0.21 * rib_s + 0.10 * np.sin(2 * R)) % 1) - 0.5) / 0.055) ** 2) * (1 - hub)
        prof = np.sqrt(np.clip(1 - rt ** 2, 0, 1)) * rib_w * (1 + 0.32 * knuckle)
        root = (1 - sstep(0.55, 1.75, R + 0.7 * (n1 - 0.5)))
        strand = polar_noise(26, 5.2, (4, 260), 0.8)

        skin = (1 - rib) * (1 - crust) * (1 - eye)
        relief = prof * 1.0
        relief = relief + (1 - rib) * (0.024 * long_fold * sstep(0.3, 1.2, R) + 0.012 * fine_fold + 0.016 * cross + 0.0045 * crepe * (1 - crust) + 0.030 * (n1 - 0.5) + 0.016 * (n2 - 0.5))
        relief = relief + (1 - rib) * (1 - eye) * 0.95 * vein_h * (1 - 0.6 * crust)
        relief = relief + (1 - rib) * crust * (0.030 * n3 + 0.020 * flake - 0.050 * split + 0.010 * fine)
        relief = relief + (1 - rib) * (0.055 * lid + 0.018 * pucker + 0.11 * dome)
        relief = relief + 0.0016 * grit * (1 - eye) + 0.0024 * fine * (1 - eye) + rib * (0.0050 * grain + 0.0075 * rings - 0.006 * ridge(n3, 14))
        relief = relief + root * 0.022 * strand

        # what the relief says about light: hollows hold shadow and dirt, crests are worn
        cav = sum(w * (relief - blur(relief, s)) / s for s, w in ((0.012, 0.35), (0.035, 0.6), (0.11, 0.9), (0.30, 0.9)))
        shade = np.clip(1 + 1.7 * cav, 0.34, 1.28)
        crestw = sstep(0.06, 0.34, cav)
        pit = sstep(0.04, 0.32, -cav)

        # ---- colour: thin skin over blood. No outlines, only depth and thickness
        C = {key: np.array(v, np.float32) for key, v in PALETTE.items()}
        mix = lambda a, b, t: a * (1 - t[..., None]) + b * t[..., None]
        span = np.maximum(np.interp(TH, spec["ribs"], spec["reach"]), R)
        q = (R + 0.6 * (n1 - 0.5) + 0.25 * (n2 - 0.5) + 0.22 * belly) / np.maximum(span, 1)
        thin = np.clip(belly * sstep(0.22, 0.55, q) * (0.45 + 1.1 * n1) * (1 - 0.5 * long_fold), 0, 1)
        col = mix(np.broadcast_to(C["wine"], X.shape + (3,)).copy(), C["crimson"], sstep(0.20, 0.62, 0.62 * n1 + 0.38 * n2 + 0.25 * thin))
        col = mix(col, C["rose"], 0.62 * thin * sstep(0.30, 0.75, n2))
        col = mix(col, C["violet"], 0.75 * sstep(0.62, 0.95, q + 0.22 * (n2 - 0.5)))
        col = mix(col, C["cobalt"], 0.34 * sstep(0.50, 0.72, noise(9, 5)) * sstep(0.35, 0.8, q))          # bruising
        col = mix(col, C["crimson"] * 0.75, 0.55 * trunk * skin)                                          # blood under the skin
        col = mix(col, np.array((34, 9, 38), np.float32), 0.72 * vein_m * skin)
        col = mix(col, C["wine"] * 0.62, 0.45 * sstep(0.52, 0.72, noise(12, 5)))
        col = col * (0.80 + 0.26 * n3 + 0.16 * fine)[..., None]
        speck = sstep(0.67, 0.74, noise(130, 2)) * (0.3 + 0.7 * n1)
        col = mix(col, C["soot"], 0.50 * speck)
        # drying toward the rim, then black crust with ash on what sticks up
        col = mix(col, C["scorch"], 0.78 * near)
        col = mix(col, C["soot"] * (0.75 + 0.6 * n3)[..., None], crust)
        col = mix(col, C["ash"], 0.42 * crust * sstep(0.45, 0.8, flake * 0.5 + n3 * 0.5 + 0.5 * crestw) * (0.5 + fine))
        ember = split * sstep(0.47, 0.60, n1) * (1 - rib)
        col = mix(col, C["ember"], np.clip(1.1 * ember, 0, 1))
        # the socket and the blister: near black, blue deep inside, one side bloodshot
        col = mix(col, C["scorch"] * 1.1, 0.75 * np.exp(-((ed - 0.60) / 0.20) ** 2) * (1 - rib))
        fibre = 0.5 + 0.5 * np.sin(46 * spin + 14 * n3 + 6 * ed)
        iris = mix(np.broadcast_to(C["violet"] * 0.45, col.shape), C["cobalt"] * 0.95, sstep(0.42, 0.12, ed) * (0.35 + 0.65 * fibre) * (0.35 + 0.8 * n2))
        iris = mix(iris, C["crimson"] * 0.8, sstep(0.30, 0.48, ed) * (0.4 + 0.6 * fibre))
        iris = mix(iris, C["soot"] * 0.45, 1 - sstep(0.10, 0.17, np.hypot(ex * 2.1, ez * 0.75) + 0.05 * (n3 - 0.5)))
        col = mix(col, iris, eye * (1 - rib))
        # horn: black at the hinge, oxblood toward the tips, pale where it is worn
        horn = mix(np.broadcast_to(C["lacquer"], col.shape), np.array((62, 20, 30), np.float32), sstep(0.25, 1.0, q) * (0.3 + 0.7 * n2) + 0.22 * grain)
        horn = mix(horn, np.array((128, 96, 100), np.float32), 0.50 * sstep(0.45, 0.95, 1 - rt + 0.6 * (n3 - 0.5)) * sstep(0.42, 0.62, n2) + 0.25 * knuckle * n3)
        horn = mix(horn, C["soot"] * 0.6, 0.6 * rings + 0.5 * ridge(n3, 14))
        col = mix(col, horn, np.maximum(rib, hub))
        col = mix(col, mix(np.broadcast_to(C["soot"], col.shape), np.array((86, 30, 48), np.float32), sstep(0.40, 0.75, strand)), 0.80 * root * (1 - 0.6 * rib))
        col = col * shade[..., None]
        grey = col.mean(-1, keepdims=True)
        col = grey + (col - grey) * (0.90 - 0.22 * n3 * (1 - ember))[..., None]        # skin is never one pure hue
        col = col * (1 - 0.42 * np.exp(-np.clip(rib_d - rib_w, 0, 9) / 0.055) * (1 - rib))[..., None]

        # ---- light through it: only where the skin is thin, stopped by vessels and folds
        glow = skin * thin * (0.30 + 0.5 * n2) * (1 - 0.9 * vein_m) * (1 - 0.8 * near) * (1 - root) * np.clip(shade, 0.4, 1.1) * 0.75
        glow = np.maximum(glow, 0.9 * ember)
        glow = np.maximum(glow, eye * (1 - rib) * sstep(0.44, 0.15, ed) * fibre * 0.35)

        # ---- gloss: wet in patches, dull where dry; blister and horn polished
        wet = sstep(0.42, 0.66, 0.6 * n2 + 0.4 * noise(7, 4))
        rough = 0.56 - 0.24 * wet + 0.16 * (n3 - 0.5) + 0.14 * (fine - 0.5) + 0.16 * pit - 0.08 * vein_m
        rough = rough + (0.90 - rough) * np.maximum(crust, 0.7 * near * (1 - wet))
        rough = rough + (0.80 - rough) * root
        rough = rough * (1 - rib) + rib * (0.30 + 0.22 * n3 + 0.20 * rings + 0.12 * grain - 0.08 * crestw)
        rough = rough * (1 - eye * (1 - rib)) + 0.09 * eye * (1 - rib)

        # ---- the big shapes go into the mesh, the rest into the normal map
        self.thick = 0.012 + np.maximum(prof, 0.19 * np.sqrt(np.clip(1 - (R / 0.55) ** 2, 0, 1))) + (1 - rib) * (0.016 * crust + 0.09 * dome + 0.035 * lid)
        self.thick *= sstep(0.0, 0.05, edge) * 0.72 + 0.28
        sag = 0.20 * belly * sstep(0.5, 2.6, R) * (1 - 0.35 * sstep(0.8, 1.05, q))
        ripple = 0.060 * np.sin(TH * 0.62 + 5 * n1) * sstep(0.55, 1.0, q) + 0.16 * (n1 - 0.5) * sstep(0.4, 1.0, q)
        curl = 0.30 * np.exp(-edge / 0.20) * (n1 - 0.38) * sstep(1.0, 2.0, R)
        self.mid = blur((sag + 0.06 * long_fold * belly) * (1 - rib), 0.03) + ripple + curl
        self.root = root
        gz, gx = np.gradient(ndimage.gaussian_filter(relief, 0.55 * size / 2048), px)
        s = 1.25
        nrm = np.stack((-gx * s, -gz * s, np.ones_like(gx)), -1)
        nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)

        # carry it past the outline, so mipmaps never pick up the background
        at = ndimage.distance_transform_edt(~inside, return_distances=False, return_indices=True)
        self.maps = {}
        for key, a in dict(color=col / 255, normal=nrm * 0.5 + 0.5, rough=rough, glow=glow).items():
            a = np.clip(a[tuple(at)], 0, 1)
            self.maps[key] = (np.repeat(a[..., None], 3, -1) if a.ndim == 2 else a)

    def sample(self, field, pts):
        uv = (pts - self.lo) / self.side * self.size - 0.5
        return ndimage.map_coordinates(field, (uv[:, 1], uv[:, 0]), order=1, mode="nearest")

    def save(self, name, out):
        for key, a in self.maps.items():
            # image row 0 is the top: V runs up
            Image.fromarray((a[::-1] * 255 + 0.5).astype(np.uint8)).save(os.path.join(out, f"{name}_{key}.png"))


def in_poly(pts, poly):
    x, y = pts[:, 0], pts[:, 1]
    res = np.zeros(len(pts), bool)
    j = len(poly) - 1
    for i in range(len(poly)):
        (xi, yi), (xj, yj) = poly[i], poly[j]
        if yi != yj:
            res ^= ((yi > y) != (yj > y)) & (x < (xj - xi) * (y - yi) / (yj - yi) + xi)
        j = i
    return res


def fur(sheet, rng, count=260):
    """Tapered tufts round the hinge, both faces: they hide the joint and break the flat edge."""
    P, F, UV = [], [], []
    for n in range(count):
        a, r = rng.uniform(0, 2 * math.pi), 0.22 + 1.05 * rng.random() ** 1.5
        deg = sheet.spec["ribs"][0] - 14 + rng.random() * (sheet.spec["ribs"][-1] - sheet.spec["ribs"][0] + 34)
        base = polar(deg, r)
        out = base / np.linalg.norm(base)
        out = np.array((out[0] + rng.normal(0, 0.28), out[1] + rng.normal(0, 0.28)))
        sgn = 1 if n % 2 else -1
        h = float(sheet.sample(sheet.thick, base[None])[0]) * 0.7
        ln, lift, w = rng.uniform(0.22, 0.52) * (1.15 - 0.4 * r), rng.uniform(0.25, 0.85), rng.uniform(0.014, 0.030)
        across = np.array((out[1], -out[0])) * w
        s = len(P)
        for t, k in ((0, 1.0), (0.55, 0.75)):
            c = base + out * ln * t
            y = sgn * (h + ln * lift * t * (1 - 0.35 * t))
            for e in (-1, 1):
                q = c + across * e * k
                P.append((q[0], y, q[1])); UV.append(base + out * 0.25 * t + across * e)
        c = base + out * ln
        P.append((c[0], sgn * (h + ln * lift * 0.62), c[1])); UV.append(base + out * 0.25)
        tri = [(s, s + 1, s + 3), (s, s + 3, s + 2), (s + 2, s + 3, s + 4)]
        F += tri + [t[::-1] for t in tri]
    return np.array(P), F, np.array(UV)


def build(name, sheet, spacing=0.118, flip=1):
    spec = sheet.spec
    loops = [sheet.loop] + sheet.holes
    pts, edges = [], []
    for lp in loops:
        s = len(pts)
        pts += lp.tolist()
        edges += [(s + i, s + (i + 1) % len(lp)) for i in range(len(lp))]
    # rows along each rib, so the lacquer reads as a rod and not as a stain
    keep = []
    for i in range(len(spec["ribs"])):
        line = rib_line(spec, i, int(spec["reach"][i] / 0.13))[2:]
        tan = np.gradient(line, axis=0)
        nor = np.stack((tan[:, 1], -tan[:, 0]), 1) / np.linalg.norm(tan, axis=1)[:, None]
        r = np.linalg.norm(line, axis=1)
        w = rib_width(spec, i, r)
        for off in (-1.12, -0.72, 0, 0.72, 1.12):
            keep.append(line + nor * (w * off)[:, None])
    keep = np.concatenate(keep)
    lo, hi = sheet.loop.min(0), sheet.loop.max(0)
    gx, gz = np.meshgrid(np.arange(lo[0], hi[0], spacing), np.arange(lo[1], hi[1], spacing * 0.866))
    gx = gx + (np.arange(gx.shape[0]) % 2)[:, None] * spacing / 2
    grid = np.stack((gx.ravel(), gz.ravel()), 1)
    from scipy.spatial import cKDTree
    rim = cKDTree(np.array(pts))
    inside = lambda q: in_poly(q, sheet.loop) & ~np.any([in_poly(q, h) for h in sheet.holes], 0)
    keep = keep[inside(keep) & (rim.query(keep)[0] > 0.03)]
    thin, taken = [], cKDTree(keep)
    grid = grid[inside(grid) & (rim.query(grid)[0] > spacing * 0.5) & (taken.query(grid)[0] > spacing * 0.45)]
    pts = np.concatenate((np.array(pts), keep, grid))
    v2, _, faces, *_ = delaunay_2d_cdt([Vector(p) for p in pts], edges, [], 0, 1e-5)
    v2 = np.array([tuple(p) for p in v2])
    faces = np.array([f for f in faces if len(f) == 3])
    faces = faces[inside(v2[faces].mean(1))]
    a, b, c = (v2[faces[:, k]] for k in range(3))
    ab, ac = b - a, c - a
    turned = ab[:, 0] * ac[:, 1] - ab[:, 1] * ac[:, 0] < 0
    faces[turned] = faces[turned][:, ::-1]
    used = np.unique(faces)
    remap = np.full(len(v2), -1)
    remap[used] = np.arange(len(used))
    v2, faces = v2[used], remap[faces]
    h = sheet.sample(sheet.thick, v2)
    n = len(v2)
    # counter-clockwise in (x, z) faces -Y
    y = sheet.sample(sheet.mid, v2)
    co = np.concatenate((np.stack((v2[:, 0], y - h, v2[:, 1]), 1), np.stack((v2[:, 0], y + h, v2[:, 1]), 1)))
    flat = np.concatenate((v2, v2))
    count = {}
    for f in faces:
        for i in range(3):
            count[(f[i], f[(i + 1) % 3])] = 1
    border = [e for e in count if (e[1], e[0]) not in count]
    fs = faces.tolist() + (faces[:, ::-1] + n).tolist()
    for i, j in border:
        fs += [(j, i, i + n), (j, i + n, j + n)]
    P, F, UV = fur(sheet, np.random.default_rng(5))
    fs += [tuple(i + len(co) for i in f) for f in F]
    co, flat = np.concatenate((co, P)), np.concatenate((flat, UV))
    if flip < 0:      # the left wing: the same one seen in a mirror, so both sag the same way
        co = co * (1, -1, 1)
        fs = [f[::-1] for f in fs]
    me = bpy.data.meshes.new(name)
    me.from_pydata(co.tolist(), [], [tuple(map(int, f)) for f in fs])
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
    uv = me.uv_layers.new(name="UVMap")
    idx = np.empty(len(me.loops), int)
    me.loops.foreach_get("vertex_index", idx)
    uv.data.foreach_set("uv", ((flat[idx] - sheet.lo) / sheet.side).astype(np.float32).ravel())
    me.set_sharp_from_angle(angle=math.radians(70))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    print("PIECE", name, "tris", len(fs), "min", co.min(0).round(3).tolist(), "max", co.max(0).round(3).tolist(), flush=True)
    return ob, co


def bone_grid(spec):
    """[(name, x, z)]: the hub, then rib by rib from the hinge outward."""
    out = [("b00", 0.0, 0.0)]
    for i, deg in enumerate(spec["ribs"]):
        for k, r in enumerate(spec["stations"]):
            out.append((f"b{i + 1}{k + 1}", *polar(deg, r)))
    return out


def weights(spec, co):
    """(vertex, bone index, weight): bilinear in angle and radius, at most four each."""
    ribs, st = np.array(spec["ribs"], float), np.array((0,) + tuple(spec["stations"]))
    th = np.clip(np.degrees(np.arctan2(co[:, 0], co[:, 2])), ribs[0], ribs[-1])
    r = np.clip(np.hypot(co[:, 0], co[:, 2]), 0, st[-1])
    i = np.clip(np.searchsorted(ribs, th) - 1, 0, len(ribs) - 2)
    k = np.clip(np.searchsorted(st, r) - 1, 0, len(st) - 2)
    u, v = (th - ribs[i]) / (ribs[i + 1] - ribs[i]), (r - st[k]) / (st[k + 1] - st[k])
    n = len(st) - 1
    bone = lambda i, k: np.where(k == 0, 0, 1 + i * n + k - 1)
    return [(bone(i + a, k + b), (u if a else 1 - u) * (v if b else 1 - v)) for a in (0, 1) for b in (0, 1)]


def skin(ob, co, spec):
    arm = bpy.data.armatures.new(ob.name + "Rig")
    ao = bpy.data.objects.new(ob.name + "Rig", arm)
    bpy.context.scene.collection.objects.link(ao)
    bpy.context.view_layer.objects.active = ao
    bpy.ops.object.mode_set(mode="EDIT")
    base = arm.edit_bones.new("Base")
    base.head, base.tail = (0, 0, 0), (0, 0, 0.1)
    bones = bone_grid(spec)
    for name, x, z in bones:
        b = arm.edit_bones.new(name)
        b.head, b.tail = (x, 0, z), (x, 0, z + 0.1)
        b.parent = base
    bpy.ops.object.mode_set(mode="OBJECT")
    groups = [ob.vertex_groups.new(name=b[0]) for b in bones]
    total = [{} for _ in co]
    for idx, w in weights(spec, co):
        for vi in range(len(co)):
            if w[vi] > 1e-4:
                total[vi][int(idx[vi])] = total[vi].get(int(idx[vi]), 0) + float(w[vi])
    for vi, row in enumerate(total):
        for g, w in row.items():
            groups[g].add([vi], w, "REPLACE")
    ob.parent = ao
    ob.modifiers.new("rig", "ARMATURE").object = ao
    return ao


# ------------------------------------------------------------------ fire
def flame_strip(path, w=1024, h=256):
    """Fire running along +U. It tiles in U; V fades out at both edges in licks."""
    rng = np.random.default_rng(7)
    U, V = np.meshgrid(np.arange(w) / w, (np.arange(h) + 0.5) / h * 2 - 1)
    a, b = fbm((h, w), (3, 5), rng, 5), fbm((h, w), (9, 5), rng, 4)
    c = fbm((h, w), (1, 3), rng, 3)
    bend = 0.55 * (c - 0.5)
    rows = np.clip(((V + bend) * 0.5 + 0.5) * h, 0, h - 1)
    b = ndimage.map_coordinates(b, (rows, U * w), order=1, mode="nearest")        # strands follow the bend
    v = np.abs(V + bend)
    body = (0.20 + 1.05 * a) - v * 1.25
    strand = np.clip(1 - np.abs(b - 0.5) * 5.0, 0, 1)
    hot = body * 1.2 + 0.60 * strand - 0.10
    alpha = sstep(0.10, 0.72, hot) * (1 - sstep(0.72, 0.98, np.abs(V)))
    val = 0.45 + 0.55 * sstep(0.45, 1.05, hot)
    rgb = np.repeat((val * 255)[..., None], 3, -1)
    Image.fromarray(np.dstack((rgb, alpha * 255)).astype(np.uint8), "RGBA").save(path)


def export(name, tail, flip, sheet, spec):
    ob, co = build(name + tail, sheet, flip=flip)
    ob.data.materials.append(bpy.data.materials.new(name + "Mat"))
    rig = skin(ob, co, spec)
    for o in bpy.context.scene.objects:
        o.select_set(o in (ob, rig))
    bpy.context.view_layer.objects.active = ob
    path = os.path.join(OUT, name + tail + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_animations=False)
    print("EXPORTED", path, flush=True)


if __name__ == "__main__":
    OUT = os.path.abspath(ARGS[0])
    ONLY = [a.split("=")[1].split(",") for a in ARGS if a.startswith("--only=")]
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name, spec in WINGS.items():
        if ONLY and name not in ONLY[0]:
            continue
        sheet = Sheet(name, 1024 if "--draft" in ARGS else 2048)
        sheet.save(name, OUT)
        for tail, flip in (("", 1), ("L", -1)):
            export(name, tail, flip, sheet, spec)
    if not ONLY:
        flame_strip(os.path.join(OUT, "LanternFlame.png"))
