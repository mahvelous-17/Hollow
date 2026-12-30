"""Hollow's shiftlock icon: a wet, slit-pupilled eye ringed by four kagune tendrils with bone hooks.

Writes assets/ui/shiftlock_atlas.png, a 4 x 4 sheet of 256 px cells that ShiftlockIcon stacks and moves:

    tendril 1  tendril 2  tendril 3  tendril 4      at rest
    tendril 1  tendril 2  tendril 3  tendril 4      the same, lit from inside, faded in on a hit
    eyeball    iris       iris hit   lids           the iris slides between the eyeball and the lids
    glow       ring       burst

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
CELL = 256
RENDER = 1024
SAMPLES = int(os.environ.get("ICON_SAMPLES", "40"))
os.makedirs(OUT, exist_ok=True)
os.makedirs(TMP, exist_ok=True)


# ------------------------------------------------------------------ scene
def scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.samples = SAMPLES
    s.cycles.use_denoising = True
    s.cycles.denoiser = "OPENIMAGEDENOISE"
    s.cycles.max_bounces = 6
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
    area("rim", (30, -18, 9), 7, 22000, (0.55, 0.7, 1))
    area("blood", (-20, -30, 6), 12, 9000, (1, 0.12, 0.1))
    return s


def material(name, build):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n = m.node_tree.nodes
    build(m.node_tree, n["Principled BSDF"])
    return m


def relief(tree, bsdf, scale, strength, stretch=(1, 1, 1)):
    """Fine bumps, so the light breaks up on the surface."""
    new, link = tree.nodes.new, tree.links.new
    where = new("ShaderNodeTexCoord")
    size = new("ShaderNodeMapping")
    size.inputs["Scale"].default_value = stretch
    link(where.outputs["Object"], size.inputs[0])
    grain = new("ShaderNodeTexNoise")
    grain.inputs["Scale"].default_value = scale
    grain.inputs["Detail"].default_value = 6
    link(size.outputs[0], grain.inputs["Vector"])
    bump = new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = strength
    bump.inputs["Distance"].default_value = 0.5
    link(grain.outputs[0], bump.inputs["Height"])
    link(bump.outputs[0], bsdf.inputs["Normal"])
    return grain


def bone(hit):
    """Ivory at the tip, stained at the root ("t" runs 0 root to 1 tip), with dark grooves and hairline cracks."""

    def build(tree, bsdf):
        new, link = tree.nodes.new, tree.links.new
        t = new("ShaderNodeAttribute")
        t.attribute_name = "t"
        ramp = new("ShaderNodeValToRGB")
        e = ramp.color_ramp.elements
        e[0].position, e[0].color = 0.0, (0.10, 0.004, 0.008, 1)
        e[1].position, e[1].color = 1.0, (0.96, 0.92, 0.82, 1)
        e.new(0.16).color = (0.36, 0.10, 0.06, 1)
        e.new(0.36).color = (0.74, 0.62, 0.46, 1)
        link(t.outputs["Fac"], ramp.inputs[0])
        groove = new("ShaderNodeAttribute")
        groove.attribute_name = "groove"
        stain = new("ShaderNodeMix")
        stain.data_type, stain.blend_type = "RGBA", "MULTIPLY"
        link(groove.outputs["Fac"], stain.inputs[0])
        link(ramp.outputs[0], stain.inputs[6])
        stain.inputs[7].default_value = (0.20, 0.07, 0.05, 1)
        crack = new("ShaderNodeTexVoronoi")
        crack.feature = "DISTANCE_TO_EDGE"
        crack.inputs["Scale"].default_value = 0.42
        thin = new("ShaderNodeMapRange")
        thin.inputs["From Max"].default_value = 0.035
        thin.inputs["To Min"].default_value = 0.75
        thin.inputs["To Max"].default_value = 0.0
        link(crack.outputs["Distance"], thin.inputs["Value"])
        lines = new("ShaderNodeMix")
        lines.data_type = "RGBA"
        link(thin.outputs[0], lines.inputs[0])
        link(stain.outputs[2], lines.inputs[6])
        lines.inputs[7].default_value = (0.10, 0.02, 0.02, 1)
        link(lines.outputs[2], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.3
        bsdf.inputs["Coat Weight"].default_value = 0.7
        bsdf.inputs["Coat Roughness"].default_value = 0.1
        relief(tree, bsdf, 1.1, 0.2)
        if hit:
            bsdf.inputs["Emission Color"].default_value = (1, 0.05, 0.03, 1)
            bsdf.inputs["Emission Strength"].default_value = 0.5

    return material("bone_hit" if hit else "bone", build)


def flesh(hit):
    """Wet red strands, black in the gaps. On a hit they burn from inside."""

    def build(tree, bsdf):
        new, link = tree.nodes.new, tree.links.new
        grain = relief(tree, bsdf, 0.7, 0.28)
        ramp = new("ShaderNodeValToRGB")
        e = ramp.color_ramp.elements
        e[0].position, e[1].position = 0.35, 0.68
        if hit:
            e[0].color, e[1].color = (0.34, 0.0, 0.006, 1), (1.0, 0.045, 0.03, 1)
        else:
            e[0].color, e[1].color = (0.10, 0.0, 0.006, 1), (0.62, 0.012, 0.022, 1)
        link(grain.outputs[0], ramp.inputs[0])
        link(ramp.outputs[0], bsdf.inputs["Base Color"])
        link(ramp.outputs[0], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 0.75 if hit else 0.12
        bsdf.inputs["Roughness"].default_value = 0.22
        bsdf.inputs["Coat Weight"].default_value = 1.0
        bsdf.inputs["Coat Roughness"].default_value = 0.05

    return material("flesh_hit" if hit else "flesh", build)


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


def sweep(name, spine, radius, mat, flat=1.0, ridges=0, seed=0.0, edge=2.0):
    """A horn: rounds of radius(u) along spine(u), with lengthwise ridges and growth rings.

    edge 2 is round in section; towards 1 it turns into a blade with a ridge facing the camera."""
    rings, sides = 200, 64
    verts, faces, ts, grooves = [], [], [], []
    for i in range(rings + 1):
        u = i / rings
        p = Vector(spine(u))
        d = (Vector(spine(min(1, u + 0.004))) - Vector(spine(max(0, u - 0.004)))).normalized()
        across = d.cross(Vector((0, 0, 1))).normalized()
        up = across.cross(d).normalized()
        r = max(radius(u), 0.02)
        for k in range(sides):
            a = 2 * math.pi * k / sides
            ridge = math.cos(a * ridges + 2.2 * noise.noise(Vector((u * 5, seed, a)))) if ridges else 0
            growth = noise.noise(Vector((u * 26, seed + 3, math.cos(a) * 0.6)))
            rough = noise.noise(Vector((u * 9, math.cos(a) * 1.5, math.sin(a) * 1.5 + seed)))
            rr = r * (1 + 0.05 * ridge * (1 - u) ** 0.4 + 0.05 * growth * (1 - u) + 0.05 * rough)
            rr /= (abs(math.cos(a)) ** edge + abs(math.sin(a)) ** edge) ** (1 / edge)
            verts.append(p + across * rr * math.cos(a) + up * rr * flat * math.sin(a))
            ts.append(u)
            grooves.append(min(1, max(0, -ridge * 0.75) * (1 - u) + max(0, -growth * 0.9) * (1 - u) ** 0.7))
    for i in range(rings):
        for k in range(sides):
            a, b = i * sides + k, i * sides + (k + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    faces.append(tuple(range(sides - 1, -1, -1)))
    return mesh(name, verts, faces, mat, {"t": ts, "groove": grooves})


# ------------------------------------------------------------------ the parts
def tendril(i, hit):
    start = math.radians(158 - 90 * i)
    seed = i * 7.3

    def path(u):
        # sweeps clockwise round the eye, and the hook at the end turns in towards it
        a = start - math.radians(92) * u
        r = 15.7 + 1.0 * math.sin(math.pi * u) - 5.0 * max(0, u - 0.35) ** 1.9
        return Vector((r * math.cos(a), r * math.sin(a), 1.2 * math.sin(math.pi * u)))

    # three strands braided round each other, thin at the root and gripping the bone at the far end
    until = 0.62
    for k in range(3):

        def strand(v, k=k):
            u = v * until
            d = (path(min(1, u + 0.01)) - path(max(0, u - 0.01))).normalized()
            across = d.cross(Vector((0, 0, 1))).normalized()
            up = across.cross(d)
            wide = 1.18 * min(1, (v + 0.02) / 0.4) ** 0.8 * (1 - 0.25 * max(0, v - 0.75) / 0.25)
            a = 2 * math.pi * k / 3 + v * 8.5 + seed
            return path(u) + across * wide * math.cos(a) + up * wide * math.sin(a)

        def thick(v):
            return 1.16 * min(1, (v + 0.01) / 0.35) ** 0.75 * (1 - max(0, v - 0.6) / 0.4) ** 0.45

        sweep(f"strand{i}{k}", strand, thick, flesh(hit), seed=seed + k)

    # the bone hook grows out of the braid
    def hook(v):
        return path(0.40 + 0.60 * v) + Vector((0, 0, 0.6))

    def hook_radius(v):
        return 2.45 * min(1, (v + 0.02) / 0.22) ** 0.5 * (1 - v) ** 0.72

    sweep(f"hook{i}", hook, hook_radius, bone(hit), flat=0.95, ridges=4, seed=seed + 5, edge=1.35)

    # thorns along the outside, leaning back
    for n, u in enumerate((0.17, 0.30, 0.44)):
        base = path(u)
        d = (path(u + 0.01) - path(u - 0.01)).normalized()
        out = Vector((base.x, base.y, 0)).normalized()
        long = (2.0, 2.7, 2.4)[n]

        def thorn(v, base=base, d=d, out=out, long=long):
            return base + out * (0.7 + long * v) - d * (1.5 * long * 0.5 * v * v) + Vector((0, 0, 0.8))

        sweep(f"thorn{i}{n}", thorn, lambda v: 0.78 * (1 - v) ** 0.8, bone(hit), seed=seed + n, edge=1.5)


HALF = 10.6  # half the width of the eye opening


def lid_y(x, side):
    """Height of the opening's edge at x: a slanted scowl, flat above and full below."""
    u = min(1, max(0, (x + HALF) / (2 * HALF)))
    if side > 0:
        y = 4.3 * math.sin(math.pi * u**0.72) ** 0.8
    else:
        y = -4.9 * math.sin(math.pi * u**1.15) ** 0.95
    return y + 0.17 * x


