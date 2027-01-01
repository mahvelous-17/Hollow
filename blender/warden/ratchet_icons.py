"""Ratchet's interface pictures: its five ability icons, its page picture and its kanji.

    python blender/warden/ratchet_icons.py MODEL_DIR FONT OUT_DIR [only...]     (needs bpy, numpy and Pillow)

MODEL_DIR holds what ratchet.py made. FONT is a Japanese serif (Shippori Mincho B1, OFL).
Writes ratchet_icons.png (1024: Notch, Drive, Brace, Overwind / Redline, kanji; the page picture at 0,512)
and ratchet_hero.png (1024).
"""
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector as V
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

MODEL, FONT, OUT = sys.argv[1:4]
ONLY = sys.argv[4:]
SAMPLES = int(os.environ.get("SAMPLES", "40"))
COLD, HOT = (0.19, 0.67, 1.0), (1.0, 0.11, 0.02)
DRUM = V((0, 0, 1.5))
SLIDE = {1: (0.13, 0.05), 2: (0.13, 0.06), 3: (0.12, 0.07), 4: (0.11, 0.09), 5: (0.05, 0.16)}
SETS = {"Fang1": "fangs", "Fang2": "fangs", "Fang3": "fangs", "Fang4": "point", "Fang5": "point", "Spine": "spine", "Hub": "hub", "Grip": "hub"}  # the rest share "gear"


def material(which, glow, power=5.0, tint=(1, 1, 1)):
    m = bpy.data.materials.new("Ratchet")
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    b = n["Principled BSDF"]
    def tex(name, raw=True):
        t = n.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(os.path.join(MODEL, "ratchet_%s_%s.png" % (which, name)), check_existing=True)
        if raw:
            t.image.colorspace_settings.name = "Non-Color"
        return t.outputs[0]
    mix = n.new("ShaderNodeMix")
    mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
    mix.inputs[0].default_value = 1
    mix.inputs[7].default_value = (*tint, 1)
    l.new(tex("color", False), mix.inputs[6])
    l.new(mix.outputs[2], b.inputs["Base Color"])
    l.new(tex("rough"), b.inputs["Roughness"])
    l.new(tex("metal"), b.inputs["Metallic"])
    nm = n.new("ShaderNodeNormalMap")
    l.new(tex("normal"), nm.inputs["Color"])
    l.new(nm.outputs[0], b.inputs["Normal"])
    k = n.new("ShaderNodeMath")
    k.operation = "MULTIPLY"
    k.inputs[1].default_value = power
    l.new(tex("glow"), k.inputs[0])
    l.new(k.outputs[0], b.inputs["Emission Strength"])
    b.inputs["Emission Color"].default_value = (*glow, 1)
    return m


def scene(glow, size):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODEL, "ratchet.glb"))
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.samples = SAMPLES
    s.cycles.use_denoising = True
    s.render.film_transparent = True
    s.render.resolution_x = s.render.resolution_y = size
    s.view_settings.view_transform = "Standard"
    s.render.image_settings.color_mode = "RGBA"
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 2.0
    cam.location, cam.rotation_euler = (0, -8, 0), (math.pi / 2, 0, 0)
    s.collection.objects.link(cam)
    s.camera = cam
    w = bpy.data.worlds.new("W")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.22, 0.25, 0.31, 1)
    s.world = w
    rim = tuple(0.35 + 0.65 * c for c in glow)
    for loc, power, wide, colour in [((-3, -4, 4), 620, 2.4, (1, 0.98, 0.95)), ((3.5, 1.5, 2), 700, 1.4, rim), ((-3, 2, -3), 420, 1.6, rim), ((2, -5, -3), 260, 3, (0.8, 0.88, 1))]:
        d = bpy.data.lights.new("L", "AREA")
        d.energy, d.size, d.color = power, wide, colour
        o = bpy.data.objects.new("L", d)
        o.location = loc
        o.rotation_euler = (-V(loc)).to_track_quat("-Z", "Y").to_euler()
        s.collection.objects.link(o)


