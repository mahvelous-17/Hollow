# Concept render of Stormline, Hollow's lightning kagune: four thin swept limbs with porcelain
# vanes, burnt copper bone, a sea-green glass edge and a long tuning-fork lance at each end.
#   python blender/stormline_concept.py <out.jpg> <back|front|close> [night]
import bpy, bmesh, math, random, sys
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
OUT, VIEW, NIGHT = args[0], args[1], "night" in args[2:]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
random.seed(4)


def mat(name, ramp, scale, rough, metal=0.0, crack=None, bump=0.25, stretch=(1, 1, 1), trans=0.0, coat=0.0, glow=0.0):
    """Noise-driven colour, roughness and relief; `crack` adds a cell-edge line colour."""
    m = bpy.data.materials.new(name); m.use_nodes = True
    N, L = m.node_tree.nodes, m.node_tree.links
    b = N["Principled BSDF"]
    co = N.new("ShaderNodeTexCoord"); mp = N.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = stretch
    L.new(co.outputs["Object"], mp.inputs[0])
    n = N.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = 9; n.inputs["Roughness"].default_value = 0.65
    L.new(mp.outputs[0], n.inputs["Vector"])
    r = N.new("ShaderNodeValToRGB"); e = r.color_ramp.elements
    while len(e) < len(ramp): e.new(0.5)
    for i, (p, c) in enumerate(ramp): e[i].position, e[i].color = p, (*c, 1)
    L.new(n.outputs["Fac"], r.inputs[0])
    col, height = r.outputs[0], n.outputs["Fac"]
    if crack:
        v = N.new("ShaderNodeTexVoronoi"); v.feature = "DISTANCE_TO_EDGE"; v.inputs["Scale"].default_value = crack[0]
        L.new(mp.outputs[0], v.inputs["Vector"])
        cr = N.new("ShaderNodeMapRange"); cr.inputs["From Max"].default_value = crack[1]
        L.new(v.outputs["Distance"], cr.inputs["Value"])
        mx = N.new("ShaderNodeMix"); mx.data_type = "RGBA"
        L.new(cr.outputs[0], mx.inputs["Factor"]); mx.inputs["A"].default_value = (*crack[2], 1); L.new(col, mx.inputs["B"])
        col = mx.outputs["Result"]
        mu = N.new("ShaderNodeMath"); mu.operation = "MULTIPLY"; L.new(cr.outputs[0], mu.inputs[0]); L.new(height, mu.inputs[1])
        height = mu.outputs[0]
        if glow:
            iv = N.new("ShaderNodeMath"); iv.operation = "SUBTRACT"; iv.inputs[0].default_value = 1; L.new(cr.outputs[0], iv.inputs[1])
            g = N.new("ShaderNodeMath"); g.operation = "MULTIPLY"; g.inputs[1].default_value = glow; L.new(iv.outputs[0], g.inputs[0])
            b.inputs["Emission Color"].default_value = (0.35, 1, 0.72, 1); L.new(g.outputs[0], b.inputs["Emission Strength"])
    L.new(col, b.inputs["Base Color"])
    rr = N.new("ShaderNodeMapRange"); rr.inputs["To Min"].default_value, rr.inputs["To Max"].default_value = rough
    L.new(n.outputs["Fac"], rr.inputs["Value"]); L.new(rr.outputs[0], b.inputs["Roughness"])
    bp = N.new("ShaderNodeBump"); bp.inputs["Strength"].default_value = bump; bp.inputs["Distance"].default_value = 0.12
    L.new(height, bp.inputs["Height"]); L.new(bp.outputs[0], b.inputs["Normal"])
    b.inputs["Metallic"].default_value = metal
    b.inputs["Transmission Weight"].default_value = trans
    b.inputs["Coat Weight"].default_value = coat
    return m


