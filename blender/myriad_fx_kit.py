# The solid shapes of Myriad's own effects, and the two surfaces they wear. Original design for Hollow.
#
#   python blender/myriad_fx_kit.py <out dir>        (numpy, scipy, scikit-image, trimesh, Pillow)
#
# Myriad's light is a liquid that hardens: what its tails throw off is wet, sets into dark crystal with
# rose light inside, and shatters. Nothing here is shared with Stormline's lightning or Bellwether's fire.
# Written in Roblox axes, 1 unit = 1 stud: X right, Y up, -Z ahead.
#
#   LinkCore, LinkBlades   one segment of the ghost centipede a tail leaves behind: 1 long, going to -Z,
#                          a sliver of light and a pair of sickles raked back; blades reach 1 to each side
#   CutEdge, CutSheet, CutComb   a cut on a circle of radius 1 in the XZ plane, 150 degrees, head at +75
#                          (0 ahead, 90 right): the edge, a torn sheet of liquid, and blades along the rim
#   Thorns1..3             crystal spikes that burst out of the road: radius 1 at the foot, about 1.7 tall
#   Star                   a hit: crystal thrown out from the middle; radius 1
#   Shard1..3              what they shatter into, about 1 long
#   Drill, DrillCore       three blades wound round the Z axis, 1 long, radius 1 at the back, point at -Z
#   Veins                  roots of light spreading over the road, radius 1
#   Splash1..8             a splash of heavy liquid thrown up +Y, one mesh for each moment; radius 1
# Writes MyriadFx.glb, MyriadFx.json (middle and size of each mesh), Crystal_*.png, Liquid_*.png
import json, math, os, sys
import numpy as np
import trimesh
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import ConvexHull, cKDTree
from skimage.measure import marching_cubes

OUT = sys.argv[-1]
os.makedirs(OUT, exist_ok=True)
TAU = 2 * math.pi
UP = np.array([0., 1, 0])
MESHES = {}
unit = lambda v: v / (np.linalg.norm(v) + 1e-9)


class Mesh:
    def __init__(s): s.v, s.t, s.f, s.n = [], [], [], 0

    def add(s, v, uv, f):
        s.v.append(np.asarray(v, float)); s.t.append(np.asarray(uv, float)); s.f.append(np.asarray(f) + s.n); s.n += len(v)

    def spike(s, pts, wide, thick, side, sections=4, uvs=None, v0=0.0):
        """A blade along pts: a lens or diamond section, `wide` across `side` and `thick` the other way.
        Each facet takes one tile of U, so the crystal's light runs along its edges."""
        uvs = uvs or sections
        pts = np.asarray(pts, float); n = len(pts)
        t = np.gradient(pts, axis=0); t /= np.linalg.norm(t, axis=1)[:, None] + 1e-9
        a = side - t * (t @ side)[:, None]; a /= np.linalg.norm(a, axis=1)[:, None] + 1e-9
        b = np.cross(t, a); k = np.arange(sections + 1) / sections * TAU
        L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]; L /= L[-1]
        V = (pts[:, None] + a[:, None] * (np.cos(k)[None, :, None] * np.broadcast_to(wide, n)[:, None, None])
             + b[:, None] * (np.sin(k)[None, :, None] * np.broadcast_to(thick, n)[:, None, None]))
        uv = np.stack(np.broadcast_arrays(k[None] / TAU * uvs, v0 + (1 - v0) * L[:, None]), -1)
        w = sections + 1; i, j = np.mgrid[0:n - 1, 0:sections]; q = i * w + j
        f = np.concatenate([np.stack([q, q + 1, q + w + 1], -1), np.stack([q, q + w + 1, q + w], -1)]).reshape(-1, 3)
        s.add(V.reshape(-1, 3), uv.reshape(-1, 2), f)
        for end, o in ((0, 1), (n - 1, 0)):                                     # closed ends
            c = np.array([[0, x, x + 1] for x in range(1, sections - 1)]) + end * w
            s.f.append(c[:, ::-1] + s.n - n * w if o else c + s.n - n * w)

    def save(s, name, flat=False):
        v, t, f = np.vstack(s.v), np.vstack(s.t), np.vstack(s.f)
        MESHES[name] = (v, t, f, flat)


