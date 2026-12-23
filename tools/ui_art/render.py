"""Renders the 3D parts of the Hollow interface art: ability icons, the portrait ring and the menu backdrop.

    python tools/ui_art/render.py OUT_DIR [name ...]        (needs the bpy package)

Every subject is built from the same two kagune the game has: Marrow (glossy crimson muscle with bone
barbs) and Myriad (black-violet plates over glowing flesh, with blades). compose.py adds the ink.
Everything lies near the XZ plane, seen from -Y, inside -1..1.
"""
import math
import os
import random
import sys

import bpy
from mathutils import Vector

OUT = sys.argv[1]
ONLY = sys.argv[2:]


def reset(size, samples, ortho=2.2, width=None):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.samples = samples
    s.cycles.use_denoising = True
    s.render.film_transparent = True
    s.render.resolution_x = width or size
    s.render.resolution_y = size
    s.view_settings.view_transform = "AgX"
    s.view_settings.look = "AgX - High Contrast"
    s.render.image_settings.color_mode = "RGBA"
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = ortho
    cam.location = (0, -8, 0)
    cam.rotation_euler = (math.pi / 2, 0, 0)
    s.collection.objects.link(cam)
    s.camera = cam
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.055, 0.08, 1)
    s.world = world


def light(loc, power, size, color, target=(0, 0, 0)):
    d = bpy.data.lights.new("L", "AREA")
    d.energy, d.size, d.color = power, size, color
    o = bpy.data.objects.new("L", d)
    o.location = loc
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(o)


def studio():
    light((-3, -4, 4), 330, 1.2, (1, 0.97, 0.93))
    light((3.5, 2.5, 1.5), 700, 1.5, (1, 0.12, 0.1))
    light((-3, 3, -2), 260, 1.5, (0.45, 0.6, 1))


def material(name, color, rough, metal=0.0, coat=0.0, emit=None, bump=0.0, scale=14.0, dark=None):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    b = n["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Coat Roughness"].default_value = 0.08
    if emit:
        b.inputs["Emission Color"].default_value = (*emit[0], 1)
        b.inputs["Emission Strength"].default_value = emit[1]
    if bump:
        noise = n.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = scale
        noise.inputs["Detail"].default_value = 6
        bn = n.new("ShaderNodeBump")
        bn.inputs["Strength"].default_value = bump
        bn.inputs["Distance"].default_value = 0.03
        l.new(noise.outputs["Fac"], bn.inputs["Height"])
        l.new(bn.outputs["Normal"], b.inputs["Normal"])
        if dark:
            ramp = n.new("ShaderNodeValToRGB")
            ramp.color_ramp.elements[0].position = 0.35
            ramp.color_ramp.elements[0].color = (*dark, 1)
            ramp.color_ramp.elements[1].position = 0.65
            ramp.color_ramp.elements[1].color = (*color, 1)
            l.new(noise.outputs["Fac"], ramp.inputs["Fac"])
            l.new(ramp.outputs["Color"], b.inputs["Base Color"])
    return m


def flesh():
    return material("Flesh", (0.42, 0.004, 0.012), 0.24, coat=0.8, bump=0.35, dark=(0.12, 0.0, 0.006))


def bone():
    return material("Bone", (0.78, 0.7, 0.58), 0.38, coat=0.2, bump=0.25, dark=(0.4, 0.3, 0.22))


def plate():
    return material("Plate", (0.035, 0.022, 0.06), 0.27, metal=0.55, coat=0.7, bump=0.3, dark=(0.008, 0.006, 0.016))


def ember():
    return material("Ember", (0.5, 0.0, 0.0), 0.4, emit=((1, 0.012, 0.01), 0.9))


def spline(pts, n):
    """Catmull-Rom through pts."""
    p = [Vector(q) for q in pts]
    p = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]
    out = []
    segs = len(p) - 3
    for i in range(n):
        t = i / (n - 1) * segs
        k = min(int(t), segs - 1)
        t -= k
        a, b, c, d = p[k : k + 4]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t**3))
    return out


def tube(path, radius, mat, sides=20, flat=1.0):
    """radius(u, angle) with u in 0..1. The frame is carried along so it never flips."""
    verts, faces = [], []
    n = len(path)
    normal = Vector((0, -1, 0))
    for i, c in enumerate(path):
        t = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
        normal = (normal - t * normal.dot(t)).normalized()
        side = t.cross(normal)
        for k in range(sides):
            a = 2 * math.pi * k / sides
            r = radius(i / (n - 1), a)
            verts.append(c + (side * math.cos(a) + normal * math.sin(a) * flat) * r)
    for i in range(n - 1):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
    faces.append(tuple(range(sides)))
    faces.append(tuple(range((n - 1) * sides, n * sides)))
    me = bpy.data.meshes.new("Tube")
    me.from_pydata(verts, [], faces)
    me.materials.append(mat)
    me.shade_smooth()
    o = bpy.data.objects.new("Tube", me)
    bpy.context.scene.collection.objects.link(o)
    return o


