# Preview renders of the Stormline kit with its baked maps.
#   python blender/stormline_preview.py <kit dir> <out prefix> <parts|front|back|arm> [night]
import bpy, math, os, sys
from mathutils import Vector as V, Matrix

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
SRC, OUTP, VIEW = args[:3]
NIGHT = "night" in args[3:]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
KINDS = ("Fang", "Sickle", "Cuff", "Greave", "Cap", "Spine", "Sinew")


def material(name):
    m = bpy.data.materials.new(name); m.use_nodes = True
    N, L = m.node_tree.nodes, m.node_tree.links
    b = N["Principled BSDF"]

    def tex(kind, srgb=False):
        n = N.new("ShaderNodeTexImage"); n.image = bpy.data.images.load(os.path.join(SRC, f"{name}_{kind}.png"))
        n.image.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
        return n.outputs["Color"]
    L.new(tex("color", True), b.inputs["Base Color"]); L.new(tex("rough"), b.inputs["Roughness"]); L.new(tex("metal"), b.inputs["Metallic"])
    nm = N.new("ShaderNodeNormalMap"); L.new(tex("normal"), nm.inputs["Color"]); L.new(nm.outputs["Normal"], b.inputs["Normal"])
    b.inputs["Emission Color"].default_value = (0.30, 1, 0.68, 1)
    mu = N.new("ShaderNodeMath"); mu.operation = "MULTIPLY"; mu.inputs[1].default_value = 4.0 if NIGHT else 1.0
    L.new(tex("glow"), mu.inputs[0]); L.new(mu.outputs[0], b.inputs["Emission Strength"])
    return m


src = {}
for k in KINDS:
    path = os.path.join(SRC, f"Storm{k}.glb")
    if not os.path.exists(path): continue
    bpy.ops.import_scene.gltf(filepath=path)
    ob = bpy.context.selected_objects[0]; ob.data.transform(ob.matrix_world)
    ob.data.materials.clear(); ob.data.materials.append(material("Storm" + k))
    src[k] = ob.data; bpy.data.objects.remove(ob)


def put(kind, at, fwd, out, s):
    """Origin, where its +Y goes, roughly where its +Z goes, scale."""
    if kind not in src: return
    y = V(fwd).normalized(); z = V(out); z = (z - y * z.dot(y)).normalized(); x = y.cross(z)
    s = (s,) * 3 if isinstance(s, (int, float)) else s
    m = Matrix((x * s[0], y * s[1], z * s[2])).transposed().to_4x4(); m.translation = V(at)
    ob = bpy.data.objects.new(kind, src[kind]); ob.matrix_world = m; scene.collection.objects.link(ob)


def flat(name, c):
    m = bpy.data.materials.new(name); m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*c, 1); return m


COAT, SKIN = flat("Coat", (0.035, 0.04, 0.055)), flat("Skin", (0.42, 0.33, 0.27))


def bone(a, b, w, d, m=COAT):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(a + b) / 2); o = bpy.context.object
    o.scale = (w, d, (b - a).length + w * 0.2); o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = (b - a).to_track_quat("Z", "Y"); o.data.materials.append(m)
    q = o.modifiers.new("b", "BEVEL"); q.width, q.segments = 0.08, 4


def cord(p, n=6, w=0.17):
    f = lambda t: ((1 - t) ** 3) * p[0] + 3 * t * (1 - t) ** 2 * p[1] + 3 * t * t * (1 - t) * p[2] + t ** 3 * p[3]
    q = [f(i / n) for i in range(n + 1)]
    for a, b in zip(q, q[1:]):
        put("Sinew", (a + b) / 2, b - a, V((0.3, 0.8, 0.5)), (w, (b - a).length * 1.12, w))


def arm(sh, el, ha, out, side):
    f = (ha - el).normalized(); c = el.lerp(ha, 0.5); out = (out - f * out.dot(f)).normalized()
    put("Cuff", c, f, out, 1)
    put("Fang", c + out * 0.44 + f * 0.42, f + out * 0.05, out, 0.92)
    put("Fang", c - out * 0.44 + f * 0.42, f - out * 0.06, -out, 0.66)
    put("Sickle", c + out * 0.42 - f * 0.30, -f + out * 0.25, out, 0.80)
    u = (el - sh).normalized(); lat = V((side, 0.15, 0.55)); lat = (lat - u * lat.dot(u)).normalized()
    put("Cap", sh.lerp(el, 0.30) + lat * 0.40, u, lat, 1.0)
    bk = lat.cross(u) * side
    for e in (-0.22, 0.22):
        cord([sh.lerp(el, 0.35) + lat * 0.40 + bk * e, sh.lerp(el, 0.6) + lat * 0.52 + bk * e, sh.lerp(el, 0.9) + lat * 0.56 + bk * e, el + f * 0.15 + lat * 0.45 + bk * e])


def leg(hip, kn, an, front, side):
    s = (an - kn).normalized(); c = kn.lerp(an, 0.5); front = (front - s * front.dot(s)).normalized()
    put("Greave", c, s, front, 1)
    put("Sickle", c - front * 0.42 + s * 0.50, -front + s * 0.05, -s, 1.0)
    put("Fang", c - front * 0.42 + s * 0.42, -front - s * 0.55, s, 0.36)
    t = (kn - hip).normalized(); lat = V((side, 0, 0.1)); lat = (lat - t * lat.dot(t)).normalized()
    put("Cap", hip.lerp(kn, 0.42) + lat * 0.44, t, lat, 0.92)
    bk = lat.cross(t) * -side
    for e in (0.25, 0.5):
        cord([hip + lat * 0.2 + bk * 0.45, hip.lerp(kn, 0.3) + bk * 0.58 + lat * (e - 0.4), hip.lerp(kn, 0.7) + bk * 0.58 + lat * (e - 0.4), kn + s * 0.2 + bk * 0.5 + lat * (e - 0.4)])


