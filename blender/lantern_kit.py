# Lantern Moth kit: Hollow's winged kagune, modelled, textured and skinned.
#   python blender/lantern_kit.py <outdir> [--only=LanternFore,...] [--draft]
# (needs bpy, numpy, scipy, Pillow). 1 unit = 1 stud.
#
#   LanternFore   the forewing: a tall, hooked blade of scaled, scorched membrane on black lacquer ribs
#   LanternHind   the hindwing, drawn out into one long streamer
#   LanternFlame.png        a strip of fire that tiles along its length (Beams)
#   LanternFlameSheet.png   a 4 x 4 flipbook of one lick of fire (ParticleEmitters)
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
PALETTE = dict(soot=(17, 12, 19), wine=(52, 9, 30), crimson=(134, 20, 50), rose=(186, 82, 106), violet=(70, 24, 92),
               cobalt=(62, 82, 224), scorch=(38, 9, 24), lacquer=(13, 11, 17), ash=(98, 94, 112), ember=(255, 58, 104))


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
    loop = smooth_loop([polar(*q) for q in spec["outline"]])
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


class Sheet:
    """The painted fields of one wing over its bounding square."""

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
        X, Z = np.meshgrid(self.lo[0] + (np.arange(size) + 0.5) * px, self.lo[1] + (np.arange(size) + 0.5) * px)
        im = Image.new("L", (size * 2, size * 2), 0)
        dr = ImageDraw.Draw(im)
        to = lambda p: [tuple(q) for q in (p - self.lo) / self.side * size * 2]
        dr.polygon(to(self.loop), fill=255)
        for h in self.holes:
            dr.polygon(to(h), fill=0)
        inside = np.array(im.resize((size, size), Image.BOX)) > 127
        edge = ndimage.distance_transform_edt(inside) * px
        self.inside = inside

        # ribs: distance and thickness
        rib_d, rib_w = np.full((size, size), 9.0), np.zeros((size, size))
        R = np.hypot(X, Z)
        for i in range(len(spec["ribs"])):
            line = rib_line(spec, i, 220)
            m = Image.new("L", (size, size), 0)
            ImageDraw.Draw(m).line([tuple(q) for q in (line - self.lo) / self.side * size], fill=255, width=1)
            d = ndimage.distance_transform_edt(np.array(m) == 0) * px
            w = (0.10 if i == 0 else 0.052) * (1 - 0.72 * np.clip(np.hypot(X, Z) / spec["reach"][i], 0, 1)) + 0.012
            closer = d - w < rib_d - rib_w  # the nearest rib wins
            rib_d, rib_w = np.where(closer, d, rib_d), np.where(closer, w, rib_w)
        R, TH = np.hypot(X, Z), np.degrees(np.arctan2(X, Z))
        hub = 1 - sstep(0.30, 0.62, R)

        # cells: moth scales on the paper, crazed charcoal on the burnt rim
        def cells(per_stud, jitter, stretch=1.0, along=1.0):
            g = per_stud
            P = np.stack((R * g / along, np.radians(TH) * np.maximum(np.round(R * 1.2) / 1.2, 0.5) * g / stretch), -1)
            base = np.floor(P)
            d1, d2 = np.full(X.shape, 9.0), np.full(X.shape, 9.0)
            who = np.zeros(X.shape)
            for i in (-1, 0, 1):
                for j in (-1, 0, 1):
                    q = base + (i, j)
                    h1 = np.modf(np.sin(q[..., 0] * 127.1 + q[..., 1] * 311.7) * 43758.5453)[0] % 1
                    h2 = np.modf(np.sin(q[..., 0] * 269.5 + q[..., 1] * 183.3) * 43758.5453)[0] % 1
                    d = np.hypot(P[..., 0] - q[..., 0] - 0.5 - jitter * (h1 - 0.5), P[..., 1] - q[..., 1] - 0.5 - jitter * (h2 - 0.5))
                    near = d < d1
                    d2 = np.where(near, d1, np.minimum(d2, d))
                    who = np.where(near, h1, who)
                    d1 = np.where(near, d, d1)
            return d2 - d1, who
        scale_gap, scale_id = cells(52, 0.75, 1.0, 1.9)      # small, longer than wide, tips outward
        coal_gap, coal_id = cells(7.5, 0.95)

        # veins: finer struts that fork off each rib and run on to the margin
        vein_im = Image.new("L", (size * 2, size * 2), 0)
        vd = ImageDraw.Draw(vein_im)
        for i in range(len(ribs_deg := spec["ribs"]) - 1):
            gap = ribs_deg[i + 1] - ribs_deg[i]
            for start, target, lean in ((0.38, 0.34, 1), (0.30, 0.66, -1), (0.58, 0.18, 1), (0.52, 0.82, -1)):
                r0, r1 = start * min(spec["reach"][i], spec["reach"][i + 1]), max(spec["reach"][i], spec["reach"][i + 1]) + 0.4
                q = np.linspace(0, 1, 40)
                side = ribs_deg[i] if lean > 0 else ribs_deg[i + 1]
                a = np.radians(side + (ribs_deg[i] + gap * target - side) * (1 - (1 - q) ** 2.2))
                rr = r0 + (r1 - r0) * q
                vd.line(to(np.stack((rr * np.sin(a), rr * np.cos(a)), 1)), fill=255, width=max(2, int(size / 340)))
        veins = ndimage.gaussian_filter(np.array(vein_im.resize((size, size), Image.BOX)) / 255.0, 0.8 * size / 1024)
        veins = np.clip(veins * 1.6, 0, 1)

        # cords: threads tied from rib to rib, sagging toward the hinge between them
        ribs = np.array(spec["ribs"], float)
        k = np.clip(np.searchsorted(ribs, TH) - 1, 0, len(ribs) - 2)
        u = np.clip((TH - ribs[k]) / (ribs[k + 1] - ribs[k]), 0, 1)
        sag = 0.17 * 4 * u * (1 - u) * np.clip(R / 3, 0, 1)
        cord_d = np.min([np.abs(R + sag - c) for c in spec["cords"]], 0)
        cell = np.searchsorted(spec["cords"], (R + sag).ravel()).reshape(R.shape) + 11 * k

        n1, n2 = fbm((size, size), (5, 5), rng), fbm((size, size), (18, 18), rng, 4)
        # washi: long pale fibres in every direction
        fibre = Image.new("L", (size, size), 0)
        fd = ImageDraw.Draw(fibre)
        for _ in range(1500):
            p, a, c = rng.uniform(0, size, 2), rng.uniform(0, 6.28), rng.normal(0, 0.012)
            pts = []
            for _ in range(18):
                pts.append(tuple(p))
                p = p + size / 1024 * 5 * np.array((math.cos(a), math.sin(a)))
                a += c + rng.normal(0, 0.10)
            fd.line(pts, fill=int(rng.uniform(70, 230)), width=max(1, size // 1024))
        fibre = ndimage.gaussian_filter(np.array(fibre) / 255.0, 0.6)

        # the burn eats in from every edge and hole, deeper on the trailing side
        deep = 0.30 + 0.34 * sstep(-4, 24, TH)
        burn = edge - deep * (0.25 + 1.1 * (n1 - 0.32)) - 0.07 * (n2 - 0.5)
        char = 1 - sstep(0.0, 0.05, burn)
        scorch = 1 - sstep(0.03, 0.62, burn)
        line = np.exp(-((burn + 0.005) / 0.017) ** 2) * sstep(0.02, 0.05, edge) * (0.22 + 0.95 * sstep(0.44, 0.62, n1))

        C = {key: np.array(v, float) for key, v in PALETTE.items()}
        mix = lambda a, b, t: a * (1 - t[..., None]) + b * t[..., None]
        # hair and scale rows run outward from the hinge: noise drawn out along the radius
        flow = fbm((1024, 1024), (4, 90), rng, 4)
        flow = ndimage.map_coordinates(flow, ((R * 60) % 1023, ((TH + 60) * 5.2 + 26 * (n1 - 0.5)) % 1023), order=1)
        fine = fbm((size, size), (150, 150), rng, 2)
        # a moth's pattern: wavy bands across the wing, bowed between the veins, their edges dusted
        span = np.interp(TH, spec["ribs"], spec["reach"])
        span = np.where(R > span, R, span) if spec["ribs"][0] < 0 else span
        q = (R + 0.42 * (n1 - 0.5) + 0.20 * 4 * u * (1 - u) + 0.16 * (flow - 0.5) + 0.10 * (fine - 0.5)) / np.maximum(span, 1)
        band = lambda c, w: np.exp(-((q - c) / w) ** 2)
        col = mix(np.broadcast_to(C["wine"], X.shape + (3,)), C["crimson"], sstep(0.16, 0.46, q))
        col = mix(col, C["rose"], 0.50 * band(0.55, 0.085) * sstep(0.25, 0.75, flow))
        col = mix(col, C["soot"], 0.72 * band(0.40, 0.022) + 0.60 * band(0.675, 0.020))
        col = mix(col, C["violet"], 0.80 * sstep(0.68, 0.86, q))
        col = mix(col, C["rose"], 0.42 * band(0.735, 0.016) * sstep(0.3, 0.7, n2))
        # structural blue: single scales catch it, thick outside the last band and thin elsewhere
        dust = sstep(0.62, 0.92, scale_id * 0.62 + 0.5 * n2) * (0.16 + 0.84 * sstep(0.66, 0.82, q))
        col = mix(col, C["cobalt"], 0.50 * dust)
        col = col * (0.62 + 0.46 * n2 + 0.34 * flow)[..., None]
        col = mix(col, C["soot"], 0.42 * sstep(0.54, 0.74, fbm((size, size), (7, 7), rng, 5)))       # worn and stained
        bare = sstep(0.60, 0.72, fbm((size, size), (11, 11), rng, 5)) * sstep(0.3, 0.5, q)             # scales rubbed off
        col = mix(col, np.array((112, 58, 74.0)), 0.40 * bare)
        # every scale has its own tone, and lies in the shadow of the next
        col = col * (0.80 + 0.36 * scale_id)[..., None]
        col = col * (1 - (0.24 * (1 - sstep(0.0, 0.45, scale_gap)) * sstep(0.5, 1.2, R)))[..., None]

        # the eyespot: dusted rings with no hard edge, a wet dark pupil and a blue crescent
        ec, er = polar(*spec["eye"][:2]), spec["eye"][2]
        ed = np.hypot(X - ec[0], (Z - ec[1]) * 0.80) / er + 0.20 * (n2 - 0.5) + 0.16 * (flow - 0.5) + 0.10 * (fine - 0.5)
        ring = lambda c, w: np.exp(-((ed - c) / w) ** 2)
        halo = 1 - sstep(0.86, 1.16, ed)
        disc = 1 - sstep(0.46, 0.62, ed)
        pupil = 1 - sstep(0.20, 0.32, ed)
        low = sstep(-0.25, 0.45, (Z - ec[1]) / er)
        dusted = (0.68 + 0.50 * scale_id)
        eye = mix(np.broadcast_to(C["soot"], col.shape), C["rose"] * 1.05, ring(0.80, 0.11) * dusted)
        eye = mix(eye, C["crimson"], disc * dusted)
        eye = mix(eye, C["cobalt"] * 1.05, ring(0.42, 0.10) * low * dusted)
        eye = mix(eye, C["soot"], pupil)
        col = mix(col, eye, 0.94 * halo)
        slit = pupil

        thread = np.exp(-(cord_d / 0.010) ** 2) * (R > 0.6) * sstep(0.35, 0.60, n1) * 0.55       # only here and there
        col = mix(col, C["soot"], 0.45 * thread)
        col = col * (1 - 0.30 * ndimage.gaussian_filter(veins, 5 * size / 1024))[..., None]          # paper sinks beside a vein
        col = mix(col, np.array((40, 16, 30.0)), 0.80 * veins)
        # fur at the root
        fur = (1 - sstep(0.7, 1.9, R + 0.9 * (flow - 0.5)))
        col = mix(col, mix(np.broadcast_to(C["soot"], col.shape), np.array((122, 48, 76.0)), sstep(0.42, 0.72, flow)), 0.85 * fur)
        col = mix(col, C["scorch"], 0.80 * scorch)
        col = mix(col, C["soot"], char)
        # charcoal: crazed plates, grey ash on their faces, embers still alive in the cracks
        seam = 1 - sstep(0.01, 0.075, coal_gap)
        col = mix(col, C["ash"], char * (0.06 + 0.40 * coal_id * sstep(0.38, 0.62, n2)) * (0.6 + 0.6 * fine) * (1 - seam))
        ember = char * seam * sstep(0.50, 0.66, n1)
        col = mix(col, C["ember"], 0.85 * ember)
        line = line * sstep(0.40, 0.62, n2)
        col = mix(col, C["cobalt"], np.clip(line * 0.8, 0, 1))
        rib = np.maximum(1 - sstep(-0.012, 0.010, rib_d - rib_w), hub)
        shade = 1 - 0.55 * np.exp(-np.clip(rib_d - rib_w, 0, 9) / 0.07)
        col = col * shade[..., None]
        grain = fbm((size, size), (40, 40), rng, 3)
        col = mix(col, C["lacquer"] * 1.0, rib)
        # split bamboo under the lacquer: long grain, a raised joint every so often, worn bright on the crest
        streak = fbm((size, size), (4, 4), rng, 3)
        grain_l = 0.5 + 0.5 * np.sin(150 * rib_d * np.sign(TH - ribs[k]) + 14 * streak + 2.5 * np.sin(5 * R))
        joint_at = np.abs((R / 0.62 + 0.12 * k) % 1 - 0.5) * 0.62
        joint = rib * np.exp(-(joint_at / 0.030) ** 2) * (1 - hub)
        crest = rib * np.clip(1 - rib_d / np.maximum(rib_w, 1e-4), 0, 1) ** 1.5 * (1 - hub)
        col = mix(col, np.array((58, 32, 42.0)), 0.55 * rib * grain_l * sstep(0.35, 0.65, grain))
        col = mix(col, np.array((118, 88, 98.0)), 0.55 * crest * sstep(0.48, 0.66, n2))
        col = mix(col, np.array((96, 64, 78.0)), 0.75 * joint)
        # the knuckle at the hinge is lashed with cord
        lash = hub * (0.5 + 0.5 * np.sin(62 * R + 3.0 * np.sin(np.radians(TH) * 3)))
        col = mix(col, np.array((92, 30, 50.0)), 0.7 * hub * lash)
        # hairline cracks in the lacquer where the fire shows
        crack = rib * np.exp(-(np.abs(n2 - 0.5) / 0.008) ** 2) * sstep(0.45, 0.6, n1)
        col = mix(col, C["ember"], crack)

        # light through the membrane: strongest mid-panel, stopped by veins, soot and thick scales
        paper = (1 - char) * (1 - rib) * (1 - 0.5 * thread) * (1 - 0.85 * veins) * (1 - 0.8 * fur)
        belly = np.exp(-((u - 0.5) / 0.36) ** 2)
        glow = paper * (0.10 + 0.34 * sstep(0.2, 0.6, q) * belly * (0.35 + 1.0 * n1) + 0.16 * bare) * (1 - 0.7 * scorch) * (1 - 0.8 * halo)
        glow = np.maximum.reduce([glow, 0.62 * ring(0.42, 0.10) * low * paper, 0.40 * ring(0.80, 0.10) * paper, 0.8 * line * (1 - rib), 0.7 * crack, 0.85 * ember * (1 - rib)])
        glow = glow * (0.62 + 0.55 * scale_id) * (0.70 + 0.5 * flow)

        # relief: ribs, threads and fibres stand up, panels belly out, the burnt rim curls
        prof = np.sqrt(np.clip(1 - (rib_d / np.maximum(rib_w, 1e-4)) ** 2, 0, 1)) * rib_w
        self.thick = 0.016 + np.maximum(prof, 0.17 * np.sqrt(np.clip(1 - (R / 0.55) ** 2, 0, 1)))
        self.thick *= sstep(0.0, 0.05, edge) * 0.75 + 0.25
        height = prof + 0.085 * 4 * u * (1 - u) * sstep(0, 0.3, cord_d) * np.clip(R / 2, 0, 1) * (1 - rib)
        height += 0.026 * ndimage.gaussian_filter(veins, 1.5 * size / 1024) + 0.006 * thread + 0.0015 * fibre + 0.012 * n2 + 0.010 * flow * (0.35 + 1.6 * fur) + 0.028 * char * n2 + 0.02 * np.exp(-(burn / 0.05) ** 2)
        height += (1 - char) * (1 - rib) * (0.0028 * sstep(0, 0.4, scale_gap) + 0.0030 * scale_id) * sstep(0.5, 1.2, R)
        height += halo * (1 - rib) * 0.008 * ring(0.80, 0.14)
        height += char * (1 - rib) * (0.024 * sstep(0, 0.16, coal_gap) + 0.016 * coal_id + 0.008 * fine)
        height += rib * (0.004 * grain_l + 0.004 * grain) + 0.022 * joint + 0.030 * hub * lash
        gz, gx = np.gradient(ndimage.gaussian_filter(height, 0.7 * size / 1024), px)
        s = 1.15
        nrm = np.stack((-gx * s, -gz * s, np.ones_like(gx)), -1)
        nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
        rough = 0.70 + 0.12 * n2 + 0.18 * char - 0.26 * dust * (1 - char) - 0.10 * bare
        rough = rough + 0.10 * (scale_id - 0.5) * (1 - char)
        rough = rough * (1 - rib) + (0.22 + 0.22 * grain + 0.16 * grain_l + 0.2 * hub * lash) * rib

        # carry the paint past the outline, so mipmaps never pick up the background
        near = ndimage.distance_transform_edt(~inside, return_distances=False, return_indices=True)
        self.maps = {}
        for key, a in dict(color=col / 255, normal=nrm * 0.5 + 0.5, rough=rough, glow=glow).items():
            a = a[tuple(near)]
            a = np.clip(a, 0, 1)
            self.maps[key] = (np.repeat(a[..., None], 3, -1) if a.ndim == 2 else a)
        self.ribs_px = rib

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


def build(name, sheet, spacing=0.15):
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
        w = (0.10 if i == 0 else 0.052) * (1 - 0.72 * r / spec["reach"][i]) + 0.012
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
    flip = ab[:, 0] * ac[:, 1] - ab[:, 1] * ac[:, 0] < 0
    faces[flip] = faces[flip][:, ::-1]
    used = np.unique(faces)
    remap = np.full(len(v2), -1)
    remap[used] = np.arange(len(used))
    v2, faces = v2[used], remap[faces]
    h = sheet.sample(sheet.thick, v2)
    n = len(v2)
    # counter-clockwise in (x, z) faces -Y
    co = np.concatenate((np.stack((v2[:, 0], -h, v2[:, 1]), 1), np.stack((v2[:, 0], h, v2[:, 1]), 1)))
    count = {}
    for f in faces:
        for i in range(3):
            count[(f[i], f[(i + 1) % 3])] = 1
    border = [e for e in count if (e[1], e[0]) not in count]
    fs = faces.tolist() + (faces[:, ::-1] + n).tolist()
    for i, j in border:
        fs += [(j, i, i + n), (j, i + n, j + n)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(co.tolist(), [], [tuple(map(int, f)) for f in fs])
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
    uv = me.uv_layers.new(name="UVMap")
    idx = np.empty(len(me.loops), int)
    me.loops.foreach_get("vertex_index", idx)
    uv.data.foreach_set("uv", ((co[idx][:, (0, 2)] - sheet.lo) / sheet.side).astype(np.float32).ravel())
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


def flame_sheet(path, cell=256):
    """One lick of fire over its life: it catches, stretches, tears apart and goes out."""
    rng = np.random.default_rng(21)
    noise = [fbm((cell * 2, cell), (6, 3), rng, 4) for _ in range(2)]
    out = Image.new("RGBA", (cell * 4, cell * 4))
    X, Y = np.meshgrid((np.arange(cell) + 0.5) / cell * 2 - 1, 1 - (np.arange(cell) + 0.5) / cell)   # y up, 0..1
    for f in range(16):
        t = f / 15
        roll = lambda n, s: np.roll(n, int(-s * t * cell), 0)[:cell]
        a, b = roll(noise[0], 1.3), roll(noise[1], 2.0)
        top = 0.38 + 0.55 * sstep(0, 0.45, t)
        y = (Y - 0.06 - 0.10 * t) / top
        x = X + (1.05 * (a - 0.5) + 0.45 * (b - 0.5)) * np.clip(y * 1.3, 0, 1.3)
        half = 0.66 * np.sqrt(np.clip(y * 6, 0, 1)) * np.clip(1 - y, 0, 1) ** 0.85
        # three tongues of uneven height share one base
        fork = 0.24 * np.clip(y * 1.6 - 0.25, 0, 1) * (0.5 + 0.5 * np.cos(x * 9.5 + 1.1))
        body = (half - fork - np.abs(x)) / 0.24
        body = np.where((y > 0) & (y < 1), body, -1)
        body = body - 2.2 * sstep(0.42, 1, t) * (b * 1.0 + 0.25) - 0.9 * (a - 0.45)
        alpha = sstep(0, 0.7, body) * (1 - sstep(0.88, 1, np.abs(X))) * sstep(0, 0.12, t + 0.05)
        val = 0.50 + 0.50 * sstep(0.3, 1.4, body)
        rgb = np.repeat((val * 255)[..., None], 3, -1)
        out.paste(Image.fromarray(np.dstack((rgb, alpha * 255)).astype(np.uint8), "RGBA"), (f % 4 * cell, f // 4 * cell))
    out.save(path)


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
        ob, co = build(name, sheet)
        ob.data.materials.append(bpy.data.materials.new(name + "Mat"))
        rig = skin(ob, co, spec)
        for o in bpy.context.scene.objects:
            o.select_set(o in (ob, rig))
        bpy.context.view_layer.objects.active = ob
        path = os.path.join(OUT, name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_animations=False)
        print("EXPORTED", path, flush=True)
    if not ONLY:
        flame_strip(os.path.join(OUT, "LanternFlame.png"))
        flame_sheet(os.path.join(OUT, "LanternFlameSheet.png"))