def plain(name, c, emit=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Roughness"].default_value = 0.8
    b.inputs["Emission Color"].default_value = (*c, 1); b.inputs["Emission Strength"].default_value = emit
    return m


K = 2.2 if NIGHT else 1.0
PORC = mat("Porcelain", [(0.34, (0.13, 0.08, 0.05)), (0.47, (0.50, 0.43, 0.33)), (0.66, (0.80, 0.77, 0.68))], 1.6, (0.12, 0.5), crack=(3.5, 0.035, (0.16, 0.10, 0.06)), bump=0.3, coat=0.7)
COPPER = mat("Copper", [(0.32, (0.05, 0.025, 0.018)), (0.48, (0.20, 0.07, 0.035)), (0.62, (0.50, 0.20, 0.085)), (0.73, (0.09, 0.27, 0.22))], 2.6, (0.25, 0.65), metal=0.85, bump=0.6)
GLASS = mat("Glass", [(0.34, (0.004, 0.035, 0.035)), (0.58, (0.012, 0.15, 0.125)), (0.78, (0.10, 0.42, 0.32))], 2.2, (0.04, 0.3), crack=(3.4, 0.022, (0.4, 0.95, 0.72)), bump=0.5, trans=0.35, coat=0.8, glow=1.5 * K)
ARC = plain("Arc", (0.22, 1.0, 0.62), 9 * K)
SKIN, COAT = plain("Skin", (0.42, 0.33, 0.27)), plain("Coat", (0.045, 0.05, 0.065))


def link(name, verts, faces, m, smooth=True):
    me = bpy.data.meshes.new(name); me.from_pydata(verts, [], faces); me.materials.append(m)
    if smooth: me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    ob = bpy.data.objects.new(name, me); scene.collection.objects.link(ob)
    return ob


def tube(path, radii, m, sides=20, rib=0.0, flat=1.0, wide=Vector((0, 1, 0))):
    """Sweep a section along a path. `flat` squashes it along `wide`."""
    vs, fs = [], []
    for i, p in enumerate(path):
        t = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        a = (wide - t * wide.dot(t)).normalized(); c = t.cross(a)
        for k in range(sides):
            th = 2 * math.pi * k / sides
            r = radii[i] * (1 + rib * math.cos(5 * th))
            vs.append(p + a * math.cos(th) * r * flat + c * math.sin(th) * r)
    for i in range(len(path) - 1):
        for k in range(sides):
            j = (k + 1) % sides
            fs.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
    fs += [tuple(range(sides))[::-1], tuple(range((len(path) - 1) * sides, len(path) * sides))]
    return link("tube", vs, fs, m)


def arc(a, b, r=0.024, amp=0.22, n=16, forks=1):
    pts = [a.lerp(b, i / n) + Vector([random.uniform(-1, 1) * amp * (b - a).length * 0.35 * math.sin(math.pi * i / n) for _ in range(3)]) for i in range(n + 1)]
    tube(pts, [r * (1 - 0.3 * i / n) for i in range(n + 1)], ARC, 6)
    for _ in range(forks):
        q = pts[random.randint(4, 9)]
        arc(q, q + Vector((random.uniform(-1, 1), random.uniform(-0.6, 0.6), random.uniform(-1, 1))) * 0.8, r * 0.55, amp, 6, 0)


def bezier(p, n):
    return [((1 - t) ** 3) * p[0] + 3 * t * (1 - t) ** 2 * p[1] + 3 * t * t * (1 - t) * p[2] + t ** 3 * p[3] for t in (i / n for i in range(n + 1))]


def vane(p, d, back, ln, w, m, thin=0.16):
    """A swept porcelain blade: starts along `d`, bends toward `back`, ends in a point."""
    d, back = d.normalized(), back.normalized()
    pts = [p + d * ln * 0.55 * u * (1.35 - 0.55 * u) + back * ln * (0.25 * u + 0.62 * u * u) for u in (i / 14 for i in range(15))]
    rad = [w * (0.35 + 0.65 * min(u / 0.28, 1)) * max(1 - u ** 1.7, 0.012) for u in (i / 14 for i in range(15))]
    tube(pts, rad, m, 16, 0, thin, d.cross(back).normalized())


def limb(side, pts, w, vanes, fork):
    """A flat, narrow whip of copper with a glass edge, swept vanes and a long two-tined lance."""
    flip = lambda v: Vector((v[0] * side, v[1], v[2]))
    n = 90
    path = bezier([flip(v) for v in pts], n)
    frames = []
    for i, p in enumerate(path):
        t = (path[min(i + 1, n)] - path[max(i - 1, 0)]).normalized()
        out = Vector((side * 0.25, 0.25, 1)); out = (out - t * out.dot(t)).normalized()
        frames.append((p, t, out, t.cross(out)))
    swell = lambda u: 0.50 + 0.62 * math.sin(math.pi * min(u / 0.75, 1) ** 0.8) * (1 - u * 0.45)
    core = [w * 0.42 * swell(i / n) * (1 - 0.35 * i / n) for i in range(n + 1)]
    tube(path, core, COPPER, 28, 0.16, 0.55, frames[45][3])
    # the glass edge runs the whole length underneath, like the edge of a sword
    edge = [f[0] - f[2] * core[i] * 1.0 for i, f in enumerate(frames)][10:84]
    tube(edge, [w * 0.50 * math.sin(math.pi * (i + 1) / 76) ** 0.6 for i in range(74)], GLASS, 22, 0, 0.22, frames[45][3])
    for q in range(vanes):
        u = 0.13 + 0.70 * q / (vanes - 1); i = int(u * n); p, t, o, b = frames[i]
        k = math.sin(math.pi * (0.22 + 0.62 * q / (vanes - 1)))
        vane(p + o * core[i] * 0.35, o, t, w * 2.7 * k, w * 0.36 * k, PORC)
        for e in (1, -1):  # flat scales hug the sides
            vane(p + b * e * core[i] * 0.32, b * e * 0.35 + o * 0.12, t, w * 1.45 * k, w * 0.32 * k, PORC, 0.3)
    P, t, o, b = frames[-1]
    tips = []
    for e, L in ((1, fork), (-1, fork * 0.74)):  # tuning-fork lance: long, straight and thin
        v = P - t * 0.3
        tine = bezier([v, P + o * e * 0.62 * w + t * 0.05 * L, P + o * e * 0.46 * w + t * 0.5 * L, P + o * e * 0.20 * w + t * L], 30)
        tube(tine, [w * 0.24 * (1 - (i / 30) ** 1.8) + 0.008 for i in range(31)], COPPER, 16, 0.1, 0.6, b)
        tube([q - o * e * w * 0.12 for q in tine[6:27]], [w * 0.24 * math.sin(math.pi * (i + 0.6) / 21.5) ** 0.6 for i in range(21)], GLASS, 14, 0, 0.4, b)
        tips.append(tine)
    vane(P - t * 0.35, o, t, w * 1.5, w * 0.3, PORC); vane(P - t * 0.35, -o, t, w * 1.2, w * 0.26, PORC)
    arc(tips[0][20], tips[1][22], 0.018, 0.3, 12, 0); arc(tips[0][12], tips[1][14], 0.016, 0.3, 10, 1)
    j = 22  # a current crawling along the back of the limb
    while j < 78:
        k = j + random.randint(12, 20); k = min(k, 84)
        arc(frames[j][0] + frames[j][2] * w * 0.75, frames[k][0] + frames[k][2] * w * 0.7, 0.014, 0.22, 14, 1); j = k + random.randint(3, 9)
    return tips[0][30]


def block(size, loc, m, rot=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc); o = bpy.context.object
    o.scale = size; o.rotation_euler = (0, rot, 0); o.data.materials.append(m)
    b = o.modifiers.new("b", "BEVEL"); b.width, b.segments = 0.09, 4


# a 5-stud figure for scale; it faces -Y, the kagune grows from its lower back (+Y)
block((2, 1, 2), (0, 0, 3), COAT); block((1.05, 1.05, 1.05), (0, 0, 4.6), SKIN)
for s in (1, -1):
    block((0.95, 0.95, 2), (s * 0.52, 0, 1), COAT); block((0.9, 0.9, 2), (s * 1.62, 0, 2.95), COAT, -s * 0.14)

for s in (1, -1):
    limb(s, [(0.25, 0.55, 3.2), (1.7, 2.0, 2.9), (1.9, 3.6, 6.6), (5.4, 5.6, 8.3)], 0.62, 11, 3.2)
    limb(s, [(0.3, 0.55, 2.7), (2.2, 1.6, 1.7), (3.6, 3.4, 1.3), (6.2, 5.8, 3.2)], 0.52, 9, 2.6)
# root: a flat copper knot under overlapping porcelain vanes
tube([Vector((0, y, 2.95)) for y in (0.35, 0.55, 0.8, 0.98, 1.08)], [0.45, 0.62, 0.55, 0.32, 0.05], COPPER, 32, 0.12)
for k in range(5):
    z = 3.75 - 0.36 * k
    vane(Vector((0, 0.5, z)), Vector((0, 1, 0.25)), Vector((0, 0.35, 1)), 1.0 - 0.1 * k, 0.3 - 0.02 * k, PORC, 0.45)

bpy.ops.mesh.primitive_plane_add(size=200); g = bpy.context.object
g.data.materials.append(mat("Street", [(0.3, (0.035, 0.037, 0.042)), (0.7, (0.09, 0.09, 0.10))], 1.2, (0.18, 0.6), bump=0.2))

w = bpy.data.worlds.new("w"); w.use_nodes = True; scene.world = w
w.node_tree.nodes["Background"].inputs[0].default_value = (0.012, 0.016, 0.03, 1) if NIGHT else (0.36, 0.43, 0.52, 1)
tgt = Vector((0, 2.2, 4.9))


def light(kind, e, c, loc, size=4):
    d = bpy.data.lights.new(kind, kind); d.energy, d.color = e, c
    if kind == "AREA": d.size = size
    o = bpy.data.objects.new(kind, d); o.location = tgt + Vector(loc)
    o.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler(); scene.collection.objects.link(o)


f = -1 if VIEW == "front" else 1
if NIGHT:
    light("AREA", 1900, (0.65, 0.75, 1), (8, 10 * f, 9)); light("AREA", 1100, (1, 0.62, 0.35), (-10, 7 * f, 2))
else:
    light("SUN", 3, (1, 0.95, 0.87), (5, 7 * f, 8)); light("AREA", 700, (0.8, 0.9, 1), (-8, 10 * f, 4), 6)
at, lens, res = {"back": (Vector((9, 19, 8.5)), 32, (1400, 900)), "front": (Vector((-3.5, -17, 4.2)), 32, (1400, 900)),
                 "close": (Vector((11.5, 11, 9.5)), 50, (1400, 900))}[VIEW]
if VIEW == "close": tgt = Vector((3.4, 4.0, 6.2))
cd = bpy.data.cameras.new("c"); cam = bpy.data.objects.new("c", cd); scene.collection.objects.link(cam); scene.camera = cam
cam.location, cd.lens = at, lens; cam.rotation_euler = (tgt - at).to_track_quat("-Z", "Y").to_euler()
r = scene.render; r.engine = "CYCLES"; scene.cycles.samples = 24; scene.cycles.use_denoising = True
scene.cycles.max_bounces = 6
scene.view_settings.view_transform = "AgX"
r.resolution_x, r.resolution_y = res; r.image_settings.file_format = "JPEG"; r.image_settings.quality = 93
r.filepath = OUT; bpy.ops.render.render(write_still=True)
