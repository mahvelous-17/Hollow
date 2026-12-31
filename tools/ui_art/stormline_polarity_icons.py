"""Icons of Stormline's polarity moves: Invert, Polarity and Dynamo, from its own game meshes.

    python tools/ui_art/stormline_polarity_icons.py KIT_DIR WORK_DIR OUT_DIR   (bpy, Pillow, numpy, scipy)

Writes HollowUiMoves4.png: 4 cells of 256 (the last one empty), repeated in src/client/Ui/Art.luau.
Mint is plus and violet is minus, as in StormlineFX.
"""
import math
import os
import random
import sys

KIT, WORK, OUT = sys.argv[1:4]
HERE = os.path.dirname(os.path.abspath(__file__))
import bpy  # noqa: E402
from mathutils import Vector as V  # noqa: E402
from PIL import Image  # noqa: E402


def functions(script, stop, *argv):
    sys.argv = [script, *argv]
    out = {"__name__": script, "__file__": os.path.join(HERE, script)}
    exec(compile(open(os.path.join(HERE, script)).read().split(stop)[0], script, "exec"), out)
    return out


S = functions("stormline_icons.py", "\nfor n, f in ", KIT, WORK)
R, meshes, put, limb = S["R"], S["meshes"], S["put"], S["limb"]
MINT, VIOLET = (0.25, 1, 0.62, 1), (0.36, 0.12, 1, 1)
kits = {}


def both():
    """Every mesh twice: once with each light."""
    S["load"]()
    kits.clear()
    for pole, colour in ((1, MINT), (-1, VIOLET)):
        for k, me in list(meshes.items()):
            if k in ("p", "m"):
                continue
            copy = me.copy()
            m = me.materials[0].copy()
            b = m.node_tree.nodes["Principled BSDF"]
            b.inputs["Emission Color"].default_value = colour
            if pole < 0:  # the glass itself is painted green: turn it
                link = b.inputs["Base Color"].links[0]
                hue = m.node_tree.nodes.new("ShaderNodeHueSaturation")
                hue.inputs["Hue"].default_value = 0.5 + 0.30
                src = link.from_socket
                # only where it glows
                mix = m.node_tree.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"
                glow = b.inputs["Emission Strength"].links[0].from_node.inputs[0].links[0].from_socket
                L = m.node_tree.links
                L.new(src, hue.inputs["Color"]); L.new(glow, mix.inputs["Factor"])
                L.new(src, mix.inputs[6]); L.new(hue.outputs["Color"], mix.inputs[7])
                L.new(mix.outputs[2], b.inputs["Base Color"])
            copy.materials.clear(); copy.materials.append(m)
            kits[(pole, k)] = copy


def of(pole):
    for k in ("Fang", "Sickle", "Cuff", "Greave", "Sinew"):
        meshes[k] = kits[(pole, k)]


def grit(points, big):
    iron = R["material"]("Iron", (0.05, 0.05, 0.06), 0.35, bump=0.6, scale=6)
    for at in points:
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=random.uniform(0.45, 1) * big, location=at, rotation=[random.random() * 3 for _ in range(3)])
        o = bpy.context.object
        o.scale = (1, 0.7, random.uniform(1, 1.7))
        o.data.materials.append(iron)


def invert():
    # one arm of each pole, chasing each other round
    of(1); S["forearm"]((-0.20, 0, 0.40), 14, 0.33)
    of(-1); S["forearm"]((0.20, 0, -0.40), 194, 0.33)


def polarity():
    # a magnet out of two hooks, with the street hanging between its ends
    of(1); put("Sickle", (0.10, 0, -0.62), (1, 0, 0.35), (-0.35, 0, 1), 0.52)
    of(-1); put("Sickle", (-0.10, 0, -0.62), (-1, 0, 0.35), (0.35, 0, 1), 0.52)
    of(1); put("Cuff", (0, -0.12, -0.66), (1, 0, 0), (0, -0.5, -1), 0.36)
    grit([(0.0, -0.1, 0.2)], 0.3)
    grit([(random.gauss(0, 0.24), random.uniform(-0.3, 0.2), random.gauss(0.28, 0.3)) for _ in range(15)], 0.13)


def dynamo():
    # a wheel of hooks, one pole after the other
    for k in range(6):
        a = math.radians(90 + 60 * k)
        d, side = V((math.cos(a), 0, math.sin(a))), V((-math.sin(a), 0, math.cos(a)))
        of(1 if k % 2 == 0 else -1)
        put("Sickle", d * 0.2 + V((0, 0.03 * k, 0)), d - side * 0.35, side, 0.43)
    grit([(math.cos(k) * 0.1, -0.15, math.sin(k) * 0.1) for k in range(0, 7)], 0.17)


JOBS = [invert, polarity, dynamo]
only = os.environ.get("ONLY")
for job in JOBS:
    if only and job.__name__ not in only:
        continue
    random.seed(5)
    R["reset"](512, int(os.environ.get("SAMPLES", "64")), 2.0)
    both(); job(); R["studio"]()
    bpy.context.scene.render.filepath = os.path.join(WORK, job.__name__ + ".png")
    bpy.ops.render.render(write_still=True)

I = functions("ink.py", "\n# ------------------------------------------------------------------ frames", WORK, WORK, OUT)
if "cutout" not in I:
    text = open(os.path.join(HERE, "ink.py")).read()
    exec("def cutout" + text.split("def cutout")[1].split("\ndef neutral")[0], I)
sheet = Image.new("RGBA", (1024, 256))
for i, job in enumerate(JOBS):
    sheet.paste(I["cutout"](job.__name__, 256, 7), (i * 256, 0))
sheet.save(os.path.join(OUT, "HollowUiMoves4.png"))