def outward(v, f):
    m = trimesh.Trimesh(v, f, process=False)
    return m


ring = lambda a, r, y=0.0: np.stack(np.broadcast_arrays(np.sin(a) * r, y, -np.cos(a) * r), -1)


def link():
    core, blades = Mesh(), Mesh()
    z = np.linspace(.62, -.62, 9); x = (z + .62) / 1.24
    fat = np.sin(np.pi * np.clip(1 - x, 0, 1) ** .8) ** .8
    core.spike(np.stack([0 * z, 0 * z, z], -1), .105 * fat + .004, .055 * fat + .003, np.array([1., 0, 0]))
    for s in (-1, 1):
        t = np.linspace(0, 1, 9)
        p = np.stack([s * (.05 + .95 * np.sin(t * 1.45) / math.sin(1.45)), .10 * np.sin(t * math.pi) - .10 * t ** 2, -.20 + .16 * t + 1.05 * t ** 2.6], -1)
        w = .17 * (1 - t) ** .75 * (.75 + .5 * np.sin(np.pi * t)) + .003
        blades.spike(p, w, .038 * (1 - t) ** .8 + .002, np.array([0., 0, 1]))
        p2 = np.stack([s * (.03 + .42 * t), .05 * np.sin(t * 3.1) + .02, .20 + .02 * t + .50 * t ** 2.2], -1)   # a smaller one behind it
        blades.spike(p2, w * .62, .026 * (1 - t) + .002, np.array([0., 0, 1]))
    core.save("LinkCore"); blades.save("LinkBlades", True)


def cut():
    rng = np.random.default_rng(5); H = math.radians(75); edge, sheet, comb = Mesh(), Mesh(), Mesh()
    n = 40; u = np.linspace(0, 1, n); a = -H + 2 * H * u
    full = np.clip(u / .75, 0, 1) ** 1.2 * np.clip((1 - u) / .25, 0, 1) ** .7
    r = 1 - .03 * full
    pts = ring(a, r); out = pts / np.linalg.norm(pts, axis=1)[:, None]
    # spike() takes one side for the whole length; an arc turns, so the edge is laid in pieces
    def arcblade(m, a, r, y, wide, thick, uvs=4.0):
        p = ring(a, r, y); o = ring(a, 1.0); k = np.array([0, .25, .5, .75, 1.0]) * TAU; N = len(a)
        V = p[:, None] + o[:, None] * (np.cos(k)[None, :, None] * wide[:, None, None]) + UP * (np.sin(k)[None, :, None] * thick[:, None, None])
        uv = np.stack(np.broadcast_arrays(k[None] / TAU * uvs, np.linspace(0, 1, N)[:, None]), -1); i, j = np.mgrid[0:N - 1, 0:4]; q = i * 5 + j
        m.add(V.reshape(-1, 3), uv.reshape(-1, 2), np.concatenate([np.stack([q, q + 1, q + 6], -1), np.stack([q, q + 6, q + 5], -1)]).reshape(-1, 3))
    arcblade(edge, a, r, 0 * a, .032 * full + .002, .018 * full + .001)
    # the sheet: thick tongues of liquid that peel off the edge, overlap, and end in drops
    for k in range(30):
        d = rng.random() ** 1.2; end = H * (1 - .10 * rng.random() - .45 * d); long = 2 * H * rng.uniform(.30, .72) * (1 - .25 * d)
        t = np.linspace(0, 1, 20); aa = np.maximum(end - long * (1 - t), -H * 1.1); curl = rng.normal() * (.04 + .13 * d)
        rr = 1 - .035 - .40 * d - .12 * (1 - t) ** 2 * rng.uniform(.1, 1.2) + .014 * np.sin(t * rng.uniform(5, 10) + rng.uniform(0, 6))
        y = curl * (1 - t) ** 1.3 + .016 * np.sin(t * rng.uniform(4, 9) + rng.uniform(0, 6))
        body = np.sin(np.pi * t ** 1.4) ** .8; bead = .55 * np.exp(-((t - .07) / .05) ** 2)
        arcblade(sheet, aa, rr, y, (.050 - .02 * d) * rng.uniform(.6, 1.3) * (body + .5 * bead) + .002, (.026 - .008 * d) * (body + bead) + .002)
    for k in range(17):                                                       # the hundred legs: sickles raked back along the rim
        x = (k + .5) / 17; b = -H + 2 * H * x; s = .30 * (.35 + .65 * math.sin(math.pi * x ** 1.3)) * rng.uniform(.85, 1.15)
        t = np.linspace(0, 1, 7); aa = b - s * 1.25 * t ** 1.7; rr = .985 + s * .62 * np.sin(t * 1.4)
        arcblade(comb, aa, rr, (.05 * (-1) ** k) * t, .034 * (1 - t) ** .7 * (.5 + s * 2) + .0015, .012 * (1 - t) + .001)
    edge.save("CutEdge"); sheet.save("CutSheet"); comb.save("CutComb", True)


