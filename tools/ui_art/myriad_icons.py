"""Icons of Myriad's later moves: Splinter, Shatter, Fracture and Ten Thousand Thorns.

    python tools/ui_art/myriad_icons.py WORK_DIR OUT_DIR     (needs bpy, Pillow, numpy, scipy)

Writes HollowUiMoves3.png: 4 cells of 256 in the order of JOBS, repeated in src/client/Ui/Art.luau.
"""
import math
import os
import random
import sys

WORK, OUT = sys.argv[1:3]
HERE = os.path.dirname(os.path.abspath(__file__))

import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402
from PIL import Image  # noqa: E402


def functions(script, stop, *argv):
    sys.argv = [script, *argv]
    out = {"__name__": script, "__file__": os.path.join(HERE, script)}
    exec(compile(open(os.path.join(HERE, script)).read().split(stop)[0], script, "exec"), out)
    return out


R = functions("render.py", "\nfor job in ", WORK)
light, thorn, plate, ember, myriad = R["light"], R["thorn"], R["plate"], R["ember"], R["myriad"]


def studio():
    light((-3, -4, 4), 420, 1.2, (1, 0.97, 0.95))
    light((3.5, 2.5, 1.5), 760, 1.5, (0.95, 0.08, 0.62))
    light((-3, 3, -2), 460, 1.5, (0.65, 0.45, 1))


def crystal(at, direction, length, r, roll=0.0):
    """One six-sided needle, facets left hard so that each catches its own light."""
    d = Vector(direction).normalized()
    side = d.cross(Vector((0, -1, 0))).normalized()
    up = side.cross(d)
    a, verts, faces = Vector(at), [], []
    for u, w in ((0, 0.45), (0.22, 1), (0.62, 0.72)):
        for k in range(6):
            t = roll + k * math.pi / 3
            verts.append(a + d * length * u + (side * math.cos(t) + up * math.sin(t)) * r * w)
    verts += [a - d * length * 0.05, a + d * length]
    for ring in (0, 6):
        faces += [(ring + k, ring + (k + 1) % 6, ring + 6 + (k + 1) % 6, ring + 6 + k) for k in range(6)]
    faces += [(18, (k + 1) % 6, k) for k in range(6)] + [(19, 12 + k, 12 + (k + 1) % 6) for k in range(6)]
    me = bpy.data.meshes.new("Crystal")
    me.from_pydata(verts, [], faces)
    me.materials.append(plate())
    bpy.context.scene.collection.objects.link(bpy.data.objects.new("Crystal", me))


def rubble(n, x0, x1, z0, z1, big):
    rock = R["material"]("Rock", (0.03, 0.03, 0.035), 0.75, bump=0.8, scale=5)
    for _ in range(n):
        at = (random.uniform(x0, x1), random.uniform(-0.4, 0.3), random.uniform(z0, z1))
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=random.uniform(0.3, 1) * big, location=at, rotation=(random.random() * 3, random.random() * 3, 0))
        bpy.context.object.data.materials.append(rock)


def splinter():
    # a spread of needles, thrown up and to the right
    for i, deg in enumerate((4, 24, 45, 66, 86)):
        a = math.radians(deg)
        d = Vector((math.cos(a), 0, math.sin(a)))
        out = 0.42 + 0.22 * (i % 2 == 0) + 0.12 * (i == 2)
        crystal(Vector((-0.82, 0.05 * i, -0.82)) + d * out, d, 1.0 + 0.16 * (i == 2), 0.115, i)
        crystal(Vector((-0.82, 0.05 * i, -0.82)) + d * (out - 0.3), d, 0.2, 0.045, i)


def shatter():
    # needles bursting out of one point
    for i in range(11):
        a = 2 * math.pi * i / 11 + random.uniform(-0.1, 0.1)
        crystal((math.cos(a) * 0.2, random.uniform(-0.2, 0.2), math.sin(a) * 0.2), (math.cos(a), 0, math.sin(a)), random.uniform(0.55, 0.85), 0.1, i)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.2, location=(0, 0.1, 0))
    bpy.context.object.data.materials.append(ember())


def fracture():
    # the tail driven down into the road, slabs standing up round it
    myriad([(-1.2, 0.1, 1.05), (-0.45, 0.1, 0.98), (0.02, 0.1, 0.5), (0.05, 0.1, -0.3)], 0.2, 7, 0.32, 0.35)
    for x, lean, tall in ((-0.72, -0.75, 0.62), (-0.34, -0.35, 0.85), (0.42, 0.38, 0.95), (0.84, 0.75, 0.68)):
        crystal((x, -0.1, -0.75), (lean, 0, 1), tall, 0.17, x)
    rubble(26, -1, 1, -0.85, -0.6, 0.17)


def thorns():
    # a wood of them, tallest at the back
    for row, (y, z, tall, n) in enumerate(((0.5, -0.7, 1.75, 6), (0.1, -0.8, 1.25, 7), (-0.3, -0.88, 0.75, 8))):
        for i in range(n):
            x = -0.95 + 1.9 * (i + 0.5 * (row % 2)) / (n - 1)
            crystal((x, y, z), (x * 0.38 + random.uniform(-0.08, 0.08), 0, 1), tall * random.uniform(0.72, 1) * (1 - 0.35 * abs(x)), 0.125, i + row)
    rubble(20, -1, 1, -0.95, -0.8, 0.13)


JOBS = [splinter, shatter, fracture, thorns]
os.makedirs(WORK, exist_ok=True)
for job in JOBS:
    random.seed(7)
    R["reset"](512, 96)
    studio()
    R["material"]("Ember", (0.12, 0.004, 0.06), 0.4, emit=((0.5, 0.01, 0.2), 0.22))  # Myriad's own magenta, kept dark
    job()
    bpy.context.scene.render.filepath = os.path.join(WORK, job.__name__ + ".png")
    bpy.ops.render.render(write_still=True)

I = functions("ink.py", "\n# ------------------------------------------------------------------ frames", WORK, WORK, OUT)
if "cutout" not in I:  # the function sits further down the script, between the sheets it draws
    text = open(os.path.join(HERE, "ink.py")).read()
    exec("def cutout" + text.split("def cutout")[1].split("\ndef neutral")[0], I)
sheet = Image.new("RGBA", (1024, 256))
for i, job in enumerate(JOBS):
    sheet.paste(I["cutout"](job.__name__, 256, 7), (i * 256, 0))
sheet.save(os.path.join(OUT, "HollowUiMoves3.png"))
