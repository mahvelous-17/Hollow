"""Aristocrat's five courses: four icons and the bar, which is its own sword laid along the screen.

    python tools/ui_art/aristocrat_courses.py WORK_DIR OUT_DIR        (needs bpy, numpy, scipy and Pillow)

Writes, both repeated in Ui/Art.luau:
    HollowUiMoves6.png   1024 x 256: Palate, Sleight, Carve, Grand Banquet
    HollowUiCourses.png  1024 x 512
        y 0    the sword at rest     1024 x 160
        y 160  the same sword, lit   1024 x 160, shown part by part
        y 320  six pictures of 160: the marks of a cut, a finisher, an air hit, a thrust, a parry; a sliver
Same look as the Incision and Elegance icons: deep indigo, a pale edge, a coil of rings with two horns.
"""
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector as V
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter

import executioner_icons as ex

# of the five parts of the blade on the sheet, in pixels: kept in step with CourseBar.luau
JOINTS = [178, 326, 474, 622, 770, 1014]


def start():
    ex.reset()
    for o in bpy.context.scene.objects:
        if o.type == "LIGHT" and o.data.color[1] < 0.5:
            o.data.color = (0.3, 0.22, 1)
        elif o.type == "LIGHT":
            o.data.color = (0.86, 0.88, 1)


