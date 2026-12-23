# Marrow kit: the normal kagune's parts, sculpted, textured and skinned.
#   python blender/marrow_kit.py <outdir> [--only=MarrowHook,...] [--nobake] [--draft]
# (needs bpy, numpy, scipy, Pillow). 1 unit = 1 stud.
#
#   MarrowRoot    the muscle that leaves the back: three heads twisting together,
#                 ending in a torn sheath the cords come out of
#   MarrowStrand  one of the three braided cords (the same mesh three times)
#   MarrowHook    neck and hook in one mesh, so the horn grows out of the flesh
#   MarrowWound   the torn mound on the back (not skinned)
#
# The first three are built straight along +Z (Roblox +Y) with their bones on the
# axis, weights linear between neighbouring bones. That is what lets the game
#   * bend them along any curve and stretch or shorten them without artefacts
#   * thicken them with MeshPart.Size.X/Z, because no bone leaves the axis
# +X is outward (the cord's outer side, the hook's cutting edge). The root has
# two bones per station; pulling them apart along Z widens it there (the pulse).
# Tendrils.luau (poseKit) is the other half of this contract.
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


def grid(rings, sides, fn):
    """fn(s, a) -> x, y, z arrays for ring parameter s and angle a; closed ends."""
    a = np.arange(sides) / sides * TAU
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
    for j in range(sides):
        k = (j + 1) % sides
        faces.append((c0, k, j))
        faces.append((c1, (n - 1) * sides + j, (n - 1) * sides + k))
    return v, faces, S.ravel(), A.ravel()


