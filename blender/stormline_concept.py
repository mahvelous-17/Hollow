# Concept render of Stormline, Hollow's lightning kagune: it is worn on the arms and legs.
# Forked blades past the fists, sickles at the elbows and crescents at the heels, in burnt copper
# bone, porcelain and sea-green glass.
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


def bone(a, b, w, d, m):
    """One boxy body segment of the figure from joint a to joint b."""
    bpy.ops.mesh.primitive_cube_add(size=1, location=(a + b) / 2); o = bpy.context.object
    o.scale = (w, d, (b - a).length + w * 0.25); o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = (b - a).to_track_quat("Z", "Y"); o.data.materials.append(m)
    v = o.modifiers.new("b", "BEVEL"); v.width, v.segments = 0.09, 4


def blade(pts, w, edge, n=40, spine=0.36):
    """A curved sword: copper back, wide thin glass edge on the `edge` side. Returns its path."""
    path = bezier(pts, n)
    side = (pts[3] - pts[0]).cross(edge).normalized()
    prof = [(0.45 + 0.55 * min(i / n / 0.25, 1)) * max(1 - (i / n) ** 2.4, 0.01) for i in range(n + 1)]
    tube(path, [w * spine * q for q in prof], COPPER, 20, 0.12, 0.6, side)
    tube([p + edge * w * 0.42 * q for p, q in zip(path[2:], prof[2:])], [w * 0.62 * q for q in prof[2:]], GLASS, 24, 0, 0.13, side)
    return path


def shell(a, b, out, r0, r1, m=COPPER):
    """A ribbed sheath of muscle that has grown over a limb segment."""
    n = 24
    tube([a.lerp(b, i / n) + out * 0.10 for i in range(n + 1)],
         [(r0 + (r1 - r0) * i / n) * (0.86 + 0.16 * math.sin(math.pi * i / n)) for i in range(n + 1)], m, 36, 0.09, 1.0, out)


def plates(a, b, out, back, count, ln, w):
    """Overlapping porcelain blades down a segment, pointing `back`."""
    w *= 0.85
    side = out.cross(b - a).normalized()
    for q in range(count):
        p = a.lerp(b, 0.08 + 0.84 * q / max(count - 1, 1)); k = 0.72 + 0.28 * math.sin(math.pi * (q + 0.6) / count)
        vane(p + out * 0.50, out, back, ln * k, w * k, PORC, 0.2)
        for e in (1, -1):
            vane(p + out * 0.30 + side * e * 0.42, out * 0.55 + side * e * 0.75, back, ln * 0.80 * k, w * 1.1 * k, PORC, 0.18)


def arm(sh, el, ha, out):
    f = (ha - el).normalized(); out = (out - f * out.dot(f)).normalized()
    u = (el - sh).normalized(); o2 = (out - u * out.dot(u)).normalized()
    shell(sh.lerp(el, 0.45), el + u * 0.1, o2, 0.60, 0.66); plates(sh.lerp(el, 0.3), el, o2, -u, 3, 0.95, 0.20)
    shell(el - f * 0.15, ha - f * 0.1, out, 0.62, 0.46); plates(el, ha, out, -f, 5, 1.15, 0.22)
    # the fork: two straight blades past the fist, one long and one short, with a gap for the current
    r = ha + out * 0.42 - f * 0.7
    A = blade([r, r + out * 0.35 + f * 0.9, r + out * 0.38 + f * 2.2, r + out * 0.12 + f * 4.3], 0.52, out)
    r2 = ha - out * 0.05 - f * 0.45
    B = blade([r2, r2 - out * 0.42 + f * 0.8, r2 - out * 0.40 + f * 1.8, r2 - out * 0.10 + f * 3.1], 0.40, -out)
    # and a sickle trailing back past the elbow
    e0 = el + out * 0.45 + f * 0.35
    blade([e0, e0 - f * 0.9 + out * 0.35, e0 - f * 1.9 + out * 0.75, e0 - f * 2.7 + out * 1.7], 0.50, (out + f * 0.3).normalized())
    arc(A[22], B[24], 0.018, 0.35, 12, 1); arc(A[30], B[33], 0.016, 0.35, 12, 0); arc(A[14], B[13], 0.016, 0.3, 10, 0)
    arc(el + out * 0.8, ha + out * 0.8, 0.014, 0.25, 14, 2)


def leg(hip, kn, an, back):
    s = (an - kn).normalized(); back = (back - s * back.dot(s)).normalized()
    t = (kn - hip).normalized(); b2 = (back - t * back.dot(t)).normalized()
    shell(kn - s * 0.1, an, back * 0.2, 0.66, 0.50)
    vane(kn - back * 0.42 + s * 0.35, -back, -s, 1.25, 0.34, PORC, 0.4)  # knee
    for q in range(3):  # shin
        vane(kn - back * 0.44 + s * (0.55 + 0.33 * q), -back * 0.5, -s, 0.85, 0.30, PORC, 0.35)
    plates(kn + s * 0.15, an, back, -s, 4, 1.05, 0.20)
    # the heel: a big crescent that kicks up behind the calf, and a short spur under it
    h = an + back * 0.3 - s * 0.1
    C = blade([h, h + back * 1.1 + s * 0.15, h + back * 2.2 - s * 0.5, h + back * 2.5 - s * 2.4], 0.58, (back + s * 0.35).normalized())
    D = blade([h - s * 0.45, h - s * 0.6 + back * 0.6, h - s * 0.9 + back * 1.2, h - s * 1.9 + back * 1.45], 0.36, (back + s * 0.2).normalized(), 30)
    arc(C[24], D[20], 0.017, 0.35, 12, 1); arc(C[33], D[27], 0.015, 0.35, 12, 0)
    # copper strands climb the thigh toward the root
    for e in (-0.28, 0.05, 0.36):
        w = b2.cross(t).normalized()
        tube(bezier([kn + b2 * 0.35 + w * e, kn.lerp(hip, 0.35) + b2 * 0.62 + w * e * 1.5, kn.lerp(hip, 0.7) + b2 * 0.62 + w * e, hip + b2 * 0.5], 16), [0.11 - 0.003 * i for i in range(17)], COPPER, 12, 0.1)


