"""Icons of Executioner's open wounds: Molt, Reopen, Gallows and Death Sentence.

    python tools/ui_art/executioner_icons.py WORK_DIR OUT_DIR        (needs bpy and Pillow)

Writes HollowUiMoves5.png: 4 cells of 256, repeated in src/client/Ui/Art.luau. The same tail as the Sting and
Puncture icons: glossy black plates over red flesh, and a horn blade at the end.
"""
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector as V
from PIL import Image, ImageFilter


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.samples = int(os.environ.get("SAMPLES", "48"))
    s.cycles.use_denoising = True
    s.render.film_transparent = True
    s.render.resolution_x = s.render.resolution_y = 512
    s.view_settings.view_transform = "Standard"
    s.render.image_settings.color_mode = "RGBA"
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 2.0
    cam.location, cam.rotation_euler = (0, -8, 0), (math.pi / 2, 0, 0)
    s.collection.objects.link(cam)
    s.camera = cam
    w = bpy.data.worlds.new("W")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.05, 0.07, 1)
    s.world = w
    for loc, power, size, colour in [((-3, -4, 4), 420, 1.0, (1, 0.97, 0.94)), ((3.5, 1.5, 2), 600, 1.2, (1, 0.16, 0.12)), ((-3, 2, -3), 300, 1.4, (1, 0.3, 0.26))]:
        d = bpy.data.lights.new("L", "AREA")
        d.energy, d.size, d.color = power, size, colour
        o = bpy.data.objects.new("L", d)
        o.location = loc
        o.rotation_euler = (-V(loc)).to_track_quat("-Z", "Y").to_euler()
        s.collection.objects.link(o)


def mat(name, colour, rough, glow=0.0, bump=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    b = n["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*colour, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Coat Weight"].default_value = 0.5
    if glow:
        b.inputs["Emission Color"].default_value = (*colour, 1)
        b.inputs["Emission Strength"].default_value = glow
    if bump:
        t, h = n.new("ShaderNodeTexNoise"), n.new("ShaderNodeBump")
        t.inputs["Scale"].default_value = 9
        h.inputs["Strength"].default_value, h.inputs["Distance"].default_value = bump, 0.05
        l.new(t.outputs[0], h.inputs["Height"])
        l.new(h.outputs["Normal"], b.inputs["Normal"])
    return m


def shell():
    return mat("Shell", (0.012, 0.009, 0.012), 0.25, bump=0.5)


def flesh():
    return mat("Flesh", (0.9, 0.05, 0.03), 0.4, glow=0.75)


def mesh(verts, faces, m, frame, smooth=True):
    me = bpy.data.meshes.new("M")
    me.from_pydata([tuple(frame @ V(v)) for v in verts], [], faces)
    me.materials.append(m)
    if smooth:
        me.shade_smooth()
    o = bpy.data.objects.new("M", me)
    bpy.context.scene.collection.objects.link(o)
    o.modifiers.new("e", "EDGE_SPLIT").split_angle = math.radians(40)
    return o


def rings(profile, sides, m, frame, squash=1.0):
    """A lathe along +Y. profile: (y, radius)."""
    v, f = [], []
    for y, r in profile:
        for k in range(sides):
            a = 2 * math.pi * k / sides
            v.append((math.cos(a) * r, y, math.sin(a) * r * squash))
    for i in range(len(profile) - 1):
        for k in range(sides):
            j = (k + 1) % sides
            f.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
    f += [tuple(range(sides)), tuple(range((len(profile) - 1) * sides, len(profile) * sides))]
    return mesh(v, f, m, frame)


def frame(at, fwd, out):
    y = V(fwd).normalized()
    x = V(out)
    x = (x - y * x.dot(y)).normalized()
    m = Matrix((x, y, x.cross(y))).transposed().to_4x4()
    m.translation = V(at)
    return m


def plate(at, fwd, out, r, long, thorn=True, red=True):
    f = frame(at, fwd, out)
    if red:
        rings([(-long * 0.75, r * 0.8), (long * 0.75, r * 0.8)], 20, flesh(), f)
    # flares toward the back, like a scale
    rings([(-long * 0.3, r * 1.16), (-long * 0.12, r * 1.1), (long * 0.2, r * 0.95), (long * 0.42, r * 0.84)], 10, shell(), f)
    if thorn:
        t = frame(f @ V((r * 0.95, 0, 0)), f.to_3x3() @ V((1, 0.9, 0)), f.to_3x3() @ V((0, 0, 1)))
        rings([(0, r * 0.32), (r * 0.5, r * 0.2), (r * 1.15, 0.002)], 6, shell(), t)


def blade(at, fwd, out, s):
    """The stinger: from its root at `at`."""
    f = frame(at, fwd, out)
    edge = [(0, 0.1), (0.1, 0.24), (0.3, 0.29), (0.6, 0.2), (1.0, 0.004)]
    for colour, wide, thick in ((shell(), 1, 0.62), (flesh(), 1.16, 0.2)):
        v, fc = [], []
        for y, r in edge:
            bend = -0.12 * (y ** 2)
            v += [((r * wide + bend) * s, y * s * (1.02 if wide > 1 else 1), 0), (bend * s, y * s, r * thick * s), ((-r * wide * 0.8 + bend) * s, y * s, 0), (bend * s, y * s, -r * thick * s)]
        for i in range(len(edge) - 1):
            for k in range(4):
                j = (k + 1) % 4
                fc.append((i * 4 + k, i * 4 + j, i * 4 + 4 + j, i * 4 + 4 + k))
        fc += [(0, 1, 2, 3), tuple(range(len(v) - 4, len(v)))]
        mesh(v, fc, colour, f, False)
    for side in (1, -1):
        t = frame(f @ V((0.2 * side * s, 0.1 * s, 0)), f.to_3x3() @ V((side * 0.8, 1, 0)), f.to_3x3() @ V((0, 0, 1)))
        rings([(0, 0.075 * s), (0.17 * s, 0.045 * s), (0.36 * s, 0.002)], 6, shell(), t)


def curve(pts, n):
    p = [V((x, y, z)) for x, y, z in pts]
    p = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]
    out = []
    for i in range(n):
        t = i / (n - 1) * (len(p) - 3)
        k = min(int(t), len(p) - 4)
        t -= k
        a, b, c, d = p[k:k + 4]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return out


