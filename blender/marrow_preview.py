# Preview renders for the Marrow kit: imports the exported GLBs with their baked
# maps and poses their bones along a resting tendril with the same formulas as
# Tendrils.luau (poseKit), so it also proves the skinning.
#   python blender/marrow_preview.py <kit dir> <out png prefix> [view,view] [night] [small]
# `fork` in the flags puts the lower arm's tip on instead of the hook.
# Views: all, root, braid, hook, claws, wound
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector, Matrix
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import marrow_kit as kit

args = sys.argv[1:]
SRC, OUTP = args[0], args[1]
VIEWS = args[2].split(",") if len(args) > 2 else ["all", "root", "braid", "hook", "wound"]
NIGHT, SMALL = "night" in args[3:], "small" in args[3:]
TIP = "MarrowFork" if "fork" in args[3:] else "MarrowHook"
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def material(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    N, L = m.node_tree.nodes, m.node_tree.links
    b = N["Principled BSDF"]

    def tex(kind, srgb=False):
        path = os.path.join(SRC, f"{name}_{kind}.png")
        if not os.path.exists(path):
            return None
        n = N.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(path)
        n.image.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
        return n.outputs["Color"]
    col = tex("color", True)
    if not col:
        b.inputs["Base Color"].default_value = (0.3, 0.05, 0.05, 1)
        return m
    L.new(col, b.inputs["Base Color"])
    L.new(tex("rough"), b.inputs["Roughness"])
    metal, glow = tex("metal"), tex("glow")
    if metal:
        L.new(metal, b.inputs["Metallic"])
    nm = N.new("ShaderNodeNormalMap")
    L.new(tex("normal"), nm.inputs["Color"])
    L.new(nm.outputs["Normal"], b.inputs["Normal"])
    if glow and name not in ("MarrowHook", "MarrowFork"):
        b.inputs["Emission Color"].default_value = (1, 0.05, 0.03, 1)
        mu = N.new("ShaderNodeMath"); mu.operation = "MULTIPLY"
        mu.inputs[1].default_value = 0.5 if NIGHT else 0.05
        L.new(glow, mu.inputs[0])
        L.new(mu.outputs[0], b.inputs["Emission Strength"])
    return m


# ---- the spine: same bezier and frames as updateArm at rest
S = 200
anchor, tip = np.array((0.42, 0.0, 0.0)), np.array((2.8, 0.1, 5.3))   # x right, y back, z up
p1 = anchor + np.array((1.1, 2.0, 1.6))
to = tip - anchor
p2 = anchor + to * 0.62 + np.array((0, 0, 1.2 + np.linalg.norm(to) * 0.08))
u = np.linspace(0, 1, S)[:, None]
SP = (1 - u) ** 3 * anchor + 3 * (1 - u) ** 2 * u * p1 + 3 * (1 - u) * u ** 2 * p2 + u ** 3 * tip
ST = np.gradient(SP, axis=0); ST /= np.linalg.norm(ST, axis=1)[:, None]
SN = np.zeros_like(SP); n = np.array((1.0, 0, 0))
for i in range(S):
    n = n - ST[i] * n.dot(ST[i]); n /= np.linalg.norm(n); SN[i] = n


def frame(t):
    f = min(max(t, 0), 1) * (S - 1); i = min(int(f), S - 2); a = f - i
    p, tan, n = (X[i] * (1 - a) + X[i + 1] * a for X in (SP, ST, SN))
    tan = tan / np.linalg.norm(tan)
    n = n - tan * n.dot(tan); n /= np.linalg.norm(n)
    return p, tan, n, np.cross(tan, n)


def mat(c, x, z):
    """bone frame: kit +X -> x, kit +Z -> z"""
    z = z / np.linalg.norm(z); x = x - z * x.dot(z); x /= np.linalg.norm(x)
    y = np.cross(z, x)
    return np.stack([x, y, z], 1), c


ROOT_END, B0, B1, TURNS = 0.32, 0.2, 0.86, 1.7
NECK0, NECK1, CURL, ROLL = 0.74, 0.97, 2.35, 0.35


def pose_root():
    out = []
    for i in range(kit.ROOT_STATIONS):
        p, t, n, b = frame(ROOT_END * i / (kit.ROOT_STATIONS - 1)); out.append(mat(p, n, t))
    return out


def pose_strand(k):
    pts = []
    for i in range(kit.STRAND_STATIONS):
        q = i / (kit.STRAND_STATIONS - 1)
        p, t, n, b = frame(B0 + q * (B1 - B0))
        off = 0.30 * math.sin(math.pi * min(max(q, 1e-6), 1 - 1e-6)) ** 0.65
        ang = (k / 3) * math.tau + q * TURNS * math.tau
        d = n * math.cos(ang) + b * math.sin(ang)
        pts.append((p + d * off, d))
    out = []
    for i, (c, d) in enumerate(pts):
        a, e = pts[max(i - 1, 0)][0], pts[min(i + 1, len(pts) - 1)][0]
        out.append(mat(c, d, e - a))
    return out


def pose_hook():
    out = []
    for i in range(kit.NECK_STATIONS - 1):
        k = i / (kit.NECK_STATIONS - 1)
        p, t, n, b = frame(NECK0 + (NECK1 - NECK0) * k); out.append(mat(p, n * math.cos(ROLL * k) + b * math.sin(ROLL * k), t))
    p, t, n, b = frame(1.0)
    hn = n * math.cos(ROLL) + b * math.sin(ROLL)
    c = p - t * 0.25
    out.append(mat(c, hn, t))
    prev = 0.0
    for q in kit.HOOK_AT:
        m = CURL * ((prev + q) / 2) ** 1.25
        c = c + (t * math.cos(m) + hn * math.sin(m)) * 3.3 * (q - prev)
        phi = CURL * q ** 1.25
        out.append(mat(c, -t * math.sin(phi) + hn * math.cos(phi), t * math.cos(phi) + hn * math.sin(phi)))
        prev = q
    return out


def place(name, pose):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, name + ".glb"))
    ob = [o for o in bpy.context.selected_objects if o.type == "MESH" and o.name.startswith("Marrow")][0]
    me = ob.data
    n = len(me.vertices)
    co = np.empty(n * 3, np.float32); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3).astype(float)
    st = kit.stations(name)
    new, tot = np.zeros((n, 3)), np.zeros(n)
    names = {g.index: g.name for g in ob.vertex_groups}
    W = np.zeros((n, len(st)))
    for v in me.vertices:
        for g in v.groups:
            W[v.index, int(names[g.group][1:3]) - 1] += g.weight
    assert np.allclose(W.sum(1), 1, atol=0.02), name
    for i, (R, c) in enumerate(pose):
        new += W[:, i:i + 1] * ((co - np.array((0, 0, st[i]))) @ R.T + c)
    me2 = me.copy()
    me2.vertices.foreach_set("co", new.astype(np.float32).ravel())
    # glTF splits vertices along the UV seams; weld them so shading is smooth again
    bm = bmesh.new(); bm.from_mesh(me2)
    for e in bm.edges:
        e.smooth = True
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bm.to_mesh(me2); bm.free()
    if "custom_normal" in me2.attributes:
        me2.attributes.remove(me2.attributes["custom_normal"])
    me2.update()
    if name in ("MarrowHook", "MarrowFork"):
        me2.set_sharp_from_angle(angle=math.radians(62))
    me2.materials.clear(); me2.materials.append(MATS.setdefault(name, None) or material(name))
    MATS[name] = me2.materials[0]
    o2 = bpy.data.objects.new(name, me2); scene.collection.objects.link(o2)
    for o in list(bpy.context.selected_objects):
        bpy.data.objects.remove(o)
    return o2


