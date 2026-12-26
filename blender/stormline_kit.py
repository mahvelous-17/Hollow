# Builds the Stormline mesh kit (Hollow's lightning kagune, worn on the arms and legs) and bakes its maps.
#
#   python blender/stormline_kit.py <out dir> [--only=StormFang,StormCuff] [--draft] [--nobake]
#
# Three materials grown into one another: burnt copper muscle, crazed porcelain plates (the
# insulators of a Tokyo power pole, turned to bone) and sea-green glass that carries the current.
# Original design for Hollow.
#
#   StormFang    long blade: two of them fork past each fist, a small one spurs the heel
#   StormSickle  curved blade: behind the elbow, and the big one at the heel
#   StormCuff    forearm sheath          StormGreave  shin sheath with the knee horn
#   StormCap     plates on the shoulder and the thigh
#   StormSpine   the root on the back    StormSinew   one link of copper cord, repeats
#
# Axes (1 unit = 1 stud): +Y runs to the hand, the foot or the point; +Z is outward (Spine: Y up,
# Z back). Every piece is symmetric in X, so one mesh serves both sides of the body.
# Meshing and baking are the Bellwether kit's.
import math, os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bellwether_kit as B
import stormline_surface as surface
from bellwether_kit import Tube, smin, smax, ell, both

B.surface.LOOKS.update(surface.LOOKS)
B.surface.CAGE.update(surface.CAGE)
sstep = surface.sstep
BIG = 9.0


def union(parts, k=0.05):
    out = parts[0]
    for d in parts[1:]:
        out = smin(out, d, k)
    return out


def leaf(pts, r, flat, tip=0.004, belly=0.25):
    """A pointed plate along a curve, `flat` times wider (in X) than it is thick."""
    t = Tube(pts, lambda u: r * (0.55 + 0.45 * sstep(0, belly, u)) * np.maximum(1 - u ** 1.9, 0) ** 0.8 + tip, 160)

    def f(p, x=0.0):
        q = np.column_stack([(p[:, 0] - x) / flat, p[:, 1], p[:, 2]])
        d, u, i = t.at(q)
        keel = 0.22 * r * np.exp(-(q[:, 0] / (0.16 * r)) ** 2) * (1 - u)       # a raised midrib
        return d - t.rad(u) - keel
    return f


def spin(p, deg):
    """Turn points about Y: what sits at `deg` from +Z toward +X comes to +Z."""
    a = math.radians(deg); c, s = math.cos(a), math.sin(a)
    return np.column_stack([p[:, 0] * c - p[:, 2] * s, p[:, 1], p[:, 0] * s + p[:, 2] * c])


# ---- blades: a copper back with a wide thin glass edge on one side
class Blade:
    def __init__(self, pts, back, width, side):
        self.t = Tube(pts, lambda u: back * (0.72 + 0.28 * sstep(0, 0.12, u)) * np.maximum(1 - u ** 2.2, 0) ** 0.75 + 0.006, 600)
        n = np.cross(self.t.tan, (1, 0, 0)); n /= np.linalg.norm(n, axis=1)[:, None]
        self.n, self.width = n * side, width

    def frame(self, p):
        d, u, i = self.t.at(p)
        return d, u, np.einsum("ij,ij->i", p - self.t.pts[i], self.n[i])

    def edge(self, u):
        """How far the glass stands out: swells early, runs out at the point, stepped like chipped flint."""
        f = (u * 9.0) % 1
        tooth = np.minimum(f / 0.86, (1 - f) / 0.14)
        return self.width * sstep(0.05, 0.26, u) * np.maximum(1 - u ** 2.6, 0) ** 0.8 * (0.86 + 0.16 * tooth)

    def parts(self, p):
        d, u, w = self.frame(p)
        a = np.arctan2(p[:, 0], w)
        rib = 0.014 * np.cos(a * 6 + u * 16) * (1 - u)
        copper = d - self.t.rad(u) - rib
        W = np.maximum(self.edge(u), 1e-3)
        thick = 0.085 * np.clip(1 - w / W, 0, 1) ** 0.8 * (1 - 0.6 * u) + 0.004
        glass = np.maximum(np.maximum(np.abs(p[:, 0]) - thick, w - W), -w - 0.05) * 0.85
        root = np.where(u <= 0.001, BIG, 0)
        y = p[:, 1]
        # a porcelain collar where the blade leaves the flesh, flared like an insulator skirt
        r = np.hypot(p[:, 0] * 1.35, p[:, 2])
        lip = 0.215 + 0.10 * sstep(-0.05, 0.22, y) + 0.018 * np.cos(np.arctan2(p[:, 2], p[:, 0]) * 7)
        collar = smax(np.abs(r - lip) - 0.035, np.abs(y - 0.10) - 0.17, 0.03) * 0.9
        return copper, collar, np.maximum(glass, root)


