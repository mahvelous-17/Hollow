"""Hollow's shiftlock icon: a wet, slit-pupilled eye held by four bone talons, sculpted and rendered in Blender.

Writes assets/ui/shiftlock_atlas.png, a 4 x 4 sheet of 128 px cells that ShiftlockIcon stacks and moves:

    talon 1  talon 2  talon 3  talon 4      bone, at rest
    talon 1  talon 2  talon 3  talon 4      the same, blood-lit, faded in on a hit
    eye      eye hit  glow     ring
    burst

Every cell shows the same 40 x 40 unit window, so the parts line up when stacked.

    blender -b -P blender/shiftlock_icon.py            (or: python3 blender/shiftlock_icon.py)
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "ui")
TMP = os.environ.get("ICON_TMP", "/tmp/shiftlock_icon")
SPAN = 40.0  # units across a cell
CELL = 128
RENDER = 512
SAMPLES = int(os.environ.get("ICON_SAMPLES", "48"))
os.makedirs(OUT, exist_ok=True)
os.makedirs(TMP, exist_ok=True)


# ------------------------------------------------------------------ scene
def scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.samples = SAMPLES
    s.cycles.use_denoising = False
    s.cycles.max_bounces = 4
    s.render.film_transparent = True
    s.render.resolution_x = s.render.resolution_y = RENDER
    s.render.image_settings.color_mode = "RGBA"
    s.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    s.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.16, 0.19, 0.26, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.5
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = SPAN
    cam.location = (0, 0, 60)
    s.collection.objects.link(cam)
    s.camera = cam

    def area(name, at, size, power, color):
        l = bpy.data.lights.new(name, "AREA")
        l.size, l.energy, l.color = size, power, color
        o = bpy.data.objects.new(name, l)
        o.location = at
        o.rotation_euler = (Vector((0, 0, 0)) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
        s.collection.objects.link(o)

    area("key", (-22, 28, 30), 12, 21000, (1, 0.96, 0.9))
    area("rim", (30, -18, 9), 10, 16000, (0.55, 0.7, 1))
    area("blood", (-20, -30, 6), 12, 9000, (1, 0.12, 0.1))
    return s


def material(name, build):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n = m.node_tree.nodes
    build(m.node_tree, n["Principled BSDF"])
    return m


def bone(hit):
    """Ivory at the tip, raw red at the root (the "t" attribute runs 0 root to 1 tip), dark in the grooves."""

    def build(tree, bsdf):
        new, link = tree.nodes.new, tree.links.new
        t = new("ShaderNodeAttribute")
        t.attribute_name = "t"
        ramp = new("ShaderNodeValToRGB")
        e = ramp.color_ramp.elements
        if hit:
            e[0].position, e[0].color = 0.0, (0.03, 0.0, 0.002, 1)
            e[1].position, e[1].color = 1.0, (1.0, 0.22, 0.12, 1)
            mid = e.new(0.4)
            mid.color = (0.42, 0.003, 0.012, 1)
        else:
            e[0].position, e[0].color = 0.02, (0.16, 0.004, 0.01, 1)
            e[1].position, e[1].color = 1.0, (0.95, 0.92, 0.84, 1)
            mid = e.new(0.24)
            mid.color = (0.52, 0.24, 0.17, 1)
            mid = e.new(0.42)
            mid.color = (0.80, 0.73, 0.60, 1)
        link(t.outputs["Fac"], ramp.inputs[0])
        groove = new("ShaderNodeAttribute")
        groove.attribute_name = "groove"
        mix = new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        link(groove.outputs["Fac"], mix.inputs[0])
        link(ramp.outputs[0], mix.inputs[6])
        mix.inputs[7].default_value = (0.16, 0.05, 0.05, 1)
        link(mix.outputs[2], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.28 if hit else 0.34
        bsdf.inputs["Coat Weight"].default_value = 1.0 if hit else 0.5
        bsdf.inputs["Coat Roughness"].default_value = 0.08
        if hit:
            link(ramp.outputs[0], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = 0.5

    return material("bone_hit" if hit else "bone", build)


def mesh(name, verts, faces, mat, attrs):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    for key, values in attrs.items():
        a = me.attributes.new(key, "FLOAT", "POINT")
        a.data.foreach_set("value", values)
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def sweep(name, spine, radius, mat, flat=1.0, ridges=0, seed=0.0, tilt=0.0):
    """A horn: circles of radius(u) along spine(u), with lengthwise ridges and growth rings."""
    rings, sides = 120, 40
    verts, faces, ts, grooves = [], [], [], []
    for i in range(rings + 1):
        u = i / rings
        p = Vector(spine(u))
        d = (Vector(spine(min(1, u + 0.004))) - Vector(spine(max(0, u - 0.004)))).normalized()
        across = d.cross(Vector((0, 0, 1))).normalized()
        up = across.cross(d).normalized()
        r = max(radius(u), 0.02)
        for k in range(sides):
            a = 2 * math.pi * k / sides + tilt
            ridge = math.cos(a * ridges + 2.2 * noise.noise(Vector((u * 5, seed, a)))) if ridges else 0
            growth = noise.noise(Vector((u * 26, seed + 3, math.cos(a) * 0.6)))
            rough = noise.noise(Vector((u * 9, math.cos(a) * 1.5, math.sin(a) * 1.5 + seed)))
            rr = r * (1 + 0.07 * ridge * (1 - u) ** 0.4 + 0.07 * growth * (1 - u) + 0.08 * rough)
            verts.append(p + across * rr * math.cos(a) + up * rr * flat * math.sin(a))
            ts.append(u)
            grooves.append(min(1, max(0, -ridge * 0.75) * (1 - u) + max(0, -growth * 1.6) * (1 - u) ** 0.7))
    for i in range(rings):
        for k in range(sides):
            a, b = i * sides + k, i * sides + (k + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    faces.append(tuple(range(sides - 1, -1, -1)))
    return mesh(name, verts, faces, mat, {"t": ts, "groove": grooves})


# ------------------------------------------------------------------ the parts
def talon(i, hit):
    start = math.radians(152 - 90 * i)

    def spine(u):
        # sweeps clockwise round the eye, and the tip hooks in towards it
        a = start - math.radians(82) * u
        r = 15.6 + 1.2 * math.sin(math.pi * u) - 4.2 * u**2.6
        return (r * math.cos(a), r * math.sin(a), 1.5 * math.sin(math.pi * u) + 1.5 * u)

    def radius(u):
        # a torn point at the root, thickest a third of the way along, then a long taper to a needle
        return 2.35 * min(1, u / 0.3) ** 0.62 * (1 - u) ** 0.66

    return sweep(f"talon{i}", spine, radius, bone(hit), flat=0.85, ridges=5, seed=i * 7.3)


HALF = 10.6  # half the width of the eye opening


def lid_y(x, side):
    """Height of the opening's edge at x: a slanted almond, fuller towards the inner corner."""
    u = (x + HALF) / (2 * HALF)
    u = min(1, max(0, u if side > 0 else 1 - u))
    return side * 5.5 * math.sin(math.pi * u**0.85) ** 0.92 + 0.13 * x


