"""Turns the renders into the interface textures: ink washes, brush strokes and the finished atlases.

    python tools/ui_art/compose.py RENDER_DIR OUT_DIR        (needs Pillow and numpy)

Writes HollowUiIcons.png (4 x 2 cells of 256), HollowUiBrush.png (white, tinted in game),
HollowUiRing.png and HollowUiBackdrop.png. Cell positions are repeated in src/client/Ui/Art.luau.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SRC, OUT = sys.argv[1], sys.argv[2]
rng = np.random.default_rng(7)


def noise(h, w, cells_y, cells_x, octaves=3):
    """Smooth value noise, 0..1, with its own density along each axis."""
    total, weight = np.zeros((h, w), np.float32), 0.0
    for o in range(octaves):
        grid = rng.random((max(2, int(cells_y * 2**o)), max(2, int(cells_x * 2**o))), dtype=np.float32)
        layer = Image.fromarray(grid).resize((w, h), Image.BICUBIC)
        total += np.asarray(layer) * 0.5**o
        weight += 0.5**o
    return np.clip(total / weight, 0, 1)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def stroke(h, w, dry=0.6, ragged=0.22, start=0.02):
    """One loaded brush pulled left to right: solid at first, splitting into dry bristle lines."""
    u = np.linspace(0, 1, w, dtype=np.float32)[None, :]
    v = np.linspace(-1, 1, h, dtype=np.float32)[:, None]
    bristle = noise(h, w, h / 5, 2.5, 2)
    edge = 1 - ragged * (0.35 + 0.65 * noise(h, w, 2, 26, 3)) - ragged * 0.8 * noise(h, w, h / 7, 5, 2) * u
    body = step(0, 0.05, edge - np.abs(v))
    cut = dry * step(0.35, 1.0, u + 0.25 * (noise(h, w, h / 9, 2, 2) - 0.5))
    streaks = step(cut - 0.06, cut + 0.1, bristle + 0.12)
    head = step(0, 0.012, u - start * (0.4 + 1.6 * noise(h, w, h / 10, 2, 2)))
    tail = step(0, 0.02, 1 - u - 0.16 * noise(h, w, h / 5, 2, 2) * dry)
    return body * streaks * head * tail


def white(alpha):
    a = (np.clip(alpha, 0, 1) * 255).astype(np.uint8)
    return Image.merge("RGBA", [Image.new("L", a.shape[::-1], 255)] * 3 + [Image.fromarray(a)])


def polar(size, tex, r0, r1, a0, a1):
    """Bends a straight stroke into an arc; angles in degrees, clockwise from the right."""
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    c = (size - 1) / 2
    r = np.hypot(x - c, y - c) / (size / 2)
    a = (np.degrees(np.arctan2(y - c, x - c)) - a0) % 360 / (a1 - a0)
    h, w = tex.shape
    iu, iv = a * (w - 1), (r - r0) / (r1 - r0) * (h - 1)
    ok = (a <= 1) & (iv >= 0) & (iv <= h - 1)
    out = np.zeros((size, size), np.float32)
    out[ok] = tex[iv[ok].astype(int), iu[ok].astype(int)]
    return out


def splatter(size, count, spread, biggest=0.05):
    im = Image.new("L", (size * 2, size * 2))
    d = ImageDraw.Draw(im)
    for _ in range(count):
        ang, dist = rng.random() * 6.283, abs(rng.normal()) * spread * size
        r = max(1.2, rng.pareto(1.6) * size * 0.004)
        r = min(r, size * biggest)
        x, y = size + np.cos(ang) * dist * 2, size + np.sin(ang) * dist * 2
        n = 14
        pts = [(x + np.cos(k / n * 6.283) * r * rng.uniform(1.6, 2.3), y + np.sin(k / n * 6.283) * r * rng.uniform(1.6, 2.3)) for k in range(n)]
        d.polygon(pts, fill=255)
    soft = np.asarray(im.filter(ImageFilter.GaussianBlur(size * 0.007)).resize((size, size), Image.LANCZOS), np.float32) / 255
    return step(0.32, 0.5, soft)  # blur then harden: round wet drops that run into each other


# ------------------------------------------------------------------ icons
CELL, BIG = 256, 512


def plate_mask(inset=0):
    """A square with two blades cut off, drawn large and scaled down for clean edges."""
    s, k, c = BIG * 2, inset * 2, 200
    im = Image.new("L", (s, s))
    ImageDraw.Draw(im).polygon([(c + k * 0.42, k), (s - 1 - k, k), (s - 1 - k, s - c - k * 0.42), (s - c - k * 0.42, s - 1 - k), (k, s - 1 - k), (k, c + k * 0.42)], fill=255)
    return im.resize((BIG, BIG), Image.LANCZOS)


ARCS = {
    "lash": [(0.76, 0.97, 176, 352, 0.8)],
    "rend": [(0.78, 0.92, 195, 345, 0.6)],
    "skewer": [],
}


def icon(name):
    y, x = np.mgrid[0:BIG, 0:BIG].astype(np.float32) / BIG * 2 - 1
    glow = np.exp(-((x * 1.05) ** 2 + (y * 1.05) ** 2) * 1.9)
    wash = noise(BIG, BIG, 5, 5, 5)
    bristle = noise(BIG, BIG, 70, 3, 2)
    level = glow * (0.45 + 0.75 * wash) * (0.75 + 0.4 * bristle)
    bg = np.stack([14 + 172 * level**1.25, 11 + 14 * level, 15 + 20 * level], -1)
    base = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8)).convert("RGBA")
    for r0, r1, a0, a1, strength in ARCS.get(name, []):
        arc = polar(BIG, stroke(160, 1400, 0.75), r0, r1, a0, a1) * strength
        tint = white(arc)
        base.alpha_composite(tint)
    if name == "skewer":  # speed lines along the thrust
        lines = Image.fromarray((stroke(BIG, BIG * 2, 1.0, 0.1) * noise(BIG, BIG * 2, 40, 1.5, 1) ** 3 * 255 * 1.6).clip(0, 255).astype(np.uint8))
        lines = lines.rotate(45, expand=True).crop((512, 512, 1024, 1024)).resize((BIG, BIG))
        base.alpha_composite(white(np.asarray(lines, np.float32) / 255 * 0.55))
    art = Image.open(os.path.join(SRC, name + ".png")).convert("RGBA").resize((BIG, BIG), Image.LANCZOS)
    a = art.getchannel("A")
    shadow = Image.new("RGBA", (BIG, BIG), (4, 2, 4, 255))
    shadow.putalpha(a.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(3)))
    base.alpha_composite(shadow)
    # lift the mid tones: these are looked at the size of a thumbnail
    rgb = np.asarray(art.convert("RGB"), np.float32) / 255
    rgb = np.clip(rgb**0.78 * 1.18, 0, 1)
    art = Image.fromarray((rgb * 255).astype(np.uint8)).convert("RGBA")
    art.putalpha(a)
    base.alpha_composite(art)
    drops = Image.new("RGBA", (BIG, BIG), (236, 228, 216, 255))
    drops.putalpha(Image.fromarray((splatter(BIG, 60, 0.36, 0.011) * 210).astype(np.uint8)))
    base.alpha_composite(drops)
    shade = np.clip(1.12 - 0.42 * (np.abs(x) ** 3 + np.abs(y) ** 3), 0, 1)[..., None]
    rgb = np.asarray(base.convert("RGB"), np.float32) * shade
    out = Image.fromarray(rgb.clip(0, 255).astype(np.uint8)).convert("RGBA")
    out.putalpha(plate_mask(4))
    return out.resize((CELL, CELL), Image.LANCZOS)


def frame():
    """The rim over every icon: a dark bevel, a bone line, and one red blade on the cut corner."""
    outer, mid, inner, core = (np.asarray(plate_mask(i), np.float32) / 255 for i in (0, 8, 13, 26))
    alpha = np.zeros((BIG, BIG), np.float32)
    rgb = np.zeros((BIG, BIG, 3), np.float32)
    y, x = np.mgrid[0:BIG, 0:BIG].astype(np.float32) / BIG
    for band, colour in ((outer - mid, (8, 8, 11)), (mid - inner, (226, 218, 204)), (inner - core, (10, 9, 13))):
        band = np.clip(band, 0, 1)
        lit = 1.0 - 0.55 * (x + y) / 2 if colour[0] > 100 else 1.0
        rgb += band[..., None] * np.array(colour, np.float32) * (lit[..., None] if hasattr(lit, "shape") else lit)
        alpha += band * (0.72 if colour[0] == 10 else 1)
    corner = (1 - step(0.27, 0.275, x + y)) * np.clip(outer - inner, 0, 1)
    rgb = rgb * (1 - corner[..., None]) + corner[..., None] * np.array((226, 34, 48), np.float32)
    im = Image.fromarray(np.dstack([rgb.clip(0, 255), (alpha.clip(0, 1) * 255)]).astype(np.uint8), "RGBA")
    return im.resize((CELL, CELL), Image.LANCZOS)


def icons():
    sheet = Image.new("RGBA", (CELL * 4, CELL * 2))
    for i, n in enumerate(["lash", "skewer", "rend", "burrow", "carapace", "block", "draw"]):
        sheet.paste(icon(n), (i % 4 * CELL, i // 4 * CELL))
    sheet.paste(frame(), (3 * CELL, CELL))
    sheet.save(os.path.join(OUT, "HollowUiIcons.png"))


# ------------------------------------------------------------------ brushes
def brushes():
    sheet = Image.new("RGBA", (1024, 1024), (255, 255, 255, 0))
    sheet.paste(white(stroke(120, 1024, 0.35, 0.16, 0.01)), (0, 4))  # Bar: mostly solid
    sheet.paste(white(stroke(248, 1024, 0.62, 0.2, 0.02)), (0, 132))  # Panel: wide, breaks up on the right
    sheet.paste(white(stroke(56, 1024, 0.85, 0.35, 0.02)), (0, 388))  # Line: a dry underline
    sheet.paste(white(splatter(504, 260, 0.2)), (4, 512))  # Splash
    grain = np.clip(noise(504, 504, 60, 60, 3) * 1.7 - 0.55, 0, 1) * np.clip(noise(504, 504, 4, 4, 4) * 1.8 - 0.4, 0, 1)
    sheet.paste(white(grain), (516, 512))  # Grime
    sheet.save(os.path.join(OUT, "HollowUiBrush.png"))


def ring():
    im = Image.open(os.path.join(SRC, "ring.png")).convert("RGBA")
    rgb = np.asarray(im.convert("RGB"), np.float32) / 255
    out = Image.fromarray((np.clip(rgb**0.82 * 1.15, 0, 1) * 255).astype(np.uint8)).convert("RGBA")
    out.putalpha(im.getchannel("A"))
    out.resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, "HollowUiRing.png"))


def backdrop():
    """A crimson brush circle with the kagune open in front of it; the character stands in the middle."""
    w, h = 1024, 744
    im = Image.new("RGBA", (w, h))
    enso = polar(h, stroke(220, 3000, 0.8, 0.2, 0.004), 0.68, 0.95, -112, 236)
    red = Image.new("RGBA", (h, h), (176, 16, 32, 255))
    red.putalpha(Image.fromarray((enso * 235).astype(np.uint8)))
    im.alpha_composite(red, ((w - h) // 2, 0))
    art = Image.open(os.path.join(SRC, "spread.png")).convert("RGBA").resize((w, h), Image.LANCZOS)
    dark = Image.new("RGBA", (w, h), (5, 3, 6, 255))
    dark.putalpha(art.getchannel("A").filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(4)))
    im.alpha_composite(dark)
    rgb = np.asarray(art.convert("RGB"), np.float32) / 255
    lit = Image.fromarray((np.clip(rgb**0.85 * 1.15, 0, 1) * 255).astype(np.uint8)).convert("RGBA")
    lit.putalpha(art.getchannel("A"))
    im.alpha_composite(lit)
    im.save(os.path.join(OUT, "HollowUiBackdrop.png"))


os.makedirs(OUT, exist_ok=True)
icons()
brushes()
ring()
backdrop()