def make(name, v, faces, attrs, sharp=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata(v.tolist(), [], faces)
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for k, val in attrs.items():
        val = np.asarray(val, np.float32)
        if len(val) == len(v) - 2:         # the two cap centres
            n = attrs["_sides"] if "_sides" in attrs else 1
            val = np.concatenate([val, [val[0], val[-1]]]).astype(np.float32)
        if k[0] != "_":
            me.attributes.new(k, "FLOAT", "POINT").data.foreach_set("value", val)
    if sharp:
        me.set_sharp_from_angle(angle=math.radians(sharp))
    return ob


# ------------------------------------------------------------------ root
def root(rings=30, sides=33):
    n_in = max(3, rings // 9)
    s = np.concatenate([np.linspace(0, 1, rings) ** 0.9, 1 + np.linspace(0, 1, n_in + 1)[1:]])

    def along(S, A):
        out = np.minimum(S, 1)
        z0 = out * 2.28
        t = z0 / ROOT_LEN * 0.32
        th = np.where(t > 0.2, (t - 0.2) * CORD_TURN, (t - 0.2) * CORD_TURN * 0.5)
        hd = heads(A, th)
        # the sheath splits into three tongues that run up along the cords
        z = z0 + (0.36 * hd ** 2.2 + 0.03 * np.sin(7 * A)) * sstep(0.62, 1.0, out)
        t = z / ROOT_LEN * 0.32
        return z, heads(A, np.where(t > 0.2, (t - 0.2) * CORD_TURN, (t - 0.2) * CORD_TURN * 0.5))

    def fn(S, A):
        out = np.minimum(S, 1)
        turn = np.clip(S - 1, 0, 1)                      # folding back inside the sheath
        z, hd = along(S, A)
        R = 0.385 + 0.185 * np.sin(math.pi * out ** 0.72) ** 1.15
        lob = 0.06 + 0.24 * sstep(0.10, 0.75, out)
        r = R * (1 - lob * (1 - hd ** 0.8))
        r = r + 0.045 * sstep(0.80, 1.0, out) * hd          # the tongues lie on the cords
        r = r * (1 - 0.35 * np.sin(turn * math.pi / 2))
        flat = 1.18 - 0.18 * out
        return r / flat * np.cos(A), r * flat * np.sin(A), z - 0.45 * turn
    v, f, S, A = grid(s, sides, fn)
    return make("MarrowRoot", v, f, {"pa": A, "ps": np.minimum(S, 1), "lobe": along(S, A)[1], "inner": (S > 1.01) * 1.0})


# ------------------------------------------------------------------ strand
def strand(rings=45, sides=14):
    s = np.linspace(0, 1, rings)

    def fn(S, A):
        r = 0.212 - 0.070 * S
        belly = 0.0
        for c, w, h in ((0.17, 0.13, 0.24), (0.53, 0.12, 0.20), (0.82, 0.07, 0.12)):
            belly = belly + h * np.exp(-(np.abs(S - c + 0.02 * np.cos(A)) / w) ** 2.4)
        r = r * (0.90 + belly) * (1 + 0.05 * np.cos(2 * A + 9 * S) + 0.03 * np.cos(3 * A - 14 * S))
        return r * np.cos(A), r * np.sin(A), S * STRAND_LEN
    v, f, S, A = grid(s, sides, fn)
    return make("MarrowStrand", v, f, {"pa": A, "ps": S})


# ------------------------------------------------------------------ hook
BARBS = ((0.105, 0.30, 0.085), (0.225, 0.24, 0.07), (0.335, 0.17, 0.055))   # where, height, length


def hook(neck=15, blade=32, sides=26):
    n_in = max(3, neck // 6)
    zb = 1 - (1 - np.linspace(0, 1, blade + 1)) ** 1.25
    # rows exactly on the barbs, so their points stay sharp
    rows = [c + o * ln for c, _, ln in BARBS for o in (-0.45, 0.0, 0.5, 1.0)]
    zb = np.array(sorted([x for x in zb if all(abs(x - r) > 0.35 / blade for r in rows)] + rows))
    # S: -1..0 the fold inside the sheath, 0..1 the neck, 1..2 the hook
    s = np.concatenate([np.linspace(-1, 0, n_in, endpoint=False), np.linspace(0, 1, neck, endpoint=False), 1 + zb])

    def height(S, A):
        n = np.clip(S, 0, 1)
        z0 = 0.42 + n * (NECK_LEN - 0.42) + HOOK_LEN * np.clip(S - 1, 0, 1)
        th = (0.74 + z0 / NECK_LEN * 0.23 - 0.2) * CORD_TURN
        hd = heads(A, th)
        # three tongues reach back down the cords
        return z0 - (0.40 * hd ** 2.2 + 0.02 * np.sin(7 * A)) * (1 - sstep(0.0, 0.42, n)), hd

    def fn(S, A):
        n = np.clip(S, 0, 1)
        turn = np.clip(-S, 0, 1)
        Z, hd = height(S, A)
        b = (Z - NECK_LEN) / HOOK_LEN
        u = np.clip(b, 0, 1)
        k = sstep(-0.12, 0.14, b)                         # flesh tube -> blade section
        r = 0.285 + 0.075 * sstep(0.35, 1.0, n)
        r = r * (1 - 0.22 * (1 - sstep(0.1, 0.75, n)) * (1 - hd ** 0.8)) + 0.055 * (1 - sstep(0, 0.30, n)) * hd
        r = r * (1 - 0.35 * np.sin(turn * math.pi / 2))
        # blade: half width (in the curl plane) and half thickness
        w = 0.36 + 0.10 * sstep(-0.02, 0.17, b)
        w = w * np.clip(1 - np.clip((u - 0.13) / 0.87, 0, 1) ** 1.35, 0, 1) ** 0.92 + 0.004
        th = np.minimum(0.33 - 0.12 * sstep(0, 0.3, b), 0.52 * w + 0.002)
        ca, sa = np.cos(A), np.sin(A)
        # sharp inner edge (+X), blunt back (-X)
        prof = np.abs(sa) ** np.where(ca > 0, 1 + 0.75 * k, 1 + 0.15 * k)
        x = ca * (r * (1 - k) + w * k)
        y = np.sign(sa) * prof * (r * (1 - k) + th * k)
        # three barbs on the back, leaning toward the neck
        back = np.clip(-ca, 0, 1) ** 7
        for c, hgt, ln in BARBS:
            q = (b - c) / ln
            up = np.where(q < 0, np.clip(1 + q / 0.45, 0, 1), np.clip(1 - q, 0, 1) ** 1.7)
            x = x - back * hgt * up
            Z = Z - back * hgt * 0.75 * up
        return x, y, Z + 0.45 * turn
    v, f, S, A = grid(s, sides, fn)
    Z = height(S, A)[0]
    return make("MarrowHook", v, f, {"pa": A, "ps": (np.clip(S, 0, 1) * NECK_LEN + np.clip(S - 1, 0, 1) * HOOK_LEN) / (NECK_LEN + HOOK_LEN),
                                     "blade": (Z - NECK_LEN) / HOOK_LEN, "inner": (S < -0.01) * 1.0}, sharp=62)


# ------------------------------------------------------------------ wound
def wound(rings=14, sides=96):
    """In the XY plane of the back, +Z out of the body, +Y up. Symmetric enough
    that both sides use it."""
    s = np.linspace(0, 1, rings)

    def edge(A):
        r = 0.54 + 0.07 * np.clip(-np.sin(A), 0, 1) + 0.025 * np.sin(5 * A + 0.7) + 0.015 * np.sin(11 * A)
        # vessels running off under the skin, long ones only downward
        for c, w, ln in ((-1.50, 0.085, 0.42), (-1.12, 0.07, 0.22), (-0.80, 0.08, 0.30), (-1.95, 0.08, 0.27), (-2.32, 0.09, 0.36),
                         (-0.32, 0.09, 0.13), (-2.85, 0.08, 0.11), (0.42, 0.10, 0.10), (1.05, 0.08, 0.06), (1.72, 0.10, 0.12), (2.5, 0.09, 0.08)):
            d = np.arctan2(np.sin(A - c), np.cos(A - c)) / w
            r = r + ln * np.exp(-np.abs(d) ** 1.25)
        return r

    def fn(S, A):
        r = 0.10 + (edge(A) - 0.10) * S ** 1.15
        hump = 0.27 * (1 - sstep(0.30, 0.86, S)) - 0.10 * (1 - sstep(0.0, 0.30, S))
        vessel = 0.055 * (1 - sstep(0.75, 1.0, S)) * sstep(0.35, 0.6, S)
        bend = 0.22 * np.sin(3 * A + 1) * np.clip((r - 0.5) / 0.4, 0, 1) ** 1.5      # the vessels wander
        return r * np.cos(A + bend), r * np.sin(A + bend), hump + vessel - 0.035
    v, f, S, A = grid(s, sides, fn)
    f = [q for q in f if (len(v) - 1) not in q]            # open underneath
    f = [tuple(reversed(q)) for q in f]
    return make("MarrowWound", v[:-1], f, {"pa": np.append(A, 0), "ps": np.append(S, 0)})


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
    caps = {len(co) - 2, len(co) - 1}
    inner = surface.attr(ob, "inner") if ob.name in ("MarrowRoot", "MarrowHook") else np.zeros(len(co))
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
    "MarrowWound": (wound, lambda: wound(rings=180 // Q, sides=640 // Q), 512),
}
surface.LOOKS.update(MarrowRoot=looks.look_root, MarrowStrand=looks.look_strand, MarrowHook=looks.look_hook, MarrowWound=looks.look_wound)
surface.CAGE.update(MarrowRoot=0.08, MarrowStrand=0.04, MarrowHook=0.055, MarrowWound=0.08)
surface.MAPS.update(MarrowRoot=("glow",), MarrowStrand=("glow",), MarrowHook=("glow", "metal"), MarrowWound=("glow",))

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
        for a in ("pa", "ps", "lobe", "inner", "blade"):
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