def lid(side, hit):
    def spine(u):
        # past the outer corner each lid runs on to a point, so the two cross like blades
        x = side * (-HALF - 0.4 + (2 * HALF + 4.6) * u)
        inside = min(HALF, max(-HALF, x))
        past = max(0, abs(x) - HALF)
        y = lid_y(inside, side) + side * 0.75 * math.sin(math.pi * min(1, u * 1.1)) - side * 0.16 * past**1.5
        return (x, y, 3.4 + 1.8 * math.sin(math.pi * min(1, u)))

    def radius(u):
        return 1.35 * math.sin(math.pi * min(1, (u + 0.03) / 1.03) ** 0.8) ** 0.7 + 0.05

    o = sweep(f"lid{side}", spine, radius, bone(False), flat=0.9, ridges=3, seed=20 + side)
    # lids are bone all along, only a little raw at the start
    values = [0.3 + 0.62 * min(1, k / len(o.data.vertices) * 2.2) for k in range(len(o.data.vertices))]
    o.data.attributes["t"].data.foreach_set("value", values)
    return o


def iris_texture(hit):
    """The front of the eye, painted: veined sclera, fibrous iris, slit pupil."""
    n = 1024
    y, x = np.mgrid[0:n, 0:n]
    x = (x + 0.5) / n * 24 - 12
    y = (y + 0.5) / n * 24 - 12
    r, a = np.hypot(x, y), np.arctan2(y, x)
    rng = np.random.default_rng(4)

    def smooth(e0, e1, v):
        t = np.clip((v - e0) / (e1 - e0), 0, 1)
        return t * t * (3 - 2 * t)

    def mix(c, new, w):
        return c + (np.array(new) - c) * w[..., None]

    img = np.ones((n, n, 3)) * np.array([0.20, 0.135, 0.125])
    # veins creep in from the rim
    veins = np.zeros((n, n))
    for _ in range(70):
        a0, w, f, p = rng.uniform(-np.pi, np.pi), rng.uniform(0.05, 0.12), rng.uniform(0.9, 2), rng.uniform(0, 6)
        reach = rng.uniform(5.2, 6.6)
        line = a0 + 0.10 * np.sin(r * f + p) + 0.04 * np.sin(r * f * 2.7 + p * 2)
        d = np.abs(np.angle(np.exp(1j * (a - line)))) * r
        veins = np.maximum(veins, np.exp(-((d / w) ** 2)) * smooth(reach, reach + 2.5, r))
    img = mix(img, [0.30, 0.004, 0.008], 0.95 * veins)
    img = mix(img, [0.05, 0.004, 0.006], 0.9 * smooth(6.5, 10.5, r))
    R = 5.1
    fib = np.zeros((n, n))
    for f in (23, 41, 67, 109):
        fib += np.sin(a * f + rng.uniform(0, 6) + 1.6 * np.sin(r * rng.uniform(0.8, 1.8) + rng.uniform(0, 6))) / 4
    fib = 0.5 + 0.5 * np.clip(fib * 1.5, -1, 1)
    dark, mid, hot = (0.10, 0.0, 0.004), (0.72, 0.018, 0.02), (1.0, 0.33, 0.06)
    iris = np.ones((n, n, 3)) * np.array(mid)
    iris = mix(iris, dark, 0.62 * (1 - fib))
    iris = mix(iris, hot, (0.75 if hit else 0.5) * fib * smooth(4.0, 1.2, r))
    iris = mix(iris, (0.03, 0, 0), smooth(R - 1.3, R - 0.1, r))
    inside = smooth(R + 0.2, R - 0.2, r)
    img = img * (1 - inside[..., None]) + iris * inside[..., None]
    if hit:  # wide open
        pupil = smooth(0.25, -0.25, (np.hypot(x / 2.5, y / 3.9) - 1) * 2.5)
    else:
        pupil = smooth(0.18, -0.18, np.abs(x) - 1.05 * np.clip(1 - (y / 4.6) ** 2, 0, None))
    img = mix(img, (0.002, 0, 0.001), pupil)
    # the upper lid's shadow falls across the top of the eye
    edge = 5.5 * np.sin(np.pi * np.clip((x + HALF) / (2 * HALF), 0, 1) ** 0.85) ** 0.92 + 0.13 * x
    img = img * (0.22 + 0.78 * smooth(0.2, 3.2, edge - y))[..., None]
    im = bpy.data.images.new("iris", n, n, float_buffer=True)
    im.colorspace_settings.name = "Non-Color"  # the numbers above are already linear
    im.pixels.foreach_set(np.dstack([img, np.ones((n, n))]).astype(np.float32).ravel())
    im.pack()
    return im


