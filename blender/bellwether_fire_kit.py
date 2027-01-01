# Solid flames for Bellwether's fire: closed shapes with ridges, a dark rim and one shared painted skin.
# Original art for Hollow.
#
#   python blender/bellwether_fire_kit.py <out dir>        (bpy, numpy, pillow, scipy)
#
#   Flame1..3    a clump of three tongues. Root at the origin, 1 tall along +Y, blown toward +X
#   Blade        the solid crescent a fist leaves: 130 degrees of a circle of radius 1 in the XZ plane,
#                its head at -Z and its tail toward +X. The same either way up, so turned over it runs the other way
#   HornL, HornR a ram's horn of fire, 1 tall, that coils toward +Z as well as round
#   Fire_1..4    the skin, from fresh to burnt out, and Glow_1..4, how much of it lights itself
#
# The rim is the shape again, slightly larger and inside out: only its far side is drawn, which leaves
# an ink line round whatever is in front.
# FireKit.json holds each mesh's centre and size in Roblox axes, as its MeshPart has them.
import json, math, os, sys
import bpy, numpy as np
from mathutils import Vector
from PIL import Image
from scipy.ndimage import gaussian_filter

OUT = sys.argv[-1]; os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
info = {}
FLAME_U, HORN_U, RIM_U = (.005, .455), (.475, .935), .975  # where each lies across the skin


class Shape:
    def __init__(s): s.V, s.F, s.UV, s.sharp = [], [], [], set()

    def loft(s, rings, uvs, flip=False, ridges=()):
        """rings: list of closed loops of points; uvs: same, with one more at the end of each loop."""
        o, n = len(s.V), len(rings[0])
        for r in rings: s.V += [tuple(p) for p in r]
        for j in range(len(rings) - 1):
            for i in range(n):
                k = (i + 1) % n
                f = [o + j * n + i, o + j * n + k, o + (j + 1) * n + k, o + (j + 1) * n + i]
                t = [uvs[j][i], uvs[j][i + 1], uvs[j + 1][i + 1], uvs[j + 1][i]]
                if flip: f, t = f[::-1], t[::-1]
                s.F.append(f); s.UV.append(t)
                if i in ridges: s.sharp.add((min(o + j * n + i, o + (j + 1) * n + i), max(o + j * n + i, o + (j + 1) * n + i)))

    def solid(s, rings, uvs, ridges, rim):
        """The shape and its ink rim. rim: how far the rim stands off, for each ring."""
        s.loft(rings, uvs, ridges=ridges)
        mids = [sum((Vector(p) for p in r), Vector()) / len(r) for r in rings]
        out = [[Vector(p) + (Vector(p) - m).normalized() * w if (Vector(p) - m).length > 1e-6 else Vector(p) for p in r] for r, m, w in zip(rings, mids, rim)]
        m = len(rings) - 1
        s.loft(out, [[(RIM_U, j / m)] * (len(rings[0]) + 1) for j in range(m + 1)], flip=True)

    def make(s, name, mirror=False):
        V = [(-x, y, z) for x, y, z in s.V] if mirror else s.V
        F = [f[::-1] for f in s.F] if mirror else s.F
        UV = [t[::-1] for t in s.UV] if mirror else s.UV
        me = bpy.data.meshes.new(name); me.from_pydata([(x, -z, y) for x, y, z in V], [], F); me.update()
        lay = me.uv_layers.new(name="UVMap")
        for p, t in zip(me.polygons, UV):
            p.use_smooth = True
            for l, c in zip(p.loop_indices, t): lay.data[l].uv = (c[0], 1 - c[1])
        for e in me.edges:
            if tuple(sorted(e.vertices)) in s.sharp: e.use_edge_sharp = True
        ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
        lo, hi = [min(v[k] for v in V) for k in range(3)], [max(v[k] for v in V) for k in range(3)]
        info[name] = {"center": [round((a + b) / 2, 4) for a, b in zip(lo, hi)], "size": [round(b - a, 4) for a, b in zip(lo, hi)], "tris": len(F) * 2}


