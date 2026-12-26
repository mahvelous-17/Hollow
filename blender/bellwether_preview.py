# Preview renders of the Bellwether kit with its baked maps.
#   python blender/bellwether_preview.py <kit dir> <out prefix> <view> [night]
# Views: parts (every piece on its own), arm, serpent, ram, head
import bpy, math, os, sys
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
SRC, OUTP, VIEW = args[:3]
NIGHT = "night" in args[3:]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
KINDS = ("Ram", "Plate", "Spur", "Flesh", "Scale", "Crest", "Head", "Jaw", "Root")


def material(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    N, L = m.node_tree.nodes, m.node_tree.links
    b = N["Principled BSDF"]

    def tex(kind, srgb=False):
        n = N.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.join(SRC, f"{name}_{kind}.png"))
        n.image.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
        return n.outputs["Color"]
    L.new(tex("color", True), b.inputs["Base Color"])
    L.new(tex("rough"), b.inputs["Roughness"])
    nm = N.new("ShaderNodeNormalMap")
    L.new(tex("normal"), nm.inputs["Color"]); L.new(nm.outputs["Normal"], b.inputs["Normal"])
    b.inputs["Emission Color"].default_value = (1, 0.33, 0.05, 1)
    mu = N.new("ShaderNodeMath"); mu.operation = "MULTIPLY"
    mu.inputs[1].default_value = 5.0 if NIGHT else 1.2
    L.new(tex("glow"), mu.inputs[0]); L.new(mu.outputs[0], b.inputs["Emission Strength"])
    return m


src = {}
for k in KINDS:
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, f"Bell{k}.glb"))
    ob = bpy.context.selected_objects[0]
    ob.data.transform(ob.matrix_world)
    ob.data.materials.clear(); ob.data.materials.append(material("Bell" + k))
    src[k] = ob.data
    bpy.data.objects.remove(ob)


def put(kind, origin, right, fwd, s):
    rx = Vector(right).normalized()
    fy = Vector(fwd); fy = (fy - rx * fy.dot(rx)).normalized()
    up = rx.cross(fy)
    s = (s,) * 3 if isinstance(s, (int, float)) else s
    m = Matrix((rx * s[0], fy * s[1], up * s[2])).transposed().to_4x4()
    m.translation = Vector(origin)
    ob = bpy.data.objects.new(kind, src[kind])
    ob.matrix_world = m
    scene.collection.objects.link(ob)


def chain(start, ang, bend, step, n):
    pos, tan = [Vector(start)], []
    for i in range(n):
        t = Vector((math.cos(ang), 0, math.sin(ang)))
        tan.append(t); pos.append(pos[-1] + t * step); ang += bend
    return pos, tan


def arm(start):
    W, SP = 2.1, 1.75
    pos, tan = chain(start, math.radians(62), math.radians(-24), SP, 6)
    B = Vector((0, -1, 0))
    put("Root", pos[0], B, tan[0], 1.55)
    for i in range(5):
        P, T = (pos[i] + pos[i + 1]) / 2, tan[i]
        N = B.cross(T)
        w = W * (0.82 + 0.05 * i)
        put("Plate", P, B, T, (w, SP, w))
        for k in range(3):
            put("Flesh", pos[i] + (pos[i + 1] - pos[i]) * (k + 0.5) / 3, B, T, (w * 0.80, SP / 3 * 1.2, w * 0.80))
        for s in (1, -1):
            put("Spur", P + B * s * w * 0.46 + N * w * 0.22, B * s + N * 0.5 + T * 0.1, T, w * 0.62)
    put("Ram", pos[5], B, tan[5], 1.65)
    return pos[5]