def eyeball(hit):
    def build(tree, bsdf):
        new, link = tree.nodes.new, tree.links.new
        tex = new("ShaderNodeTexImage")
        tex.image = iris_texture(hit)
        uv = new("ShaderNodeUVMap")
        link(uv.outputs[0], tex.inputs[0])
        link(tex.outputs[0], bsdf.inputs["Base Color"])
        link(tex.outputs[0], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 1.6 if hit else 0.6
        bsdf.inputs["Roughness"].default_value = 0.35
        bsdf.inputs["Coat Weight"].default_value = 1
        bsdf.inputs["Coat Roughness"].default_value = 0.03

    cols, rows = 96, 48
    verts, faces = [], []
    for j in range(rows + 1):
        for i in range(cols + 1):
            x = -HALF + 2 * HALF * i / cols
            lo, hi = lid_y(x, -1), lid_y(x, 1)
            y = lo + (hi - lo) * j / rows
            verts.append((x, y, math.sqrt(max(0, 13**2 - x * x - y * y)) - 9.6))
    for j in range(rows):
        for i in range(cols):
            a = j * (cols + 1) + i
            faces.append((a, a + 1, a + cols + 2, a + cols + 1))
    o = mesh("eyeball", verts, faces, material("eye", build), {})
    layer = o.data.uv_layers.new(name="UVMap")
    for loop in o.data.loops:
        v = o.data.vertices[loop.vertex_index].co
        layer.data[loop.index].uv = (v.x / 24 + 0.5, v.y / 24 + 0.5)
    return o


# ------------------------------------------------------------------ pictures
def render(name, build):
    s = scene()
    build()
    s.render.filepath = os.path.join(TMP, name + ".png")
    bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(s.render.filepath)
    px = np.empty(RENDER * RENDER * 4, np.float32)
    im.pixels.foreach_get(px)
    return px.reshape(RENDER, RENDER, 4)[::-1].copy()


def blur(a, radius):
    """Gaussian on a square array, radius in pixels."""
    n = a.shape[0]
    k = np.exp(-0.5 * (np.arange(-int(3 * radius), int(3 * radius) + 1) / radius) ** 2)
    k /= k.sum()
    pad = len(k) // 2
    for axis in (0, 1):
        p = np.pad(a, [(pad, pad) if ax == axis else (0, 0) for ax in (0, 1)])
        a = np.apply_along_axis(lambda v: np.convolve(v, k, "valid"), axis, p)
    return a[:n, :n]


def shrink(px):
    """Average down to a cell, weighting colour by alpha, and carry colour out under the clear pixels."""
    f = RENDER // CELL
    pre = np.dstack([px[..., :3] * px[..., 3:], px[..., 3]])
    pre = pre.reshape(CELL, f, CELL, f, 4).mean((1, 3))
    a = pre[..., 3:]
    return np.dstack([np.where(a > 0.004, pre[..., :3] / np.maximum(a, 0.004), 0), a[..., 0]])


def shadowed(px, strength=0.8, radius=5.0):
    """Lay the part over its own soft dark edge, so it reads on a bright wall too."""
    edge = np.clip(blur(px[..., 3], radius) * 1.7, 0, 1) * strength
    a = px[..., 3] + edge * (1 - px[..., 3])
    ink = np.array([0.02, 0.015, 0.03])
    rgb = (px[..., :3] * px[..., 3:] + ink * (edge * (1 - px[..., 3]))[..., None]) / np.maximum(a, 1e-4)[..., None]
    return np.dstack([rgb, a])


def flat(color, alpha):
    return np.dstack([np.ones((RENDER, RENDER, 3)) * np.array(color), np.clip(alpha, 0, 1)])


def painted():
    y, x = np.mgrid[0:RENDER, 0:RENDER]
    x, y = (x + 0.5) / RENDER * SPAN - 20, (y + 0.5) / RENDER * SPAN - 20
    r, a = np.hypot(x, y), np.arctan2(y, x)
    glow = np.exp(-((r / 8.5) ** 2)) * 0.85
    glow *= np.clip((20 - r) / 5, 0, 1)
    # a shock ring: a sharp front with a soft tail inside, uneven round its edge
    wob = 0.25 * np.sin(a * 7 + 1) + 0.18 * np.sin(a * 13 + 4)
    front = 17.6 + wob
    ring = np.exp(-(((r - front) / 0.38) ** 2)) + 0.45 * np.exp(-np.clip(front - r, 0, None) / 1.5) * (r < front)
    ring *= 0.72 + 0.28 * np.sin(a * 3 + 0.6)
    # a burst: fine torn streaks of different lengths
    rng = np.random.default_rng(11)
    burst = np.zeros_like(r)
    for i in range(30):
        a0 = (i + rng.uniform(-0.35, 0.35)) / 30 * 2 * np.pi
        r0, length, width = rng.uniform(7, 10), rng.uniform(3, 9.5), rng.uniform(0.22, 0.6)
        u = np.clip((r - r0) / length, 0, 1)
        d = np.abs(np.angle(np.exp(1j * (a - a0)))) * r
        w = width * np.sin(np.pi * u**0.6) + 1e-3
        burst = np.maximum(burst, np.clip((w - d) / 0.12 + 0.5, 0, 1) * (u > 0) * (u < 1))
    return flat((0.85, 0.05, 0.05), glow), flat((1, 1, 1), ring), flat((1, 1, 1), burst)


def main():
    cells = []
    for hit in (False, True):
        for i in range(4):
            cells.append(shadowed(render(f"talon{i}{hit}", lambda: talon(i, hit))))
    for hit in (False, True):
        cells.append(shadowed(render(f"eye{hit}", lambda: (eyeball(hit), lid(1, hit), lid(-1, hit)))))
    cells += painted()
    big = np.zeros((RENDER, RENDER, 4))  # a large still for people to look at
    for c in cells[:4] + [cells[8]]:
        a = c[..., 3:] + big[..., 3:] * (1 - c[..., 3:])
        big[..., :3] = (c[..., :3] * c[..., 3:] + big[..., :3] * big[..., 3:] * (1 - c[..., 3:])) / np.maximum(a, 1e-4)
        big[..., 3:] = a
    sheet = np.zeros((CELL * 4, CELL * 4, 4))
    for k, c in enumerate(cells):
        j, i = divmod(k, 4)
        sheet[j * CELL : (j + 1) * CELL, i * CELL : (i + 1) * CELL] = shrink(c)
    for name, px in (("shiftlock_atlas", sheet), ("shiftlock_big", big)):
        n = px.shape[0]
        im = bpy.data.images.new(name, n, n, alpha=True)
        im.pixels.foreach_set(np.clip(px[::-1], 0, 1).astype(np.float32).ravel())
        im.filepath_raw = os.path.join(OUT if "atlas" in name else TMP, name + ".png")
        im.file_format = "PNG"
        im.save()


main()
