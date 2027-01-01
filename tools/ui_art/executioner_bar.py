"""Executioner's bar: its own tail laid along the screen, five plates and the stinger.

    python tools/ui_art/executioner_bar.py WORK_DIR OUT_DIR        (needs bpy, numpy, scipy and Pillow)

Writes HollowUiWounds.png, 1024 x 512, repeated in src/client/Ui/Art.luau:
    y 0    the tail at rest            1024 x 160
    y 160  the same tail, burning      1024 x 160, shown plate by plate
    y 320  six pictures of 160: a cut, a cut white hot, a flare, an armour plate, its raw flesh, a shard
"""
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Vector as V
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter

import executioner_icons as ex

WORK, OUT = sys.argv[1:3]
STEP, FIRST = 0.27, -0.86  # of the plates, in halves of the width


def tail(lit):
    random.seed(4)
    ex.reset()
    s = bpy.context.scene
    s.render.resolution_x, s.render.resolution_y = 2048, 320
    for o in s.objects:
        if o.type == "LIGHT" and o.data.color[1] > 0.9:
            o.location = (-1.5, -4, 5)
            o.rotation_euler = (-V(o.location)).to_track_quat("-Z", "Y").to_euler()
            o.data.energy = 620
    f = ex.flesh().node_tree.nodes["Principled BSDF"]
    f.inputs["Emission Strength"].default_value = 0.9 if lit else 0
    if lit:
        f.inputs["Base Color"].default_value = f.inputs["Emission Color"].default_value = (0.86, 0.018, 0.02, 1)
    else:
        f.inputs["Base Color"].default_value = (0.05, 0.006, 0.006, 1)
    bump = next(n for n in ex.shell().node_tree.nodes if n.type == "BUMP")
    bump.inputs["Strength"].default_value = 0.16
    along = ex.frame((0, 0, 0), (1, 0, 0), (0, 0, 1))
    ex.rings([(FIRST + 0.03, 0.03), (FIRST + 0.06, 0.07), (FIRST + STEP * 5, 0.066)], 20, ex.flesh(), along)
    for i in range(5):
        x, r = FIRST + STEP * (i + 0.5), 0.088 - 0.004 * i
        # a scale: its back edge stands off the one behind it
        ex.rings([(x - STEP * 0.42, r * 1.3), (x - STEP * 0.36, r * 1.34), (x - STEP * 0.1, r * 1.08), (x + STEP * 0.3, r * 0.86), (x + STEP * 0.5, r * 0.78)], 8, ex.shell(), along)
        for up in (1, -1):
            big = 1 if (i % 2 == 0) == (up == 1) else 0.55
            t = ex.frame((x - STEP * 0.3, 0, up * r * 1.2), (-0.9, 0, up * 0.75), (0, 1, 0))
            ex.rings([(-0.02, r * 0.34 * big), (r * 0.5 * big, r * 0.2 * big), (r * 1.05 * big, 0.001)], 6, ex.shell(), t)
    ex.blade((FIRST + STEP * 5 - 0.02, 0, 0), (1, 0, 0), (0, 0, 1), 0.38)
    p = os.path.join(WORK, f"tail_{lit}.png")
    s.render.filepath = p
    bpy.ops.render.render(write_still=True)
    im = Image.open(p).convert("RGBA").resize((1024, 160), Image.LANCZOS)
    a = im.getchannel("A")
    out = Image.new("RGBA", im.size, (4, 3, 4, 0))
    out.putalpha(a.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(1)))
    if lit:  # light bleeding out of the seams
        n = np.asarray(im).astype(float)
        hot = np.clip((n[..., 0] - n[..., 1] * 1.6 - 70) / 120, 0, 1) * n[..., 3] / 255
        g = np.clip(gaussian_filter(hot, 7) * 1.5, 0, 0.75)
        glow = np.dstack([np.full_like(g, 255), np.full_like(g, 34), np.full_like(g, 26), g * 255]).astype(np.uint8)
        under = Image.fromarray(glow, "RGBA")
        under.alpha_composite(out)
        out = under
    out.alpha_composite(im)
    return out


def cut(white):
    """One pull of a claw: wide in the middle, dry at the ends, a hot line where it went in."""
    n, rng = 640, np.random.default_rng(7)
    y, x = np.mgrid[0:n, 0:n] / (n - 1) * 2 - 1
    a = math.radians(-62)
    u, v = x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a)
    v = v - 0.13 * (1 - u * u) + 0.065
    along = np.clip(1 - np.abs(u / 0.93), 0, 1)
    half = 0.17 * along ** 0.62
    streak = gaussian_filter(rng.standard_normal((n, n)), 1.1)
    # stretch the grain along the cut
    iu, iv = ((u + 1.5) / 3 * 40).clip(0, n - 1).astype(int), ((v + 1.5) / 3 * (n - 1)).clip(0, n - 1).astype(int)
    grain = streak[iv, iu] / streak.std()
    d = np.abs(v) / np.maximum(half, 1e-4)
    alpha = np.clip((1 - d + 0.2 * grain * (1 - along) - 0.08) * 7, 0, 1) * (along > 0)
    core = np.exp(-((v + half * 0.22) / np.maximum(half * 0.26, 1e-3)) ** 2) * np.clip(along * 2.2, 0, 1)
    dark = np.clip((d - 0.45) * 1.6 + 0.16 * grain, 0, 1)
    red, deep, hot = np.array([226, 22, 32]), np.array([66, 2, 8]), np.array([255, 226, 214])
    if white:
        red, deep, hot = np.array([255, 190, 176]), np.array([214, 30, 34]), np.array([255, 255, 255])
    rgb = red + (deep - red) * dark[..., None]
    rgb = rgb + (hot - rgb) * np.clip(core, 0, 1)[..., None]
    halo = gaussian_filter(alpha, 20) * (0.75 if white else 0.5)
    full = alpha + halo * (1 - alpha)
    rgb = (rgb * alpha[..., None] + np.array([255, 30, 26]) * (halo * (1 - alpha))[..., None]) / np.maximum(full, 1e-4)[..., None]
    return Image.fromarray(np.dstack([rgb.clip(0, 255), full * 255]).astype(np.uint8), "RGBA").resize((160, 160), Image.LANCZOS)


