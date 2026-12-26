# Marrow kit: the normal kagune's parts, sculpted, textured and skinned.
#   python blender/marrow_kit.py <outdir> [--only=MarrowHook,...] [--nobake] [--draft]
# (needs bpy, numpy, scipy, Pillow). 1 unit = 1 stud.
#
#   MarrowRoot    the muscle that leaves the back: three heads twisting together,
#                 bone spurs breaking through, ending in a torn sheath
#   MarrowStrand  one of the three braided cords (the same mesh three times)
#   MarrowHook    neck and hook in one mesh: the tip of the upper pair of arms
#   MarrowFork    neck and two diverging claws: the tip of the lower pair
#   MarrowWound   the torn mound on the back (not skinned)
#
# The muscle grooves, spurs, horn grooves and barbs are real geometry in the game
# mesh. Its columns of vertices run along the muscle bundles and wind with them,
# so a groove needs few triangles and never zigzags across the mesh.
#
# All but the wound are built straight along +Z (Roblox +Y) with their bones on the
# axis, weights linear between neighbouring bones. That is what lets the game
#   * bend them along any curve and stretch or shorten them without artefacts
#   * thicken them with MeshPart.Size.X/Z, because no bone leaves the axis
# +X is outward (the cord's outer side, the hook's cutting edge). The root has
# two bones per station; pulling them apart along Z widens it there (the pulse).
# MarrowKit.luau is the other half of this contract.
import bpy, math, os, sys
import numpy as np
from PIL import Image
from scipy import ndimage
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import myriad_surface as surface
import marrow_surface as looks

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
OUT = os.path.abspath(ARGS[0])
ONLY = [a.split("=")[1].split(",") for a in ARGS if a.startswith("--only=")]
ONLY = ONLY[0] if ONLY else None
TAU = 2 * math.pi
sstep = surface.sstep

# ---- the contract with Tendrils.luau
ROOT_LEN, ROOT_STATIONS = 2.7, 10       # t 0 .. 0.32 along the tendril
STRAND_LEN, STRAND_STATIONS = 5.4, 15   # t 0.2 .. 0.86
NECK_LEN, HOOK_LEN = 1.9, 3.3           # t 0.74 .. 0.97, then the hook
NECK_STATIONS = 5                       # the last one is where the hook starts
HOOK_AT = (0.06, 0.13, 0.22, 0.32, 0.43, 0.55, 0.68, 0.82, 1.0)
CORD_TURN = 1.7 * TAU / 0.66            # how fast the cords wind, radians per t (they start at t = 0.2)


def heads(A, th):
    """1 on the crest of each of three lobes, 0 in the clefts between them."""
    d = (A - th + math.pi / 3) % (TAU / 3) - math.pi / 3
    return np.abs(np.cos(1.5 * d))


def winding(z):
    """How far the three heads of the root have wound round each other at height z."""
    t = z / ROOT_LEN * 0.32
    return np.where(t > 0.2, 1.0, 0.5) * (t - 0.2) * CORD_TURN