def crystal(m, rng, foot, way, tall, fat, bend, sections=5):
    t = np.linspace(0, 1, 8); side = unit(np.cross(way, rng.normal(size=3)))
    p = foot + np.outer(t * tall, way) + np.outer(t ** 2 * bend, UP) * tall
    w = fat * (1 - t) ** .72 * (1 + .18 * np.sin(t * 9 + rng.uniform(0, 6))) + .002
    m.spike(p, w, w * rng.uniform(.55, .85), side, sections)


def thorns():
    for i in range(3):
        rng = np.random.default_rng(20 + i); m = Mesh()
        for k in range(15):
            big = k < 5; a = k * 2.4 + rng.uniform(-.3, .3); r = rng.uniform(.05, .35) if big else rng.uniform(.4, 1)
            lean = (.18 + .85 * r) * rng.uniform(.7, 1.2); way = unit(np.array([math.cos(a) * lean, 1, math.sin(a) * lean]))
            tall = rng.uniform(1.15, 1.75) if big else rng.uniform(.4, .95) * (1.25 - .5 * r)
            crystal(m, rng, np.array([math.cos(a) * r, -.18, math.sin(a) * r]), way, tall, (.15 if big else .085) * rng.uniform(.8, 1.25), .10)
        m.save(f"Thorns{i + 1}", True)


def star():
    rng = np.random.default_rng(31); m = Mesh(); n = 22; i = np.arange(n) + .5
    y = 1 - 2 * i / n; a = math.pi * (1 + 5 ** .5) * i; r = np.sqrt(1 - y * y)
    for d in np.column_stack([r * np.cos(a), y, r * np.sin(a)]) + rng.normal(size=(n, 3)) * .22:
        crystal(m, rng, unit(d) * .06, unit(d), rng.uniform(.65, .94) if rng.random() < .4 else rng.uniform(.3, .55), .055 * rng.uniform(.7, 1.3), 0, 4)
    m.save("Star", True)


def shards():
    for i in range(3):
        rng = np.random.default_rng(41 + i); p = rng.normal(size=(11, 3)); p /= np.linalg.norm(p, axis=1)[:, None]
        p *= np.array([.17, .11, .5]) * rng.uniform(.75, 1, (11, 1)); p = np.vstack([p, [[0, 0, .5], [0, 0, -.5]]]); h = ConvexHull(p); m = Mesh()
        for q in h.simplices: m.add(p[q], np.stack([p[q][:, 0] * 2 + .5, p[q][:, 2] * .6 + .6], -1), [[0, 1, 2]])
        m.save(f"Shard{i + 1}", True)