def thorn(at, direction, length, r, bend=None, mat=None, flat=1.0):
    d = Vector(direction).normalized()
    bend = Vector(bend) if bend else Vector((0, 0, 0))
    a = Vector(at)
    path = spline([a, a + d * length * 0.5 + bend * length * 0.35, a + d * length * 0.85 + bend * length], 14)
    tube(path, lambda u, _: max(r * (1 - u) ** 0.8, 0.0015), mat or bone(), 12, flat)


def marrow(pts, r=0.13, tip=0.45, twist=5, barbs=0, tip_bend=None):
    """Two cords of muscle wound round each other, ending in a bone hook."""
    core = spline(pts, 160)
    n = len(core)
    for phase in (0, math.pi):
        path = []
        for i, c in enumerate(core):
            u = i / (n - 1)
            t = (core[min(i + 1, n - 1)] - core[max(i - 1, 0)]).normalized()
            nrm = (Vector((0, -1, 0)) - t * t.y * -1).normalized()
            side = t.cross(nrm)
            a = phase + u * twist * 2 * math.pi
            path.append(c + (side * math.cos(a) + nrm * math.sin(a)) * r * 0.52 * (1 - 0.62 * u))
        tube(path, lambda u, a: r * 0.72 * (1 - 0.62 * u) * (1 + 0.09 * math.sin(u * 120) ** 3), flesh(), 24)
    end = (core[-1] - core[-6]).normalized()
    thorn(core[-1] - end * 0.05, end, tip, r * 0.5, tip_bend)
    for b in range(barbs):
        u = 0.3 + 0.6 * b / max(barbs - 1, 1)
        i = int(u * (n - 1))
        t = (core[i + 1] - core[i - 1]).normalized()
        side = t.cross(Vector((0, -1, 0))) * (1 if b % 2 else -1)
        thorn(core[i] + side * r * 0.5, side + t * 0.7, r * 2.1 * (1 - 0.4 * u), r * 0.2)


def myriad(pts, r=0.15, count=9, blades=0.42, tip=0.5, tip_bend=None, sides=(1, -1), taper=0.5):
    """Overlapping plates over glowing flesh, a pair of blades under each, a spear at the end."""
    core = spline(pts, count * 24)
    n = len(core)
    tube(core, lambda u, a: r * 0.72 * (1 - taper * u), ember(), 16)
    for k in range(count):
        a, b = int(k * n / count), min(int((k + 0.97) * n / count), n - 1)
        seg = core[a : b + 1]
        size = 1 - taper * k / count
        tube(seg, lambda u, _, s=size: r * s * (0.8 + 0.42 * u**1.6), plate(), 18, 0.85)
        mid = seg[len(seg) // 2]
        t = (seg[-1] - seg[0]).normalized()
        for sg in sides:
            side = t.cross(Vector((0, -1, 0))) * sg
            thorn(mid + side * r * size * 0.75, side + t * 0.35, blades * size, r * 0.36 * size, t * 0.42 - side * 0.12, plate(), 0.35)
    end = (core[-1] - core[-6]).normalized()
    thorn(core[-1] - end * 0.04, end, tip, r * 0.55, tip_bend, plate(), 0.5)


def icon_lash():
    marrow([(-1.15, 0, -0.95), (-0.72, -0.1, -0.1), (0.0, -0.1, 0.42), (0.62, 0, 0.28), (0.72, 0, -0.12)], 0.2, 0.55, 4, 5, (-0.5, 0, -0.1))


def icon_skewer():
    d = Vector((1, 0, 1)).normalized()
    s = Vector((1, 0, -1)).normalized()
    for g in (1, -1):
        pts = []
        for i in range(9):
            u = i / 8
            a = u * 2.6 * math.pi
            pts.append(d * (-1.55 + 1.95 * u) + s * g * math.cos(a) * 0.3 * (1 - 0.75 * u) + Vector((0, g * math.sin(a) * 0.25, 0)))
        marrow(pts, 0.17, 0.2, 4)
    thorn(d * 0.25, d, 0.98, 0.17, None, None, 0.6)
    for g in (1, -1):
        thorn(d * 0.42 + s * g * 0.08, s * g - d * 0.75, 0.42, 0.06)


def icon_rend():
    # two tails closing from both sides, each ending in one long blade
    for g in (1, -1):
        y = 0.25 * g
        myriad([(g * -1.1, y, -1.15), (g * -0.98, y, -0.2), (g * -0.55, y, 0.42), (g * -0.02, y, 0.52)], 0.2, 7, 0.34, 0.1, None, (g,))
        thorn((g * -0.06, y, 0.53), (g * 0.9, 0, -0.35), 1.25, 0.17, (g * -0.12, 0, -0.5), plate(), 0.45)


def icon_burrow():
    myriad([(-1.25, 0.1, 0.25), (-0.85, 0.1, 0.72), (-0.4, 0.1, 0.45), (-0.32, 0.1, -0.5)], 0.17, 7, 0.36, 0.1)
    random.seed(4)
    for i in range(7):
        x = 0.0 + i * 0.15
        lean = (x - 0.45) * 0.9
        thorn((x, random.uniform(-0.25, 0.2), -0.6), (lean, 0, 1), 0.95 - abs(x - 0.45) * 0.6 + random.uniform(-0.1, 0.12), 0.095, (-lean * 1.1, 0, 0), plate(), 0.7)
    rock = material("Rock", (0.03, 0.03, 0.035), 0.75, bump=0.8, scale=5)
    for i in range(26):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=random.uniform(0.06, 0.2), location=(random.uniform(-0.75, 1.15), random.uniform(-0.4, 0.3), random.uniform(-0.78, -0.52)), rotation=(random.random() * 3, random.random() * 3, 0))
        bpy.context.object.data.materials.append(rock)
    bpy.ops.mesh.primitive_plane_add(size=1.6, location=(0.4, 0.2, -0.66))
    bpy.context.object.data.materials.append(ember())