def steel(glow=0.0):
    """Long grain in indigo."""
    m = bpy.data.materials.get("Steel")
    if m:
        return m
    m = bpy.data.materials.new("Steel")
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    b = n["Principled BSDF"]
    b.inputs["Roughness"].default_value, b.inputs["Metallic"].default_value = 0.34, 0.35
    uv, mp, t, r = n.new("ShaderNodeUVMap"), n.new("ShaderNodeMapping"), n.new("ShaderNodeTexNoise"), n.new("ShaderNodeValToRGB")
    mp.inputs["Scale"].default_value = (3, 34, 1)
    t.inputs["Scale"].default_value, t.inputs["Detail"].default_value = 1.6, 5
    r.color_ramp.elements[0].position, r.color_ramp.elements[1].position = 0.36, 0.72
    r.color_ramp.elements[0].color = (0.012, 0.01, 0.06, 1) if not glow else (0.07, 0.04, 0.36, 1)
    r.color_ramp.elements[1].color = (0.1, 0.085, 0.42, 1) if not glow else (0.42, 0.34, 1, 1)
    l.new(uv.outputs[0], mp.inputs[0])
    l.new(mp.outputs[0], t.inputs["Vector"])
    l.new(t.outputs[0], r.inputs[0])
    l.new(r.outputs[0], b.inputs["Base Color"])
    if glow:
        l.new(r.outputs[0], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = glow
    return m


def edge(dull=False):
    return ex.mat("Edge", (0.2, 0.17, 0.5) if dull else (0.86, 0.85, 1), 0.4, glow=0.1 if dull else 0.9)


def horn():
    return ex.mat("Horn", (0.03, 0.024, 0.16), 0.22, bump=0.25)


def keen(u, point):
    """How wide a blade still is, `point` of it running out to the tip."""
    return 1 - max(0, (u - 1 + point) / point) ** 1.9


def sword(pts, wide, point=0.3, face=None, rim=None, lift=0.0, bow=0.5, n=40, thin=1.0):
    """A single-edged blade along pts. The cutting edge is on the left of the way it points."""
    c = ex.curve(pts, n)
    face, rim = face or steel(), rim or edge()
    v, f, uv, rv, rf = [], [], [], [], []
    for i, p in enumerate(c):
        u = i / (n - 1)
        d = (c[min(i + 1, n - 1)] - c[max(i - 1, 0)]).normalized()
        side = V((-d.z, 0, d.x))
        taper = keen(u, point)
        w = wide * (0.82 + 0.18 * u) * taper
        cut, back = p + side * w * bow, p - side * w * (1 - bow)
        ridge = p + side * w * (bow - 0.66)
        v += [cut + V((0, lift, 0)), ridge + V((0, lift - 0.2 * w, 0)), back + V((0, lift, 0))]
        uv += [(u, 0), (u, 0.66), (u, 1)]
        e = 0.055 * thin * (wide / 0.3) ** 0.4 * (0.35 + 0.65 * taper)
        rv += [cut + side * e * 0.5 + V((0, lift - 0.03, 0)), cut - side * e * 0.5 + V((0, lift - 0.06, 0)), back + side * e * 0.18 + V((0, lift - 0.03, 0)), back - side * e * 0.18 + V((0, lift - 0.03, 0))]
        if i:
            a = 3 * i - 3
            f += [(a, a + 1, a + 4, a + 3), (a + 1, a + 2, a + 5, a + 4)]
            b = 4 * i - 4
            rf += [(b, b + 1, b + 5, b + 4), (b + 2, b + 3, b + 7, b + 6)]
    o = ex.mesh(v, f, face, Matrix.Identity(4), False)
    layer = o.data.uv_layers.new(name="UVMap")
    for loop in o.data.loops:
        layer.data[loop.index].uv = uv[loop.vertex_index]
    ex.mesh(rv, rf, rim, Matrix.Identity(4), False)
    return c


def hilt(at, way, r=0.2, coils=5, horns=1.0):
    f = ex.frame(at, way, (-V(way).z, 0, V(way).x))
    for i in range(coils):
        y = (i - coils + 0.6) * r * 0.42
        big = r * (1.12 - 0.05 * abs(i - 1.5))
        ex.rings([(y - r * 0.24, big * 0.8), (y - r * 0.13, big), (y + r * 0.1, big * 1.02), (y + r * 0.24, big * 0.8)], 22, horn(), f)
    for s in (1, -1):
        t = ex.curve([f @ V((s * r * 0.8, 0, 0)), f @ V((s * r * 1.5, -r * 0.1, 0)), f @ V((s * r * 1.75, r * 0.9 * horns + r * 0.4, 0))], 9)
        for i in range(8):
            d = t[i + 1] - t[i]
            a, b = r * 0.3 * (1 - i / 8) ** 0.8, r * 0.3 * (1 - (i + 1) / 8) ** 0.8 + 0.001
            ex.rings([(-d.length * 0.55, a), (d.length * 0.55, b)], 8, horn(), ex.frame((t[i] + t[i + 1]) / 2, d, (0, 1, 0)))


def crescent(mid, angle, long, wide, bow=0.2, depth=-0.5, deep=True):
    """A cut in the air: violet, white where it is thickest."""
    for k, (m, w, l, dy) in enumerate([(ex.mat("Cut", (0.2, 0.1, 0.95), 0.6, glow=0.8), wide, long, 0), (ex.mat("Hot", (0.9, 0.88, 1), 0.6, glow=1.0), wide * 0.4, long * 0.9, -0.03)]):
        v, f, n = [], [], 28
        c, s = math.cos(angle), math.sin(angle)
        for i in range(n + 1):
            u = i / n * 2 - 1
            h = w * (1 - abs(u) ** 1.7)
            y = bow * (1 - u * u) + (wide * 0.16 if k else 0)
            for q in (y + h * 0.5, y - h * 0.5):
                x = u * l
                v.append((mid[0] + x * c - q * s, depth + dy, mid[1] + x * s + q * c))
            if i:
                f.append((2 * i - 2, 2 * i - 1, 2 * i + 1, 2 * i))
        ex.mesh(v, f, m, Matrix.Identity(4), False)


def star(mid, r, depth=-0.7, thin=0.13, arms=4, turn=0.0, m=None):
    v = [(mid[0], depth - 0.02, mid[1])]
    for i in range(arms * 2):
        a = turn + math.pi * i / arms
        q = r * (1 if i % 2 == 0 else thin)
        v.append((mid[0] + math.cos(a) * q, depth, mid[1] + math.sin(a) * q))
    ex.mesh(v, [(0, i + 1, (i + 1) % (arms * 2) + 1) for i in range(arms * 2)], m or edge(), Matrix.Identity(4), False)


def outline(pts, wide, point, depth):
    """Only the rim of a blade: what is not really there."""
    c, n = ex.curve(pts, 40), 40
    m = ex.mat("Ghost", (0.36, 0.28, 1), 0.5, glow=0.8)
    a, b = [], []
    for i, p in enumerate(c):
        u = i / (n - 1)
        d = (c[min(i + 1, n - 1)] - c[max(i - 1, 0)]).normalized()
        side = V((-d.z, 0, d.x))
        w = wide * (0.82 + 0.18 * u) * keen(u, point)
        a.append(p + side * w * 0.5)
        b.append(p - side * w * 0.5)
    for line in (a, b):
        v, f = [], []
        for i, p in enumerate(line):
            d = (line[min(i + 1, n - 1)] - line[max(i - 1, 0)]).normalized()
            s = V((-d.z, 0, d.x)) * 0.017 * math.sin(math.pi * min(1, 0.12 + i / n * 0.9)) ** 0.5
            v += [p + s + V((0, depth, 0)), p - s + V((0, depth, 0))]
            if i:
                f.append((2 * i - 2, 2 * i - 1, 2 * i + 1, 2 * i))
        ex.mesh(v, f, m, Matrix.Identity(4), False)
    v = [p + V((0, depth + 0.1, 0)) for pair in zip(a, b) for p in pair]
    ex.mesh(v, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(n - 1)], veil(), Matrix.Identity(4), False)


