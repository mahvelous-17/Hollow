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
    for k in ("GauntR", "GauntL", "Plate", "Flesh", "Scale", "Crest", "Head", "Jaw"):
        bpy.ops.import_scene.gltf(filepath=os.path.join(KIT, f"Bell{k}.glb"))
        ob = bpy.context.selected_objects[0]
        ob.data.transform(ob.matrix_world)
        m = bpy.data.materials.new(k)
        m.use_nodes = True
        N, L = m.node_tree.nodes, m.node_tree.links
        b = N["Principled BSDF"]

        def tex(kind, srgb=False):
            n = N.new("ShaderNodeTexImage")
            n.image = bpy.data.images.load(os.path.join(KIT, f"Bell{'GauntR' if k == 'GauntL' else k}_{kind}.png"))
            n.image.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
            return n.outputs["Color"]
        L.new(tex("color", True), b.inputs["Base Color"])
        L.new(tex("rough"), b.inputs["Roughness"])
        nm = N.new("ShaderNodeNormalMap")
        L.new(tex("normal"), nm.inputs["Color"]); L.new(nm.outputs["Normal"], b.inputs["Normal"])
        if k in ("GauntR", "GauntL", "Plate"):
            L.new(tex("metal"), b.inputs["Metallic"])
        b.inputs["Emission Color"].default_value = (1, 0.24, 0.02, 1)
        mu = N.new("ShaderNodeMath"); mu.operation = "MULTIPLY"; mu.inputs[1].default_value = 1.3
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


def gaunt(side, at, fwd, dorsal, s, stem):
    """A gauntlet with its cuff at `at`, and the thin stem that joins it to the back, at `stem`."""
    f = Vector(fwd).normalized()
    d = Vector(dorsal); d = (d - f * d.dot(f)).normalized()
    put("Gaunt" + side, at, f.cross(d), f, s)
    a, b = Vector(at) - f * 1.25 * s, Vector(stem)
    bow = a - f * 0.35
    n = 9
    P = [a * (1 - u) ** 2 + bow * 2 * u * (1 - u) + b * u * u for u in (i / n for i in range(n + 1))]
    w = 0.42 * s
    for i in range(n):
        t = P[i + 1] - P[i]
        r = t.cross(Vector((0, -1, 0.01)))
        put("Flesh", (P[i] + P[i + 1]) / 2, r, t, (w, t.length * 1.3, w))
        if i in (2, 4, 6):
            put("Plate", (P[i] + P[i + 1]) / 2, r, t, (w * 1.35, t.length * 1.1, w * 1.35))


def scene(name, build):
    R["reset"](512, 24, 2.0)
    load(); build(); R["studio"]()
    bpy.context.scene.render.filepath = os.path.join(WORK, name + ".png")
    bpy.ops.render.render(write_still=True)


def toll():
    gaunt("R", (-0.15, 0, -0.12), (0.62, -0.62, 0.36), (-0.25, -0.35, 1), 0.52, (-1.25, 0.6, -1.3))


def stampede():
    gaunt("R", (-0.5, 0.5, 0.42), (0.5, -0.8, 0.12), (-0.1, -0.3, 1), 0.4, (-1.5, 1.2, 0.0))
    gaunt("L", (-0.2, -0.6, -0.42), (0.5, -0.8, 0.12), (-0.1, -0.3, 1), 0.4, (-1.5, 0.3, -0.9))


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