def flare():
    n = 160
    y, x = np.mgrid[0:n, 0:n] / (n - 1) * 2 - 1
    r = np.hypot(x, y)
    a = np.clip(np.exp(-(r / 0.3) ** 2) + 0.8 * np.exp(-(y / 0.035) ** 2) * np.clip(1 - np.abs(x), 0, 1) ** 2, 0, 1) * np.clip((1 - r) * 4, 0, 1)
    return Image.fromarray(np.dstack([np.full((n, n, 3), 255), a * 255]).astype(np.uint8), "RGBA")


SCUTE = [(0, -0.86), (0.5, -0.34), (0.4, 0.34), (0, 0.9), (-0.4, 0.34), (-0.5, -0.34)]


def scute(raw):
    k = 4
    n = 160 * k
    at = lambda p, s=1: (n / 2 + p[0] * s * n / 2, n / 2 + p[1] * s * n / 2)
    im = Image.new("RGBA", (n, n))
    d = ImageDraw.Draw(im)
    if raw:
        d.polygon([at(p) for p in SCUTE], fill=(44, 3, 6, 235))
        m = Image.new("L", (n, n))
        ImageDraw.Draw(m).polygon([at(p, 0.9) for p in SCUTE], fill=255)
        y, x = np.mgrid[0:n, 0:n] / (n - 1) * 2 - 1
        rng = np.random.default_rng(3)
        g = sum(gaussian_filter(rng.standard_normal((n, n)), s) * s for s in (9, 20, 40))
        vein = np.exp(-(g / g.std() / 0.16) ** 2)
        body = np.clip(1 - np.hypot(x / 0.6, y / 1.0), 0, 1)
        c = np.array([120, 8, 12]) + body[..., None] * np.array([100, 12, 12]) + vein[..., None] * np.array([120, 70, 60])
        im.paste(Image.fromarray(c.clip(0, 255).astype(np.uint8), "RGB"), (0, 0), m)
        d.line([at(p) for p in SCUTE + SCUTE[:2]], fill=(236, 84, 76, 255), width=3 * k)
    else:
        top = (0, -0.1)
        for i, shade in enumerate([58, 34, 20, 26, 44, 82]):
            d.polygon([at(SCUTE[i]), at(SCUTE[(i + 1) % 6]), at(top)], fill=(shade, shade - 2, shade + 2, 255))
        d.line([at(SCUTE[0]), at(top), at(SCUTE[3])], fill=(120, 118, 122, 255), width=2 * k)
        d.line([at(p) for p in SCUTE + SCUTE[:2]], fill=(206, 204, 202, 255), width=3 * k)
    return im.resize((160, 160), Image.LANCZOS)


def shard():
    k = 4
    im = Image.new("RGBA", (160 * k, 160 * k))
    d = ImageDraw.Draw(im)
    d.polygon([(200, 90), (470, 250), (330, 560), (180, 340)], fill=(40, 38, 42, 255))
    d.polygon([(200, 90), (470, 250), (300, 300)], fill=(104, 102, 106, 255))
    d.line([(200, 90), (470, 250), (330, 560), (180, 340), (200, 90)], fill=(210, 206, 204, 255), width=10)
    return im.resize((160, 160), Image.LANCZOS)


sheet = Image.new("RGBA", (1024, 512))
sheet.paste(tail(False), (0, 0))
sheet.paste(tail(True), (0, 160))
for i, im in enumerate([cut(False), cut(True), flare(), scute(False), scute(True), shard()]):
    sheet.paste(im, (160 * i, 320))
os.makedirs(OUT, exist_ok=True)
sheet.save(os.path.join(OUT, "HollowUiWounds.png"))

# how it reads at the size of the screen: 3 cuts, and 5 with Raw
demo = Image.new("RGBA", (1100, 420), (38, 42, 58, 255))
for row, n in enumerate((0, 3, 5)):
    w, h, x0, y0 = 660, 103, 300, 20 + 130 * row
    demo.alpha_composite(sheet.crop((0, 0, 1024, 160)).resize((w, h), Image.LANCZOS), (x0, y0))
    edge = 1024 if n == 5 else int((FIRST + 1 + STEP * n) * 512)
    if n:
        demo.alpha_composite(sheet.crop((0, 160, edge, 320)).resize((int(w * edge / 1024), h), Image.LANCZOS), (x0, y0))
    for i in range(n):
        c = sheet.crop((160 if n == 5 and i < 2 else 0, 320, 320 if n == 5 and i < 2 else 160, 480)).resize((116, 116), Image.LANCZOS)
        demo.alpha_composite(c, (int(x0 + (FIRST + 1 + STEP * (i + 0.5)) / 2 * w - 58), y0 - 6))
    for i in range(3):
        raw = i >= 3 - row
        demo.alpha_composite(sheet.crop((640 if raw else 480, 320, 800 if raw else 640, 480)).resize((56, 56), Image.LANCZOS), (x0 - 150 + 44 * i, y0 + 24))
demo.convert("RGB").save(os.path.join(WORK, "demo.jpg"))
