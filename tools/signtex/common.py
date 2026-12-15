"""Shared helpers for Hollow's sign-face texture generator.

Everything is drawn with PIL + numpy. The goal is a face that reads like a
photo of a real Tokyo sign: printed acrylic lit from behind by tubes, real
Japanese typefaces squeezed to fit, small print, and years of city grime.
"""
import math, random, os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops

FONT_DIR = os.environ.get("SIGN_FONTS", "/tmp/fonts")

def F(name):
    return os.path.join(FONT_DIR, name)

FONTS = {
    "goth_black": F("ZenKakuGothicNew-Black.ttf"),
    "goth_bold": F("ZenKakuGothicNew-Bold.ttf"),
    "mplus_black": F("MPLUS1p-Black.ttf"),
    "noto": F("NotoSansJP.ttf"),
    "mincho": F("ShipporiMincho-ExtraBold.ttf"),
    "serif": F("NotoSerifJP.ttf"),
    "brush": F("YujiSyuku-Regular.ttf"),
    "reggae": F("ReggaeOne-Regular.ttf"),
    "decol": F("KaiseiDecol-Bold.ttf"),
    "antique": F("ZenAntique-Regular.ttf"),
    "round": F("MPLUSRounded1c-ExtraBold.ttf"),
    "kiwi": F("KiwiMaru-Medium.ttf"),
    "pop": F("HachiMaruPop-Regular.ttf"),
    "yusei": F("YuseiMagic-Regular.ttf"),
    "dela": F("DelaGothicOne-Regular.ttf"),
    "rock": F("RocknRollOne-Regular.ttf"),
    "dot": F("DotGothic16-Regular.ttf"),
    "oswald": F("Oswald.ttf"),
    "bebas": F("BebasNeue-Regular.ttf"),
    "script": F("Pacifico-Regular.ttf"),
    "sawarabi": F("SawarabiMincho-Regular.ttf"),
}

_font_cache = {}
def font(key, size, weight=None):
    k = (key, size, weight)
    if k not in _font_cache:
        f = ImageFont.truetype(FONTS[key], size)
        if weight is not None:
            try:
                f.set_variation_by_axes([weight])
            except Exception:
                pass
        _font_cache[k] = f
    return _font_cache[k]

def hexc(s, a=255):
    s = s.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), a)

# ---------------------------------------------------------------- text