FANG = Blade([(0, -0.38, -0.02), (0, 0.10, 0.03), (0, 0.90, 0.17), (0, 2.00, 0.26), (0, 3.10, 0.20), (0, 4.10, 0.0)], 0.155, 0.40, -1)
SICKLE = Blade([(0, -0.35, 0.0), (0, 0.12, 0.0), (0, 0.80, 0.10), (0, 1.50, 0.46), (0, 1.98, 1.10), (0, 2.12, 1.85), (0, 1.98, 2.60)], 0.165, 0.46, 1)
if FANG.n[300][2] < 0: FANG.n = -FANG.n              # glass on the outside of the gentle bow
if SICKLE.n[380][1] < 0: SICKLE.n = -SICKLE.n        # and on the outside of the hook


# ---- sheaths
def muscle_tube(p, rx, rz, half, seed, strands=9, power=2.7):
    x, y, z = p.T
    a = np.arctan2(x / rx, z / rz)
    r = (np.abs(x / rx) ** power + np.abs(z / rz) ** power) ** (1 / power)
    rope = np.abs(np.sin(a * strands / 2 + y * 2.2 + seed))
    d = (r - 1) * min(rx, rz) * 0.92 - 0.030 * rope
    return smax(d, np.abs(y) - half, 0.12)


def ring(p, y0, rx, rz, w, h):
    """A ribbed porcelain lip round the limb."""
    r = np.hypot(p[:, 0] / rx, p[:, 2] / rz)
    d = np.hypot((r - 1) * min(rx, rz), (p[:, 1] - y0) * h) - w
    return d * 0.85


def lens(p, c, r):
    return ell(both(p), c, r)


def cuff_parts(p):
    y = p[:, 1]
    t = np.clip((y + 0.66) / 1.32, 0, 1)
    k = (1.10 - 0.20 * t + 0.05 * np.sin(math.pi * t))[:, None]                # thick at the elbow, slim at the wrist
    q = p / np.column_stack([k, np.ones(len(p)), k])
    copper = muscle_tube(q, 0.52, 0.56, 0.62, 0.3) * 0.9
    for s in (1, -1):                                                         # sockets of the fork
        copper = smin(copper, ell(p, (0, 0.38, 0.46 * s), (0.24, 0.40, 0.22)), 0.10)
    porc = ring(p, 0.60, 0.50, 0.54, 0.065, 0.8)
    porc = smin(porc, ring(p, 0.44, 0.545, 0.585, 0.05, 1.1), 0.03)
    for i, y0 in enumerate((0.26, 0.02, -0.22, -0.46)):
        s = 1 - 0.06 * i
        porc = np.minimum(porc, leaf([(0, y0 + 0.16, 0.50), (0, y0 - 0.06, 0.62), (0, y0 - 0.36 * s, 0.72), (0, y0 - 0.72 * s, 0.92)], 0.062, 4.0)(p))
    for deg in (58, -58, 122, -122):
        q2 = spin(p, deg)
        for i, y0 in enumerate((0.16, -0.16, -0.46)):
            porc = np.minimum(porc, leaf([(0, y0 + 0.14, 0.51), (0, y0 - 0.08, 0.60), (0, y0 - 0.32, 0.66), (0, y0 - 0.60, 0.77)], 0.052, 3.7)(q2))
    glass = lens(p, (0.52, 0.10, 0), (0.10, 0.36, 0.12))
    return copper, porc, glass


