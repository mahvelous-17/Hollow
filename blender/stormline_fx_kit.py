# Builds the solid shapes of Stormline's effects: lightning, slashes, hit bursts, broken road.
#
#   python blender/stormline_fx_kit.py <out dir>
#
# Writes StormFx.glb (every mesh in one file) and StormFx.json (where each mesh sits against its
# own origin, for StormlineFX.luau). Everything here is written in Roblox axes, 1 unit = 1 stud:
# X right, Y up, -Z ahead. Original design for Hollow.
#
#   Bolt1..4      forked lightning along +Z, 10 long: Core is the channel, Sheath its glow and forks
#   Arc1..3       a small arc from z -1 to z 1 that leaps up (+Y), for bodies and the road
#   Burst1..2     a hit: Core is a star of shards, Sheath the lightning thrown out of it; radius 1
#   Slash1..2     a cut on a circle of radius 1 in the XZ plane, 150 degrees, its head at +75
#                 (0 is ahead, 90 to the right): Edge, Flow (torn streams behind it), Veins
#   Web1..2       lightning spreading over the road, radius 1
#   Crack1..2     road slabs heaved up round a pit, radius 1, and Seam, the glow between them
#   Rock1..3      a chunk of road
import json, math, os, sys
import numpy as np
from scipy.spatial import ConvexHull, Voronoi

OUT = (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])[0]
MESHES = {}


class Mesh:
    def __init__(self):
        self.v, self.f, self.n = [], [], 0

    def add(self, v, f):
        self.v.append(np.asarray(v, float)); self.f += [tuple(i + self.n for i in q) for q in f]; self.n += len(v)

    def tube(self, pts, rad, sides=5, flat=None):
        """A tube along pts. flat = (axis, factor) squashes it along that axis."""
        pts = np.asarray(pts, float); n = len(pts); rad = np.broadcast_to(rad, n)
        t = np.gradient(pts, axis=0); t /= np.linalg.norm(t, axis=1)[:, None] + 1e-9
        ref = np.array([0.31, 0.9, 0.17]); u = np.cross(t[0], ref); u /= np.linalg.norm(u)
        rings = []
        for i in range(n):
            u = u - t[i] * (u @ t[i]); u /= np.linalg.norm(u) + 1e-9
            w = np.cross(t[i], u)
            a = np.arange(sides) / sides * 2 * math.pi
            r = np.outer(np.cos(a), u) + np.outer(np.sin(a), w)
            if flat is not None:
                r = r - np.outer(r @ flat[0], flat[0]) * (1 - flat[1])
            rings.append(pts[i] + r * rad[i])
        f = [(i * sides + j, i * sides + (j + 1) % sides, (i + 1) * sides + (j + 1) % sides, (i + 1) * sides + j)
             for i in range(n - 1) for j in range(sides)]
        f += [tuple(range(sides))[::-1], tuple((n - 1) * sides + j for j in range(sides))]
        self.add(np.vstack(rings), f)

    def save(self, name):
        MESHES[name] = (np.vstack(self.v), self.f)


def unit(v):
    return v / (np.linalg.norm(v) + 1e-9)


def crooked(rng, a, b, amp, levels, squash=None, fall=0.52):
    """Lightning's own path: the middle of every piece thrown aside, again and again."""
    pts = [np.asarray(a, float), np.asarray(b, float)]
    size = amp * np.linalg.norm(pts[1] - pts[0])
    for _ in range(levels):
        out = [pts[0]]
        for p, q in zip(pts, pts[1:]):
            d = unit(q - p); k = rng.normal(size=3); k -= d * (k @ d)
            if squash is not None: k = k * squash
            out += [(p + q) / 2 + d * rng.uniform(-.12, .12) * np.linalg.norm(q - p) + unit(k) * size * rng.uniform(.35, 1), q]
        pts, size = out, size * fall
    return np.array(pts)