def lids():
    for side in (1, -1):
        long = 6.2 if side > 0 else 4.0

        def spine(u, side=side, long=long):
            # past its far corner each lid runs on to a point, so the two cross like blades
            x = side * (-HALF - 0.6 + (2 * HALF + 0.6 + long) * u)
            inside = min(HALF, max(-HALF, x))
            past = max(0, side * x - HALF)
            y = lid_y(inside, side) + side * (1.0 * math.sin(math.pi * min(1, u * 1.15)) ** 0.7 if u < 0.87 else 0)
            return (x, y + side * (0.10 * past - 0.10 * past**1.6), 3.6 + 1.6 * math.sin(math.pi * u))

        def radius(u, side=side):
            heavy = 2.0 if side > 0 else 1.45
            return heavy * min(1, (u + 0.01) / 0.34) ** 0.75 * (1 - u) ** 0.62 * 1.18 + 0.03

        o = sweep(f"lid{side}", spine, radius, bone(False), flat=0.8, ridges=3, seed=20 + side, edge=1.3)
        n = len(o.data.vertices)
        o.data.attributes["t"].data.foreach_set("value", [0.2 + 0.8 * min(1, k / n * 1.7) for k in range(n)])

        # the wet red rim between bone and eye
        def rim(u, side=side):
            x = -HALF + 2 * HALF * u
            return (x, lid_y(x, side) - side * 0.05, 3.3 + 0.8 * math.sin(math.pi * u))

        sweep(f"rim{side}", rim, lambda u: 0.62 * math.sin(math.pi * min(1, max(0, u))) ** 0.5, flesh(False), seed=30 + side)