MATS = {}
place("MarrowRoot", pose_root())
for k in range(3):
    place("MarrowStrand", pose_strand(k))
place(TIP, pose_hook())
if os.path.exists(os.path.join(SRC, "MarrowWound.glb")):
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, "MarrowWound.glb"))
    w = bpy.context.selected_objects[0]
    w.data.transform(w.matrix_world)
    w.data.materials.clear(); w.data.materials.append(material("MarrowWound"))
    # kit +Z out of the back (+y here), +Y up, +X follows
    w.matrix_world = Matrix(((-1, 0, 0, 0.42), (0, 0, 1, 0.28), (0, 1, 0, 0), (0, 0, 0, 1)))
bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.22, -0.15)); body = bpy.context.object
body.scale = (2, 1, 1.7)
g = bpy.data.materials.new("cloth"); g.use_nodes = True
g.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.05, 0.05, 0.06, 1)
body.data.materials.append(g)

world = bpy.data.worlds.new("w"); world.use_nodes = True
WN, WL = world.node_tree.nodes, world.node_tree.links
bg = WN["Background"]
if NIGHT:
    bg.inputs[0].default_value = (0.012, 0.014, 0.035, 1)
else:
    bg.inputs[0].default_value = (0.32, 0.37, 0.45, 1); bg.inputs[1].default_value = 0.7