def tail(pts, n, r0, r1, side=1, tip=0.5):
    c = curve(pts, n + 1)
    for i in range(n):
        d = c[i + 1] - c[i]
        out = V((-d.z, 0, d.x)) * side
        plate((c[i] + c[i + 1]) / 2, d, out, r0 + (r1 - r0) * i / n, d.length, i % 2 == 0)
    if tip:
        d = c[-1] - c[-2]
        blade(c[-1] - d * 0.2, d, V((-d.z, 0, d.x)) * side, tip)


def slash(mid, angle, long, wide, bow=0.16, depth=-0.4):
    """A red crescent."""
    v, f, n = [], [], 24
    c, s = math.cos(angle), math.sin(angle)
    for i in range(n + 1):
        u = i / n * 2 - 1
        w = wide * (1 - abs(u) ** 1.7)
        y = bow * (1 - u * u)
        for h, dy in ((y + w * 0.5, 0), (y - w * 0.5, 0)):
            x = u * long
            v.append((mid[0] + x * c - h * s, depth + dy, mid[1] + x * s + h * c))
        if i:
            f.append((2 * i - 2, 2 * i - 1, 2 * i + 1, 2 * i))
    mesh(v, f, mat("Cut", (1.0, 0.035, 0.03), 0.6, glow=0.95), Matrix.Identity(4), False)
    inner = []
    for i in range(n + 1):
        u = i / n * 2 - 1
        w = wide * 0.34 * (1 - abs(u) ** 1.4)
        y = bow * (1 - u * u)
        for h in (y + w * 0.5, y - w * 0.5):
            x = u * long * 0.86
            inner.append((mid[0] + x * c - h * s, depth - 0.02, mid[1] + x * s + h * c))
    mesh(inner, f, mat("Hot", (1, 0.8, 0.74), 0.6, glow=1.0), Matrix.Identity(4), False)