def tongue(s, root, tall, fat, lean, yaw, twist, hook, steps=12):
    """One tongue: a soft four-sided spike with hollow faces that twists as it rises."""
    rings, uvs, rim = [], [], []
    for j in range(steps + 1):
        t = j / steps
        w = fat * (.72 + .6 * math.sin(min(t / .34, 1) * math.pi / 2) ** 2) * max(0, 1 - t ** 1.6) ** 1.15  # a belly, then a long point
        x = lean * t ** 1.7 - hook * math.sin(t * math.pi * 1.25) * (1 - .35 * t)
        c = Vector(root) + Vector((x * math.cos(yaw), tall * t, x * math.sin(yaw)))
        ring = []
        for i in range(8):
            a = math.pi - i * math.pi / 4; r = 1 if i % 2 == 0 else .62  # ridge, hollow, ridge
            px, pz = w * r * math.cos(a), w * .62 * r * math.sin(a); b = twist * t + yaw
            ring.append(c + Vector((px * math.cos(b) - pz * math.sin(b), 0, px * math.sin(b) + pz * math.cos(b))))
        rings.append(ring)
        uvs.append([(FLAME_U[0] + (FLAME_U[1] - FLAME_U[0]) * i / 8, .01 + .97 * t) for i in range(9)])
        rim.append(.016 * min(1, max(0, (t - .12) / .2)) * (1 - t * .5))
    s.solid(rings, uvs, (0, 2, 4, 6), rim)


for k, parts in enumerate([
    [((0, 0, 0), 1, .19, .62, 0, .8, .13), ((-.17, 0, .08), .56, .13, .36, .25, -.6, .09), ((.17, 0, -.07), .64, .13, .42, -.2, .6, .08)],
    [((.02, 0, 0), 1, .2, .78, .1, -.9, .16), ((-.16, 0, -.07), .7, .13, .5, -.25, .8, .12)],
    [((0, 0, .03), .96, .21, .5, -.1, 1.0, .1), ((-.18, 0, -.05), .72, .12, .4, .2, .7, .1), ((.17, 0, .06), .5, .13, .4, .1, -.7, .06)]]):
    s = Shape()
    for p in parts: tongue(s, *p)
    s.make(f"Flame{k + 1}")

# the crescent: thickest just behind its head, a knife's edge outward
s = Shape(); rings, uvs, rim = [], [], []
N = 26
for j in range(N + 1):
    a = j / N; th = math.radians(130 * a)
    full = min(1, a / .16) ** .6 * (1 - a) ** .75
    out, in_, up = .035 * full, .15 * full, .062 * full
    ring = []
    for dr, dy in ((out, 0), (-.02 * full, up), (-in_, up * .25), (-in_, -up * .25), (-.02 * full, -up)):
        r = 1 + dr; ring.append((r * math.sin(th), dy, -r * math.cos(th)))
    rings.append(ring)
    u = FLAME_U[0] + (FLAME_U[1] - FLAME_U[0]) * a; hot = .28 * a
    uvs.append([(u, .01 + hot * .6), (u, .1 + hot), (u, .36 + hot), (u, .40 + hot), (u, .16 + hot), (u, .01 + hot * .6)])
    rim.append(.008 * full)
s.solid(rings, uvs, (0, 1, 2, 3, 4), rim)
s.make("Blade")

# the horn: a log spiral that also climbs toward +Z, ringed like a ram's, with flames off its back
s = Shape(); rings, uvs, rim, spine = [], [], [], []
N, TURN = 60, 1.3
for j in range(N + 1):
    t = j / N; th = -math.pi * .5 - .25 + TURN * 2 * math.pi * t; r = .42 * math.exp(-1.5 * t)
    c = Vector((r * math.cos(th), r * math.sin(th), .34 * t ** 1.2)); spine.append((c, th, r))
for j in range(N + 1):
    t = j / N; c, th, r = spine[j]
    go = (spine[min(j + 1, N)][0] - spine[max(j - 1, 0)][0]).normalized()
    out = Vector((math.cos(th), math.sin(th), 0)); out = (out - go * out.dot(go)).normalized(); side = go.cross(out)
    knob = (t * 17) % 1
    w = .088 * (min(1, t / .1) ** .7) * (1 - t) ** .5 * (.86 + .26 * knob ** 1.6)
    ring = [c + out * (w * math.cos(a) * (1.1 if i == 0 else 1)) + side * (w * .95 * math.sin(a)) for i, a in ((i, i * math.pi / 4) for i in range(8))]
    rings.append(ring)
    uvs.append([(HORN_U[0] + (HORN_U[1] - HORN_U[0]) * i / 8, .01 + .97 * t) for i in range(9)])
    rim.append(.014 * (1 - t * .6))