scene.world = world


def light(kind, energy, color, rot=None, loc=None, size=1):
    d = bpy.data.lights.new(kind, kind); d.energy, d.color = energy, color
    if kind == "AREA":
        d.size = size
    o = bpy.data.objects.new(kind, d)
    if loc:
        o.location = loc; rot = (Vector((2, 0, 4)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    o.rotation_euler = rot; scene.collection.objects.link(o)


if NIGHT:
    light("AREA", 260, (0.6, 0.7, 1), loc=(7, 7, 9), size=2)
    light("AREA", 120, (1, 0.3, 0.5), loc=(-5, 6, 3), size=2)
else:
    light("SUN", 3.2, (1, 0.95, 0.88), rot=(math.radians(-50), math.radians(12), math.radians(15)))
    light("AREA", 160, (0.8, 0.9, 1), loc=(-4, 8, 7), size=3)
cd = bpy.data.cameras.new("cam"); cam = bpy.data.objects.new("cam", cd)
scene.collection.objects.link(cam); scene.camera = cam
scene.render.engine = "CYCLES"
scene.cycles.samples = 16
scene.cycles.use_denoising = True
scene.view_settings.view_transform = "AgX" if NIGHT else "Standard"
P = lambda t: Vector(frame(t)[0])
views = {
    "all": (Vector((4.5, 15, 5)), Vector((2.0, 0.5, 3.4)), 40, (900, 1000)),
    "root": (P(0.15) + Vector((1.2, 4.6, 1.6)), P(0.2), 55, (1000, 800)),
    "braid": (P(0.55) + Vector((2.2, 4.6, 1.0)), P(0.55), 45, (1000, 800)),
    "hook": (P(1) + Vector((2.0, 6.6, 1.2)), P(1) + Vector((0.7, 0, 0.3)), 45, (1000, 800)),
    "claws": (P(1) + Vector((-1.5, 3.0, 6.0)), P(1) + Vector((1.0, 0, 0.0)), 45, (1000, 800)),
    "wound": (Vector((0.9, 3.8, 1.6)), Vector((0.42, 0.3, -0.1)), 50, (1000, 800)),
}
for v in VIEWS:
    at, tgt, lens, res = views[v]
    cam.location = at; cam.rotation_euler = (tgt - at).to_track_quat("-Z", "Y").to_euler(); cd.lens = lens
    k = 0.6 if SMALL else 1
    scene.render.resolution_x, scene.render.resolution_y = int(res[0] * k), int(res[1] * k)
    scene.render.filepath = f"{OUTP}_{v}.png"
    bpy.ops.render.render(write_still=True)