def drill():
    m, c = Mesh(), Mesh()
    for k in range(3):
        n = 60; t = np.linspace(0, 1, n); a = t * TAU * 1.6 + k * TAU / 3; r = (1 - t) ** .8 * .86 + .02; z = .5 - t
        axis = np.stack([np.cos(a), np.sin(a), 0 * a], -1); p = axis * (r * .72)[:, None] + np.stack([0 * z, 0 * z, z], -1)
        w = r * .28 * np.clip(t / .12, 0, 1) ** .6 + .004; h = .020 * np.clip(t / .1, 0, 1) * (.4 + r) + .002
        kk = np.arange(5) / 4 * TAU
        V = p[:, None] + axis[:, None] * (np.cos(kk)[None, :, None] * w[:, None, None]) + np.array([0, 0, 1.]) * (np.sin(kk)[None, :, None] * h[:, None, None])
        uv = np.stack(np.broadcast_arrays(kk[None] / TAU * 4, t[:, None]), -1); i, j = np.mgrid[0:n - 1, 0:4]; q = i * 5 + j
        f = np.concatenate([np.stack([q, q + 1, q + 6], -1), np.stack([q, q + 6, q + 5], -1)]).reshape(-1, 3); m.add(V.reshape(-1, 3), uv.reshape(-1, 2), f)
        rim = axis * (r * 1.0)[:, None] + np.stack([0 * z, 0 * z, z], -1)
        c.spike(rim, .016 * (.3 + r) * np.clip(t / .1, 0, 1) + .001, .016 * (.3 + r) * np.clip(t / .1, 0, 1) + .001, np.array([0., 0, 1]))
    m.save("Drill"); c.save("DrillCore")


def veins():
    rng = np.random.default_rng(51); m = Mesh()
    def grow(p, a, far, rad, deep):
        pts = [p]; n = max(5, int(far / .055))
        for _ in range(n): a += rng.normal() * .24; p = p + np.array([math.cos(a), 0, math.sin(a)]) * far / n; pts.append(p)
        pts = np.array(pts); t = np.linspace(0, 1, len(pts)); r = rad * (1 - t) ** .6 + .0012
        m.spike(pts, r, r * .7, np.array([math.sin(a), 0, -math.cos(a)]), 4)
        if deep:
            for _ in range(3): i = rng.integers(1, len(pts) - 1); grow(pts[i], a + rng.choice([-1, 1]) * rng.uniform(.4, 1.1), far * rng.uniform(.35, .6), rad * (1 - t[i]) ** .6 * .75, deep - 1)
    for k in range(9): grow(np.zeros(3), k / 9 * TAU + rng.uniform(-.2, .2), rng.uniform(.6, .92), .017, 2)
    m.save("Veins")


