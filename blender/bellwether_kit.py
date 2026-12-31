# Builds the Bellwether (Hollow's Chimera-type kagune) mesh kit and bakes its maps.
#
#   python blender/bellwether_kit.py <out dir> [--only=BellGauntR,BellPlate] [--draft] [--nobake]
#   (python with the bpy wheel and scikit-image; or blender -b -P ... -- <out dir>)
#
# A pair of huge ram-horned gauntlets worn on the user's own arms, each joined to the back
# by a thin stem of muscle, and one long serpent for a tail. Original design for Hollow.
#
#   BellGauntR the right gauntlet: a bone fist, stepped plates, a coiled horn on each side
#              and an elbow spike, in black glass, gold and molten cracks. BellGauntL is its mirror image and uses the same maps
#   BellPlate  ringed keratin sleeve, on the stems
#   BellSpur   goat-horn spur (not used in the game now)
#   BellFlesh  one link of stem muscle, repeats along its length
#   BellScale  one link of the serpent's body, repeats along its length
#   BellCrest  dorsal thorn of the serpent
#   BellHead   serpent skull: horns, eyes, fangs      BellJaw  its lower jaw and tongue
#   BellRoot   torn collar with bone claws where a limb leaves the back
#
# Axes (1 unit = 1 stud): a piece points along +Y, dorsal +Z, right +X. The organic pieces
# are signed distance fields: a dense copy is meshed for the sculpt, a coarse one is
# decimated into the game mesh, and bellwether_surface.py bakes one onto the other.
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Matrix
from scipy.spatial import cKDTree
from skimage.measure import marching_cubes

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bellwether_surface as surface

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
OUT = next((a for a in ARGS if not a.startswith("--")), "/tmp/bellwether")
ONLY = next((a.split("=", 1)[1].split(",") for a in ARGS if a.startswith("--only=")), None)
DRAFT = "--draft" in ARGS
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


# ------------------------------------------------------------------ distance fields
def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def ell(p, c, r):
    q = (p - np.array(c)) / np.array(r)
    k0 = np.linalg.norm(q, axis=1)
    k1 = np.linalg.norm(q / np.array(r), axis=1) + 1e-9
    return k0 * (k0 - 1) / k1


def both(p):
    q = p.copy()
    q[:, 0] = np.abs(q[:, 0])
    return q


class Tube:
    """A tapering tube along a curve; `rad(u)` and `shape(u, p, i)` set its thickness."""

    def __init__(self, pts, rad, n=500):
        pts = np.asarray(pts, float)
        if len(pts) < 60:                                 # control points: Catmull-Rom through them
            e = np.vstack([2 * pts[0] - pts[1], pts, 2 * pts[-1] - pts[-2]])
            out = []
            for i in range(len(pts) - 1):
                a, b, c, d = e[i:i + 4]
                t = np.linspace(0, 1, 40, endpoint=False)[:, None]
                out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
            pts = np.vstack(out + [pts[-1:]])
        s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
        self.length = s[-1]
        self.u = np.linspace(0, 1, n)
        self.pts = np.stack([np.interp(self.u * s[-1], s, pts[:, k]) for k in range(3)], 1)
        self.tan = np.gradient(self.pts, axis=0)
        self.tan /= np.linalg.norm(self.tan, axis=1)[:, None]
        self.rad = rad
        self.tree = cKDTree(self.pts)

    def at(self, p):
        """distance to the centre line, position along it 0..1, index of the nearest sample"""
        d, i = self.tree.query(p, workers=-1)
        off = np.einsum("ij,ij->i", p - self.pts[i], self.tan[i])
        u = np.clip(self.u[i] + off / self.length, 0, 1)
        inside = (i > 0) & (i < len(self.pts) - 1)
        d = np.where(inside, np.sqrt(np.maximum(d * d - off * off, 0)), d)
        return d, u, i

    def __call__(self, p):
        d, u, _ = self.at(p)
        return d - self.rad(u)


