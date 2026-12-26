"""Ability icons of the Stormline kagune, from its own game meshes, in the ink style of the others.

    python tools/ui_art/stormline_icons.py KIT_DIR WORK_DIR        (needs bpy, Pillow and numpy)

Writes HollowUiIconsStormline.png: 4 x 1 cells of 256 (Jolt, Surge, Tempest, empty). Cell
positions are repeated in src/client/Ui/Art.luau.
"""
import math
import os
import sys

KIT, WORK = sys.argv[1], sys.argv[2]
HERE = os.path.dirname(os.path.abspath(__file__))

import bpy  # noqa: E402
from mathutils import Matrix, Vector as V  # noqa: E402


def functions(script, stop):
    """What a script here defines, without the run at its end."""
    sys.argv = [script, WORK, WORK]
    out = {"__name__": script}
    exec(compile(open(os.path.join(HERE, script)).read().split(stop)[0], script, "exec"), out)
    return out


R = functions("render.py", "\nfor job in ")
C = functions("compose.py", "\nos.makedirs(OUT")
meshes = {}


def load():
    meshes.clear()
    for k in ("Fang", "Sickle", "Cuff", "Greave", "Sinew"):
        bpy.ops.import_scene.gltf(filepath=os.path.join(KIT, f"Storm{k}.glb"))
        ob = bpy.context.selected_objects[0]
        ob.data.transform(ob.matrix_world)
        m = bpy.data.materials.new(k)
        m.use_nodes = True
        N, L = m.node_tree.nodes, m.node_tree.links
        b = N["Principled BSDF"]

        def tex(kind, srgb=False):
            n = N.new("ShaderNodeTexImage")
            n.image = bpy.data.images.load(os.path.join(KIT, f"Storm{k}_{kind}.png"))
            n.image.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
            return n.outputs["Color"]
        L.new(tex("color", True), b.inputs["Base Color"])
        L.new(tex("rough"), b.inputs["Roughness"])
        L.new(tex("metal"), b.inputs["Metallic"])
        nm = N.new("ShaderNodeNormalMap")
        L.new(tex("normal"), nm.inputs["Color"]); L.new(nm.outputs["Normal"], b.inputs["Normal"])
        b.inputs["Emission Color"].default_value = (0.25, 1, 0.62, 1)
        mu = N.new("ShaderNodeMath"); mu.operation = "MULTIPLY"; mu.inputs[1].default_value = 3
        L.new(tex("glow"), mu.inputs[0]); L.new(mu.outputs[0], b.inputs["Emission Strength"])
        ob.data.materials.clear(); ob.data.materials.append(m)
        meshes[k] = ob.data
        bpy.data.objects.remove(ob)


def put(kind, at, fwd, out, s):
    y = V(fwd).normalized(); z = V(out); z = (z - y * z.dot(y)).normalized(); x = y.cross(z)
    m = Matrix((x * s, y * s, z * s)).transposed().to_4x4(); m.translation = V(at)
    ob = bpy.data.objects.new(kind, meshes[kind]); ob.matrix_world = m
    bpy.context.scene.collection.objects.link(ob)


def limb(a, b, w):
    a, b = V(a), V(b)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(a + b) / 2)
    o = bpy.context.object
    o.scale = (w, w, (b - a).length); o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = (b - a).to_track_quat("Z", "Y")
    o.data.materials.append(R["material"]("Sleeve", (0.012, 0.013, 0.018), 0.6))
    q = o.modifiers.new("b", "BEVEL"); q.width, q.segments = 0.06, 4


def forearm(at, ang, s, reach=1.0, tilt=-0.35):
    """An armed forearm in the picture plane, pointing along `ang` degrees."""
    a = math.radians(ang); f = V((math.cos(a), tilt * 0.4, math.sin(a))).normalized()
    out = V((-math.sin(a), tilt, math.cos(a))); c = V(at)
    out = (out - f * out.dot(f)).normalized()
    limb(c - f * 0.9 * s, c + f * 0.95 * s, 0.62 * s)
    put("Cuff", c, f, out, s)
    put("Fang", c + (out * 0.44 + f * 0.42) * s, f + out * 0.05, out, 0.92 * s * reach)
    put("Fang", c + (-out * 0.44 + f * 0.42) * s, f - out * 0.06, -out, 0.66 * s * reach)
    put("Sickle", c + (out * 0.42 - f * 0.30) * s, -f + out * 0.25, out, 0.80 * s)


def shin(at, ang, s, turn):
    a = math.radians(ang); d = V((math.cos(a), -0.1, math.sin(a))).normalized()
    back = V((-math.sin(a), 0, math.cos(a))) * turn; c = V(at)
    limb(c - d * 1.0 * s, c + d * 0.95 * s, 0.66 * s)
    put("Greave", c, d, V((0, -1, 0)) - back * 0.6, s)
    put("Sickle", c + (back * 0.42 + d * 0.5) * s, back, -d, 1.05 * s)


def scene(name, build):
    R["reset"](512, 24, 2.0)
    load(); build(); R["studio"]()
    bpy.context.scene.render.filepath = os.path.join(WORK, name + ".png")
    bpy.ops.render.render(write_still=True)


def jolt():
    forearm((-0.42, 0, -0.34), 32, 0.40)


def surge():
    forearm((-0.44, 0.35, -0.46), 48, 0.33)
    forearm((0.44, -0.35, -0.46), 132, 0.33)


def tempest():
    for k in range(3):
        a = 90 + 120 * k
        shin((0.40 * math.cos(math.radians(a)), 0, 0.40 * math.sin(math.radians(a))), a, 0.33, 1)


for n, f in (("jolt", jolt), ("surge", surge), ("tempest", tempest)):
    scene(n, f)

C["ARCS"].update(jolt=[(0.76, 0.97, 196, 300, 0.7)], surge=[], tempest=[(0.80, 0.98, 20, 100, 0.8), (0.80, 0.98, 140, 220, 0.8), (0.80, 0.98, 260, 340, 0.8)])
sheet = C["Image"].new("RGBA", (1024, 256))
for i, n in enumerate(("jolt", "surge", "tempest")):
    sheet.paste(C["icon"](n), (i * 256, 0))
sheet.save(os.path.join(WORK, "HollowUiIconsStormline.png"))