s.solid(rings, uvs, (0,), rim)
base = len(s.V)
for k in range(6):  # flames blown back off it, on the outer bend
    t = .1 + .085 * k; c, th, r = spine[round(t * N)]
    go = (spine[round(t * N) + 1][0] - c).normalized(); out = Vector((math.cos(th), math.sin(th), 0))
    f = Shape(); tongue(f, (0, 0, 0), .26 * (1 - .8 * t) * (1.2 if k % 2 else .75), .07 * (1 - .5 * t), -.24 * (1 - .8 * t) * (1.2 if k % 2 else .75), (k % 3 - 1) * .5, .8, .02, 7)
    o = len(s.V); side = go.cross(out)
    s.V += [tuple(c + out * (.04 + p[1]) + go * p[0] + side * p[2]) for p in f.V]
    s.F += [[i + o for i in q] for q in f.F]; s.UV += f.UV; s.sharp |= {(a + o, b + o) for a, b in f.sharp}
s.make("HornR"); s.make("HornL", mirror=True)

bpy.ops.export_scene.gltf(filepath=f"{OUT}/FireKit.glb", export_format="GLB", export_materials="NONE", export_yup=True)
json.dump(info, open(f"{OUT}/FireKit.json", "w"), indent=1); print(json.dumps(info, indent=1))

# ------------------------------------------------------------------ the skin
RAMP = np.array([  # share of the way out, colour
    (0.00, 255, 250, 226), (0.07, 255, 236, 160), (0.15, 255, 190, 60), (0.30, 255, 122, 16),
    (0.50, 226, 58, 8), (0.68, 140, 18, 8), (0.84, 46, 8, 10), (1.00, 14, 6, 10)], float)
W, H = 1024, 512
rng = np.random.default_rng(7)
u, v = np.meshgrid((np.arange(W) + .5) / W, (np.arange(H) + .5) / H)


def streaks(sx, sy, seed):
    n = gaussian_filter(np.random.default_rng(seed).random((H, W)), (sy, sx), mode="wrap"); return (n - n.mean()) / n.std()


fine, wide, blot = streaks(3, 38, 1), streaks(11, 60, 2), streaks(7, 12, 3)
fu = np.clip((u - FLAME_U[0]) / (FLAME_U[1] - FLAME_U[0]), 0, 1); hu = np.clip((u - HORN_U[0]) / (HORN_U[1] - HORN_U[0]), 0, 1)
facet = np.array([-.13, .04, .25, .11, -.10, .06, .27, .09])  # each face its own tone: lit from one side, like a carved thing
ridge = lambda q: np.exp(-(((q * 4 + .5) % 1 - .5) / .09) ** 2)  # light caught along the ridges
flame = v * 1.02 + facet[np.minimum((fu * 8).astype(int), 7)] * np.clip(v * 3, 0, 1) - .13 * ridge(fu) * np.clip(v * 4, 0, 1)
ring = (v * 17) % 1
horn = .19 + .44 * (1 - np.cos(hu * 2 * np.pi)) / 2 * 1.25 + .17 * (1 - ring) ** 2 - .10 * np.exp(-((ring - .9) / .1) ** 2) + .12 * v + .10 * np.sin(hu * 2 * np.pi)
tone0 = np.where(u < .465, flame, horn) + .035 * fine + .05 * wide
step = np.array([0, .045, .11, .21, .33, .47, .62, .78, .92, 1.0])  # flat bands of paint
for s in range(4):
    cool = (.03, .14, .30, .50)[s]
    k = np.clip(tone0 + cool, 0, .9999) * 9
    flat = np.interp(np.floor(k) / 9 + np.clip((k % 1 - .55) / .45, 0, 1) / 9, np.arange(10) / 9, step)
    rim = u > .945
    flat = np.where(rim, np.clip(.62 + .5 * v + cool, 0, 1), flat)
    rgb = np.stack([np.interp(flat, RAMP[:, 0], RAMP[:, c]) for c in (1, 2, 3)], -1)
    a = np.ones((H, W))
    if s >= 2:  # eaten away in tatters
        a = np.clip((blot * .5 + .35 * fine + (1.15, .25)[s - 2] - .5 * v) * 4 + .5, 0, 1)
        a = np.where(rim, np.clip((.75, .3)[s - 2] - v + .5, 0, 1).round() * (s == 2), a)
    Image.fromarray(np.dstack([rgb, a * 255]).clip(0, 255).astype(np.uint8) if s >= 2 else rgb.clip(0, 255).astype(np.uint8)).save(f"{OUT}/Fire_{s + 1}.png")
    glow = np.interp(flat, [0, .3, .5, .7, .9], [255, 235, 200, 110, 0])
    Image.fromarray(glow.astype(np.uint8)).save(f"{OUT}/Glow_{s + 1}.png")