# ---- gauntlet (the right one; the left is its mirror image, made at the end of build)
# The user's own fist and forearm sit inside it. Origin: the wrist. The back of the hand is +Z,
# the thumb is at -X, the fist points along +Y and the open cuff swallows the elbow.
def _coil():
    t = np.linspace(0, 1, 400)
    a = math.radians(48) + t * math.tau * 1.30             # from the back of the hand over the wrist and round
    R = 0.70 - 0.42 * t ** 0.9
    c = np.stack([0.70 + 0.52 * t ** 0.85 + 0.07 * np.sin(math.pi * t), -0.10 + R * np.cos(a), -0.02 + R * np.sin(a)], 1)
    # rooted deep inside the bone, so the horn grows out of the hand
    s = np.linspace(0, 1, 60, endpoint=False)[:, None]
    p0, p1, p2 = np.array((0.26, 0.62, 0.16)), np.array((0.50, 0.56, 0.36)), c[0]
    return np.vstack([(1 - s) ** 2 * p0 + 2 * s * (1 - s) * p1 + s * s * p2, c])


COIL_RINGS = 19


def coil_r(u):
    f = (u * COIL_RINGS) % 1
    ridge = np.minimum(f / 0.72, (1 - f) / 0.28)           # each ring rises slowly and drops off
    return (0.315 * (1 - u) ** 0.70 + 0.016) * (0.80 + 0.20 * surface.sstep(0.0, 0.16, u)) * (1 + 0.12 * ridge * (1 - surface.sstep(0.72, 0.95, u)))


COIL = Tube(_coil(), coil_r, 900)


class Block:
    """A bone with rounded edges laid along a-b, its outside towards `out`; `swell` thickens its front end."""

    def __init__(self, a, b, out, wide, thick, soft=0.09, swell=0.0):
        a, b = np.array(a, float), np.array(b, float)
        self.c, L = (a + b) / 2, np.linalg.norm(b - a)
        y = (b - a) / L
        z = np.array(out, float); z -= y * z.dot(y); z /= np.linalg.norm(z)
        self.m, self.h = np.stack([np.cross(y, z), y, z]), np.array((wide, L / 2, thick))
        self.soft, self.swell = soft, swell

    def own(self, p):
        return (p - self.c) @ self.m.T

    def rim(self, p):
        """distance to its outline, seen from outside"""
        q = np.abs(self.own(p))
        return np.maximum(q[:, 0] - self.h[0], q[:, 1] - self.h[1]) + self.soft * 0.6

    def __call__(self, p):
        q = self.own(p)
        t = np.clip(q[:, 1] / self.h[1], -1, 1)
        q[:, 2] += 0.35 * q[:, 0] ** 2 / self.h[0]                          # humped across
        q[:, [0, 2]] /= (1 + self.swell * t)[:, None]
        q = np.abs(q) - self.h + self.soft
        return (np.linalg.norm(np.maximum(q, 0), axis=1) + np.minimum(q.max(1), 0) - self.soft) * 0.9


# the fist: three bones a finger (over the back, the striking face, tucked into the palm), then the thumb
FINGERS = []
for x, long, w in ((-0.63, 0.00, 0.205), (-0.205, 0.09, 0.220), (0.225, 0.05, 0.215), (0.625, -0.07, 0.190)):
    FINGERS.append([
        Block((x * 0.90, 0.52, 0.36), (x, 1.26 + long, 0.40), (0, 0, 1), w, 0.17, 0.09, 0.10),
        Block((x, 1.30 + long, 0.36), (x, 1.24 + long, -0.44), (0, 1, 0), w * 1.02, 0.19, 0.10, -0.06),
        Block((x, 1.18 + long, -0.50), (x * 0.96, 0.58, -0.56), (0, 0, -1), w * 0.94, 0.16, 0.09, -0.08)])
THUMB = [Block((-0.66, 0.10, -0.10), (-0.98, 0.62, -0.38), (-1, 0.3, -0.3), 0.23, 0.20, 0.12, 0.10),
         Block((-0.98, 0.60, -0.42), (-0.60, 0.98, -0.80), (-0.7, 0.5, -0.8), 0.22, 0.17, 0.11, 0.06),
         Block((-0.64, 0.95, -0.80), (-0.12, 1.00, -0.84), (0, 0.2, -1), 0.20, 0.14, 0.10, -0.10)]
KNUCKLES = [((f[0].c[0] * 1.02, f[1].c[1] + 0.02, 0.44), f[0].h[0]) for f in FINGERS]


ELBOW = Tube([(0, -0.62, 0.50), (0, -1.02, 0.78), (0, -1.46, 0.96), (0, -1.92, 1.02), (0, -2.34, 0.92)],
             lambda u: 0.27 * (1 - u) ** 0.8 + 0.008)