def weapon(place, glow, teeth, spin=0.0):
    """Put the whole blade together, with `teeth` of its fangs driven out and lit."""
    coat = {k: material(k, glow) for k in ("fangs", "point", "spine", "hub", "gear")}
    low = {k: material(k, glow, 0.8) for k in ("fangs", "point")}
    lit = material("gear", glow, 4, glow)
    dull = material("gear", glow, 0, (0.06, 0.07, 0.09))
    parts = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
    def put(o, at, mat):
        c = bpy.data.objects.new("P", o.data.copy())
        c.data.materials.clear()
        c.data.materials.append(mat)
        c.matrix_world = place @ at
        bpy.context.scene.collection.objects.link(c)
    turn = lambda a: Matrix.Translation(DRUM) @ Matrix.Rotation(a, 4, "Y") @ Matrix.Translation(-DRUM)
    for name in ("Grip", "Hub", "Spine"):
        put(parts[name], Matrix(), coat[SETS[name]])
    for i, (x, z) in SLIDE.items():
        k = 1 if i <= teeth else 0.3
        put(parts[f"Fang{i}"], Matrix.Translation((x * k, 0, z * k)), (coat if i <= teeth else low)[SETS[f"Fang{i}"]])
    put(parts["Wheel"], turn(spin), coat["gear"])
    for i in range(5):
        put(parts["Tooth"], turn(spin + math.radians(72 * i)), lit if i < teeth else dull)
    for i in range(14):
        put(parts["Link"], Matrix.Translation((-0.33, 0, 2.62 + i * 0.21)), coat["gear"])
    for o in parts.values():
        o.hide_render = True


def place(scale, tilt, yaw, focus):
    """Weapon space to picture: `focus` (a point of the blade) in the middle."""
    return Matrix.Scale(scale, 4) @ Matrix.Rotation(math.radians(tilt), 4, "Y") @ Matrix.Rotation(math.radians(yaw), 4, "Z") @ Matrix.Translation(-V(focus))


def render(glow, size, teeth, at, spin=0.0):
    scene(glow, size)
    weapon(at, glow, teeth, spin)
    path = os.path.join(OUT, "_r%d.png" % os.getpid())
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    img = Image.open(path).convert("RGBA")
    os.remove(path)
    return img


def light(img, draw_on, colour, blur):
    """Add strokes of light: a white core and a coloured bloom, over or behind."""
    size = img.size[0]
    mask = Image.new("L", (size * 2, size * 2), 0)
    draw_on(ImageDraw.Draw(mask), size * 2)
    mask = mask.resize(img.size, Image.LANCZOS)
    bloom = mask.filter(ImageFilter.GaussianBlur(blur * size))
    bloom = bloom.point(lambda v: min(255, int(v * 2.1)))
    glow = Image.composite(Image.new("RGB", img.size, (255, 255, 255)), Image.new("RGB", img.size, colour), mask)
    a = ImageChops.lighter(mask, bloom)
    layer = glow.convert("RGBA")
    layer.putalpha(a)
    return layer


def sparks(seed, at, aim, count, spread, far):
    rnd = random.Random(seed)
    def go(d, n):
        for _ in range(count):
            a = math.radians(aim + rnd.gauss(0, spread))
            r0, r1 = rnd.uniform(0.02, far * 0.5), rnd.uniform(0.05, 0.17)
            x, y = at[0] + math.cos(a) * r0, at[1] - math.sin(a) * r0
            w = rnd.uniform(0.0035, 0.009)
            ex, ey = x + math.cos(a) * r1, y - math.sin(a) * r1
            px, py = -math.sin(a) * w, -math.cos(a) * w
            d.polygon([(x * n, y * n), ((ex + px) * n, (ey + py) * n), ((ex + math.cos(a) * w * 2) * n, (ey - math.sin(a) * w * 2) * n), ((ex - px) * n, (ey - py) * n)], fill=255)
    return go


def crescent(cx, cy, r, a0, a1, thick):
    def go(d, n):
        out, inn = [], []
        for i in range(41):
            t = i / 40
            a = math.radians(a0 + (a1 - a0) * t)
            w = thick * math.sin(math.pi * t ** 1.6)
            out.append(((cx + math.cos(a) * r) * n, (cy - math.sin(a) * r) * n))
            inn.append(((cx + math.cos(a) * (r - w)) * n, (cy - math.sin(a) * (r - w)) * n))
        d.polygon(out + inn[::-1], fill=255)
    return go


def lines(rows):
    """Streaks: (x, y, angle, length, width)."""
    def go(d, n):
        for x, y, a, long, w in rows:
            a = math.radians(a)
            c, s = math.cos(a), -math.sin(a)
            d.polygon([(x * n, y * n), ((x + c * long * 0.7 - s * w) * n, (y + s * long * 0.7 + c * w) * n), ((x + c * long) * n, (y + s * long) * n), ((x + c * long * 0.7 + s * w) * n, (y + s * long * 0.7 - c * w) * n)], fill=255)
    return go


def over(*layers):
    img = layers[0]
    for l in layers[1:]:
        img = Image.alpha_composite(img, l)
    return img


ICE, FIRE, EMBER = (70, 176, 255), (255, 78, 20), (255, 150, 60)


def clear(n):
    return Image.new("RGBA", (n, n), (0, 0, 0, 0))