def veil():
    m = ex.mat("Veil", (0.16, 0.1, 0.7), 0.6, glow=0.5)
    m.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.3
    return m


def palate():
    # the sword hung across the body, and the blow that died on it
    way = (0.5, 0, -1)
    hilt((-0.5, 0, 0.56), way, 0.2)
    sword([(-0.52, 0, 0.6), (-0.3, 0, 0.16), (0.02, 0, -0.36), (0.46, 0, -0.88)], 0.3, 0.35)
    crescent((0.42, 0.3), math.radians(-52), 0.62, 0.17, 0.2, -0.3)
    star((0.0, -0.04), 0.5, -0.8, 0.12, 4, math.radians(20))
    star((0.0, -0.04), 0.3, -0.78, 0.2, 4, math.radians(65))


def sleight():
    # one sword where it is, and the one they thought they saw
    outline([(-0.5, 0, -0.5), (-0.56, 0, -0.1), (-0.5, 0, 0.36), (-0.24, 0, 0.9)], 0.32, 0.4, 0.3)
    outline([(-0.44, 0, -0.52), (-0.3, 0, -0.1), (-0.04, 0, 0.32), (0.34, 0, 0.74)], 0.31, 0.4, 0.2)
    hilt((-0.42, 0, -0.56), (1, 0, 0.34), 0.2)
    sword([(-0.46, 0, -0.58), (0.0, 0, -0.44), (0.46, 0, -0.2), (0.9, 0, 0.2)], 0.31, 0.4)


def carve():
    # far wider than it has any right to be, and the one cut it makes
    crescent((0.1, 0.14), math.radians(-38), 1.02, 0.3, 0.5, 0.3)
    hilt((-0.58, 0, -0.66), (1, 0, 0.9), 0.17)
    sword([(-0.62, 0, -0.68), (-0.26, 0, -0.36), (0.2, 0, 0.04), (0.74, 0, 0.72)], 0.56, 0.5)


def banquet():
    # upright, with all five plates served round it
    hilt((0, 0, -0.56), (0, 0, 1), 0.2)
    sword([(0, 0, -0.62), (-0.03, 0, -0.1), (0, 0, 0.3), (0.05, 0, 0.66)], 0.3, 0.45)
    for i in range(5):
        a = math.radians(180 - 45 * i)
        star((math.cos(a) * 0.76, -0.02 + math.sin(a) * 0.84), 0.13, -0.5, 1, 2)
    for s in (1, -1):
        crescent((0.44 * s, -0.1), math.radians(90 + 16 * s), 0.46, 0.13, -0.14 * s, -0.3)