# a short spike on each knuckle, leaning out from the middle of the fist
STUDS = [Tube([(c[0], c[1] - 0.10, c[2] - 0.06), (c[0] * 1.05, c[1] + 0.10, c[2] + 0.20), (c[0] * 1.12, c[1] + 0.40, c[2] + 0.32), (c[0] * 1.18, c[1] + 0.66 - 0.10 * abs(c[0]), c[2] + 0.30)],
              lambda u, w=w: w * 0.72 * (1 - u) ** 0.85 + 0.006, 200) for c, w in KNUCKLES]
EMBER_AT, EMBER_R = np.array((0, 0.42, 0.60)), np.array((0.27, 0.21, 0.15))              # the molten eye on the back of the hand


def EMBER(p):
    return ell(p, EMBER_AT, EMBER_R)
# three plates of horn lap up the forearm: front edge, back edge, size, flare at the back
PLATES = [(0.16, -0.42, 1.00, 0.26), (-0.28, -0.84, 1.10, 0.32), (-0.70, -1.34, 1.24, 0.36)]


def arm_shape(p):
    """angle round the forearm (0 = its outside) and distance from its axis, 1 = the bare muscle"""
    ang = np.arctan2(p[:, 0], p[:, 2])
    return ang, (np.abs(p[:, 0] / 0.52) ** 2.4 + np.abs(p[:, 2] / 0.50) ** 2.4) ** (1 / 2.4)


def plate_dist(p, k):
    """distance to forearm plate k, and how far back along it (0 front .. 1 back edge)"""
    front, back, size, flare = PLATES[k]
    ang, r = arm_shape(p)
    lat = np.abs(ang) / math.pi
    v = (front - p[:, 1]) / (front - back)
    vc = np.clip(v, 0, 1.2)
    keel = 0.10 * np.exp(-(ang / 0.20) ** 2) * vc + 0.045 * np.exp(-((np.abs(ang) - 1.05) / 0.16) ** 2) * vc
    mid = size + 0.10 + flare * vc ** 1.7 + 0.05 * np.sin(math.pi * np.clip(vc, 0, 1))
    lip = 0.035 * np.exp(-((v - 0.93) / 0.10) ** 2)             # the free edge is thick and rolled
    d = np.abs((r - mid) * 0.50 - keel) - 0.060 - lip
    tooth = 0.17 * np.exp(-(ang / 0.26) ** 2) + 0.09 * np.exp(-((np.abs(ang) - 1.05) / 0.20) ** 2) + 0.05 * np.exp(-((np.abs(ang) - 1.9) / 0.16) ** 2)
    cut = np.maximum(p[:, 1] - front, (back - tooth + 0.022 * np.sin(ang * 11 + k * 2)) - p[:, 1])
    under = (lat - 0.80 + 0.02 * np.sin(p[:, 1] * 13 + k)) * 1.5      # open on the inside of the arm
    return smax(smax(d, cut, 0.05), under, 0.05), v


def forearm(p):
    _, r = arm_shape(p)
    d = (r - 0.98 - 0.05 * np.sin(np.clip(-p[:, 1], 0, 1.2) * 2.6)) * 0.50
    d = smax(d, np.maximum(p[:, 1] - 0.25, -1.24 - p[:, 1]), 0.10)
    return smax(d, -np.maximum((r - 0.80) * 0.50, p[:, 1] + 0.86), 0.04)     # hollow, for the elbow


def knuckles(p):
    """Battered domes over the finger roots: what the fist hits with."""
    d = np.full(len(p), 9.0)
    for c, w in KNUCKLES:
        one = smin(ell(p, c, (w * 0.98, 0.27, 0.23)), ell(p, (c[0], c[1] + 0.16, c[2] - 0.02), (w * 0.55, 0.20, 0.13)), 0.06)
        d = np.minimum(d, one)
    return d


def hand(p):
    d = ell(p, (0, 0.42, -0.06), (0.84, 0.80, 0.55))
    for bones in FINGERS:
        one = bones[0](p)
        for b in bones[1:]:
            one = smin(one, b(p), 0.035)
        d = smin(d, one, 0.022)
    d = smin(d, knuckles(p), 0.05)
    d = smin(d, SHIELD(p), 0.03)
    d = smin(d, np.maximum(np.abs(np.hypot((p[:, 0]) / EMBER_R[0], (p[:, 1] - EMBER_AT[1]) / EMBER_R[1]) - 1.28) * 0.22 - 0.045, np.abs(p[:, 2] - 0.60) - 0.13), 0.02)
    d = smin(d, EMBER(p), 0.008)
    for t in STUDS:
        d = smin(d, t(p), 0.03)
    one = THUMB[0](p)
    for b in THUMB[1:]:
        one = smin(one, b(p), 0.04)
    return smin(d, one, 0.03)


