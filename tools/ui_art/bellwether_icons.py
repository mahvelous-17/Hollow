"""Ability icons of the Bellwether kagune, from its own game meshes, in the ink style of the others.

    python tools/ui_art/bellwether_icons.py KIT_DIR WORK_DIR        (needs bpy, Pillow and numpy)

Writes HollowUiIconsBellwether.png: 4 x 1 cells of 256 (Toll, Stampede, Devour, empty). Cell
positions are repeated in src/client/Ui/Art.luau.
"""
import math
import os
import sys

KIT, WORK = sys.argv[1], sys.argv[2]
HERE = os.path.dirname(os.path.abspath(__file__))

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402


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
    for k in ("Ram", "Plate", "Spur", "Flesh", "Scale", "Crest", "Head", "Jaw"):
        bpy.ops.import_scene.gltf(filepath=os.path.join(KIT, f"Bell{k}.glb"))
        ob = bpy.context.selected_objects[0]
        ob.data.transform(ob.matrix_world)
        m = bpy.data.materials.new(k)
        m.use_nodes = True
        N, L = m.node_tree.nodes, m.node_tree.links
        b = N["Principled BSDF"]

        def tex(kind, srgb=False):
            n = N.new("ShaderNodeTexImage")
            n.image = bpy.data.images.load(os.path.join(KIT, f"Bell{k}_{kind}.png"))
            n.image.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
            return n.outputs["Color"]
        L.new(tex("color", True), b.inputs["Base Color"])
        L.new(tex("rough"), b.inputs["Roughness"])
        nm = N.new("ShaderNodeNormalMap")
        L.new(tex("normal"), nm.inputs["Color"]); L.new(nm.outputs["Normal"], b.inputs["Normal"])
        b.inputs["Emission Color"].default_value = (1, 0.33, 0.05, 1)
        mu = N.new("ShaderNodeMath"); mu.operation = "MULTIPLY"; mu.inputs[1].default_value = 4
        L.new(tex("glow"), mu.inputs[0]); L.new(mu.outputs[0], b.inputs["Emission Strength"])
        ob.data.materials.clear(); ob.data.materials.append(m)
        meshes[k] = ob.data
        bpy.data.objects.remove(ob)


def put(kind, origin, right, fwd, s):
    rx = Vector(right).normalized()
    fy = Vector(fwd); fy = (fy - rx * fy.dot(rx)).normalized()
    s = (s,) * 3 if isinstance(s, (int, float)) else s
    m = Matrix((rx * s[0], fy * s[1], rx.cross(fy) * s[2])).transposed().to_4x4()
    m.translation = Vector(origin)
    ob = bpy.data.objects.new(kind, meshes[kind]); ob.matrix_world = m
    bpy.context.scene.collection.objects.link(ob)


def chain(start, ang, bends, step):
    pts, tan = [Vector(start)], []
    for b in bends:
        a = math.radians(ang); ang += b
        tan.append(Vector((math.cos(a), 0, math.sin(a)))); pts.append(pts[-1] + tan[-1] * step)
    return pts, tan


def arm(start, ang, bends, w, ram, turn=0.0):
    """A ram arm in the picture plane; `turn` swings its head toward the viewer."""
    step = w * 0.83
    P, T = chain(start, ang, bends, step)
    B = Vector((0, -1, 0))
    for i, t in enumerate(T):
        c = (P[i] + P[i + 1]) / 2; n = B.cross(t)
        put("Plate", c, B, t, (w, step, w))
        for k in range(3):
            put("Flesh", P[i].lerp(P[i + 1], (k + 0.5) / 3), B, t, (w * 0.8, step * 0.4, w * 0.8))
        for s in (1, -1):
            put("Spur", c + B * s * w * 0.46 + n * w * 0.22, B * s + n * 0.5, t, w * 0.62)
    t = T[-1]
    fwd = t * math.cos(turn) + B * math.sin(turn)
    put("Ram", P[-1], B * math.cos(turn) - t * math.sin(turn), fwd, ram)


def scene(name, build):
    R["reset"](512, 24, 2.0)
    load(); build(); R["studio"]()
    bpy.context.scene.render.filepath = os.path.join(WORK, name + ".png")
    bpy.ops.render.render(write_still=True)


def toll():
    arm((-0.92, 0, -1.12), 88, (-10, -26, -34, -34), 0.50, 0.38, 0.45)


def stampede():
    for z, y in ((0.36, 0.5), (-0.46, -0.3)):
        arm((-1.42, y, z - 0.42), 30, (-8, -10), 0.50, 0.39, 0.55)


def devour():
    w = 0.44
    P, T = chain((-0.62, 0, -1.2), 118, (-6, -16, -22, -28, -34, -20), 0.30)
    B = Vector((0, -1, 0))
    for i, t in enumerate(T):
        n = B.cross(t); c = (P[i] + P[i + 1]) / 2
        put("Scale", c, B, t, (w, 0.30 * 1.36, w))
        put("Crest", c + n * w * 0.45, n, t, 0.30)
    t = (T[-1] + Vector((-0.1, -0.35, 0.25))).normalized()
    r = (B - t * B.dot(t)).normalized(); n = r.cross(t); s = 0.52
    a = P[-1] + t * 0.1 * s
    put("Head", a, r, t * math.cos(0.3) + n * math.sin(0.3), s)
    put("Jaw", a + t * 0.36 * s, r, t * math.cos(0.75) - n * math.sin(0.75), s)


for n, f in (("toll", toll), ("stampede", stampede), ("devour", devour)):
    scene(n, f)

C["ARCS"].update(toll=[(0.76, 0.97, 176, 352, 0.8)], stampede=[(0.76, 0.97, 300, 420, 0.7)], devour=[])
sheet = C["Image"].new("RGBA", (1024, 256))
for i, n in enumerate(("toll", "stampede", "devour")):
    sheet.paste(C["icon"](n), (i * 256, 0))
sheet.save(os.path.join(WORK, "HollowUiIconsBellwether.png"))