def eye_texture(part, hit):
    """The front of the eye, painted. part "ball" is the veined white, "iris" the fibrous iris and slit pupil."""
    n = 2048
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

    img = np.ones((n, n, 3)) * np.array([0.13, 0.07, 0.065])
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
    if part == "ball":
        # the upper lid's shadow falls across the top
        edge = 4.3 * np.sin(np.pi * np.clip((x + HALF) / (2 * HALF), 0, 1) ** 0.72) ** 0.8 + 0.17 * x
        img = img * (0.18 + 0.82 * smooth(0.2, 3.4, edge - y))[..., None]
    R = 5.0
    fib = np.zeros((n, n))
    for f in (23, 41, 67, 109):
        fib += np.sin(a * f + rng.uniform(0, 6) + 1.6 * np.sin(r * rng.uniform(0.8, 1.8) + rng.uniform(0, 6))) / 4
    fib = 0.5 + 0.5 * np.clip(fib * 1.5, -1, 1)
    dark, mid, hot = (0.10, 0.0, 0.004), (0.72, 0.018, 0.02), (1.0, 0.33, 0.06)
    iris = np.ones((n, n, 3)) * np.array(mid)
    iris = mix(iris, dark, 0.62 * (1 - fib))
    iris = mix(iris, hot, (0.75 if hit else 0.5) * fib * smooth(4.0, 1.2, r))
    # a bright collar round the pupil, then a black outer ring
    iris = mix(iris, (1.0, 0.62, 0.16), 0.7 * np.exp(-(((np.hypot(x * 1.5, y * 0.62) - 2.4) / 0.55) ** 2)) * (0.4 + 0.6 * fib))
    iris = mix(iris, (0.012, 0, 0), smooth(R - 1.25, R - 0.15, r))
    iris = iris * (0.45 + 0.55 * smooth(4.6, 0.5, y))[..., None]
    inside = smooth(R + 0.2, R - 0.2, r)
    if part == "iris":
        img = iris
    if hit:  # wide open
        pupil = smooth(0.25, -0.25, (np.hypot(x / 2.5, y / 3.9) - 1) * 2.5)
    else:
        pupil = smooth(0.18, -0.18, np.abs(x) - 1.05 * np.clip(1 - (y / 4.6) ** 2, 0, None))
    if part == "iris":
        img = mix(img, (0.002, 0, 0.001), pupil)
        # the window's reflection, painted so it stays put and sharp
        shine = smooth(0.25, -0.25, np.hypot((x + 1.75) / 0.85, (y - 1.75) / 0.6) - 1)
        shine = np.maximum(shine, 0.3 * smooth(0.2, -0.2, np.hypot((x - 1.9) / 0.55, (y + 2.1) / 0.4) - 1))
        img = mix(img, (1.0, 0.95, 0.9), 0.92 * shine)
        alpha = smooth(R + 0.05, R - 0.35, r)
    else:
        alpha = np.ones((n, n))
    im = bpy.data.images.new("eye", n, n, alpha=True, float_buffer=True)
    im.colorspace_settings.name = "Non-Color"  # the numbers above are already linear
    im.pixels.foreach_set(np.dstack([img, alpha]).astype(np.float32).ravel())
    im.pack()
    return im