def greave_parts(p):
    y = p[:, 1]
    t = np.clip((y + 0.75) / 1.5, 0, 1)
    k = (1.08 - 0.26 * t + 0.12 * np.sin(math.pi * np.clip(t * 1.2, 0, 1)))[:, None]
    calf = p - np.column_stack([np.zeros(len(p)), np.zeros(len(p)), -0.07 * np.sin(math.pi * t)])
    q = calf / np.column_stack([k, np.ones(len(p)), k])
    copper = muscle_tube(q, 0.54, 0.58, 0.72, 1.1, 11) * 0.9
    copper = smin(copper, ell(p, (0, 0.52, -0.42), (0.24, 0.34, 0.26)), 0.10)  # socket of the heel blade
    porc = ring(p, 0.66, 0.44, 0.47, 0.06, 0.8)
    # knee: a horn that rises off the front
    porc = np.minimum(porc, leaf([(0, -0.18, 0.54), (0, -0.52, 0.70), (0, -0.92, 0.78), (0, -1.36, 0.72)], 0.085, 3.6)(p))
    for i, y0 in enumerate((0.44, 0.16, -0.10)):
        porc = np.minimum(porc, leaf([(0, y0 + 0.18, 0.50), (0, y0 - 0.05, 0.62), (0, y0 - 0.34, 0.69), (0, y0 - 0.64, 0.80)], 0.064, 4.2)(p))
    for deg in (62, -62, 128, -128):
        q2 = spin(p, deg)
        for i, y0 in enumerate((0.36, 0.04, -0.28)):
            porc = np.minimum(porc, leaf([(0, y0 + 0.15, 0.49), (0, y0 - 0.08, 0.60), (0, y0 - 0.34, 0.67), (0, y0 - 0.64, 0.79)], 0.054, 3.6)(q2))
    glass = lens(p, (0.55, -0.12, 0), (0.10, 0.40, 0.12))
    return copper, porc, glass


def cap_parts(p):
    copper = smax(ell(p, (0, 0.05, -0.02), (0.44, 0.58, 0.20)) - 0.018 * np.abs(np.sin(p[:, 0] * 22 + p[:, 1] * 3)), -(p[:, 2] + 0.14), 0.05)
    porc = np.full(len(p), BIG)
    for i, y0 in enumerate((0.36, 0.08, -0.22)):
        s = 1.05 - 0.10 * i
        porc = np.minimum(porc, leaf([(0, y0 + 0.24, 0.09), (0, y0, 0.24), (0, y0 - 0.34 * s, 0.33), (0, y0 - 0.74 * s, 0.54)], 0.075, 5.2)(p))
    q = both(p)
    for i, y0 in enumerate((0.20, -0.12)):
        porc = np.minimum(porc, leaf([(0, y0 + 0.16, 0.05), (0, y0 - 0.06, 0.17), (0, y0 - 0.32, 0.24), (0, y0 - 0.60, 0.36)], 0.055, 3.2)(q, 0.30))
    return copper, porc, np.full(len(p), BIG)


ARMS = [Tube([(0.05, y * 0.35, 0.10), (0.24, y * 0.70, 0.16), (0.50, y * 1.05, 0.10), (0.80, y * 1.30, -0.10)], lambda u: 0.115 * (1 - u) ** 0.7 + 0.012, 200) for y in (0.98, 0.66, 0.30, -0.42, -0.72, -1.0)]


