# Preview renders for the Lantern Moth kit: loads the exported GLBs with their maps and
# poses the bones with the same formula as LanternWings.luau (place), so it also proves
# the skinning.   python blender/lantern_preview.py <kit dir> <out prefix> [night] [small]
import bpy, math, os, sys
import numpy as np
from mathutils import Matrix, Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lantern_kit as kit

SRC, OUTP, FLAGS = sys.argv[1], sys.argv[2], sys.argv[3:]
NIGHT = "night" in FLAGS
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
unit = lambda v: v / np.linalg.norm(v)


def material(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    N, L = m.node_tree.nodes, m.node_tree.links
    b = N["Principled BSDF"]

    def tex(kind, space):
        n = N.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.join(SRC, f"{name}_{kind}.png"))
        n.image.colorspace_settings.name = space
        return n.outputs["Color"]
    col = tex("color", "sRGB")
    L.new(col, b.inputs["Base Color"])
    L.new(tex("rough", "Non-Color"), b.inputs["Roughness"])
    nm = N.new("ShaderNodeNormalMap")
    L.new(tex("normal", "Non-Color"), nm.inputs["Color"])
    L.new(nm.outputs["Normal"], b.inputs["Normal"])
    mu = N.new("ShaderNodeMath")
    mu.operation = "MULTIPLY"
    mu.inputs[1].default_value = 2.2 if NIGHT else 0.5
    L.new(tex("glow", "Non-Color"), mu.inputs[0])
    L.new(col, b.inputs["Emission Color"])
    L.new(mu.outputs[0], b.inputs["Emission Strength"])
    return m


def place(spec, hinge, axis, chord, bend=0.0, length=1.0, spread=1.0):
    """World matrix of every bone: a fan round the hinge, curved toward the wing's normal."""
    axis = unit(np.array(axis, float))
    chord = np.array(chord, float)
    chord = unit(chord - axis * chord.dot(axis))
    normal = np.cross(chord, axis)
    out = []
    for name, x, z in kit.bone_grid(spec):
        r0, th0 = math.hypot(x, z), math.atan2(x, z)
        r, th = r0 * length, th0 * spread
        d = axis * math.cos(th) + chord * math.sin(th)
        phi = bend * r
        s, n = (r, 0.0) if abs(phi) < 1e-4 else (math.sin(phi) / bend, (1 - math.cos(phi)) / bend)
        pos = np.array(hinge) + d * s + normal * n
        er = d * math.cos(phi) + normal * math.sin(phi)
        et = chord * math.cos(th) - axis * math.sin(th)
        world = np.stack((et, np.cross(er, et), er), 1)
        c, k = math.cos(th0), math.sin(th0)
        rest = np.array(((c, 0, k), (0, 1, 0), (-k, 0, c)))
        out.append((name, Matrix.LocRotScale(Vector(pos), Matrix((world @ rest.T).tolist()), None)))
    return out


def wing(name, hinge, axis, chord, **o):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, name + ("L" if hinge[0] < 0 else "") + ".glb"))
    new = [x for x in bpy.data.objects if x not in before]
    mesh = next(x for x in new if x.type == "MESH" and x.name.startswith("Lantern"))
    rig = next(x for x in new if x.type == "ARMATURE")
    mesh.data.materials.clear()
    mesh.data.materials.append(material(name))
    bpy.context.view_layer.update()
    # rest positions come from the file; pose is relative to them
    for bname, m in place(kit.WINGS[name], hinge, axis, chord, **o):
        pb = rig.pose.bones[bname]
        x, z = next((x, z) for n, x, z in kit.bone_grid(kit.WINGS[name]) if n == bname)
        pb.matrix = rig.matrix_world.inverted() @ m @ Matrix.Translation((-x, 0, -z)) @ rig.matrix_world @ pb.bone.matrix_local
        bpy.context.view_layer.update()


# x right, y back, z up; the figure faces -y
for s in (1, -1):
    wing("LanternFore", (0.35 * s, 0.55, 0.85), (0.50 * s, 0.42, 0.80), (0.80 * s, 0.25, -0.5), bend=0.05 * s)
    wing("LanternHind", (0.32 * s, 0.58, 0.45), (0.86 * s, 0.50, -0.10), (0.1 * s, 0.1, -1), bend=0.05 * s)


def block(size, at, color=(0.05, 0.05, 0.06, 1)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at)
    o = bpy.context.object
    o.scale = size
    b = o.modifiers.new("b", "BEVEL")
    b.width, b.segments = 0.12, 3
    m = bpy.data.materials.new("body")
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = color
    o.data.materials.append(m)


for size, at in (((1.9, 1, 2), (0, 0, 0)), ((1, 1, 1.1), (0, 0, 1.6)), ((0.9, 0.95, 2), (0.5, 0, -2)), ((0.9, 0.95, 2), (-0.5, 0, -2)),
                 ((0.85, 0.9, 2), (1.45, 0, 0)), ((0.85, 0.9, 2), (-1.45, 0, 0))):
    block(size, at)
block((60, 60, 0.4), (0, 0, -3.25), (0.10, 0.10, 0.11, 1) if NIGHT else (0.35, 0.35, 0.36, 1))
world = scene.world = bpy.data.worlds.new("w")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.012, 0.016, 0.035, 1) if NIGHT else (0.55, 0.66, 0.80, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
for loc, e, c in ((((-9, 12, 14)), 900 if NIGHT else 2600, (0.7, 0.8, 1) if NIGHT else (1, 0.95, 0.88)), ((10, 8, 3), 200, (1, 0.7, 0.5))):
    l = bpy.data.lights.new("l", "AREA")
    l.energy, l.color, l.size = e, c, 5
    o = bpy.data.objects.new("l", l)
    o.location = loc
    o.rotation_euler = (Vector((0, 0, 1)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(o)
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = "CYCLES"
scene.cycles.samples = 24
scene.cycles.use_denoising = True
scene.view_settings.view_transform = "AgX" if NIGHT else "Standard"
scene.render.resolution_x, scene.render.resolution_y = (640, 480) if "small" in FLAGS else (1280, 960)
VIEWS = [f[5:] for f in FLAGS if f.startswith("view=")]
for view, loc, at in (("close", (3.6, 7.0, 3.6), (2.0, 1.2, 2.6)), ("back", (0, 19, 3.5), (0, 0, 1.4)), ("side", (13, 11, 5), (0.5, 0.5, 1.6)), ("front", (-6, -15, 1.5), (0, 0, 1.6))):
    if VIEWS and view not in VIEWS:
        continue
    cam.location = loc
    cam.rotation_euler = (Vector(at) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = f"{OUTP}_{view}.png"
    bpy.ops.render.render(write_still=True)