def splash():
    rng = np.random.default_rng(61); jets = []
    for k in range(64):
        a = k * 2.39996; out = rng.uniform(.2, 1.0) ** .8; up = 1.75 * (1 - .62 * out) + rng.normal() * .10
        jets.append((np.array([math.cos(a) * out * 1.15, up, math.sin(a) * out * 1.15]) * rng.uniform(.55, 1.05), rng.uniform(.026, .058), rng.uniform(.12, .5), rng.normal(size=3) * .05))
    times = [.16, .28, .42, .58, .76, .96, 1.18, 1.42]; G = 1.2
    for i, T in enumerate(times):
        C, R = [], []
        for v, rad, slow, wob in jets:                                          # each jet a string of beads that starts as one thread and necks into drops
            s = np.linspace(slow, 1, 30); p = np.outer(s, v) * T + np.outer(np.sin(s * 6 + rad * 90), wob) * T; p[:, 1] -= .5 * G * T * T * s ** .5
            part = np.clip(T * 1.25 - .25, 0, 1); neck = 1 - part * (np.sin(s * 17 / (1.05 - slow) * .6 + rad * 300) * .5 + .5) * .95
            C.append(p); R.append(rad * neck * (.55 + .75 * s ** 2 + .7 * (s > .95)) * (1.25 - .55 * T ** .7))
        a = np.arange(70) / 70 * TAU; rr = .15 + .42 * T ** .7                    # the thin crown the jets rise out of
        for y in np.linspace(0, 1, 5):
            C.append(np.stack([np.cos(a) * (rr + .10 * y), y * (.34 * np.sin(np.pi * min(T * .9, 1)) * (1 + .35 * np.sin(a * 9))), np.sin(a) * (rr + .10 * y)], -1)); R.append(np.full(70, .046 * max(0, 1 - T * .95)))
        C, R = np.vstack(C), np.concatenate(R); ok = (R > .008) & (C[:, 1] > -.06); C, R = C[ok], R[ok]
        lo, hi = C.min(0) - .16, C.max(0) + .16; h = max((hi - lo).max() / 150, .009); N = np.ceil((hi - lo) / h).astype(int); F = np.zeros(N, np.float32)
        for c, r in zip(C, R):
            w = max(2.0 * r, 1.6 * h); b0 = np.maximum(((c - w - lo) / h).astype(int), 0); b1 = np.minimum(((c + w - lo) / h).astype(int) + 2, N)
            g = np.meshgrid(*[np.arange(x, y) * h + o for x, y, o in zip(b0, b1, lo)], indexing="ij"); d2 = sum((q - o) ** 2 for q, o in zip(g, c)) / (w * w)
            F[b0[0]:b1[0], b0[1]:b1[1], b0[2]:b1[2]] += np.clip(1 - d2, 0, None) ** 2
        v, f, _, _ = marching_cubes(F, .58); v = v * h + lo; f = f[:, ::-1]
        t = trimesh.Trimesh(v, f, process=True); trimesh.smoothing.filter_taubin(t, iterations=3)
        if len(t.faces) > 5200: t = t.simplify_quadric_decimation(face_count=5200)
        v = np.asarray(t.vertices); r = np.linalg.norm(v, axis=1); m = Mesh()
        m.add(v, np.stack([np.arctan2(v[:, 2], v[:, 0]) / TAU * 3, np.clip(r / 1.3, 0, 1)], -1), np.asarray(t.faces)); m.save(f"Splash{i + 1}")