def text_img(txt, key, size, fill, stroke=0, stroke_fill=None, weight=None, track=0):
    """Render one line of text to a tight RGBA image."""
    f = font(key, size, weight)
    if track == 0:
        bb = f.getbbox(txt, stroke_width=stroke)
        w, h = bb[2] - bb[0], bb[3] - bb[1]
        im = Image.new("RGBA", (max(1, w + 4), max(1, h + 4)), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        d.text((2 - bb[0], 2 - bb[1]), txt, font=f, fill=fill, stroke_width=stroke, stroke_fill=stroke_fill)
        return im
    parts = [text_img(c, key, size, fill, stroke, stroke_fill, weight) for c in txt]
    asc = f.getbbox("国")
    H = max(p.height for p in parts)
    W = sum(p.width for p in parts) + track * (len(parts) - 1)
    im = Image.new("RGBA", (max(1, W), H), (0, 0, 0, 0))
    x = 0
    for c, p in zip(txt, parts):
        cb = f.getbbox(c, stroke_width=stroke)
        y = max(0, cb[1] - asc[1])
        im.alpha_composite(p, (x, min(y, H - p.height)))
        x += p.width + track
    return im

def vtext_img(txt, key, size, fill, stroke=0, stroke_fill=None, weight=None, gap=0.04):
    """Tategaki: stack characters top to bottom, rotate long-vowel marks."""
    f = font(key, size, weight)
    cells = []
    for c in txt:
        cc = c
        rot = False
        if c in "ー〜～-―":
            cc, rot = "ー", True
        g = Image.new("RGBA", (int(size * 1.25), int(size * 1.25)), (0, 0, 0, 0))
        d = ImageDraw.Draw(g)
        d.text((g.width / 2, g.height / 2), cc, font=f, fill=fill, anchor="mm",
               stroke_width=stroke, stroke_fill=stroke_fill)
        if rot:
            g = g.rotate(-90)
        if c in "、。":
            g = g.transform(g.size, Image.AFFINE, (1, 0, -size * 0.45, 0, 1, size * 0.45))
        cells.append(g)
    step = int(size * (1 + gap))
    H = step * len(cells) + int(size * 0.25)
    im = Image.new("RGBA", (int(size * 1.25), H), (0, 0, 0, 0))
    for i, g in enumerate(cells):
        im.alpha_composite(g, (0, i * step))
    bb = im.getbbox()
    return im.crop(bb) if bb else im

def fit(im, w, h, squeeze_min=0.55, grow=True):
    """Scale an image into w x h. Japanese signs squeeze type horizontally
    before they shrink it, so allow a horizontal squash down to squeeze_min."""
    sx, sy = w / im.width, h / im.height
    s = min(sy, sx / squeeze_min) if grow else min(1.0, min(sy, sx / squeeze_min))
    nh = im.height * s
    nw = min(im.width * s, w)
    if im.width * s > w:
        nw = w
    return im.resize((max(1, int(nw)), max(1, int(nh))), Image.LANCZOS)

def paste_c(base, im, cx, cy):
    base.alpha_composite(im, (int(cx - im.width / 2), int(cy - im.height / 2)))

def place(base, im, box, align="c", squeeze_min=0.55):
    x0, y0, x1, y1 = box
    t = fit(im, x1 - x0, y1 - y0, squeeze_min)
    if align == "c":
        x = x0 + (x1 - x0 - t.width) / 2
    elif align == "l":
        x = x0
    else:
        x = x1 - t.width
    y = y0 + (y1 - y0 - t.height) / 2
    base.alpha_composite(t, (int(x), int(y)))
    return t

def shadowed(im, off=(2, 2), blur=1.5, color=(0, 0, 0, 140)):
    pad = int(abs(off[0]) + abs(off[1]) + blur * 3 + 2)
    out = Image.new("RGBA", (im.width + pad * 2, im.height + pad * 2), (0, 0, 0, 0))
    a = im.split()[3]
    sh = Image.new("RGBA", im.size, color)
    sh.putalpha(a.point(lambda v: v * color[3] // 255))
    out.alpha_composite(sh, (pad + off[0], pad + off[1]))
    out = out.filter(ImageFilter.GaussianBlur(blur)) if blur else out
    out.alpha_composite(im, (pad, pad))
    return out

# ---------------------------------------------------------------- noise

def fbm(w, h, rng, octaves=5, base=8):
    acc = np.zeros((h, w), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        n = base * (2 ** o)
        g = rng.random((max(2, h * n // max(w, h) + 2), n + 2)).astype(np.float32)
        im = Image.fromarray((g * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
        acc += np.asarray(im, np.float32) / 255 * amp
        tot += amp
        amp *= 0.5
    acc /= tot
    acc = (acc - acc.min()) / max(1e-6, acc.max() - acc.min())
    return acc

def to_np(im):
    return np.asarray(im.convert("RGBA"), np.float32) / 255

def from_np(a):
    return Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")

# ---------------------------------------------------------------- lighting

def backlight(im, rng, tubes="v", n=None, strength=1.0, tint=None, edge=0.22):
    """Light an acrylic face the way fluorescent tubes or LED modules behind it
    do: bright bands over each tube, darker between them and at the edges."""
    a = to_np(im)
    h, w = a.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    u, v = xx / w, yy / h
    L = np.full((h, w), 0.80, np.float32)
    if tubes in ("v", "h"):
        if n is None:
            n = max(1, round((w if tubes == "v" else h) / (h if tubes == "v" else w) * 1.4))
        coord = u if tubes == "v" else v
        sig = 0.42 / n
        for i in range(n):
            c = (i + 0.5) / n + rng.normal(0, 0.012)
            L += 0.28 * np.exp(-((coord - c) ** 2) / (2 * sig * sig))
        # tube ends are dimmer
        along = v if tubes == "v" else u
        L *= 0.86 + 0.14 * np.sin(np.clip(along, 0, 1) * math.pi) ** 0.5
    elif tubes == "led":
        L += 0.10 * fbm(w, h, rng, 3, 4)
    # edge falloff inside the frame
    ex = np.minimum(u, 1 - u) * w / max(w, h)
    ey = np.minimum(v, 1 - v) * h / max(w, h)
    e = np.minimum(ex, ey)
    L *= 1 - edge * np.exp(-e / 0.06)
    L = 1 + (L - 1) * strength
    L = np.clip(L, 0.45, 1.25)
    rgb = a[..., :3] * L[..., None]
    # overexposed whites bloom slightly warm or cool
    t = np.array(tint if tint is not None else (1.0, 1.0, 1.0), np.float32)
    rgb = rgb * t
    # soft clip like a camera does on a lightbox
    k = 0.86
    rgb = np.where(rgb < k, rgb, k + (1 - k) * (1 - np.exp(-(rgb - k) / (1 - k))))
    a[..., :3] = np.clip(rgb, 0, 1)
    return from_np(a)

def grime(im, rng, amount=1.0, streaks=True, bugs=False, yellow=0.0, top_heavy=True):
    a = to_np(im)
    h, w = a.shape[:2]
    rgb = a[..., :3]
    n = fbm(w, h, rng, 5, 3)
    dirt = (n - 0.45).clip(0, 1) * 0.55 * amount
    yy = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    if top_heavy:
        dirt = dirt + 0.10 * amount * np.exp(-yy / 0.08)
    # vertical run streaks from the top lip
    if streaks:
        s = np.zeros((h, w), np.float32)
        for _ in range(int(rng.integers(6, 18) * amount) + 1):
            x = rng.integers(0, w)
            ln = rng.uniform(0.15, 0.9) * h
            wd = rng.uniform(1, max(2, w / 90))
            str_ = rng.uniform(0.05, 0.22) * amount
            xs = np.arange(w, dtype=np.float32)
            col = np.exp(-((xs - x) ** 2) / (2 * wd * wd))
            row = np.clip(1 - yy[:, 0] * h / ln, 0, 1) ** 0.7
            s += str_ * row[:, None] * col[None, :]
        dirt = dirt + s
    # fine speckle and scratches
    sp = rng.random((h, w)).astype(np.float32)
    dirt += (sp > 0.998) * 0.18 * amount
    dirt = np.clip(dirt, 0, 0.75)
    grime_col = np.array([0.20, 0.17, 0.13], np.float32)
    rgb = rgb * (1 - dirt[..., None]) + grime_col * dirt[..., None] * 0.35
    if yellow:
        rgb = rgb * np.array([1.0, 0.97 - 0.05 * yellow, 0.88 - 0.15 * yellow], np.float32)
    a[..., :3] = rgb
    out = from_np(a)
    if bugs:
        ov = Image.new("RGBA", out.size, (0, 0, 0, 0))
        d = ImageDraw.Draw(ov)
        for _ in range(int(rng.integers(4, 16))):
            x = rng.integers(4, w - 4)
            y = h - rng.integers(3, max(4, int(h * 0.12)))
            r = rng.uniform(0.6, 1.8) * max(1, min(w, h) / 256)
            d.ellipse((x - r, y - r * 0.6, x + r, y + r * 0.6), fill=(25, 20, 15, int(rng.integers(90, 180))))
        out.alpha_composite(ov.filter(ImageFilter.GaussianBlur(0.6)))
    return out

def scratches(im, rng, n=30, alpha=40):
    ov = Image.new("RGBA", im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    w, h = im.size
    for _ in range(n):
        x, y = rng.uniform(0, w), rng.uniform(0, h)
        ang = rng.uniform(0, math.pi)
        ln = rng.uniform(2, w * 0.05)
        d.line((x, y, x + math.cos(ang) * ln, y + math.sin(ang) * ln),
               fill=(255, 255, 255, int(rng.integers(alpha // 3, alpha))), width=1)
    out = im.copy(); out.alpha_composite(ov)
    return out

def sheen(im, rng, strength=0.06):
    a = to_np(im)
    h, w = a.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    ang = rng.uniform(0.6, 1.1)
    d = (xx / w * math.cos(ang) + yy / h * math.sin(ang))
    c = rng.uniform(0.3, 0.8)
    s = np.exp(-((d - c) ** 2) / 0.02) * strength
    a[..., :3] = np.clip(a[..., :3] + s[..., None], 0, 1)
    return from_np(a)

def frame(im, rng, color=(178, 180, 182), px=None, screws=True, dark=False):
    """Bake the aluminium extrusion rim into the face edge."""
    w, h = im.size
    px = px or max(3, int(min(w, h) * 0.035))
    out = im.copy()
    d = ImageDraw.Draw(out)
    base = np.array(color, np.float32)
    for i in range(px):
        t = i / max(1, px - 1)
        # bevel: lit top-left outer, dark inner lip
        k = 1.15 - 0.55 * t if not dark else 0.6 - 0.25 * t
        c = tuple(int(min(255, v * k)) for v in base) + (255,)
        d.rectangle((i, i, w - 1 - i, h - 1 - i), outline=c)
    # inner shadow line onto the acrylic
    ov = Image.new("RGBA", out.size, (0, 0, 0, 0))
    od = ImageDraw.Draw(ov)
    od.rectangle((px, px, w - 1 - px, h - 1 - px), outline=(0, 0, 0, 120))
    od.rectangle((px + 1, px + 1, w - 2 - px, h - 2 - px), outline=(0, 0, 0, 50))
    od.rectangle((px + 2, px + 2, w - 3 - px, h - 3 - px), outline=(0, 0, 0, 20))
    out.alpha_composite(ov)
    if screws:
        r = max(1.2, px * 0.28)
        for (x, y) in ((px / 2, px / 2), (w - px / 2, px / 2), (px / 2, h - px / 2), (w - px / 2, h - px / 2)):
            d.ellipse((x - r, y - r, x + r, y + r), fill=(90, 92, 95, 255))
            d.ellipse((x - r * 0.5, y - r * 0.5, x + r * 0.2, y + r * 0.2), fill=(210, 212, 215, 255))
    # tarnish on the rim
    a = to_np(out)
    n = fbm(w, h, rng, 4, 6)
    mask = np.zeros((h, w), np.float32)
    mask[:px, :] = 1; mask[-px:, :] = 1; mask[:, :px] = 1; mask[:, -px:] = 1
    a[..., :3] *= (1 - mask * (n * 0.35))[..., None]
    return from_np(a)

def gradient(w, h, c0, c1, vertical=True):
    a = np.zeros((h, w, 4), np.float32)
    t = np.linspace(0, 1, h if vertical else w, dtype=np.float32)
    t = t[:, None] if vertical else t[None, :]
    for i in range(3):
        a[..., i] = c0[i] / 255 * (1 - t) + c1[i] / 255 * t
    a[..., 3] = 1
    return from_np(a)

def rgba(c):
    return c if len(c) == 4 else tuple(c) + (255,)