def molt():
    # the plates stay behind, grey and hollow, and what was in them slips out raw
    c = curve([(-0.5, 0.3, -0.98), (-0.72, 0.3, -0.5), (-0.62, 0.3, 0.05), (-0.3, 0.3, 0.42)], 6)
    for i in range(5):
        d = c[i + 1] - c[i]
        plate((c[i] + c[i + 1]) / 2, d, V((-d.z, 0, d.x)), 0.3 - 0.01 * i, d.length * 1.05, True, False)
    way = curve([(-0.34, 0.1, 0.38), (0.02, 0, 0.72), (0.42, -0.1, 0.62), (0.56, -0.15, 0.2), (0.3, -0.2, -0.12)], 25)
    for i in range(24):
        d = way[i + 1] - way[i]
        r = 0.125 - 0.0018 * i + 0.014 * math.sin(i * 1.9)
        rings([(-d.length * 0.6, r * 0.9), (0, r), (d.length * 0.6, r * 0.9)], 16, flesh(), frame((way[i] + way[i + 1]) / 2, d, V((-d.z, 0, d.x))))
    d = way[-1] - way[-3]
    blade(way[-1] - d * 0.2, d, V((-d.z, 0, d.x)), 0.7)


def reopen():
    # five cuts, and the point that opens them
    for i in range(5):
        slash((-0.4 + 0.2 * i, 0.3 - 0.15 * i), math.radians(50 + 5 * i), 0.6 - 0.05 * abs(i - 2), 0.15, 0.12, -0.1 if i != 2 else -0.5)
    tail([(0.95, 0.2, -0.95), (0.62, 0.2, -0.86), (0.36, 0.1, -0.5), (0.12, 0, -0.14)], 5, 0.17, 0.13, 1, 0.72)


def gallows():
    # a noose of plates hung from the top, and the point closing it
    tail([(0.1, 0.15, 0.98), (0.08, 0.15, 0.55), (0.02, 0.15, 0.2), (-0.42, 0.1, -0.12), (-0.5, 0, -0.56), (-0.05, -0.1, -0.84), (0.4, -0.15, -0.6), (0.44, -0.2, -0.22)], 13, 0.135, 0.125, -1, 0.6)


def sentence():
    # the blade over the mark
    blade((0, 0, 0.62), (0, 0, -1), (1, 0, 0), 1.12)
    tail([(0.55, 0.3, 0.98), (0.3, 0.25, 1.0), (0.1, 0.1, 0.86), (0.02, 0, 0.6)], 4, 0.19, 0.18, 1, 0)
    for k in range(7):
        a = math.radians(180 + 30 * k)
        long = 0.3 if k in (0, 3, 6) else 0.2
        slash((math.cos(a) * (long + 0.13), -0.5 + math.sin(a) * (long + 0.1)), a, long, 0.085, 0.03, 0.2)


if __name__ == "__main__":
    WORK, OUT = sys.argv[1:3]
    sheet = Image.new("RGBA", (1024, 256))
    for i, job in enumerate([molt, reopen, gallows, sentence]):
        p = os.path.join(WORK, job.__name__ + ".png")
        if os.environ.get("ONLY", job.__name__) == job.__name__:
            random.seed(4)
            reset()
            job()
            bpy.context.scene.render.filepath = p
            bpy.ops.render.render(write_still=True)
        im = Image.open(p).convert("RGBA").resize((256, 256), Image.LANCZOS)
        # a dark line round it, as the others have
        ink = Image.new("RGBA", im.size, (10, 6, 8, 0))
        ink.putalpha(im.getchannel("A").filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(1)))
        ink.alpha_composite(im)
        sheet.paste(ink, (256 * i, 0))
    os.makedirs(OUT, exist_ok=True)
    sheet.save(os.path.join(OUT, "HollowUiMoves5.png"))