def serpent(start, open_=0.6):
    pos, tan = [Vector(start)], []
    a = math.radians(-14)
    for i in range(11):
        t = Vector((math.cos(a), 0, math.sin(a)))
        tan.append(t); pos.append(pos[-1] + t * 1.0)
        a += math.radians(15 if i < 6 else -22)
    B = Vector((0, -1, 0))
    put("Root", pos[0], B, tan[0], 1.0)
    for i in range(11):
        T = tan[i]; N = B.cross(T)
        w = 1.3 - 0.03 * i
        put("Scale", (pos[i] + pos[i + 1]) / 2, B, T, (w, 1.34, w))
        put("Crest", (pos[i] + pos[i + 1]) / 2 + N * w * 0.46, N, T, 0.85)
    T = tan[-1]; N = B.cross(T); P = pos[-1]
    put("Head", P + T * 0.2, B, T, 1.25)
    jt = (T * math.cos(open_) - N * math.sin(open_))
    put("Jaw", P + T * (0.2 + 0.34 * 1.25) - N * 0.06 * 1.25, B, jt, 1.25)
    return P


if VIEW == "parts":
    for i, k in enumerate(KINDS):
        x, z = (i % 5) * 3.6, -(i // 5) * 3.8
        d = {"Ram": 1.0, "Head": 1.25, "Jaw": 1.3, "Spur": 1.7, "Crest": 2.0, "Root": 1.5, "Plate": 2.0, "Flesh": 1.8, "Scale": 2.0}[k]
        put(k, (x, 0, z), (0.80, 0.55, 0.22), (0.45, -0.80, 0.40), d)
    tgt, at, lens, res = Vector((7.2, 0, -1.7)), Vector((7.2, -26, 1)), 50, (1500, 760)
elif VIEW == "arm":
    arm((0, 0, 0)); tgt, at, lens, res = Vector((4.0, 0, 3.2)), Vector((3.5, -14, 6)), 38, (1200, 800)
elif VIEW == "serpent":
    serpent((0, 0, 0)); tgt, at, lens, res = Vector((5.4, 0, 2.4)), Vector((6.0, -13.0, 4.0)), 38, (1200, 700)
elif VIEW == "ram":
    p = arm((0, 0, 0)); tgt, at, lens, res = p + Vector((1.0, 0, 0)), p + Vector((7.5, -5.5, 2.2)), 45, (1100, 850)
elif VIEW == "head":
    p = serpent((0, 0, 0)); tgt, at, lens, res = p + Vector((1.2, 0, -0.3)), p + Vector((4.2, -4.6, 1.3)), 45, (1100, 850)

world = bpy.data.worlds.new("w"); world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs[0].default_value = (0.012, 0.014, 0.035, 1) if NIGHT else (0.30, 0.38, 0.50, 1)
scene.world = world


def light(kind, energy, color, loc, size=2):
    d = bpy.data.lights.new(kind, kind); d.energy, d.color = energy, color
    if kind == "AREA":
        d.size = size
    o = bpy.data.objects.new(kind, d); o.location = tgt + Vector(loc)
    o.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(o)


if NIGHT:
    light("AREA", 500, (0.6, 0.7, 1), (6, -7, 7)); light("AREA", 200, (1, 0.4, 0.6), (-7, -6, 0))
else:
    light("SUN", 3.2, (1, 0.95, 0.88), (5, -6, 9)); light("AREA", 250, (0.8, 0.9, 1), (-6, -8, 3), 3)
cd = bpy.data.cameras.new("cam"); cam = bpy.data.objects.new("cam", cd)
scene.collection.objects.link(cam); scene.camera = cam
cam.location, cd.lens = at, lens
cam.rotation_euler = (tgt - at).to_track_quat("-Z", "Y").to_euler()
r = scene.render
r.engine = "CYCLES"; scene.cycles.samples = 12; scene.cycles.use_denoising = True
scene.view_settings.view_transform = "AgX" if NIGHT else "Standard"
r.resolution_x, r.resolution_y = res
r.image_settings.file_format = "JPEG"
r.filepath = f"{OUTP}_{VIEW}{'_night' if NIGHT else ''}.jpg"
bpy.ops.render.render(write_still=True)