V = Vector
# a 5-stud figure caught mid-lunge, facing -Y
lo, hi = V((0, 0.25, 2.5)), V((0, -0.45, 4.15))
bone(lo, hi, 1.9, 1.0, COAT); bone(V((0, -0.72, 4.62)), V((0, -0.86, 5.25)), 1.0, 1.0, SKIN)
AR = (V((1.35, -0.42, 4.0)), V((2.2, -0.9, 3.05)), V((2.35, -2.2, 3.35)))
AL = (V((-1.35, -0.38, 4.0)), V((-2.45, 0.15, 3.65)), V((-3.45, 1.0, 3.05)))
LR = (V((0.52, 0.0, 2.45)), V((0.75, -1.45, 1.95)), V((0.70, -1.25, 0.45)))
LL = (V((-0.52, 0.2, 2.45)), V((-0.80, 0.55, 1.25)), V((-1.0, 1.95, 0.55)))
for a in (AR, AL): bone(a[0], a[1], 0.80, 0.80, COAT); bone(a[1], a[2], 0.60, 0.60, COAT)
for a in (LR, LL): bone(a[0], a[1], 0.92, 0.95, COAT); bone(a[1], a[2], 0.66, 0.66, COAT)
bone(V((0.70, -1.05, 0.22)), V((0.70, -1.75, 0.22)), 0.85, 0.42, COAT); bone(V((-1.0, 2.05, 0.45)), V((-1.05, 1.75, 0.12)), 0.85, 0.42, COAT)
arm(*AR, V((0.45, 0, 1))); arm(*AL, V((-0.3, 0.2, 1)))
leg(*LR, V((0.15, 1, 0))); leg(*LL, V((-0.15, 0.5, 1)))
# root: a small coil on the back that feeds all four limbs
up = (hi - lo).normalized(); bk = V((0, 1, 0.42)).normalized()
for q in range(6): vane(lo.lerp(hi, 0.05 + 0.17 * q) + bk * 0.5, bk, up, 0.95 - 0.05 * q, 0.26, PORC, 0.4)
for s in (1, -1):
    c = lo.lerp(hi, 0.5) + bk * 0.5
    for e in (0.0, 0.22):
        tube(bezier([c, c + V((s * 0.5, 0.25, 0.5 + e)), V((s * 1.0, 0.25, 4.2 + e)), V((s * 1.5, -0.1, 4.0 + e))], 18), [0.15 - 0.003 * i for i in range(19)], COPPER, 14, 0.12)
        tube(bezier([c, c + V((s * 0.4, 0.2, -0.5)), V((s * 0.65, 0.75, 2.9 - e)), V((s * 0.55, 0.45, 2.4 - e))], 18), [0.14 - 0.003 * i for i in range(19)], COPPER, 14, 0.12)

bpy.ops.mesh.primitive_plane_add(size=200); g = bpy.context.object
g.data.materials.append(mat("Street", [(0.3, (0.035, 0.037, 0.042)), (0.7, (0.09, 0.09, 0.10))], 1.2, (0.18, 0.6), bump=0.2))

w = bpy.data.worlds.new("w"); w.use_nodes = True; scene.world = w
w.node_tree.nodes["Background"].inputs[0].default_value = (0.012, 0.016, 0.03, 1) if NIGHT else (0.36, 0.43, 0.52, 1)
tgt = Vector((0, -0.9, 3.0)) if VIEW == 'front' else Vector((-0.5, 0, 2.9))


def light(kind, e, c, loc, size=4):
    d = bpy.data.lights.new(kind, kind); d.energy, d.color = e, c
    if kind == "AREA": d.size = size
    o = bpy.data.objects.new(kind, d); o.location = tgt + Vector(loc)
    o.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler(); scene.collection.objects.link(o)


f = -1 if VIEW != "back" else 1
if NIGHT:
    light("AREA", 1900, (0.65, 0.75, 1), (8, 10 * f, 9)); light("AREA", 1100, (1, 0.62, 0.35), (-10, 7 * f, 2))
else:
    light("SUN", 3, (1, 0.95, 0.87), (5, 7 * f, 8)); light("AREA", 700, (0.8, 0.9, 1), (-8, 10 * f, 4), 6)
at, lens, res = {"back": (Vector((7.4, 11.0, 6.4)), 38, (1400, 900)), "front": (Vector((8.8, -9.6, 5.4)), 36, (1400, 900)),
                 "close": (Vector((9.0, -5.2, 5.4)), 46, (1400, 900))}[VIEW]
if VIEW == "close": tgt = Vector((2.0, -2.2, 3.3))
cd = bpy.data.cameras.new("c"); cam = bpy.data.objects.new("c", cd); scene.collection.objects.link(cam); scene.camera = cam
cam.location, cd.lens = at, lens; cam.rotation_euler = (tgt - at).to_track_quat("-Z", "Y").to_euler()
r = scene.render; r.engine = "CYCLES"; scene.cycles.samples = 24; scene.cycles.use_denoising = True
scene.cycles.max_bounces = 6
scene.view_settings.view_transform = "AgX"
r.resolution_x, r.resolution_y = res; r.image_settings.file_format = "JPEG"; r.image_settings.quality = 93
r.filepath = OUT; bpy.ops.render.render(write_still=True)