def coil(r0, r1, turns, z0=0.0, n=40, phase=0.0, squash=1.0):
    return [(math.cos(phase + u * turns * 2 * math.pi) * (r0 + (r1 - r0) * u), -0.5 * u, math.sin(phase + u * turns * 2 * math.pi) * (r0 + (r1 - r0) * u) * squash + z0) for u in (i / (n - 1) for i in range(n))]


def icon_carapace():
    myriad(coil(0.84, 0.16, 2.15, 0, 40, -2.2), 0.23, 20, 0.36, 0.2, None, (1,), 0.45)


def icon_block():
    # the tendrils wound into a round shield, bone points outward
    marrow(coil(0.7, 0.12, 2.2, 0, 40, -1.2), 0.25, 0.15, 12)
    for k in range(9):
        a = 2 * math.pi * k / 9 + 0.2
        d = Vector((math.cos(a), 0, math.sin(a)))
        thorn(d * 0.72 + Vector((0, 0.15, 0)), d, 0.36, 0.085, (-d.z * 0.3, 0, d.x * 0.3))


def icon_draw():
    for g in (1, -1):
        marrow([(g * 0.06, 0, -0.95), (g * 0.5, 0, -0.35), (g * 0.78, 0, 0.25), (g * 0.42, 0, 0.62)], 0.19, 0.5, 4, 4, (g * -0.35, 0, -0.35))
        marrow([(g * 0.03, 0.2, -0.95), (g * 0.2, 0.2, -0.3), (g * 0.3, 0.2, 0.2), (g * 0.08, 0.2, 0.5)], 0.14, 0.42, 4, 0, (g * -0.1, 0, 0.0))


def ring():
    lac = material("Lacquer", (0.006, 0.006, 0.009), 0.16, coat=1)
    circle = lambda r, wob=0, ph=0.0, y=0: [Vector((math.cos(a) * (r + wob * math.cos(9 * a + ph)), y + wob * math.sin(9 * a + ph), math.sin(a) * (r + wob * math.cos(9 * a + ph)))) for a in (2 * math.pi * i / 480 for i in range(481))]
    tube(circle(0.8), lambda u, a: 0.075, lac, 20, 1)
    tube(circle(0.715), lambda u, a: 0.018, bone(), 12)
    for ph in (0, math.pi):
        tube(circle(0.83, 0.075, ph), lambda u, a: 0.042 * (1 + 0.1 * math.sin(u * 900)), flesh(), 16)
    for deg, ln in ((214, 0.3), (226, 0.42), (238, 0.3), (34, 0.3), (46, 0.42), (58, 0.3)):
        a = math.radians(deg)
        d = Vector((math.cos(a), 0, math.sin(a)))
        thorn(d * 0.82, d, ln, 0.05, Vector((-d.z, 0, d.x)) * 0.25)


def spread():
    """Four tendrils opening from one spine: the backdrop for the player's own character in the menu."""
    for g in (1, -1):
        marrow([(g * 0.02, 0.1, -0.45), (g * 0.75, -0.3, -0.35), (g * 1.3, -0.2, 0.35), (g * 1.08, 0, 1.12), (g * 0.66, 0, 1.2)], 0.18, 0.55, 5, 5, (g * -0.2, 0, -0.45))
        marrow([(g * 0.02, 0.1, -0.6), (g * 0.8, -0.4, -0.85), (g * 1.55, -0.3, -0.6), (g * 1.85, 0, 0.1)], 0.15, 0.5, 5, 3, (g * -0.4, 0, 0.2))


JOBS = {n[5:]: f for n, f in list(globals().items()) if n.startswith("icon_")}


def shoot(name):
    if name == "spread":
        reset(1024, 56, 4.4, 1408)
        light((-3, -4, 4), 60, 2, (0.8, 0.88, 1))
        light((2.6, 3, 2.5), 1500, 1.2, (1, 0.1, 0.09))
        light((-2.6, 3, 2.5), 900, 1.2, (0.6, 0.75, 1))
        light((0, -5, -3), 110, 1.5, (1, 0.25, 0.2))
        spread()
        bpy.context.scene.camera.location.z = 0.2
    elif name == "ring":
        reset(768, 64, 2.45)
        studio()
        ring()
    else:
        reset(512, 48, 2.0)
        studio()
        JOBS[name]()
    bpy.context.scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)


for job in ONLY or [*JOBS, "ring", "spread"]:
    shoot(job)