def notch():
    img = render(COLD, 512, 1, place(0.275, 42, -14, (0.2, 0, 3.6)))
    return over(light(img, crescent(0.36, 0.62, 0.5, 100, -24, 0.1), ICE, 0.02), img, light(img, sparks(3, (0.74, 0.5), -48, 15, 24, 0.24), EMBER, 0.008))


def drive():
    img = render(COLD, 512, 2, place(0.275, 47, 42, (0.1, 0, 3.6)))
    streak = [(0.2, 0.62, 43, 0.5, 0.011), (0.36, 0.84, 43, 0.5, 0.012), (0.13, 0.78, 43, 0.3, 0.008), (0.44, 0.72, 43, 0.42, 0.007)]
    return over(light(img, lines(streak), ICE, 0.016), img, light(img, sparks(5, (0.83, 0.18), 222, 16, 34, 0.26), EMBER, 0.008))


def brace():
    img = render(COLD, 512, 3, place(0.275, -58, -10, (0.2, 0, 3.4)))
    star = [(0.52, 0.46, a, l, 0.014) for a, l in ((32, 0.34), (122, 0.3), (212, 0.3), (302, 0.34), (77, 0.17), (167, 0.17), (257, 0.17), (347, 0.17))]
    return over(img, light(img, lines(star), ICE, 0.024), light(img, sparks(8, (0.52, 0.46), 60, 20, 80, 0.3), EMBER, 0.008))


def fade(img):
    """What runs out of the slot's diamond melts away rather than being cut."""
    n = img.size[0]
    k = Image.new("L", (n, n), 0)
    c, r = n / 2, n * 0.56
    ImageDraw.Draw(k).polygon([(c, c - r), (c + r, c), (c, c + r), (c - r, c)], fill=255)
    k = k.filter(ImageFilter.GaussianBlur(n * 0.035))
    e = Image.new("L", (n, n), 0)
    ImageDraw.Draw(e).rectangle([n * 0.02, n * 0.02, n * 0.98, n * 0.98], fill=255)
    k = ImageChops.multiply(k, e.filter(ImageFilter.GaussianBlur(n * 0.008)))
    img.putalpha(ImageChops.multiply(img.getchannel("A"), k))
    return img


def overwind():
    img = render(COLD, 512, 5, place(0.74, 18, -14, (0.1, 0, 1.6)), 0.3)
    ring = [crescent(0.47, 0.56, 0.44, a, a + 88, 0.05) for a in (200, 320, 80)]
    def rings(d, n):
        for r in ring:
            r(d, n)
    return over(light(img, rings, ICE, 0.022), img)


def redline():
    img = render(HOT, 512, 5, place(0.275, 42, -14, (0.2, 0, 3.6)))
    rnd = random.Random(4)
    flames = [(0.16 + 0.15 * i + rnd.uniform(-0.02, 0.02), 0.86 - 0.15 * i - 0.06, 96 + rnd.uniform(-10, 10), rnd.uniform(0.2, 0.36), 0.018) for i in range(5)]
    return over(light(img, lines(flames), FIRE, 0.03), img, light(img, sparks(6, (0.5, 0.45), 90, 18, 40, 0.5), FIRE, 0.01))


def hero():
    n = 1024
    img = render(COLD, n, 5, place(0.22, 40, -20, (0.15, 0, 2.75)))
    return over(light(img, crescent(0.4, 0.62, 0.52, 112, -40, 0.06), ICE, 0.016), img, light(img, sparks(12, (0.66, 0.47), -52, 26, 24, 0.22), EMBER, 0.006))


def kanji():
    img = clear(512)
    d = ImageDraw.Draw(img)
    f = ImageFont.truetype(FONT, 440)
    d.text((256, 256), "\u6b6f", font=f, fill=(255, 255, 255, 255), anchor="mm")
    return img


ALL = {"notch": notch, "drive": drive, "brace": brace, "overwind": overwind, "redline": redline, "kanji": kanji, "hero": hero}
for name, make in ALL.items():
    if not ONLY or name in ONLY:
        img = make()
        (img if name in ("kanji", "hero") else fade(img)).save(os.path.join(OUT, "ratchet_%s.png" % name))
if all(os.path.exists(os.path.join(OUT, "ratchet_%s.png" % k)) for k in ALL):
    sheet = clear(1024)
    for i, k in enumerate(("notch", "drive", "brace", "overwind", "redline", "kanji")):
        sheet.paste(Image.open(os.path.join(OUT, "ratchet_%s.png" % k)).resize((256, 256), Image.LANCZOS), (i % 4 * 256, i // 4 * 256))
    sheet.paste(Image.open(os.path.join(OUT, "ratchet_hero.png")).resize((512, 512), Image.LANCZOS), (0, 512))
    sheet.save(os.path.join(OUT, "ratchet_icons.png"))