SHIELD = Block((0, 0.02, 0.44), (0, 0.84, 0.56), (0, 0, 1), 0.62, 0.13, 0.08, 0.14)      # on the back of the hand


def sdf_gaunt(p):
    d = smin(hand(p), forearm(p), 0.10)
    for k in range(3):
        d = smin(d, plate_dist(p, k)[0], 0.02)
    d = smin(d, ELBOW(p), 0.06)
    return smin(d, COIL(both(p)), 0.045)


# ---- arm plate: a sleeve open underneath, width 1, length 1
def plate_parts(p):
    x, y, z = p.T
    ang = np.arctan2(x, z)                                  # 0 on the spine, +-pi under
    lat = np.abs(ang) / math.pi
    r = (np.abs(x / 0.50) ** 2.5 + np.abs((z + 0.02) / 0.44) ** 2.5) ** 0.4
    rear = np.clip(-(y - 0.12) / 0.62, 0, 1)
    swell = 1 + 0.17 * rear ** 1.6 - 0.10 * np.clip(y / 0.5, 0, 1)
    d = (r - swell) * 0.44
    keel = np.exp(-(ang / 0.17) ** 2) * (0.055 + 0.07 * rear)
    side = np.exp(-((np.abs(ang) - 1.15) / 0.20) ** 2) * (0.030 + 0.035 * rear)
    return x, y, z, ang, lat, d - keel - side, rear


def sdf_plate(p):
    x, y, z, ang, lat, d, rear = plate_parts(p)
    shell = np.abs(d + 0.045) - 0.045
    back = -0.50 - 0.17 * np.exp(-(ang / 0.24) ** 2) - 0.09 * np.exp(-((np.abs(ang) - 1.15) / 0.26) ** 2) + 0.10 * surface.sstep(0.5, 0.72, lat)
    front = 0.50 - 0.05 * np.cos(ang * 4)
    cut = np.maximum(back - y, y - front)
    under = (lat - 0.70 + 0.05 * np.cos(y * 13)) * 1.35
    return smax(smax(shell, cut, 0.05), under, 0.05)


# ---- spur and crest
def spur_r(u):
    f = (u * 13) % 1
    return (0.20 * (1 - u) ** 0.85 + 0.008) * (1 + 0.10 * np.minimum(f / 0.7, (1 - f) / 0.3) * (1 - surface.sstep(0.45, 0.75, u)))


SPUR = Tube([(-0.16, 0.02, 0), (0.18, 0.06, 0), (0.52, -0.06, 0), (0.80, -0.36, 0), (0.95, -0.78, 0), (0.98, -1.16, 0)], spur_r)


def sdf_spur(p):
    base = ell(p, (-0.02, 0.02, 0), (0.20, 0.31, 0.25))
    return smin(SPUR(p), base, 0.09)


CREST = Tube([(-0.1, 0.1, 0), (0.22, 0.04, 0), (0.48, -0.16, 0), (0.64, -0.46, 0), (0.70, -0.80, 0)], lambda u: 0.17 * (1 - u) ** 0.8 + 0.006)


def sdf_crest(p):
    q = p * np.array((1, 1, 1.9))                           # flattened: a fin, not a horn
    return smin(CREST(q), ell(q, (0, 0.03, 0), (0.12, 0.30, 0.24)), 0.07) * 0.62


# ---- serpent head
HORN = Tube([(0.30, 0.62, 0.30), (0.42, 0.34, 0.50), (0.56, -0.06, 0.60), (0.66, -0.48, 0.56), (0.70, -0.86, 0.40)],
            lambda u: (0.145 * (1 - u) ** 0.8 + 0.006) * (1 + 0.10 * np.abs(np.sin(u * 30)) * (1 - u)))
CHEEK = Tube([(0.50, 0.42, -0.02), (0.68, 0.16, 0.0), (0.80, -0.16, -0.02)], lambda u: 0.095 * (1 - u) ** 0.8 + 0.005)
BROW = Tube([(0.22, 0.52, 0.33), (0.38, 0.86, 0.32), (0.435, 1.14, 0.255), (0.29, 1.50, 0.15)], lambda u: 0.072 * np.sin(math.pi * np.clip(u * 0.9 + 0.08, 0, 1)) + 0.012)
FANG = Tube([(0.235, 1.80, 0.02), (0.250, 1.90, -0.16), (0.240, 1.88, -0.36), (0.215, 1.76, -0.60)], lambda u: 0.072 * (1 - u) ** 0.75 + 0.005)
EYE = np.array((0.395, 1.09, 0.165))
K_EYE = np.array((0.090, 0.108, 0.080))