def spine_parts(p):
    q = both(p)
    copper = ell(p, (0, 0, 0.02), (0.34, 0.52, 0.24)) - 0.016 * np.abs(np.sin(np.arctan2(p[:, 0], p[:, 1]) * 9))
    for t in ARMS:
        d, u, _ = t.at(q)
        copper = smin(copper, d - t.rad(u) - 0.010 * np.cos(np.arctan2(p[:, 2] - 0.1, p[:, 1]) * 5), 0.09)
    col = Tube([(0, -1.05, -0.02), (0, -0.4, 0.10), (0, 0.4, 0.10), (0, 1.12, -0.02)], lambda u: 0.12 + 0.05 * np.sin(math.pi * u), 200)
    copper = smin(copper, col(p), 0.09)
    porc = np.full(len(p), BIG)
    # standing fins down the backbone, tallest in the middle, swept up
    r = np.column_stack([p[:, 0] * 2.4, p[:, 1], p[:, 2]])
    for y0, s in ((0.86, 0.62), (0.46, 0.86), (0.02, 1.0), (-0.44, 0.84), (-0.86, 0.60)):
        t = Tube([(0, y0 - 0.12, 0.06), (0, y0, 0.06 + 0.26 * s), (0, y0 + 0.20 * s, 0.06 + 0.50 * s), (0, y0 + 0.62 * s, 0.06 + 0.70 * s)],
                 lambda u, s=s: 0.150 * s * np.maximum(1 - u ** 1.6, 0) ** 0.8 + 0.005, 160)
        porc = np.minimum(porc, t(r) * 0.42)
    glass = lens(p, (0.19, 0.0, 0.18), (0.085, 0.26, 0.085))
    glass = np.minimum(glass, lens(p, (0.12, 0.62, 0.12), (0.055, 0.15, 0.06)))
    glass = np.minimum(glass, lens(p, (0.12, -0.62, 0.12), (0.055, 0.15, 0.06)))
    return copper, porc, glass


PARTS = {"StormFang": FANG.parts, "StormSickle": SICKLE.parts, "StormCuff": cuff_parts, "StormGreave": greave_parts, "StormCap": cap_parts, "StormSpine": spine_parts}


def field(name):
    def f(p):
        c, po, g = PARTS[name](p)
        return smin(smin(c, po, 0.022), g, 0.018)
    return f


def sinew_section(a):
    r = 0.5 * (1 + 0.05 * np.cos(a * 5))
    return np.cos(a) * r, np.sin(a) * r


SDF = {  # field, box, game triangles, texture size, sculpt voxel
    "StormFang": (field("StormFang"), ((-0.40, -0.62, -0.52), (0.40, 4.25, 0.86)), 3200, 1024, 0.0090),
    "StormSickle": (field("StormSickle"), ((-0.40, -0.60, -0.62), (0.40, 2.75, 2.75)), 3200, 1024, 0.0085),
    "StormCuff": (field("StormCuff"), ((-1.10, -1.45, -1.10), (1.10, 0.90, 1.10)), 7000, 2048, 0.0095),
    "StormGreave": (field("StormGreave"), ((-1.10, -1.60, -1.10), (1.10, 1.00, 1.10)), 7500, 2048, 0.0100),
    "StormCap": (field("StormCap"), ((-0.75, -1.20, -0.30), (0.75, 0.85, 0.75)), 3000, 1024, 0.0080),
    "StormSpine": (field("StormSpine"), ((-1.05, -1.60, -0.35), (1.05, 1.65, 1.00)), 6000, 2048, 0.0090),
}
RINGS = {
    "StormSinew": (lambda: B.ring_link("StormSinew", 16, 4, sinew_section), lambda: B.ring_link("StormSinew", 420, 170, sinew_section), 512),
}

if __name__ == "__main__":
    B.build(sys.modules[__name__], SDF, RINGS)