if VIEW == "parts":
    for (k, x, z, s) in (("Fang", 0, 1.3, 1), ("Sickle", 5.4, 0.6, 1), ("Cuff", 9.2, 1.4, 1.35), ("Greave", 12.4, 1.4, 1.35), ("Cap", 1.4, -2.0, 1.9), ("Spine", 6.0, -2.2, 1.45), ("Sinew", 10.4, -2.0, 1.7)):
        put(k, (x, 0, z), (0.92, 0.25, 0.30) if k in ("Fang", "Sickle") else (0.2, -0.1, 1), (-0.25, -0.75, 0.75) if k not in ("Fang", "Sickle") else (-0.3, -0.35, 1), s)
    tgt, at, lens, res = V((6.6, 0, 0)), V((6.6, -26, 2)), 52, (1500, 760)
else:
    lo, hi = V((0, 0.25, 2.5)), V((0, -0.45, 4.15))
    bone(lo, hi, 1.9, 1.0); bone(V((0, -0.72, 4.62)), V((0, -0.86, 5.25)), 1.0, 1.0, SKIN)
    AR = (V((1.42, -0.42, 4.0)), V((2.2, -0.9, 3.05)), V((2.35, -2.2, 3.35))); AL = (V((-1.42, -0.38, 4.0)), V((-2.45, 0.15, 3.65)), V((-3.45, 1.0, 3.05)))
    LR = (V((0.52, 0.0, 2.45)), V((0.75, -1.45, 1.95)), V((0.70, -1.25, 0.45))); LL = (V((-0.52, 0.2, 2.45)), V((-0.80, 0.55, 1.25)), V((-1.0, 1.95, 0.55)))
    for a in (AR, AL): bone(a[0], a[1], 0.8, 0.8); bone(a[1], a[2], 0.7, 0.7)
    for a in (LR, LL): bone(a[0], a[1], 0.92, 0.92); bone(a[1], a[2], 0.72, 0.72)
    bone(V((0.70, -1.05, 0.22)), V((0.70, -1.75, 0.22)), 0.8, 0.42); bone(V((-1.0, 2.05, 0.45)), V((-1.05, 1.75, 0.12)), 0.8, 0.42)
    arm(*AR, V((0.45, 0, 1)), 1); arm(*AL, V((-0.3, 0.2, 1)), -1)
    leg(*LR, V((0, -1, 0.2)), 1); leg(*LL, V((0, -0.6, -1)), -1)
    up = (hi - lo).normalized(); bk = V((0, 1, 0.42)).normalized()
    put("Spine", lo.lerp(hi, 0.58) + bk * 0.50, up, bk, 1.12)
    bpy.ops.mesh.primitive_plane_add(size=200); bpy.context.object.data.materials.append(flat("Street", (0.05, 0.052, 0.058)))
    tgt, at, lens, res = {"front": (V((0, -0.9, 2.9)), V((8.8, -9.6, 5.4)), 40, (1200, 780)), "back": (V((-0.5, 0, 2.9)), V((6.2, 11.0, 6.4)), 40, (1200, 780)),
                          "arm": (V((2.2, -2.4, 3.3)), V((9.0, -4.6, 5.0)), 46, (1200, 780))}[VIEW]

w = bpy.data.worlds.new("w"); w.use_nodes = True; scene.world = w
w.node_tree.nodes["Background"].inputs[0].default_value = (0.012, 0.016, 0.03, 1) if NIGHT else (0.34, 0.41, 0.50, 1)


def light(kind, e, c, loc, size=4):
    d = bpy.data.lights.new(kind, kind); d.energy, d.color = e, c
    if kind == "AREA": d.size = size
    o = bpy.data.objects.new(kind, d); o.location = tgt + V(loc)
    o.rotation_euler = (-V(loc)).to_track_quat("-Z", "Y").to_euler(); scene.collection.objects.link(o)


f = -1 if at.y < 0 else 1
if NIGHT:
    light("AREA", 900, (0.65, 0.75, 1), (6, 8 * f, 8)); light("AREA", 450, (1, 0.62, 0.35), (-8, 6 * f, 2))
else:
    light("SUN", 3.0, (1, 0.95, 0.87), (5, 7 * f, 8)); light("AREA", 500, (0.8, 0.9, 1), (-7, 9 * f, 4), 6)
cd = bpy.data.cameras.new("c"); cam = bpy.data.objects.new("c", cd); scene.collection.objects.link(cam); scene.camera = cam
cam.location, cd.lens = at, lens; cam.rotation_euler = (tgt - at).to_track_quat("-Z", "Y").to_euler()
r = scene.render; r.engine = "CYCLES"; scene.cycles.samples = 14; scene.cycles.use_denoising = True
scene.view_settings.view_transform = "AgX"
r.resolution_x, r.resolution_y = res; r.image_settings.file_format = "JPEG"
r.filepath = f"{OUTP}_{VIEW}.jpg"; bpy.ops.render.render(write_still=True)