def row(z0, ys, xs, length, r, lean=-0.05):
    return [Tube([(x, y, z0), (x * 0.99, y + lean * 0.3, z0 + length * 0.5), (x * 0.96, y + lean, z0 + length)], lambda u, r=r: r * (1 - u) ** 0.8 + 0.004, 60)
            for x, y in zip(xs, ys)]


UPPER = row(0.0, [0.86, 1.02, 1.18, 1.34, 1.50, 1.65], [0.375, 0.375, 0.36, 0.34, 0.315, 0.29], -0.17, 0.036)
LOWER = row(-0.10, [0.62, 0.78, 0.94, 1.10, 1.26], [0.335, 0.325, 0.305, 0.28, 0.25], 0.17, 0.034)
LFANG = Tube([(0.17, 1.44, -0.12), (0.18, 1.50, 0.06), (0.165, 1.44, 0.26)], lambda u: 0.052 * (1 - u) ** 0.75 + 0.004)
TONGUE = Tube([(0, 0.35, -0.10), (0, 0.80, -0.02), (0, 1.20, 0.05), (0, 1.55, 0.03)], lambda u: 0.085 - 0.045 * u)
FORK = Tube([(0.0, 1.50, 0.035), (0.05, 1.68, 0.02), (0.12, 1.88, 0.07)], lambda u: 0.038 * (1 - u) + 0.006)


def skull(p):
    q = both(p)
    d = ell(p, (0, 0.55, 0.14), (0.50, 0.80, 0.34))
    d = smin(d, ell(q, (0.36, 0.42, 0.04), (0.30, 0.52, 0.30)), 0.10)      # jaw muscles
    d = smin(d, ell(p, (0, 1.36, 0.06), (0.37, 0.72, 0.235)), 0.12)       # snout
    d = smin(d, ell(q, (0.17, 1.80, 0.07), (0.165, 0.24, 0.16)), 0.09)    # lips over the fangs
    d = smin(d, BROW(q), 0.085)
    r = np.hypot(p[:, 0] / 1.05, (p[:, 2] - 0.02) / 0.92)
    neck = np.maximum(np.abs(p[:, 1] + 0.02) - 0.34, r - 0.47 + 0.09 * surface.sstep(-0.08, -0.36, p[:, 1]))
    d = smin(d, neck, 0.12)
    d = smax(d, -ell(q, EYE + (0.05, 0.02, 0.0), (0.12, 0.155, 0.10)), 0.03)   # socket
    d = smax(d, -ell(q, (0.13, 2.00, 0.13), (0.035, 0.08, 0.03)), 0.02)        # nostril
    d = smax(d, -ell(q, (0.375, 1.42, 0.09), (0.05, 0.075, 0.035)), 0.02)      # heat pit
    return d


def sdf_head(p):
    q = both(p)
    d = skull(p)
    mouth = np.where(p[:, 1] > 0.30, -(p[:, 2] + 0.045), -1.0) * 1.0        # flat gum line
    d = smax(d, mouth, 0.03)
    d = smax(d, -ell(p, (0, 1.12, -0.12), (0.27, 0.80, 0.20)), 0.03)        # palate
    d = np.minimum(d, ell(q, EYE, K_EYE))
    for t in [HORN, CHEEK]:
        d = smin(d, t(q), 0.045)
    d = smin(d, FANG(q), 0.025)
    for t in UPPER:
        d = smin(d, t(q), 0.012)
    return d


HINGE = np.array((0, 0.34, -0.06))


def sdf_jaw(p):
    p = p + HINGE                                           # the piece's origin is the hinge
    q = both(p)
    arm = ell(q, (0.30, 0.62, -0.17), (0.115, 0.62, 0.14))
    d = smin(arm, ell(p, (0, 1.20, -0.20), (0.31, 0.60, 0.145)), 0.10)
    d = smin(d, ell(p, (0, 0.72, -0.25), (0.30, 0.62, 0.10)), 0.10)          # throat skin
    d = smax(d, p[:, 2] + 0.095, 0.025)
    d = smax(d, -ell(p, (0, 0.98, -0.05), (0.215, 0.70, 0.13)), 0.03)
    d = np.minimum(d, smin(TONGUE(p * np.array((0.62, 1, 1))) * 1.0, FORK(q), 0.02))
    d = smin(d, LFANG(q), 0.02)
    for t in LOWER:
        d = smin(d, t(q), 0.012)
    return d


