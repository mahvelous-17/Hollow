# Preview renders for the Myriad kit: imports the exported GLBs with their baked
# maps, assembles one short tail the way Myriad.luau does and renders it.
#   python blender/myriad_preview.py <kit dir> <out png prefix> [view,view] [night]
# Views: tail, plate, blade, spear, gap
import bpy, math, os, sys
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
SRC, OUTP = args[0], args[1]
VIEWS = args[2].split(",") if len(args) > 2 else ["tail", "plate", "blade", "spear", "gap"]
NIGHT = "night" in args[3:]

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
    L.new(tex("color", True), b.inputs["Base Color"])
    L.new(tex("rough"), b.inputs["Roughness"])
    metal, glow = tex("metal"), tex("glow")
    if metal:
        L.new(metal, b.inputs["Metallic"])
    nm = N.new("ShaderNodeNormalMap")
    L.new(tex("normal"), nm.inputs["Color"])
    L.new(nm.outputs["Normal"], b.inputs["Normal"])
    if glow:
        L.new(tex("color", True), b.inputs["Emission Color"])  # as in Roblox: glow x colour map
        mu = N.new("ShaderNodeMath"); mu.operation = "MULTIPLY"
        mu.inputs[1].default_value = 5.0 if NIGHT else 1.2
        L.new(glow, mu.inputs[0])
        L.new(mu.outputs[0], b.inputs["Emission Strength"])
    return m


src = {}
for k in ("Plate", "Blade", "Spike", "Spear", "Flesh"):
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, f"Myriad{k}.glb"))
    ob = bpy.context.selected_objects[0]
    ob.rotation_mode = "QUATERNION"
    ob.data.transform(ob.matrix_world)
    ob.data.materials.clear()
    ob.data.materials.append(material("Myriad" + k))
    src[k] = ob.data
    bpy.data.objects.remove(ob)


def put(kind, origin, right, fwd, scale):
    rx = right.normalized()
    fy = (fwd - rx * fwd.dot(rx)).normalized()
    up = rx.cross(fy)
    m = Matrix((rx * scale[0], fy * scale[1], up * scale[2])).transposed().to_4x4()
    m.translation = origin
    ob = bpy.data.objects.new(kind, src[kind])
    ob.matrix_world = m
    scene.collection.objects.link(ob)


# a tail that arches and curls, five segments and the spear
W, SP, SEGS = 2.2, 1.95, 5
pos, tan = [Vector((0, 0, 0))], []
ang = math.radians(48)
for i in range(SEGS + 1):
    t = Vector((math.cos(ang), 0, math.sin(ang)))
    tan.append(t)
    pos.append(pos[-1] + t * SP)
    ang -= math.radians(17)
Bn = Vector((0, -1, 0))
for i in range(SEGS):
    P = (pos[i] + pos[i + 1]) / 2
    T = tan[i]
    N = Vector((-T.z, 0, T.x))
    B = T.cross(N)
    w = W * (1 - 0.02 * i)
    put("Plate", P, B, T, (w, SP, w))
    for side in (0, 1):
        s = 1 if side == 0 else -1
        L = B * s
        j = ((i * 7 + side * 3 + 15) % 5) / 4 - 0.5
        sb = w * (0.8 + 0.14 * j)
        put("Blade", P + L * (w * 0.4) + N * (w * (0.06 + 0.05 * j)) - T * (SP * 0.05),
            L + N * (0.3 + 0.25 * j) + T * (0.2 - 0.12 * j), T, (sb, sb, sb))
    if i % 2 == 0:
        put("Spike", P + N * (w * 0.24) - T * (SP * 0.05), N * 0.9 - T * 0.2, T, (0.55 * w,) * 3)
    for k in range(3):
        a = pos[i] + (pos[i + 1] - pos[i]) * (k + 0.5) / 3
        put("Flesh", a, B, T, (w * 0.76, SP / 3 * 1.12, w * 0.76))
T = (tan[SEGS] + tan[SEGS - 1]).normalized()
N = Vector((-T.z, 0, T.x))
P = (pos[SEGS] + pos[SEGS + 1]) / 2
put("Spear", P - T * SP * 0.62, T.cross(N), T, (W * 1.2,) * 3)

world = bpy.data.worlds.new("w")
world.use_nodes = True
WN, WL = world.node_tree.nodes, world.node_tree.links
bg = WN["Background"]
if NIGHT:
    bg.inputs[0].default_value = (0.012, 0.014, 0.035, 1)
else:
    tc = WN.new("ShaderNodeTexCoord"); sep = WN.new("ShaderNodeSeparateXYZ")
    rp = WN.new("ShaderNodeValToRGB")
    rp.color_ramp.elements[0].position, rp.color_ramp.elements[0].color = 0.45, (0.05, 0.05, 0.06, 1)
    rp.color_ramp.elements[1].position, rp.color_ramp.elements[1].color = 0.62, (0.25, 0.42, 0.75, 1)
    mr = WN.new("ShaderNodeMapRange"); mr.inputs["From Min"].default_value = -1
    WL.new(tc.outputs["Generated"], sep.inputs[0]); WL.new(sep.outputs["Z"], mr.inputs["Value"])
    WL.new(mr.outputs[0], rp.inputs[0]); WL.new(rp.outputs[0], bg.inputs[0])
scene.world = world


def light(kind, energy, color, rot=None, loc=None, size=1):
    d = bpy.data.lights.new(kind, kind)
    d.energy, d.color = energy, color
    if kind == "AREA":
        d.size = size
    o = bpy.data.objects.new(kind, d)
    if loc:
        o.location = loc
        rot = (Vector((5, 0, 3)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    o.rotation_euler = rot
    scene.collection.objects.link(o)


if NIGHT:
    light("AREA", 500, (0.6, 0.7, 1), loc=(12, -9, 9), size=2)
    light("AREA", 250, (1, 0.3, 0.5), loc=(-4, -8, 2), size=2)
else:
    light("SUN", 3.6, (1, 0.96, 0.9), rot=(math.radians(48), math.radians(10), math.radians(25)))
    light("AREA", 260, (0.8, 0.9, 1), loc=(-3, -10, 8), size=3)

cd = bpy.data.cameras.new("cam")
cam = bpy.data.objects.new("cam", cd)
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = "CYCLES"
scene.cycles.samples = 24
scene.cycles.use_denoising = True
scene.view_settings.view_transform = "AgX" if NIGHT else "Standard"
m = lambda i: (pos[i] + pos[i + 1]) / 2
views = {
    "tail": (Vector((5.4, -15, 6.5)), Vector((5.6, 0, 3.2)), 38, (1280, 760)),
    "plate": (m(1) + Vector((-0.6, -4.4, 3.6)), m(1) + Vector((0.2, 0, 0.2)), 50, (1000, 760)),
    "blade": (m(2) + Vector((0.4, -6.2, 2.2)), m(2) + Vector((-0.3, -1.2, -0.3)), 50, (1000, 760)),
    "spear": (P + Vector((1.2, -6.0, 4.2)), P + T * 1.0, 45, (1000, 760)),
    "gap": (pos[2] + Vector((-0.4, -2.6, 2.4)), pos[2] + Vector((0, 0, 0.3)), 50, (1000, 760)),
}
for v in VIEWS:
    at, tgt, lens, res = views[v]
    cam.location = at
    cam.rotation_euler = (tgt - at).to_track_quat("-Z", "Y").to_euler()
    cd.lens = lens
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.filepath = f"{OUTP}_{v}.png"
    bpy.ops.render.render(write_still=True)
    print("RENDERED", scene.render.filepath, flush=True)