def bundles(per_head, seed, start=0.0, heads_n=3, uneven=0.30):
    """Edges of the muscle bundles round a part, so many to a head."""
    rng = np.random.default_rng(seed)
    e = []
    for h in range(heads_n):
        w = 1 + uneven * rng.uniform(-1, 1, per_head)
        w[per_head // 2] += 0.35 if per_head > 1 else 0
        e.extend((h - 0.5 + np.concatenate([[0], np.cumsum(w)[:-1]]) / w.sum()) * TAU / heads_n)
    return np.array(e) + start


def across(A, edges):
    """Which bundle an angle is in, and the round profile across it (0 in the groove)."""
    x = (A - edges[0]) % TAU
    e = np.append(edges - edges[0], TAU)
    k = np.clip(np.searchsorted(e, x, side="right") - 1, 0, len(edges) - 1)
    f = (x - e[k]) / (e[k + 1] - e[k])
    return k, np.clip(1 - (2 * f - 1) ** 2, 0, 1) ** 0.55


def columns(sides, edges, per, exact=()):
    """Vertex columns: evenly spaced for a sculpt (sides), or `per` to a bundle and
    some at exact angles, where a spur has its point."""
    if sides:
        return np.arange(sides) / sides * TAU
    e = np.append(edges, edges[0] + TAU)
    a = np.concatenate([np.linspace(e[i], e[i + 1], per, endpoint=False) for i in range(len(edges))]) % TAU
    ex = np.array(exact) % TAU
    if len(ex):
        gap = np.abs((a[:, None] - ex + math.pi) % TAU - math.pi).min(1)
        a = np.concatenate([a[gap > 0.045], ex])
    return np.sort(a)


def grid(rings, cols, fn, **attrs):
    """fn(S, A) -> x, y, z for ring parameter S and column angle A; closed ends.
    Returns a piece: vertices, faces and per-vertex attributes."""
    a = np.arange(cols) / cols * TAU if isinstance(cols, int) else cols
    sides = len(a)
    S, A = np.meshgrid(rings, a, indexing="ij")
    xyz = np.stack(fn(S, A), -1)
    n = len(rings)
    faces = []
    for i in range(n - 1):
        for j in range(sides):
            k = (j + 1) % sides
            faces.append((i * sides + j, i * sides + k, (i + 1) * sides + k, (i + 1) * sides + j))
    v = xyz.reshape(-1, 3)
    v = np.concatenate([v, xyz[0].mean(0)[None], xyz[-1].mean(0)[None]])
    c0, c1 = n * sides, n * sides + 1
    # a sculpt stays open: its ends are hidden, and subdividing a fan of hundreds of
    # triangles round one point takes minutes
    for j in range(sides if sides < 100 else 0):
        k = (j + 1) % sides
        faces.append((c0, k, j))
        faces.append((c1, (n - 1) * sides + j, (n - 1) * sides + k))
    at = {"pa": A, "ps": S, **{k: f(S, A) for k, f in attrs.items()}}
    at = {k: np.concatenate([np.ravel(np.broadcast_to(x, S.shape)), [np.ravel(x)[0] if np.size(x) > 1 else x, np.ravel(x)[-1] if np.size(x) > 1 else x]]) for k, x in at.items()}
    at["cap"] = np.zeros(len(v)); at["cap"][-2:] = 1
    return v, faces, at


def join(*pieces):
    vs, fs, at, base = [], [], {}, 0
    for v, f, a in pieces:
        vs.append(v); fs += [tuple(i + base for i in q) for q in f]; base += len(v)
        for k, x in a.items():
            at.setdefault(k, []).append(x)
    return np.concatenate(vs), fs, {k: np.concatenate(x) for k, x in at.items()}


def make(name, piece, sharp=None):
    v, faces, attrs = piece
    me = bpy.data.meshes.new(name)
    me.from_pydata(v.tolist(), [], faces)
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for k, val in attrs.items():
        me.attributes.new(k, "FLOAT", "POINT").data.foreach_set("value", np.asarray(val, np.float32))
    if sharp:
        me.set_sharp_from_angle(angle=math.radians(sharp))
    return ob


# ------------------------------------------------------------------ root
ROOT_EDGES = bundles(3, 21)
# bone spurs: height up the root, length, half width, angle. Two rows, so that one faces
# the camera on a right arm and the other on a left arm (the mesh is not mirrored)
_ROW = ROOT_EDGES[3:5].mean()
SPURS = ((0.44, 0.32, 0.18, _ROW), (0.82, 0.52, 0.21, _ROW), (1.24, 0.42, 0.18, _ROW), (1.58, 0.26, 0.14, _ROW),
         (0.60, 0.36, 0.18, 0.0), (1.00, 0.52, 0.21, 0.0), (1.40, 0.38, 0.17, 0.0))


def wrap(a):
    return (a + math.pi) % TAU - math.pi


def root(rings=40, sides=None):
    n_in = max(3, rings // 12)
    body = np.linspace(0, 1, rings) ** 0.92
    if not sides:
        rows = [(c + o * w) / 2.28 for c, _, w, _ in SPURS for o in (-0.8, 0.0)]
        body = np.array(sorted([x for x in body if all(abs(x - r) > 0.35 / rings for r in rows)] + rows))
    s = np.concatenate([body, 1 + np.linspace(0, 1, n_in + 1)[1:]])
    cols = columns(sides, ROOT_EDGES, 5, [x + o for x in (_ROW, 0.0) for o in (-0.2, -0.1, 0.0, 0.1, 0.2)])
    rnd = np.random.default_rng(22).uniform(0, 1, (len(ROOT_EDGES), 3))

    def height(S, A):
        out = np.minimum(S, 1)
        # the sheath splits into three tongues that run up along the cords
        return out * 2.28 + (0.38 * heads(A, 0) ** 2.2 + 0.03 * np.sin(7 * A)) * sstep(0.62, 1.0, out)

    def spur(S, A):
        """0..1 up the nearest spur, and how close its foot is."""
        up, foot, tall = 0.0, 0.0, 0.0
        for c, h, w, x in SPURS:
            d = np.hypot((np.minimum(S, 1) * 2.28 - c) / w, wrap(A - x) / (w / 0.52))
            u = np.clip(1 - d, 0, 1)
            up, tall = np.maximum(up, u), np.maximum(tall, h * u ** 1.25)
            foot = np.maximum(foot, np.exp(-((d - 1.05) / 0.28) ** 2))
        return up, foot, tall

    def fn(S, A):
        out = np.minimum(S, 1)
        turn = np.clip(S - 1, 0, 1)                      # folding back inside the sheath
        z, hd = height(S, A), heads(A, 0)
        k, prof = across(A, ROOT_EDGES)
        R = 0.40 + 0.235 * np.sin(math.pi * out ** 0.72) ** 1.15
        r = R * (1 - (0.05 + 0.22 * sstep(0.10, 0.75, out)) * (1 - hd ** 0.8))
        # each bundle swells at its own height, and the grooves close toward the sheath
        belly = np.exp(-((out - 0.25 - 0.4 * rnd[k, 0]) / 0.24) ** 2)
        r = r - 0.088 * (1 - prof) * (0.35 + 0.65 * sstep(0.0, 0.18, out)) * (1 - 0.6 * sstep(0.72, 0.95, out))
        r = r + prof * (0.055 * belly - 0.018)
        r = r + 0.045 * sstep(0.80, 1.0, out) * hd          # the tongues lie on the cords
        up, foot, tall = spur(S, A)
        r = r + tall + 0.035 * foot * (up <= 0.45)
        r = r * (1 - 0.35 * np.sin(turn * math.pi / 2))
        flat = 1.16 - 0.16 * out
        a = A + winding(z)
        return r / flat * np.cos(a), r * flat * np.sin(a), z - 0.45 * turn + 0.45 * tall
    return make("MarrowRoot", grid(s, cols, fn, ps=lambda S, A: np.minimum(S, 1), lobe=lambda S, A: heads(A, 0),
                                   inner=lambda S, A: (S > 1.01) * 1.0, spur=lambda S, A: spur(S, A)[0],
                                   groove=lambda S, A: 1 - across(A, ROOT_EDGES)[1]), sharp=None)


# ------------------------------------------------------------------ strand
STRAND_EDGES = bundles(2, 31, heads_n=2, uneven=0.25)
STRAND_WIND = -5.0       # the bundles wind against the braid, like a laid rope


def strand(rings=58, sides=None):
    s = np.linspace(0, 1, rings)
    rnd = np.random.default_rng(32).uniform(0, 1, (4, 4))

    def fn(S, A):
        k, prof = across(A, STRAND_EDGES)
        r = 0.242 - 0.074 * S
        belly = 0.0
        for c, w, h in ((0.17, 0.13, 0.22), (0.53, 0.12, 0.20), (0.82, 0.07, 0.12)):
            belly = belly + h * np.exp(-(np.abs(S - c + 0.02 * np.cos(A)) / w) ** 2.4)
        r = r * (0.90 + belly)
        # tight bands of sinew between the bellies pull the grooves shut
        band = np.exp(-((S - 0.37) / 0.035) ** 2) + np.exp(-((S - 0.70) / 0.035) ** 2)
        r = r - 0.056 * (1 - prof) * (1 - 0.7 * band) * (1 - 0.6 * sstep(0.88, 1, S))
        r = r + 0.022 * prof * np.sin(math.pi * (S * (2 + 2 * rnd[k, 0]) + rnd[k, 1])) - 0.018 * band
        a = A + STRAND_WIND * S
        return r * np.cos(a), r * np.sin(a), S * STRAND_LEN
    return make("MarrowStrand", grid(s, columns(sides, STRAND_EDGES, 5), fn, ta=lambda S, A: np.cos(A + STRAND_WIND * S),
                                     groove=lambda S, A: 1 - across(A, STRAND_EDGES)[1]))


# ------------------------------------------------------------------ hook and fork
BARBS = ((0.105, 0.32, 0.085), (0.225, 0.26, 0.07), (0.335, 0.18, 0.055))   # where, height, length
NECK_CREST = (0.97 - 0.2) * CORD_TURN      # where the heads point where the neck meets the horn
NECK_EDGES = bundles(3, 41, start=NECK_CREST)


def barbs_out(x, Z, b, ca, barbs):
    """Thorns on the back of a blade, leaning toward the neck."""
    back = np.clip(-ca, 0, 1) ** 7
    for c, hgt, ln in barbs:
        q = (b - c) / ln
        up = np.where(q < 0, np.clip(1 + q / 0.45, 0, 1), np.clip(1 - q, 0, 1) ** 1.7)
        x = x - back * hgt * up
        Z = Z - back * hgt * 0.75 * up
    return x, Z


def channel(ca, u):
    """The two grooves cut along the flat of a blade, 0..1 deep."""
    d = np.clip((1 - ca) / 2, 0, 1)

    def g(c, w, u0, u1):
        return np.clip(1 - ((d - c) / w) ** 2, 0, 1) ** 0.7 * sstep(u0, u0 + 0.08, u) * (1 - sstep(u1 - 0.14, u1, u))
    return np.maximum(g(0.30, 0.10, 0.14, 0.86), 0.8 * g(0.60, 0.09, 0.12, 0.55))


def rows_with(z, barbs):
    """Rows exactly on the barbs, so their points stay sharp."""
    rows = [c + o * ln for c, _, ln in barbs for o in (-0.45, 0.0, 0.5, 1.0)]
    return np.array(sorted([x for x in z if all(abs(x - r) > 0.35 / len(z) for r in rows)] + rows))


def neck_shape(S, A):
    """The flesh of the neck, S -1..0 the fold inside the sheath, 0..1 along it.
    Gives height, head crest, radius and how far it is wound at that height."""
    n, turn = np.clip(S, 0, 1), np.clip(-S, 0, 1)
    hd = heads(A, NECK_CREST)
    # three tongues reach back down the cords
    z = 0.42 + n * (NECK_LEN - 0.42) - (0.40 * hd ** 2.2 + 0.02 * np.sin(7 * A)) * (1 - sstep(0.0, 0.42, n))
    k, prof = across(A, NECK_EDGES)
    r = 0.295 + 0.085 * sstep(0.35, 1.0, n)
    r = r * (1 - 0.22 * (1 - sstep(0.1, 0.75, n)) * (1 - hd ** 0.8)) + 0.055 * (1 - sstep(0, 0.30, n)) * hd
    r = r - 0.055 * (1 - prof) * sstep(0.1, 0.4, n) + 0.02 * prof * np.sin(math.pi * n)
    r = r * (1 - 0.35 * np.sin(turn * math.pi / 2))
    return z, r, 0.45 * turn


def neck_wind(z):
    return np.minimum(z - NECK_LEN, 0) / NECK_LEN * 0.23 * CORD_TURN


def neck_groove(S, A):
    return (1 - across(A, NECK_EDGES)[1]) * sstep(0.1, 0.4, S) * (S <= 1)


def hook(neck=18, blade=34, sides=40):
    n_in = max(3, neck // 6)
    zb = rows_with(1 - (1 - np.linspace(0, 1, blade + 1)) ** 1.25, BARBS)
    s = np.concatenate([np.linspace(-1, 0, n_in, endpoint=False), np.linspace(0, 1, neck, endpoint=False), 1 + zb])

    def height(S, A):
        return neck_shape(S, A)[0] + HOOK_LEN * np.clip(S - 1, 0, 1)

    def fn(S, A):
        Z, fold = height(S, A), neck_shape(S, A)[2]
        r = neck_shape(S, A)[1]
        b = (Z - NECK_LEN) / HOOK_LEN
        u = np.clip(b, 0, 1)
        k = sstep(-0.12, 0.14, b)                         # flesh tube -> blade section
        a = A + neck_wind(Z)
        # blade: half width (in the curl plane) and half thickness
        w = 0.38 + 0.11 * sstep(-0.02, 0.17, b)
        w = w * np.clip(1 - np.clip((u - 0.13) / 0.87, 0, 1) ** 1.35, 0, 1) ** 0.92 + 0.004
        th = np.minimum(0.35 - 0.12 * sstep(0, 0.3, b), 0.54 * w + 0.002)
        ca, sa = np.cos(A), np.sin(A)
        # sharp inner edge (+X), blunt back (-X)
        y = np.sign(sa) * np.abs(sa) ** np.where(ca > 0, 1.75, 1.15) * th * (1 - 0.34 * channel(ca, u))
        x = np.cos(a) * r * (1 - k) + ca * w * k
        y = np.sin(a) * r * (1 - k) + y * k
        # the growth rings at the foot of the horn stand out as steps
        step = np.exp(-((b - 0.045) / 0.016) ** 2) + 0.7 * np.exp(-((b - 0.155) / 0.014) ** 2)
        x, y = x * (1 + 0.07 * step), y * (1 + 0.10 * step)
        x, Z = barbs_out(x, Z, b, ca, BARBS)
        return x, y, Z + fold
    return make("MarrowHook", grid(s, sides, fn,
        ps=lambda S, A: (np.clip(S, 0, 1) * NECK_LEN + np.clip(S - 1, 0, 1) * HOOK_LEN) / (NECK_LEN + HOOK_LEN),
        blade=lambda S, A: (height(S, A) - NECK_LEN) / HOOK_LEN, inner=lambda S, A: (S < -0.01) * 1.0,
        groove=neck_groove, solid=lambda S, A: 0.0 * S, part=lambda S, A: 0.0 * S), sharp=62)


CLAWS = ((1, 3.05, ((0.16, 0.25, 0.10), (0.33, 0.17, 0.075))), (-1, 2.35, ((0.24, 0.20, 0.11),)))   # side, length, barbs


def fork(neck=18, blade=30, sides=36, claw=22):
    """The lower arms end in two claws that part and close again: a gripping tip
    against the upper arms' cutting hook. Same neck, same bones."""
    n_in = max(3, neck // 6)
    knob = max(6, neck // 3)
    s = np.concatenate([np.linspace(-1, 0, n_in, endpoint=False), np.linspace(0, 1, neck, endpoint=False), 1 + np.linspace(0, 1, knob)])

    def height(S, A):
        return neck_shape(S, A)[0] + 0.42 * np.sin(np.clip(S - 1, 0, 1) * math.pi / 2)

    def fn(S, A):
        Z, (_, r, fold) = height(S, A), neck_shape(S, A)
        c = np.clip(S - 1, 0, 1)
        # a knuckle, wide across the two claws
        wide = sstep(0.55, 1.0, np.clip(S, 0, 1))
        r = r * np.sqrt(np.clip(1 - c ** 2.4, 0, 1)) + 0.004
        a = A + neck_wind(Z)
        return r * (1 + 0.05 * wide) * np.cos(a), r * (1 + 0.42 * wide) * np.sin(a), Z + fold
    stub = grid(s, sides, fn, ps=lambda S, A: np.clip(S, 0, 2) / 2, blade=lambda S, A: (neck_shape(S, A)[0] - NECK_LEN) / HOOK_LEN + 0.26 * np.clip(S - 1, 0, 1),
                inner=lambda S, A: (S < -0.01) * 1.0, groove=neck_groove, solid=lambda S, A: 0 * S, part=lambda S, A: 0 * S)
    out = [stub]
    for i, (side, length, barbs) in enumerate(CLAWS):
        def bl(S, A, side=side, length=length, barbs=barbs):
            u = S
            ca, sa = np.cos(A), np.sin(A)
            w = 0.315 * (1 + 0.16 * np.exp(-((u - 0.17) / 0.10) ** 2)) * np.clip(1 - np.clip((u - 0.1) / 0.9, 0, 1) ** 1.5, 0, 1) ** 0.9 + 0.004
            th = np.minimum(0.215 - 0.05 * sstep(0, 0.4, u), 0.6 * w + 0.002)
            x = ca * w
            y = np.sign(sa) * np.abs(sa) ** np.where(ca > 0, 1.7, 1.15) * th * (1 - 0.34 * channel(ca, u))
            step = np.exp(-((u - 0.10) / 0.018) ** 2) + 0.7 * np.exp(-((u - 0.19) / 0.016) ** 2)
            x, y = x * (1 + 0.08 * step), y * (1 + 0.12 * step)
            Z = NECK_LEN - 0.12 + u * (length + 0.12)
            x, Z = barbs_out(x, Z, u, ca, barbs)
            # they part from the knuckle, then lean back together at the points
            y = y + side * (0.20 + 0.52 * np.sin(math.pi * np.clip(u, 0, 1) ** 0.8 * 0.80))
            return x, y, Z
        zb = rows_with(1 - (1 - np.linspace(0, 1, blade + 1)) ** 1.25, barbs)
        out.append(grid(zb, claw, bl, blade=lambda S, A: 0.06 + 0.94 * S, inner=lambda S, A: 0 * S, groove=lambda S, A: 0 * S,
                        solid=lambda S, A: 0 * S + 1, part=lambda S, A, i=i: 0 * S + 1 + i))
    return make("MarrowFork", join(*out), sharp=62)


# ------------------------------------------------------------------ wound
def wound(rings=14, sides=96):
    """In the XY plane of the back, +Z out of the body, +Y up. Symmetric enough
    that both sides use it."""
    s = np.linspace(0, 1, rings)

    def edge(A):
        r = (0.47 + 0.05 * np.clip(-np.sin(A), 0, 1) + 0.035 * np.sin(3 * A + 0.7) + 0.022 * np.sin(7 * A + 2.1)
             + 0.016 * np.sin(13 * A) + 0.010 * np.sin(23 * A + 0.4))
        # vessels running off under the skin, long ones only downward
        for c, w, ln in ((-1.62, 0.13, 0.40), (-0.86, 0.10, 0.27), (-2.42, 0.16, 0.16), (-0.10, 0.13, 0.10), (1.25, 0.18, 0.09)):
            d = np.arctan2(np.sin(A - c), np.cos(A - c)) / w
            r = r + ln * np.exp(-np.abs(d) ** 1.8)
        return r

    def fn(S, A):
        r = 0.10 + (edge(A) - 0.10) * S ** 1.15
        hump = 0.27 * (1 - sstep(0.30, 0.86, S)) - 0.10 * (1 - sstep(0.0, 0.30, S))
        vessel = 0.055 * (1 - sstep(0.75, 1.0, S)) * sstep(0.35, 0.6, S)
        bend = 0.22 * np.sin(3 * A + 1) * np.clip((r - 0.5) / 0.4, 0, 1) ** 1.5      # the vessels wander
        return r * np.cos(A + bend), r * np.sin(A + bend), hump + vessel - 0.035
    v, f, at = grid(s, sides, fn)
    f = [q for q in f if (len(v) - 1) not in q]            # open underneath
    f = [tuple(reversed(q)) for q in f]
    return make("MarrowWound", (v[:-1], f, {k: x[:-1] for k, x in at.items()}))


# ------------------------------------------------------------------ UVs
G = 0.010


def unwrap(ob):
    me = ob.data
    uv = me.uv_layers.new(name="UVMap")
    co = surface.coords(ob)
    out = np.zeros((len(me.loops), 2))
    if ob.name == "MarrowWound":
        ext = np.abs(co[:, :2]).max() + 0.01
        for p in me.polygons:
            for li, vi in zip(p.loop_indices, p.vertices):
                out[li] = 0.5 + co[vi, :2] / ext * (0.5 - G)
        uv.data.foreach_set("uv", out.astype(np.float32).ravel())
        return
    pa, ps = surface.attr(ob, "pa"), surface.attr(ob, "ps")
    caps = set(np.nonzero(surface.attr(ob, "cap") > 0.5)[0].tolist())
    inner = surface.attr(ob, "inner") if "inner" in me.attributes else np.zeros(len(co))
    part = surface.attr(ob, "part") if "part" in me.attributes else np.zeros(len(co))
    for p in me.polygons:
        vs = list(p.vertices)
        ring = [v for v in vs if v not in caps]
        ang = {v: pa[v] for v in ring}
        if max(ang.values()) - min(ang.values()) > math.pi:
            ang = {v: x + (TAU if x < math.pi else 0) for v, x in ang.items()}
        mean = np.mean(list(ang.values()))
        smid = np.mean([ps[v] for v in ring])
        for li, vi in zip(p.loop_indices, vs):
            x = ang.get(vi, mean) / TAU
            s = ps[vi]
            if ob.name == "MarrowRoot":
                # a strip at the top for the inside of the sheath
                if max(inner[v] for v in vs) > 0.5:
                    s = 0.955 + (0.03 if inner[vi] > 0.5 else 0.0) + (0.01 if vi in caps else 0)
                    out[li] = (G + (1 - 2 * G) * x, s)
                else:
                    out[li] = (G + (1 - 2 * G) * x, G + 0.925 * s)
            elif ob.name == "MarrowStrand":
                # four lengths side by side in a square
                k = min(int(smid * 4), 3)
                cx, cy = k % 2, k // 2
                out[li] = (0.5 * cx + G + (0.5 - 2 * G) * x, 0.5 * cy + G + (0.5 - 2 * G) * (s * 4 - k))
            elif ob.name == "MarrowFork":
                # the neck across the bottom, then two columns for each claw
                if part[vs[0]] < 0.5:
                    s = 0.375 * s + 0.02 if max(inner[v] for v in vs) < 0.5 else 0.014 - (0.010 if inner[vi] > 0.5 else 0)
                    out[li] = (G + (1 - 2 * G) * x, s)
                else:
                    face = 0 if (mean % TAU) < math.pi else 1
                    d = (ang.get(vi, mean) - (TAU if mean >= TAU else 0)) / math.pi - face
                    c = 2 * (round(part[vs[0]]) - 1) + face
                    out[li] = (0.25 * c + G + (0.25 - 2 * G) * d, 0.415 + (0.575 - G) * s)
            else:
                # hook: one column per face, split along the two edges
                face = 0 if (mean % TAU) < math.pi else 1
                d = (ang.get(vi, mean) - (TAU if mean >= TAU else 0)) / math.pi - face
                if max(inner[v] for v in vs) > 0.5:       # the fold inside: a strip at the bottom
                    s = 0.018 - (0.012 if inner[vi] > 0.5 else 0)
                    out[li] = (0.5 * face + G + (0.5 - 2 * G) * d, s)
                else:
                    out[li] = (0.5 * face + G + (0.5 - 2 * G) * d, 0.03 + (0.96 - G) * s)
    uv.data.foreach_set("uv", out.astype(np.float32).ravel())


# ------------------------------------------------------------------ bones
def stations(name):
    if name == "MarrowRoot":
        return [ROOT_LEN * i / (ROOT_STATIONS - 1) for i in range(ROOT_STATIONS)]
    if name == "MarrowStrand":
        return [STRAND_LEN * i / (STRAND_STATIONS - 1) for i in range(STRAND_STATIONS)]
    return [NECK_LEN * i / (NECK_STATIONS - 1) for i in range(NECK_STATIONS)] + [NECK_LEN + HOOK_LEN * q for q in HOOK_AT]


def skin(ob):
    st = np.array(stations(ob.name))
    pair = ob.name == "MarrowRoot"
    arm = bpy.data.armatures.new(ob.name + "Rig")
    ao = bpy.data.objects.new(ob.name + "Rig", arm)
    bpy.context.scene.collection.objects.link(ao)
    for o in bpy.context.scene.objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = ao
    ao.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    base = arm.edit_bones.new("Base")
    base.head, base.tail = (0, 0, 0), (0, 0, 0.1)
    names = []
    for i, z in enumerate(st):
        row = []
        for half in ("a", "b") if pair else ("",):
            b = arm.edit_bones.new(f"b{i + 1:02d}{half}")
            b.head, b.tail = (0, 0, z), (0, 0, z + 0.1)
            b.parent = base
            row.append(b.name)
        names.append(row)
    bpy.ops.object.mode_set(mode="OBJECT")
    co = surface.coords(ob)
    groups = {n: ob.vertex_groups.new(name=n) for row in names for n in row}
    half_w = np.abs(co[:, 1]).max() * 1.02
    for vi, (x, y, z) in enumerate(co):
        i = int(np.clip(np.searchsorted(st, z) - 1, 0, len(st) - 2))
        f = float(np.clip((z - st[i]) / (st[i + 1] - st[i]), 0, 1))
        for row, w in ((names[i], 1 - f), (names[i + 1], f)):
            shares = (0.5 + 0.5 * y / half_w, 0.5 - 0.5 * y / half_w) if pair else (1.0,)
            for n, sh in zip(row, shares):
                if w * sh > 1e-4:
                    groups[n].add([vi], w * sh, "REPLACE")
    ob.parent = ao
    ob.modifiers.new("rig", "ARMATURE").object = ao
    if pair:
        print("ROOT half width", round(float(half_w), 4))
    return ao


# ------------------------------------------------------------------ build all
# game mesh, bake source (same shape, dense), texture size
Q = 2 if "--draft" in ARGS else 1       # draft: a quarter of the sculpt and half the texture size, for look tests
PIECES = {
    "MarrowRoot": (root, lambda: root(rings=380 // Q, sides=540 // Q), 1024 // Q),
    "MarrowStrand": (strand, lambda: strand(rings=800 // Q, sides=260 // Q), 1024 // Q),
    "MarrowHook": (hook, lambda: hook(neck=190 // Q, blade=380 // Q, sides=400 // Q), 1024 // Q),
    "MarrowFork": (fork, lambda: fork(neck=190 // Q, blade=330 // Q, sides=400 // Q, claw=220 // Q), 1024 // Q),
    "MarrowWound": (wound, lambda: wound(rings=180 // Q, sides=640 // Q), 512),
}
surface.LOOKS.update(MarrowRoot=looks.look_root, MarrowStrand=looks.look_strand, MarrowHook=looks.look_hook, MarrowFork=looks.look_hook, MarrowWound=looks.look_wound)
surface.CAGE.update(MarrowRoot=0.08, MarrowStrand=0.04, MarrowHook=0.055, MarrowFork=0.05, MarrowWound=0.08)
surface.MAPS.update(MarrowRoot=("glow",), MarrowStrand=("glow",), MarrowHook=("glow", "metal"), MarrowFork=("glow", "metal"), MarrowWound=("glow",))

def patch_misses(name):
    """Bake rays that miss leave pure black, mostly on the thin rim of a torn sheath.
    Such texels take the nearest baked ones, with a flat normal and no glow. Rays that
    hit the far side of the rim leave a normal lying on its side; those go flat too."""
    path = lambda kind: os.path.join(OUT, f"{name}_{kind}.png")
    img = {k: np.array(Image.open(path(k)).convert("RGB")) for k in ("color", "normal", "rough", "glow")}
    miss = img["color"].max(2) == 0
    near = ndimage.distance_transform_edt(miss, return_distances=False, return_indices=True)
    img["normal"][img["normal"][..., 2] < 150] = (128, 128, 255)
    for k, a in img.items():
        a[miss] = a[tuple(near)][miss] if k in ("color", "rough") else (128, 128, 255) if k == "normal" else 0
        Image.fromarray(a).save(path(k))


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    scene = bpy.context.scene
    for name, (low_fn, high_fn, size) in PIECES.items():
        if ONLY and name not in ONLY:
            continue
        low = low_fn()
        co = surface.coords(low)
        print("PIECE", name, "tris", sum(len(p.vertices) - 2 for p in low.data.polygons),
              "min", co.min(0).round(3).tolist(), "max", co.max(0).round(3).tolist(), flush=True)
        unwrap(low)
        if "--nobake" not in ARGS:
            high = high_fn()
            high.name = name + "_sculpt"
            surface.sculpt_and_bake(low, high, size, OUT)
            bpy.data.objects.remove(high, do_unlink=True)
            patch_misses(name)
        for a in ("pa", "ps", "cap", "lobe", "inner", "blade", "spur", "groove", "solid", "part", "ta"):
            if a in low.data.attributes:
                low.data.attributes.remove(low.data.attributes[a])
        low.data.materials.clear()
        low.data.materials.append(bpy.data.materials.new(name + "Mat"))
        rig = skin(low) if name != "MarrowWound" else None
        for o in scene.objects:
            o.select_set(o in (low, rig))
        bpy.context.view_layer.objects.active = low
        path = os.path.join(OUT, name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_animations=False)
        print("EXPORTED", path, flush=True)
        low.hide_render = True