# ---- torn collar
CLAWS = []
for k in range(5):
    a = math.tau * (k + 0.25) / 5
    s = 1 + 0.18 * math.sin(k * 2.4)
    c = np.array((math.cos(a), 0, math.sin(a)))
    CLAWS.append(Tube([c * 0.50 + (0, -0.12, 0), c * 0.70 + (0, 0.08, 0), c * 0.76 + (0, 0.36 * s, 0), c * 0.62 + (0, 0.72 * s, 0)],
                      lambda u: 0.115 * (1 - u) ** 0.75 + 0.006, 200))


def sdf_root(p):
    a = np.arctan2(p[:, 2], p[:, 0])
    r = np.hypot(p[:, 0], p[:, 2])
    lump = 0.045 * np.sin(a * 5 + 0.6) + 0.030 * np.sin(a * 11 + 1.7)
    d = np.hypot((r - 0.50 - lump * 0.5) / 1.0, (p[:, 1] + 0.05) / 1.5) - 0.17 - lump
    torn = smax(np.abs(r - 0.47) - 0.035, np.abs(p[:, 1] - 0.10) - 0.20 - 0.10 * np.sin(a * 7 + 0.4) - 0.05 * np.sin(a * 17), 0.03)
    d = smin(d, torn, 0.08)
    for t in CLAWS:
        d = smin(d, t(p), 0.05)
    return d


# ------------------------------------------------------------------ meshing
def polygonise(f, box, h):
    """Marching cubes that only samples the field near the surface."""
    lo, hi = np.array(box[0], float), np.array(box[1], float)
    B = 8
    nb = np.ceil((hi - lo) / (h * B)).astype(int)
    n = nb * B + 1
    vol = np.empty(n, np.float32)
    c = np.stack(np.meshgrid(*[np.arange(k) for k in nb], indexing="ij"), -1).reshape(-1, 3)
    dc = f(lo + (c + 0.5) * h * B)
    near = np.abs(dc) < h * B * 1.55
    for (i, j, k), d in zip(c, dc):
        vol[i * B:i * B + B + 1, j * B:j * B + B + 1, k * B:k * B + B + 1] = d
    cell = np.stack(np.meshgrid(*[np.arange(B + 1)] * 3, indexing="ij"), -1).reshape(-1, 3)
    todo = c[near]
    for s in range(0, len(todo), 1500):
        part = todo[s:s + 1500]
        pts = lo + (part[:, None, :] * B + cell[None]).reshape(-1, 3) * h
        v = f(pts).astype(np.float32).reshape(len(part), B + 1, B + 1, B + 1)
        for (i, j, k), b in zip(part, v):
            vol[i * B:i * B + B + 1, j * B:j * B + B + 1, k * B:k * B + B + 1] = b
    v, t, _, _ = marching_cubes(vol, 0.0)
    return v * h + lo, t[:, ::-1]