def eyeball(part, hit=False):
    def build(tree, bsdf):
        new, link = tree.nodes.new, tree.links.new
        tex = new("ShaderNodeTexImage")
        tex.image = eye_texture(part, hit)
        tex.image.alpha_mode = "CHANNEL_PACKED"
        uv = new("ShaderNodeUVMap")
        link(uv.outputs[0], tex.inputs[0])
        link(tex.outputs[0], bsdf.inputs["Base Color"])
        link(tex.outputs[0], bsdf.inputs["Emission Color"])
        link(tex.outputs[1], bsdf.inputs["Alpha"])
        glow = 0.35 if part == "ball" else (2.2 if hit else 1.0)
        bsdf.inputs["Emission Strength"].default_value = glow
        bsdf.inputs["Roughness"].default_value = 0.35
        bsdf.inputs["Coat Weight"].default_value = 1
        bsdf.inputs["Coat Roughness"].default_value = 0.04

    cols, rows = 96, 48
    verts, faces = [], []
    for j in range(rows + 1):
        for i in range(cols + 1):
            if part == "ball":
                x = -HALF + 2 * HALF * i / cols
                lo, hi = lid_y(x, -1), lid_y(x, 1)
                y = lo + (hi - lo) * j / rows
            else:  # whole and round: ShiftlockIcon keeps it inside the lids
                x, y = 5.3 * (2 * i / cols - 1), 5.3 * (2 * j / rows - 1)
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


def shadowed(px, strength=0.8, radius=10.0):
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


def crisp(px, amount=0.7):
    """Sharpen and deepen a finished cell: it is only ever seen small."""
    a = px[..., 3]
    out = px.copy()
    for k in range(3):
        soft = blur(px[..., k] * a, 2.0) / np.maximum(blur(a, 2.0), 1e-3)
        c = np.clip(px[..., k] + amount * (px[..., k] - soft), 0, 1)
        out[..., k] = np.clip(c * (0.86 + 0.28 * c), 0, 1)
    return out


def main():
    cells = []
    for hit in (False, True):
        for i in range(4):
            cells.append(shadowed(render(f"tendril{i}{hit}", lambda: tendril(i, hit))))
    cells.append(render("ball", lambda: eyeball("ball")))
    cells.append(render("iris", lambda: eyeball("iris")))
    cells.append(render("irisTrue", lambda: eyeball("iris", True)))
    cells.append(shadowed(render("lids", lids)))
    cells += painted()
    big = np.zeros((RENDER, RENDER, 4))  # a large still for people to look at
    for c in cells[:4] + [cells[8], cells[9], cells[11]]:
        a = c[..., 3:] + big[..., 3:] * (1 - c[..., 3:])
        big[..., :3] = (c[..., :3] * c[..., 3:] + big[..., :3] * big[..., 3:] * (1 - c[..., 3:])) / np.maximum(a, 1e-4)
        big[..., 3:] = a
    sheet = np.zeros((CELL * 4, CELL * 4, 4))
    for k, c in enumerate(cells):
        j, i = divmod(k, 4)
        sheet[j * CELL : (j + 1) * CELL, i * CELL : (i + 1) * CELL] = crisp(shrink(c)) if k < 12 else shrink(c)
    for name, px in (("shiftlock_atlas", sheet), ("shiftlock_big", big)):
        n = px.shape[0]
        im = bpy.data.images.new(name, n, n, alpha=True)
        im.pixels.foreach_set(np.clip(px[::-1], 0, 1).astype(np.float32).ravel())
        im.filepath_raw = os.path.join(OUT if "atlas" in name else TMP, name + ".png")
        im.file_format = "PNG"
        im.save()


main()