def shoot(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return Image.open(path).convert("RGBA")


def inked(im, grow=5):
    ink = Image.new("RGBA", im.size, (8, 6, 16, 0))
    ink.putalpha(im.getchannel("A").filter(ImageFilter.MaxFilter(grow)).filter(ImageFilter.GaussianBlur(1)))
    ink.alpha_composite(im)
    return ink


def bar(lit, work):
    random.seed(4)
    start()
    s = bpy.context.scene
    s.render.resolution_x, s.render.resolution_y = 2048, 320
    face, rim = steel(0.55 if lit else 0), edge(not lit)
    hilt((-0.66, 0, -0.005), (1, 0, 0), 0.075, 7, 0.7)
    sword([(-0.67, 0, -0.012), (-0.2, 0, -0.01), (0.4, 0, 0.0), (0.985, 0, 0.07)], 0.15, 0.42, face, rim, n=120, thin=0.62)
    im = inked(shoot(os.path.join(work, f"bar_{int(lit)}.png")).resize((1024, 160), Image.LANCZOS))
    # the seams between the courses, cut aslant into the blade
    d = Image.new("RGBA", (4096, 640))
    for x in JOINTS[1:-1]:
        ImageDraw.Draw(d).line([(x * 4 + 12, 190), (x * 4 - 12, 450)], fill=(8, 6, 20, 255), width=14)
    d = np.asarray(d.resize((1024, 160), Image.LANCZOS)).copy()
    d[..., 3] = (d[..., 3] * (np.asarray(im.getchannel("A")) > 250)).astype(np.uint8)
    im.alpha_composite(Image.fromarray(d, "RGBA"))
    if lit:
        a = np.asarray(im.getchannel("A")).astype(float) / 255
        g = np.clip(gaussian_filter(a, 8) * 0.8, 0, 0.6)
        g[:, : JOINTS[0]] = 0
        halo = Image.fromarray(np.dstack([np.full_like(g, 120), np.full_like(g, 92), np.full_like(g, 255), g * 255]).astype(np.uint8), "RGBA")
        halo.alpha_composite(im)
        im = halo
    return im


def mark(kind):
    """What each course looks like, etched into the blade. White, so the game can colour it."""
    k, n = 4, 640
    m = Image.new("L", (n, n))
    d = ImageDraw.Draw(m)

    def taper(pts, wide):
        for i in range(len(pts) - 1):
            for t in np.linspace(0, 1, 160 if len(pts) < 9 else 24):
                u = (i + t) / (len(pts) - 1)
                x, y = pts[i][0] + (pts[i + 1][0] - pts[i][0]) * t, pts[i][1] + (pts[i + 1][1] - pts[i][1]) * t
                r = wide * max(0.16, math.sin(math.pi * u) ** 0.7)
                d.ellipse([x - r, y - r, x + r, y + r], fill=255)

    def arc(cx, cy, r, a, b, wide):
        taper([(cx + r * math.cos(math.radians(a + (b - a) * i / 30)), cy + r * math.sin(math.radians(a + (b - a) * i / 30))) for i in range(31)], wide)

    if kind == "Cuts":  # two cuts, there and back
        taper([(190, 490), (380, 150)], 26)
        taper([(300, 500), (480, 180)], 20)
    elif kind == "Finish":  # one all the way round
        arc(320, 320, 175, -60, 250, 30)
    elif kind == "Air":  # up off the ground
        taper([(170, 500), (470, 500)], 15)
        taper([(320, 430), (320, 130)], 26)
        taper([(210, 270), (320, 130)], 18)
        taper([(430, 270), (320, 130)], 18)
    elif kind == "Thrust":  # straight through
        for x in (150, 320):
            taper([(x, 170), (x + 190, 320), (x, 470)], 26)
    else:  # crossed
        taper([(160, 160), (480, 480)], 26)
        taper([(480, 160), (160, 480)], 26)
    m = m.resize((160, 160), Image.LANCZOS)
    im = Image.new("RGBA", (160, 160), (255, 255, 255, 0))
    im.putalpha(m)
    return im


def sliver():
    im = Image.new("RGBA", (640, 640))
    d = ImageDraw.Draw(im)
    d.polygon([(220, 60), (420, 260), (340, 590), (230, 330)], fill=(58, 48, 150, 255))
    d.polygon([(220, 60), (420, 260), (290, 330)], fill=(150, 140, 240, 255))
    d.line([(220, 60), (420, 260), (340, 590)], fill=(236, 232, 255, 255), width=12)
    return im.resize((160, 160), Image.LANCZOS)


if __name__ == "__main__":
    WORK, OUT = sys.argv[1:3]
    only = os.environ.get("ONLY", "")
    os.makedirs(OUT, exist_ok=True)
    if only != "bar":
        sheet = Image.new("RGBA", (1024, 256))
        for i, job in enumerate([palate, sleight, carve, banquet]):
            random.seed(4)
            start()
            job()
            sheet.paste(inked(shoot(os.path.join(WORK, job.__name__ + ".png")).resize((256, 256), Image.LANCZOS)), (256 * i, 0))
        sheet.save(os.path.join(OUT, "HollowUiMoves6.png"))
    if only != "icons":
        sheet = Image.new("RGBA", (1024, 512))
        sheet.paste(bar(False, WORK), (0, 0))
        sheet.paste(bar(True, WORK), (0, 160))
        for i, kind in enumerate(["Cuts", "Finish", "Air", "Thrust", "Parry"]):
            sheet.paste(mark(kind), (160 * i, 320))
        sheet.paste(sliver(), (800, 320))
        sheet.save(os.path.join(OUT, "HollowUiCourses.png"))