def refine(f, v, t):
    """Every triangle into four, the new vertices moved onto the surface: creases a hair wide."""
    e = np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), axis=1)
    key, inv = np.unique(e[:, 0].astype(np.int64) * len(v) + e[:, 1], return_inverse=True)
    mid = (v[key // len(v)] + v[key % len(v)]) / 2
    n = len(t)
    a, b, c = (len(v) + inv.reshape(3, n))
    t = np.concatenate([np.stack(x, 1) for x in ((t[:, 0], a, c), (a, t[:, 1], b), (c, b, t[:, 2]), (a, b, c))])
    v = np.concatenate([v, mid])
    face = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    nrm = np.stack([sum(np.bincount(t[:, i], face[:, k], len(v)) for i in range(3)) for k in range(3)], 1)
    nrm /= np.linalg.norm(nrm, axis=1)[:, None] + 1e-12
    for s in range(0, len(v), 300000):
        p, d = v[s:s + 300000], nrm[s:s + 300000]
        at, slope = f(p), (f(p + d * 1e-3) - f(p - d * 1e-3)) / 2e-3
        ok = np.abs(slope) > 0.2
        v[s:s + 300000] = p - d * np.where(ok, np.clip(at / np.where(ok, slope, 1), -2e-3, 2e-3), 0)[:, None]
    return v, t


def to_object(name, verts, tris):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts.tolist(), [], tris.tolist())
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    # drop crumbs that float free
    seen, shells = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        stack, part = [v], []
        seen.add(v)
        while stack:
            w = stack.pop(); part.append(w)
            for e in w.link_edges:
                o = e.other_vert(w)
                if o not in seen:
                    seen.add(o); stack.append(o)
        shells.append(part)
    big = max(len(s) for s in shells)
    dead = [v for s in shells if len(s) < big * 0.004 for v in s]
    if dead:
        bmesh.ops.delete(bm, geom=dead, context="VERTS")
    bm.to_mesh(me); bm.free()
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
    me.update()
    return ob


def activate(ob):
    for o in scene.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def game_mesh(name, f, box, h, tris):
    v, t = polygonise(f, box, h)
    ob = to_object(name, v, t)
    activate(ob)
    m = ob.modifiers.new("d", "DECIMATE")
    m.ratio = tris / len(ob.data.polygons)
    bpy.ops.object.modifier_apply(modifier="d")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.003, area_weight=0.3, correct_aspect=True, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    split_overlaps(ob)
    return ob


def split_overlaps(ob, size=2048):
    """The projection lays a horn over the bone behind it in one island. Walk each island face by
    face and lift out whatever would land on a face already laid down, then pack again."""
    me = ob.data
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    loops = [list(p.loop_indices) for p in me.polygons]
    verts = [list(p.vertices) for p in me.polygons]
    corner = lambda f, i: (verts[f][i], round(uv[loops[f][i], 0], 5), round(uv[loops[f][i], 1], 5))
    edges = {}
    for f in range(len(loops)):
        n = len(loops[f])
        for i in range(n):
            edges.setdefault(frozenset((corner(f, i), corner(f, (i + 1) % n))), []).append(f)
    near = [[] for _ in loops]
    for fs in edges.values():
        for a in fs:
            near[a] += [b for b in fs if b != a]

    def pixels(f):
        q = uv[loops[f]] * size
        c = q.mean(0)
        q = c + (q - c) * 0.97                              # neighbours may touch
        lo, hi = np.floor(q.min(0)).astype(int), np.ceil(q.max(0)).astype(int) + 1
        x, y = np.meshgrid(np.arange(lo[0], hi[0]) + 0.5, np.arange(lo[1], hi[1]) + 0.5)
        s = [(q[(i + 1) % len(q), 0] - q[i, 0]) * (y - q[i, 1]) - (q[(i + 1) % len(q), 1] - q[i, 1]) * (x - q[i, 0]) for i in range(len(q))]
        inside = np.all([v > 0 for v in s], 0) | np.all([v < 0 for v in s], 0)
        yy, xx = np.nonzero(inside)
        return np.clip(yy + lo[1], 0, size - 1), np.clip(xx + lo[0], 0, size - 1)
    layer = np.full(len(loops), -1)
    left, k = set(range(len(loops))), 0
    while left:
        laid = np.zeros((size, size), bool)
        for start in sorted(left):
            if layer[start] >= 0:
                continue
            stack = [start]
            while stack:
                f = stack.pop()
                if layer[f] >= 0:
                    continue
                px = pixels(f)
                if laid[px].any():
                    continue
                laid[px] = True
                layer[f] = k
                stack += [g for g in near[f] if layer[g] < 0]
        left = {f for f in left if layer[f] < 0}
        k += 1
    print("UV", ob.name, "layers", k, "lifted", int((layer > 0).sum()), flush=True)
    for f, l in enumerate(layer):
        uv[loops[f]] += (2.0 * l, 0)
    me.uv_layers[0].data.foreach_set("uv", uv.ravel())
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, margin=0.003)
    bpy.ops.object.mode_set(mode="OBJECT")