def fork(rng, mesh, path, length, rad, count, deep, squash=None, floor=None, wide=(.35, .85)):
    """Branches leaving the path forward and to the side, thinner, some of them forked again."""
    for _ in range(count):
        i = rng.integers(max(1, len(path) // 10), int(len(path) * .88))
        d = unit(path[min(i + 2, len(path) - 1)] - path[i - 1])
        k = rng.normal(size=3); k -= d * (k @ d)
        if squash is not None: k = k * squash
        go = unit(d + unit(k) * rng.uniform(*wide))
        long = length * rng.uniform(.45, 1)
        end = path[i] + go * long
        if floor is not None: end[1] = floor
        p = crooked(rng, path[i], end, .15, 3 if long > length * .6 else 2, squash)
        mesh.tube(p, rad * np.linspace(1, .12, len(p)), 3 if rad < .02 else 4)
        if deep: fork(rng, mesh, p, length * .5, rad * .6, 2, deep - 1, squash, floor, wide)


def bolt(seed, name):
    rng = np.random.default_rng(seed)
    p = crooked(rng, (0, 0, 0), (0, 0, 10), .085, 5)
    u = np.linspace(0, 1, len(p)); body = .55 + .45 * np.sin(np.pi * np.clip(u * 1.1, 0, 1)) ** .5
    swell = 1 + .35 * np.interp(u, np.linspace(0, 1, 9), rng.uniform(-1, 1, 9))
    core, sheath = Mesh(), Mesh()
    core.tube(p, .036 * body * swell, 6)
    sheath.tube(p, .085 * body * swell, 6)
    fork(rng, sheath, p, 3.4, .06, 6, 1)
    fork(rng, sheath, p, 1.4, .035, 6, 0, wide=(.6, 1.3))
    core.save(name + "Core"); sheath.save(name + "Sheath")


def arc(seed, name):
    rng = np.random.default_rng(seed); m = Mesh()
    j = crooked(rng, (0, 0, -1), (0, 0, 1), .13, 4)
    u = np.linspace(0, 1, len(j)); j[:, 1] += np.sin(np.pi * u) ** .8 * .62
    m.tube(j, .034 * (.35 + .65 * np.sin(np.pi * u) ** .6), 5)
    fork(rng, m, j, .55, .016, 3, 0, wide=(.7, 1.4))
    m.save(name)


def sphere(rng, n, jitter=.25):
    i = np.arange(n) + .5; y = 1 - 2 * i / n; a = math.pi * (1 + 5 ** .5) * i
    r = np.sqrt(1 - y * y)
    d = np.column_stack([r * np.cos(a), y, r * np.sin(a)]) + rng.normal(size=(n, 3)) * jitter
    return d / np.linalg.norm(d, axis=1)[:, None]


def burst(seed, name):
    rng = np.random.default_rng(seed); core, sheath = Mesh(), Mesh()
    for d in sphere(rng, 15):
        long = rng.uniform(.3, .62) if rng.random() < .7 else rng.uniform(.75, .98)
        t = np.linspace(0, 1, 7)
        core.tube(d * (t * long)[:, None], (.027 * (1 - t) ** 1.15 + .0015) * (1.1 if long < .7 else .8), 4)
    for d in sphere(rng, 12):
        long = rng.uniform(.55, 1)
        p = crooked(rng, d * .05, d * long, .12, 4)
        sheath.tube(p, .03 * np.linspace(1, .1, len(p)), 5)
        fork(rng, sheath, p, .42, .014, 2, 1, wide=(.4, 1))
    core.save(name + "Core"); sheath.save(name + "Sheath")


def ring(a, r, y):
    return np.column_stack([np.sin(a) * r, y, -np.cos(a) * r])


def slash(seed, name):
    rng = np.random.default_rng(seed); edge, flow, veins = Mesh(), Mesh(), Mesh()
    H = math.radians(75); UP = np.array([0., 1, 0])
    # the cutting edge: a thin sickle of light, sharp both ends, fullest behind the head
    n = 44; u = np.linspace(0, 1, n); a = -H + 2 * H * u
    full = np.clip(u / .72, 0, 1) ** 1.3 * np.clip((1 - u) / .28, 0, 1) ** .8
    v, f = [], []
    for i in range(n):
        w, h = .052 * full[i] + .002, .017 * full[i] + .0015
        o = np.array([math.sin(a[i]), 0, -math.cos(a[i])])
        for r, y in ((1, 0), (1 - w * .35, h), (1 - w, 0), (1 - w * .35, -h)): v.append(o * r + UP * y)
    f = [(i * 4 + j, i * 4 + (j + 1) % 4, i * 4 + 4 + (j + 1) % 4, i * 4 + 4 + j) for i in range(n - 1) for j in range(4)]
    edge.add(v, f)
    # streams torn off the edge: each its own ribbon with a thickness, trailing in and curling up or down
    for k in range(38):
        x = rng.random() ** 1.3                                           # 0 at the edge, 1 deep inside
        end = H * (1 - .16 * rng.random() - .55 * x)
        start = max(-H, end - 2 * H * rng.uniform(.35, .8) * (1 - .3 * x))
        n = 22; t = np.linspace(0, 1, n); a = start + (end - start) * t
        curl = rng.normal() * (.05 + .16 * x)
        r = 1 - .05 - .46 * x - .10 * (1 - t) ** 2 * rng.uniform(.2, 1.4) + .012 * np.sin(t * rng.uniform(4, 9) + rng.uniform(0, 6))
        y = curl * (1 - t) ** 1.4 + .012 * np.sin(t * rng.uniform(5, 11) + rng.uniform(0, 6)) + rng.normal() * .02
        fat = np.sin(np.pi * np.clip(t, 0, 1) ** 1.5) ** .9
        flow.tube(ring(a, r, y), (.026 - .013 * x) * rng.uniform(.45, 1.25) * fat + .0015, 5, (UP, .38))
    for k in range(4):                                                    # and current twisting round it
        s, e = sorted((rng.uniform(-H, -.1), rng.uniform(.3, H * .97)))
        m = 26; t = np.linspace(0, 1, m); tw = rng.uniform(5, 10); ph = rng.uniform(0, 6)
        j = rng.normal(size=(m, 3)) * .018
        p = ring(s + (e - s) * t, .93 - .12 * k * .8 + .05 * np.cos(t * tw + ph), .075 * np.sin(t * tw + ph)) + j
        veins.tube(p, .0085 * np.sin(np.pi * np.clip(t, .04, .96)) ** .5, 4)
        fork(rng, veins, p, .26, .0055, 4, 0, wide=(.5, 1.2))
    edge.save(name + "Edge"); flow.save(name + "Flow"); veins.save(name + "Veins")


def web(seed, name):
    rng = np.random.default_rng(seed); core, sheath = Mesh(), Mesh(); flat = np.array([1, .12, 1])
    arms = 8
    for k in range(arms):
        a = (k + rng.uniform(-.3, .3)) / arms * 2 * math.pi; far = rng.uniform(.6, 1)
        p = crooked(rng, (math.cos(a) * .05, .012, math.sin(a) * .05), (math.cos(a) * far, .006, math.sin(a) * far), .13, 5, flat)
        u = np.linspace(0, 1, len(p)); p[:, 1] = np.abs(p[:, 1]) * .6 + .006
        for _ in range(2):                                                 # here and there it leaps clear of the road
            c, w = rng.uniform(.15, .8), rng.uniform(.05, .1); p[:, 1] += np.clip(1 - ((u - c) / w) ** 2, 0, 1) * rng.uniform(.03, .1)
        core.tube(p, .0075 * (1 - u) ** .6 + .0012, 5); sheath.tube(p, .017 * (1 - u) ** .6 + .002, 5)
        fork(rng, sheath, p, .44, .0078, 5, 1, flat, .006, (.5, 1.2))
    core.save(name + "Core"); sheath.save(name + "Sheath")


def crack(seed, name):
    rng = np.random.default_rng(seed); slabs, seam = Mesh(), Mesh()
    pts = [(0.0, 0.0)]
    for r, n in ((.2, 6), (.42, 10), (.68, 15), (.95, 19), (1.25, 22), (1.6, 24)):
        for i in range(n):
            a = (i + rng.uniform(-.33, .33)) / n * 2 * math.pi + r * 3; q = r * rng.uniform(.87, 1.13)
            pts.append((math.cos(a) * q, math.sin(a) * q))
    vor = Voronoi(np.array(pts))
    for k, c in enumerate(pts):
        r = math.hypot(*c); poly = vor.regions[vor.point_region[k]]
        if r > 1.02 or -1 in poly or not poly: continue
        q = vor.vertices[poly]; ang = np.arctan2(q[:, 1] - c[1], q[:, 0] - c[0]); q = q[np.argsort(ang)]
        mid = q.mean(0); out = np.array([mid[0], 0, mid[1]]) / (r + 1e-6)
        heave = math.exp(-((r - .46) / .22) ** 2) * rng.uniform(.5, 1.15)
        tilt = heave * .62 + rng.normal() * .05; lift = .012 + .085 * heave + (0 if r > .2 else -.01)
        axis = np.cross((0, 1, 0), out); axis = axis if np.linalg.norm(axis) > .1 else np.array([1., 0, 0])
        axis = unit(axis + rng.normal(size=3) * .25)
        ct, st = math.cos(-tilt), math.sin(-tilt)                          # the inner side lifts, as if pushed from below
        K = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
        R = np.eye(3) + st * K + (1 - ct) * K @ K
        gone = np.clip((1.02 - r) / .25, 0, 1)
        thick = .075 * gone + .012; n = len(q)
        def layer(shrink, y): s = mid + (q - mid) * shrink; return np.column_stack([s[:, 0] - mid[0], np.full(n, y), s[:, 1] - mid[1]])
        rough = lambda L, k: L + rng.normal(size=L.shape) * k
        L = np.vstack([rough(layer(.80, 0), .003), layer(.90, -.010), rough(layer(.94, -thick * .55), .006), layer(.86, -thick)])
        L = L @ R.T + np.array([mid[0], lift * gone + .004, mid[1]])
        F = [tuple(range(n))[::-1]] + [(a * n + i, a * n + (i + 1) % n, (a + 1) * n + (i + 1) % n, (a + 1) * n + i) for a in range(3) for i in range(n)]
        slabs.add(L, F)
        if r < .8:
            for i in range(n):                                              # the crack along each side, lit from below
                p, s = q[i], q[(i + 1) % n]
                P = np.linspace(p, s, 4) + np.vstack([np.zeros(2), rng.normal(size=(2, 2)) * .008, np.zeros(2)])
                seam.tube(np.column_stack([P[:, 0], np.full(4, .004), P[:, 1]]), .013 * (1 - r / .95), 4)
    slabs.save(name); seam.save(name + "Seam")


def rock(seed, name):
    rng = np.random.default_rng(seed)
    p = sphere(rng, 15, .3) * np.array([1, .62, .8]) * rng.uniform(.75, 1, (15, 1)) * .5
    h = ConvexHull(p); m = Mesh(); c = p.mean(0)
    f = [tuple(t) if np.dot(np.cross(p[t[1]] - p[t[0]], p[t[2]] - p[t[0]]), p[t[0]] - c) > 0 else tuple(t[::-1]) for t in h.simplices]
    m.add(p, f); m.save(name)


for i in range(4): bolt(11 + i, f"Bolt{i + 1}")
for i in range(3): arc(31 + i, f"Arc{i + 1}")
for i in range(2): burst(41 + i, f"Burst{i + 1}")
for i in range(2): slash(51 + i, f"Slash{i + 1}")
for i in range(2): web(61 + i, f"Web{i + 1}")
for i in range(2): crack(71 + i, f"Crack{i + 1}")
for i in range(3): rock(81 + i, f"Rock{i + 1}")

import bpy
bpy.ops.wm.read_factory_settings(use_empty=True)
info = {}
for name, (v, f) in MESHES.items():
    lo, hi = v.min(0), v.max(0)
    me = bpy.data.meshes.new(name)
    # Roblox turns an imported file half round about Y: its (x, y, z) is Blender's (-x, z, y)
    me.from_pydata(np.column_stack([-v[:, 0], v[:, 2], v[:, 1]]).tolist(), [], [list(q) for q in f])
    import bmesh
    b = bmesh.new(); b.from_mesh(me)
    if not name.startswith(("Crack", "Rock")) or name.endswith("Seam"):
        bmesh.ops.recalc_face_normals(b, faces=b.faces)
        for q in b.faces: q.smooth = True
    else:
        bmesh.ops.recalc_face_normals(b, faces=b.faces)
    bmesh.ops.triangulate(b, faces=b.faces); b.to_mesh(me); b.free()
    uv = me.uv_layers.new(name="UVMap")                                      # laid over from above, a tile every 0.6
    co = np.array([me.vertices[l.vertex_index].co[:] for l in me.loops])
    uv.data.foreach_set("uv", (np.column_stack([co[:, 0] + co[:, 2] * .5, co[:, 1] + co[:, 2] * .5]) / .6).ravel())
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
    info[name] = dict(center=((lo + hi) / 2).round(4).tolist(), size=(hi - lo).round(4).tolist(), tris=len(me.polygons))
os.makedirs(OUT, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "StormFx.glb"), export_format="GLB", export_materials="NONE", export_yup=True)
json.dump(info, open(os.path.join(OUT, "StormFx.json"), "w"), indent=1)
for k, i in info.items(): print(f"{k:14s} {i['tris']:6d}  {i['size']}")