def textures():
    N = 512; f = lambda s, k: (lambda n: n / n.std())(gaussian_filter(np.random.default_rng(k).standard_normal((N, N)), s, mode="wrap"))
    st = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1)); V = (1 - (np.arange(N) + .5) / N)[:, None]
    srgb = lambda a: (np.where(a <= .0031308, a * 12.92, 1.055 * np.clip(a, 1e-6, 1) ** (1 / 2.4) - .055) * 255).clip(0, 255).astype(np.uint8)
    def normal(h, k):
        gx, gy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k, (np.roll(h, 1, 0) - np.roll(h, -1, 0)) * k; n = np.dstack([-gx, -gy, np.ones_like(h)]); n /= np.linalg.norm(n, axis=2)[..., None]; return ((n * .5 + .5) * 255).astype(np.uint8)
    def grey(a, name): Image.fromarray((np.clip(np.broadcast_to(a, (N, N)), 0, 1) * 255).astype(np.uint8)).convert("RGB").save(f"{OUT}/{name}.png")
    # crystal: dark glass with long broken planes inside, light along every edge, burning up toward the point
    Y, X = np.mgrid[0:N, 0:N] / N; rng = np.random.default_rng(7); P = rng.uniform(0, 1, (12, 2)); P = np.vstack([P + [i, j] for i in (-1, 0, 1) for j in (-1, 0, 1)])
    d, k = cKDTree(P * [.55, 1]).query(np.stack([Y * .55 + .3 * X, X], -1).reshape(-1, 2), 2, workers=-1); gap = (d[:, 1] - d[:, 0]).reshape(N, N); face = np.random.default_rng(3).random(len(P))[k[:, 0]].reshape(N, N)
    crack = np.exp(-(gap / .006) ** 2); glowin = np.exp(-gap / .03); tip = st(.25, 1, V); rim = np.minimum(X, 1 - X)
    g = np.clip(np.exp(-(rim / .045) ** 2) * (.30 + .70 * tip) + .16 * np.exp(-rim / .13) * tip + .22 * crack * tip + .65 * st(.62, 1, V) * (.55 + .45 * face), 0, 1)
    dark = np.array([.020, .004, .040]) * (1 - face[..., None]) + np.array([.060, .006, .095]) * face[..., None]
    rose, hot = np.array([.80, .012, .30]), np.array([1, .38, .72]); L = st(.5, 1, g)[..., None]; k2 = st(.02, .4, g)[..., None]
    Image.fromarray(srgb(dark * (1 - k2) + (rose * (1 - L) + hot * L) * k2)).save(f"{OUT}/Crystal_color.png")
    grey(g, "Crystal_glow"); grey(.10 + .14 * face + .2 * crack, "Crystal_rough"); grey(.35 - .3 * k2[..., 0], "Crystal_metal"); Image.fromarray(normal(face * .5 + .9 * (1 - glowin) * .3, 5)).save(f"{OUT}/Crystal_normal.png")
    # liquid: thick and wet, near black where it is deep, rose where it is flung thin
    n = f(22, 11) + .5 * f(9, 12); g = np.clip(.06 + .50 * st(.55, 1.0, V) + .30 * st(.8, 2.2, n), 0, 1); k2 = st(.05, .6, g)[..., None]
    base = np.array([.095, .003, .040]) * (1 + .3 * f(30, 13)[..., None]).clip(.3, 2)
    Image.fromarray(srgb(base * (1 - k2) + rose * k2)).save(f"{OUT}/Liquid_color.png"); grey(g, "Liquid_glow"); grey(np.full((N, N), .06), "Liquid_rough"); Image.fromarray(normal(n * .5, 3)).save(f"{OUT}/Liquid_normal.png")


for fn in (link, cut, thorns, star, shards, drill, veins, splash, textures): fn()
scene, info = trimesh.Scene(), {}
for name, (v, t, f, flat) in MESHES.items():
    lo, hi = v.min(0), v.max(0); g = trimesh.Trimesh(v, f, process=False)
    parts = [p for p in [f]]; q = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    if not name.startswith("Splash"):                                          # each closed piece faces outward
        lab = trimesh.graph.connected_component_labels(np.asarray(trimesh.Trimesh(np.round(v, 6), f, process=False).face_adjacency) if False else trimesh.graph.face_adjacency(f), node_count=len(f))
        for k in range(lab.max() + 1):
            sel = lab == k; c = v[f[sel]].reshape(-1, 3).mean(0)
            if (q[sel] * (v[f[sel]].mean(1) - c)).sum() < 0: f[sel] = f[sel][:, ::-1]
    if flat:                                                                   # hard facets, like broken glass
        v, t = v[f].reshape(-1, 3), t[f].reshape(-1, 2); f = np.arange(len(v)).reshape(-1, 3)
    # an imported file comes in turned half round about Y
    m = trimesh.Trimesh(v * [-1, 1, -1], f, process=False); m.visual = trimesh.visual.TextureVisuals(uv=t); m.vertex_normals
    scene.add_geometry(m, node_name=name, geom_name=name)
    info[name] = dict(center=((lo + hi) / 2).round(4).tolist(), size=(hi - lo).round(4).tolist(), tris=len(f))
open(os.path.join(OUT, "MyriadFx.glb"), "wb").write(trimesh.exchange.gltf.export_glb(scene, include_normals=True))
json.dump(info, open(os.path.join(OUT, "MyriadFx.json"), "w"), indent=1)
for k, i in info.items(): print(f"{k:12s} {i['tris']:6d} {i['center']} {i['size']}")