def ring_link(name, A, NL, section, ends=0.05):
    """A closed sleeve, length 1 along Y, that repeats end to end. `section(a)` is its outline."""
    th = np.arange(A) / A * math.tau
    x, z = section(th)
    verts, faces, pa, pt, cap = [], [], [], [], []
    for k in range(NL + 1):
        t = k / NL
        r = 1 - ends * abs(2 * t - 1) ** 6
        verts += [(x[i] * r, t - 0.5, z[i] * r) for i in range(A)]
        pa += list(th); pt += [t] * A; cap += [0.0] * A
    for k in range(NL):
        for i in range(A):
            j = (i + 1) % A
            faces.append((k * A + i, k * A + j, (k + 1) * A + j, (k + 1) * A + i))
    for k, t in ((0, 0.0), (NL, 1.0)):
        verts.append((0, t - 0.5, 0)); pa.append(0); pt.append(t); cap.append(1.0)
        c = len(verts) - 1
        faces += [(c, k * A + i, k * A + (i + 1) % A) for i in range(A)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
    for n, v in (("pa", pa), ("pt", pt), ("cap", cap)):
        me.attributes.new(n, "FLOAT", "POINT").data.foreach_set("value", np.array(v, np.float32))
    return ob


def scale_section(a):
    # round, a low keel along the spine, a flat belly
    s = np.sin(a)
    r = 0.5 * (1 + 0.10 * np.exp(-((a - math.pi / 2) / 0.22) ** 2))
    return np.cos(a) * r, np.where(s < 0, np.sign(s) * np.abs(s) ** 1.25 * 0.41, s * r * 0.94)


def flesh_section(a):
    return np.cos(a) * 0.5, np.sin(a) * 0.45


SDF = {  # field, box, game triangles, texture size, sculpt voxel
    "BellGauntR": (sdf_gaunt, ((-1.6, -2.6, -1.3), (1.6, 2.35, 1.4)), 16000, 2048, 0.0105),
    "BellPlate": (sdf_plate, ((-0.78, -0.85, -0.62), (0.78, 0.65, 0.78)), 3000, 1024, 0.0065),
    "BellSpur": (sdf_spur, ((-0.5, -1.35, -0.4), (1.25, 0.5, 0.4)), 1100, 512, 0.0070),
    "BellCrest": (sdf_crest, ((-0.35, -1.0, -0.3), (0.95, 0.5, 0.3)), 600, 512, 0.0060),
    "BellHead": (sdf_head, ((-1.05, -1.05, -0.75), (1.05, 2.25, 0.85)), 11000, 2048, 0.0085),
    "BellJaw": (sdf_jaw, ((-0.6, -0.55, -0.5), (0.6, 1.8, 0.5)), 6000, 1024, 0.0065),
    "BellRoot": (sdf_root, ((-1.0, -0.6, -1.0), (1.0, 1.1, 1.0)), 5000, 1024, 0.0095),
}
RINGS = {
    "BellFlesh": (lambda: ring_link("BellFlesh", 26, 6, flesh_section), lambda: ring_link("BellFlesh", 420, 170, flesh_section), 1024),
    "BellScale": (lambda: ring_link("BellScale", 26, 6, scale_section), lambda: ring_link("BellScale", 560, 240, scale_section), 1024),
}


def build(K, SDF, RINGS):
    """Mesh, unwrap, bake and export every piece asked for. `K` is the module whose looks are used."""
    for name in list(SDF) + list(RINGS):
        if ONLY and name not in ONLY:
            continue
        if name in SDF:
            f, box, tris, size, h = SDF[name]
            low = game_mesh(name, f, box, h * 3, tris)
        else:
            low_fn, high_fn, size = RINGS[name]
            low = low_fn()
            surface.unwrap_ring(low)
        co = np.array([v.co for v in low.data.vertices])
        print("PIECE", name, "tris", sum(len(p.vertices) - 2 for p in low.data.polygons),
              "min", co.min(0).round(4).tolist(), "max", co.max(0).round(4).tolist(), flush=True)
        if "--nobake" not in ARGS:
            if name in SDF:
                v, t = polygonise(f, box, h * (1.8 if DRAFT else 1))
                high = to_object(name + "_sculpt", *(v, t) if DRAFT else refine(f, v, t))
            else:
                high = high_fn(); high.name = name + "_sculpt"
            surface.sculpt_and_bake(low, high, size // 2 if DRAFT else size, OUT, K, DRAFT)
            bpy.data.objects.remove(high, do_unlink=True)
        for a in [a.name for a in low.data.attributes if a.name in ("pa", "pt", "cap")]:
            low.data.attributes.remove(low.data.attributes[a])
        low.data.materials.clear()
        low.data.materials.append(bpy.data.materials.new(name + "Mat"))
        activate(low)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True, export_apply=True, export_yup=True)
        if name == "BellGauntR":                            # the left hand: mirrored, on the same maps
            low.name = low.data.name = "BellGauntL"
            low.data.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
            low.data.flip_normals()
            bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "BellGauntL.glb"), export_format="GLB", use_selection=True, export_apply=True, export_yup=True)
        low.hide_render = True


if __name__ == "__main__":
    build(sys.modules[__name__], SDF, RINGS)
