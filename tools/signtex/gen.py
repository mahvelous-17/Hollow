import sys, math, random, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from common import *
from content import *

ROMAJI_FONTS = ("oswald", "bebas", "script")

def name_img(txt, fkey, size, fill, stroke=0, sf=None):
    w = 700 if fkey == "noto" else None
    if fkey in ROMAJI_FONTS and any(ord(c) > 0x2FF for c in txt):
        fkey = "goth_black"
    return text_img(txt, fkey, size, fill, stroke, sf, weight=w)

def logo_mark(ch, size, bg, fg, rng, ring=True):
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse((0, 0, size - 1, size - 1), fill=bg)
    if ring:
        k = size * 0.08
        d.ellipse((k, k, size - 1 - k, size - 1 - k), outline=fg, width=max(1, int(size * 0.035)))
    t = text_img(ch, "goth_black" if len(ch) > 1 else "mincho", int(size * 0.62), fg)
    t = fit(t, int(size * 0.62), int(size * 0.62), 0.7)
    paste_c(im, t, size / 2, size / 2)
    return im

# ------------------------------------------------------------ tenant panel
def tenant_panel(t, rng, W=256, H=256, floor="3F"):
    cat, name, sub, style, pal, fk = t
    bg, fg = hexc(pal[0]), hexc(pal[1])
    im = Image.new("RGBA", (W, H), bg)
    d = ImageDraw.Draw(im)
    pad = int(W * 0.06)
    if style == "grad":
        im = gradient(W, H, bg, fg, vertical=rng.random() < 0.5)
        d = ImageDraw.Draw(im)
        fg = (255, 255, 255, 255)
    if style == "split":
        band = int(H * 0.30)
        d.rectangle((0, 0, W, band), fill=bg)
        d.rectangle((0, band, W, H), fill=(250, 250, 248, 255))
    # floor tag
    tag_w = int(W * 0.20)
    tag_col = fg if style in ("white", "vacant", "split") else (255, 255, 255, 255)
    tag_txt_col = (255, 255, 255, 255) if style in ("white", "vacant") else bg
    if style == "split":
        tag_col, tag_txt_col = (255, 255, 255, 255), bg
    if style != "vacant":
        d.rectangle((pad, pad, pad + tag_w, pad + int(tag_w * 0.8)), fill=tag_col)
        ft = text_img(floor, "oswald", 60, tag_txt_col, weight=700)
        place(im, ft, (pad + 3, pad + 3, pad + tag_w - 3, pad + int(tag_w * 0.8) - 3), squeeze_min=0.8)
    # category line
    if style == "split":
        c = text_img(cat, "goth_black", 60, (255, 255, 255, 255) if sum(bg[:3]) < 500 else (20, 20, 20, 255))
        place(im, c, (pad + tag_w + 10, int(H * 0.06), W - pad, int(H * 0.26)), squeeze_min=0.7)
        nb = (pad, int(H * 0.34), W - pad, int(H * 0.78))
        ncol = bg if sum(bg[:3]) < 600 else (20, 20, 20, 255)
        if pal[1] != "#ffffff" and sum(bg[:3]) > 600:
            ncol = fg
    elif style == "vacant":
        c = text_img("テナント募集", "goth_black", 80, fg)
        place(im, c, (pad, int(H * 0.12), W - pad, int(H * 0.42)), squeeze_min=0.6)
        c = text_img("空室あり 事務所・店舗可", "goth_bold", 40, (30, 30, 30, 255))
        place(im, c, (pad, int(H * 0.47), W - pad, int(H * 0.60)), squeeze_min=0.6)
        c = text_img("お問合せは管理会社まで", "goth_black", 70, fg)
        place(im, c, (pad, int(H * 0.64), W - pad, int(H * 0.82)), squeeze_min=0.6)
        c = text_img("(株)東和不動産 管理部", "goth_bold", 30, (60, 60, 60, 255))
        place(im, c, (pad, int(H * 0.84), W - pad, int(H * 0.93)), squeeze_min=0.6)
        nb = None
    else:
        c = text_img(cat, "goth_bold", 48, fg if style == "white" else (fg[0], fg[1], fg[2], 220))
        place(im, c, (pad + tag_w + 10, pad, W - pad, pad + int(tag_w * 0.8)), align="l", squeeze_min=0.6)
        nb = (pad, int(H * 0.30), W - pad, int(H * 0.76))
        ncol = fg
    if nb:
        stroke = 0
        sf = None
        if style in ("solid", "grad"):
            stroke, sf = 4, (0, 0, 0, 160)
        n = name_img(name, fk, 150, ncol, stroke, sf)
        if style in ("dark", "grad"):
            glow = n.filter(ImageFilter.GaussianBlur(6))
            gn = Image.new("RGBA", n.size, (0, 0, 0, 0)); gn.alpha_composite(glow); gn.alpha_composite(n)
            n = gn
        place(im, n, nb, squeeze_min=0.5)
        # sub line
        s = text_img(sub, "oswald" if all(ord(ch) < 0x300 for ch in sub) else "goth_bold", 44,
                     ncol if style != "white" else (60, 60, 60, 255))
        place(im, s, (pad, int(H * 0.79), W - pad, int(H * 0.89)), squeeze_min=0.55)
        # tiny phone line
        ph = ["OPEN 18:00 - LAST", "OPEN 11:00 - 23:00", "年中無休", "定休日 日曜・祝日", "OPEN 20:00 - 5:00", "初めての方歓迎", "完全予約制", "ENTRANCE ↑"][int(rng.integers(0, 8))]
        p = text_img(ph, "goth_bold", 26, (fg[0], fg[1], fg[2], 170) if style != "white" else (90, 90, 90, 255), weight=400)
        place(im, p, (pad, int(H * 0.905), W - pad, int(H * 0.965)), squeeze_min=0.7)
        if style == "dark":
            d = ImageDraw.Draw(im)
            d.rectangle((pad * 0.6, pad * 0.6, W - pad * 0.6, H - pad * 0.6), outline=tuple(int(fg[k] * 0.55 + bg[k] * 0.45) for k in range(3)) + (255,), width=1)
    if style == "white" and rng.random() < 0.7:
        d = ImageDraw.Draw(im)
        d.rectangle((0, H - int(H * 0.025), W, H), fill=fg)
    # lighting + age
    tint = (1.0, 0.99, 0.95) if rng.random() < 0.5 else (0.96, 1.0, 1.04)
    im = backlight(im, rng, "h", n=2, strength=1.0, tint=tint, edge=0.18)
    im = grime(im, rng, amount=rng.uniform(0.25, 0.7), bugs=rng.random() < 0.6, yellow=rng.uniform(0, 0.25))
    im = scratches(im, rng, 8, 22)
    im = sheen(im, rng, 0.04)
    return im

def blade_atlas(tenants, rng, out):
    A = Image.new("RGBA", (1024, 1024), (0, 0, 0, 255))
    floors = ["B1", "1F", "2F", "3F", "4F", "5F", "6F", "7F", "8F", "9F"]
    for i, t in enumerate(tenants[:16]):
        cx, cy = (i % 4) * 256, (i // 4) * 256
        p = tenant_panel(t, rng, floor=floors[int(rng.integers(1, len(floors)))])
        A.alpha_composite(p, (cx, cy))
    A.convert("RGB").save(out, quality=92)
    return A

if __name__ == "__main__":
    rng = np.random.default_rng(7)
    os.makedirs("out", exist_ok=True)
    blade_atlas(TENANTS[:16], rng, "out/blade_a.png")

# ------------------------------------------------------------ fascia (1024x160)
def fascia(s, rng, W=1024, H=160):
    name, sub, small, style, pal, fk, logo = s
    bg, fg = hexc(pal[0]), hexc(pal[1])
    if style == "grad":
        im = gradient(W, H, bg, fg, vertical=False); fg = (255, 255, 255, 255)
    else:
        im = Image.new("RGBA", (W, H), bg)
    d = ImageDraw.Draw(im)
    acc = fg
    if style == "white":
        # coloured stripes top and bottom, classic shop lightbox
        d.rectangle((0, 0, W, int(H * 0.10)), fill=fg)
        d.rectangle((0, H - int(H * 0.21), W, H), fill=fg)
    if style in ("red", "blue", "navy", "green", "yellow"):
        d.rectangle((0, H - int(H * 0.21), W, H), fill=(250, 250, 248, 255) if style != "yellow" else fg)
    if style == "wood":
        # printed wood grain board, lit by goosenecks (not backlit)
        a = to_np(im)
        h, w = a.shape[:2]
        n = fbm(w, h, rng, 5, 3)
        xx = np.linspace(0, 1, w, dtype=np.float32)[None, :]
        grain = 0.5 + 0.5 * np.sin((xx * 40 + n * 6) * math.pi)
        a[..., :3] *= (0.75 + 0.35 * grain)[..., None]
        im = from_np(a); d = ImageDraw.Draw(im)
    # logo
    pad = int(H * 0.12)
    lx = pad
    ls = int(H * 0.62)
    if logo:
        lb = fg if style in ("white", "wood", "dark") else (255, 255, 255, 255)
        lf = bg if style not in ("wood", "dark") else (bg if style == "dark" else (30, 20, 10, 255))
        if style == "grad": lf = hexc(pal[0])
        m = logo_mark(logo, ls, lb, lf, rng)
        im.alpha_composite(m, (lx, int((H * 0.86 - ls) / 2) + 2))
        lx += ls + int(pad * 0.8)
    # name
    stroke, sf = 0, None
    ncol = fg
    if style in ("red", "blue", "navy", "green"):
        ncol = (255, 255, 255, 255); stroke, sf = 3, (0, 0, 0, 120)
    if style == "yellow":
        stroke, sf = 4, (255, 255, 255, 255)
    if style == "grad":
        stroke, sf = 5, (40, 0, 40, 200)
    n = name_img(name, fk, 170, ncol, stroke, sf)
    if style in ("dark", "grad"):
        g = n.filter(ImageFilter.GaussianBlur(5)); gn = Image.new("RGBA", n.size, (0, 0, 0, 0)); gn.alpha_composite(g); gn.alpha_composite(n); n = gn
    if style == "wood":
        n = shadowed(n, (3, 3), 2, (0, 0, 0, 180))
    right = W - pad
    sb = int(W * 0.24)
    tb = place(im, n, (lx, int(H * 0.12), right - sb - 10, int(H * 0.77)), align="l", squeeze_min=0.5)
    # sub (right side stacked)
    scol = ncol if style not in ("white",) else (40, 40, 40, 255)
    sim = text_img(sub, "goth_bold", 50, scol)
    place(im, sim, (right - sb, int(H * 0.14), right, int(H * 0.46)), align="r", squeeze_min=0.5)
    # small print strip
    spc = fg if style in ("red", "blue", "navy", "green") else ((255, 255, 255, 255) if style in ("white",) else scol)
    if style == "yellow": spc = (255, 255, 255, 255) if sum(fg[:3]) < 400 else (30, 30, 30, 255)
    if style in ("red", "blue", "navy", "green"): spc = bg
    sp = text_img(small, "goth_bold", 40, spc)
    place(im, sp, (pad, H - int(H * 0.19), W - pad, H - int(H * 0.06)), align="r", squeeze_min=0.6)
    ph = text_img(["OPEN 11:00 - 23:00", "年中無休 営業中", "OPEN 10:00 - 22:00", "SINCE 1987", "創業昭和四十年", "OPEN 17:00 - 24:00"][int(rng.integers(0, 6))], "goth_black", 50, scol)
    place(im, ph, (right - sb, int(H * 0.50), right, int(H * 0.74)), align="r", squeeze_min=0.7)
    if style == "wood":
        im = frame(im, rng, (60, 45, 30), px=7, screws=False, dark=True)
        im = grime(im, rng, 0.6, streaks=True, yellow=0)
        im = sheen(im, rng, 0.03)
    else:
        tint = (1.0, 0.99, 0.95) if rng.random() < 0.5 else (0.97, 1.0, 1.03)
        im = backlight(im, rng, "v", n=6, strength=0.9, tint=tint, edge=0.2)
        im = grime(im, rng, rng.uniform(0.25, 0.7), bugs=rng.random() < 0.7, yellow=rng.uniform(0, 0.25))
        im = scratches(im, rng, 12, 22)
        im = sheen(im, rng, 0.035)
        im = frame(im, rng, (190, 192, 195), px=6)
    return im

def fascia_atlas(shops, rng, out):
    A = Image.new("RGBA", (1024, 1024), (0, 0, 0, 255))
    for i, s in enumerate(shops[:6]):
        A.alpha_composite(fascia(s, rng), (0, i * 170))
    A.convert("RGB").save(out)
    return A

# ------------------------------------------------------------ stand sign (256x512)
def stand(s, rng, W=256, H=512):
    cat, name, menu, pal = s
    bg, fg = hexc(pal[0]), hexc(pal[1])
    im = Image.new("RGBA", (W, H), bg)
    d = ImageDraw.Draw(im)
    pad = 14
    d.rectangle((0, 0, W, 70), fill=fg)
    c = text_img(cat, "goth_black", 60, bg)
    place(im, c, (pad, 10, W - pad, 60), squeeze_min=0.6)
    v = vtext_img(name, "brush" if not name.isascii() else "goth_black", 110, fg, 3, (0, 0, 0, 120)) if not name.isascii() else text_img(name, "script", 90, fg).rotate(90, expand=True)
    place(im, v, (pad, 82, W // 2 - 4, H - 60), squeeze_min=0.6)
    y = 92
    for (it, pr) in menu:
        a = text_img(it, "goth_bold", 40, fg)
        place(im, a, (W // 2, y, W - pad, y + 34), align="l", squeeze_min=0.5)
        b = text_img(pr, "goth_black", 50, (255, 230, 60, 255) if sum(bg[:3]) < 300 else fg)
        place(im, b, (W // 2, y + 38, W - pad, y + 82), align="r", squeeze_min=0.5)
        d.line((W // 2, y + 92, W - pad, y + 92), fill=tuple(int(fg[k] * 0.45 + bg[k] * 0.55) for k in range(3)) + (255,), width=1)
        y += 108
    d.rectangle((0, H - 52, W, H), fill=fg)
    e = text_img("営業中 ↓ 地下1階", "goth_black", 40, bg)
    place(im, e, (pad, H - 48, W - pad, H - 6), squeeze_min=0.5)
    im = backlight(im, rng, "v", n=2, strength=1.0, edge=0.2)
    im = grime(im, rng, rng.uniform(0.4, 0.9), bugs=True, yellow=rng.uniform(0, 0.3))
    im = scratches(im, rng, 14, 26)
    im = frame(im, rng, (40, 40, 42), px=7, dark=True)
    return im

def stand_atlas(stands, rng, out):
    A = Image.new("RGBA", (1024, 1024), (0, 0, 0, 255))
    for i, s in enumerate(stands[:8]):
        A.alpha_composite(stand(s, rng), ((i % 4) * 256, (i // 4) * 512))
    A.convert("RGB").save(out)
    return A

# ------------------------------------------------------------ nobori flag (128x512)
def nobori(s, rng, W=128, H=512):
    big, top, bot, pal = s
    bg, fg = hexc(pal[0]), hexc(pal[1])
    im = Image.new("RGBA", (W, H), bg)
    d = ImageDraw.Draw(im)
    # chichi loops on the pole side and white border band typical of nobori
    d.rectangle((0, 0, W, 54), fill=fg)
    t = text_img(top, "goth_black", 60, bg)
    place(im, t, (6, 6, W - 6, 48), squeeze_min=0.5)
    v = vtext_img(big, "brush" if rng.random() < 0.6 else "goth_black", 110, fg, 4, (0, 0, 0, 90) if sum(bg[:3]) > 300 else (255, 255, 255, 60))
    place(im, v, (8, 62, W - 8, H - 70), squeeze_min=0.7)
    d.rectangle((0, H - 62, W, H), fill=fg)
    b = text_img(bot, "goth_bold", 50, bg)
    place(im, b, (6, H - 58, W - 6, H - 8), squeeze_min=0.4)
    # fabric: horizontal folds, sun fade, frayed tail
    a = to_np(im)
    yy = np.arange(H, dtype=np.float32)[:, None]
    xx = np.arange(W, dtype=np.float32)[None, :]
    folds = 0.08 * np.sin(yy / H * math.pi * rng.uniform(5, 9) + xx / W * 2.0 + rng.uniform(0, 6))
    folds += 0.05 * np.sin(xx / W * math.pi * 3 + yy / H * 7)
    a[..., :3] *= (1 + folds)[..., None]
    fade = rng.uniform(0.05, 0.25)
    a[..., :3] = a[..., :3] * (1 - fade) + fade * 0.92
    # weave texture
    weave = (np.sin(xx * 2.3) * np.sin(yy * 2.3)) * 0.02
    a[..., :3] += weave[..., None]
    # sides: pole loops (left) as darker stitched band
    a[:, :6, :3] *= 0.85
    im = from_np(a)
    d = ImageDraw.Draw(im)
    for y in range(4, H, 7):
        d.point((7, y), fill=(255, 255, 255, 90))
    im = grime(im, rng, 0.35, streaks=False, yellow=0.1, top_heavy=False)
    return im

def nobori_atlas(nob, rng, out):
    A = Image.new("RGBA", (1024, 1024), (0, 0, 0, 255))
    for i, s in enumerate(nob[:16]):
        A.alpha_composite(nobori(s, rng), ((i % 8) * 128, (i // 8) * 512))
    A.convert("RGB").save(out)
    return A

# ------------------------------------------------------------ wall box sign (512x256)
def wallbox(s, rng, W=512, H=256):
    name, sub, pal, fk = s
    bg, fg = hexc(pal[0]), hexc(pal[1])
    im = Image.new("RGBA", (W, H), bg)
    d = ImageDraw.Draw(im)
    pad = 20
    n = name_img(name, fk, 150, fg)
    place(im, n, (pad, 26, W - pad, 160), squeeze_min=0.45)
    d.rectangle((0, 178, W, H), fill=fg)
    s2 = text_img(sub, "goth_black", 60, bg)
    place(im, s2, (pad, 188, W - pad, 240), squeeze_min=0.5)
    im = backlight(im, rng, "h", n=2, strength=1.0, edge=0.22)
    im = grime(im, rng, rng.uniform(0.5, 1.0), bugs=True, yellow=rng.uniform(0.1, 0.4))
    im = scratches(im, rng, 14, 24)
    im = frame(im, rng, (175, 178, 182), px=9)
    return im

def wallbox_atlas(wb, rng, out):
    A = Image.new("RGBA", (1024, 1024), (0, 0, 0, 255))
    for i, s in enumerate(wb[:8]):
        A.alpha_composite(wallbox(s, rng), ((i % 2) * 512, (i // 2) * 256))
    A.convert("RGB").save(out)
    return A

def all_main():
    rng = np.random.default_rng(7)
    os.makedirs("out", exist_ok=True)
    blade_atlas(TENANTS[:16], rng, "out/blade_a.png")
    blade_atlas(TENANTS[16:32], rng, "out/blade_b.png")
    blade_atlas(TENANTS[32:] + TENANTS[:12], rng, "out/blade_c.png")
    fascia_atlas(SHOPS[0:6], rng, "out/fascia_a.png")
    fascia_atlas(SHOPS[6:12], rng, "out/fascia_b.png")
    fascia_atlas(SHOPS[12:18], rng, "out/fascia_c.png")
    fascia_atlas(SHOPS[18:24], rng, "out/fascia_d.png")
    fascia_atlas(SHOPS[24:27] + SHOPS[0:3], rng, "out/fascia_e.png")
    stand_atlas(STANDS, rng, "out/stand_a.png")
    nobori_atlas(NOBORI, rng, "out/nobori_a.png")
    wallbox_atlas(WALLBOX, rng, "out/wallbox_a.png")

if __name__ == "__main__" and len(sys.argv) > 1 and sys.argv[1] == "all":
    all_main()

# ------------------------------------------------------------ rooftop billboards (1024x512)
def _can(w, h, body, band, txt):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    a = np.zeros((h, w, 4), np.float32)
    x = np.linspace(-1, 1, w, dtype=np.float32)
    shade = (0.35 + 0.75 * np.sqrt(np.clip(1 - x * x, 0, 1)))
    spec = np.exp(-((x + 0.45) ** 2) / 0.006) * 0.8 + np.exp(-((x - 0.55) ** 2) / 0.01) * 0.25
    for i in range(3):
        a[..., i] = (body[i] / 255 * shade + spec)[None, :]
    a[..., 3] = 1
    im = from_np(a)
    d = ImageDraw.Draw(im)
    d.rectangle((0, int(h * 0.35), w, int(h * 0.62)), fill=band)
    t = vtext_img(txt, "brush", 80, (255, 255, 255, 255)) if len(txt) <= 3 else text_img(txt, "brush", 80, (255, 255, 255, 255))
    place(im, t, (int(w * 0.15), int(h * 0.12), int(w * 0.85), int(h * 0.88)), squeeze_min=0.6)
    # re-shade band and text
    b = to_np(im)
    b[..., :3] *= (0.55 + 0.5 * np.sqrt(np.clip(1 - x * x, 0, 1)))[None, :, None]
    b[..., :3] += spec[None, :, None] * 0.6
    # rims
    b[:int(h * 0.05), :, :3] = 0.75 * shade[None, :, None]
    b[-int(h * 0.04):, :, :3] = 0.65 * shade[None, :, None]
    out = from_np(b)
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, w - 1, h - 1), radius=int(w * 0.12), fill=255)
    out.putalpha(m)
    return out

def billboard(kind, rng, W=1024, H=512):
    if kind == "beer":
        im = gradient(W, H, (255, 196, 40), (150, 70, 0))
        d = ImageDraw.Draw(im)
        for _ in range(140):
            x, y, r = rng.uniform(0, W * 0.55), rng.uniform(0, H), rng.uniform(1, 7)
            d.ellipse((x - r, y - r, x + r, y + r), outline=(255, 245, 200, 255), width=1)
        t = vtext_img("極冷生", "brush", 200, (255, 255, 255, 255), 6, (90, 30, 0, 255))
        place(im, shadowed(t, (6, 6), 6), (40, 20, 330, H - 60), squeeze_min=0.8)
        can = _can(200, 380, (200, 205, 210), (190, 10, 20, 255), "極冷")
        im.alpha_composite(shadowed(can, (14, 10), 10, (60, 20, 0, 150)), (560, 40))
        place(im, text_img("キンキンに、", "goth_black", 90, (255, 255, 255, 255), 4, (120, 40, 0, 255)), (300, 60, 550, 150), squeeze_min=0.5)
        place(im, text_img("うまい。", "goth_black", 90, (255, 255, 255, 255), 4, (120, 40, 0, 255)), (300, 160, 550, 260), squeeze_min=0.5)
        place(im, text_img("ゴールドラガー", "goth_black", 80, (120, 30, 0, 255)), (300, 300, 550, 360), squeeze_min=0.5)
        place(im, text_img("新発売", "goth_black", 110, (200, 10, 20, 255), 4, (255, 255, 255, 255)), (300, 365, 550, 450), squeeze_min=0.5)
        place(im, text_img("GOLD LAGER  ALC.5%", "oswald", 40, (255, 255, 255, 255), weight=600), (800, 440, 1000, 470), squeeze_min=0.5)
        place(im, text_img("ストップ！20歳未満飲酒・飲酒運転。妊娠中や授乳期の飲酒は控えましょう。", "goth_bold", 30, (90, 40, 0, 255)), (30, H - 40, W - 30, H - 14), squeeze_min=0.5)
    elif kind == "mobile":
        im = Image.new("RGBA", (W, H), (250, 250, 250, 255))
        d = ImageDraw.Draw(im)
        d.polygon([(0, H), (0, H * 0.55), (W * 0.65, 0), (W, 0), (W, H * 0.1), (W * 0.2, H)], fill=(230, 0, 110, 255))
        d.polygon([(W * 0.72, H), (W, H * 0.45), (W, H)], fill=(20, 20, 30, 255))
        ph = Image.new("RGBA", (180, 360), (0, 0, 0, 0))
        pd = ImageDraw.Draw(ph)
        pd.rounded_rectangle((0, 0, 179, 359), radius=28, fill=(25, 25, 30, 255))
        g = gradient(160, 330, (40, 160, 255), (230, 0, 110))
        m = Image.new("L", g.size, 0); ImageDraw.Draw(m).rounded_rectangle((0, 0, 159, 329), radius=20, fill=255); g.putalpha(m)
        ph.alpha_composite(g, (10, 15))
        place(ph, text_img("5G", "bebas", 120, (255, 255, 255, 255)), (20, 120, 160, 230))
        im.alpha_composite(shadowed(ph.rotate(-8, expand=True, resample=Image.BICUBIC), (10, 10), 10), (700, 50))
        d.rectangle((30, 30, 470, 140), fill=(250, 250, 250, 255))
        place(im, text_img("ひかりモバイル", "round", 100, (230, 0, 110, 255)), (40, 40, 460, 130), align="l", squeeze_min=0.6)
        place(im, text_img("使い放題", "goth_black", 140, (255, 255, 255, 255), 6, (20, 20, 30, 255)), (40, 150, 680, 290), align="l", squeeze_min=0.6)
        place(im, text_img("月額 2,980円〜", "goth_black", 120, (255, 255, 255, 255), 6, (230, 0, 110, 255)), (40, 300, 680, 410), align="l", squeeze_min=0.6)
        place(im, text_img("※税込3,278円。通信速度は混雑状況により変化します。詳しくは店頭またはWEBで。", "goth_bold", 30, (60, 60, 60, 255)), (40, H - 44, 700, H - 18), align="l", squeeze_min=0.4)
    elif kind == "condo":
        im = gradient(W, H, (30, 70, 150), (240, 170, 120))
        d = ImageDraw.Draw(im)
        x = 520
        while x < W:
            bw = rng.integers(40, 110); bh = rng.integers(120, 360)
            d.rectangle((x, H - bh, x + bw, H), fill=(25, 30, 50, 255))
            for wy in range(H - bh + 10, H, 14):
                for wx in range(x + 6, x + bw - 6, 12):
                    if rng.random() < 0.55:
                        d.rectangle((wx, wy, wx + 6, wy + 7), fill=(255, 215, 140, 255))
            x += bw + rng.integers(2, 12)
        tw = 120
        d.rectangle((700, 40, 700 + tw, H), fill=(210, 215, 225, 255))
        for wy in range(50, H, 16):
            d.rectangle((706, wy, 694 + tw, wy + 8), fill=(255, 220, 150, 255) if rng.random() < 0.7 else (60, 70, 90, 255))
        place(im, text_img("THE TOWER", "bebas", 90, (255, 255, 255, 255)), (40, 30, 520, 110), align="l")
        place(im, text_img("新築分譲マンション", "mincho", 80, (255, 255, 255, 255)), (40, 120, 520, 200), align="l", squeeze_min=0.6)
        place(im, text_img("好評分譲中", "mincho", 120, (255, 230, 170, 255), 3, (30, 30, 60, 255)), (40, 210, 520, 330), align="l", squeeze_min=0.6)
        place(im, text_img("モデルルーム公開中 予約受付中", "goth_black", 60, (255, 255, 255, 255)), (40, 350, 640, 410), align="l", squeeze_min=0.5)
        place(im, text_img("※掲載の完成予想図は計画段階の図面を基に描き起こしたもので実際とは異なります。", "goth_bold", 26, (240, 240, 240, 255)), (40, H - 40, 680, H - 16), align="l", squeeze_min=0.4)
    elif kind == "loan":
        im = Image.new("RGBA", (W, H), (255, 255, 255, 255))
        d = ImageDraw.Draw(im)
        d.rectangle((0, 0, W, 110), fill=(245, 180, 0, 255))
        d.rectangle((0, H - 110, W, H), fill=(20, 20, 20, 255))
        # owl mark
        d.ellipse((50, 140, 290, 380), fill=(245, 180, 0, 255))
        d.ellipse((90, 200, 160, 270), fill=(255, 255, 255, 255)); d.ellipse((180, 200, 250, 270), fill=(255, 255, 255, 255))
        d.ellipse((112, 222, 138, 248), fill=(20, 20, 20, 255)); d.ellipse((202, 222, 228, 248), fill=(20, 20, 20, 255))
        d.polygon([(158, 270), (182, 270), (170, 300)], fill=(200, 80, 0, 255))
        place(im, text_img("あなたの暮らしに、ちょうどいい。", "goth_black", 60, (30, 30, 30, 255)), (30, 18, W - 30, 92), squeeze_min=0.5)
        place(im, text_img("フクロウ", "dela", 160, (20, 20, 20, 255)), (330, 130, W - 40, 290), align="l", squeeze_min=0.6)
        place(im, text_img("ご融資 最短30分", "goth_black", 100, (230, 30, 30, 255)), (330, 290, W - 40, 390), align="l", squeeze_min=0.5)
        place(im, text_img("まずはお気軽にご相談を", "goth_black", 70, (245, 180, 0, 255)), (30, H - 100, 560, H - 40), align="l")
        place(im, text_img("ご利用は計画的に。お借入れの際は契約内容をよくご確認ください。", "goth_bold", 24, (220, 220, 220, 255)), (30, H - 34, W - 30, H - 10), align="l", squeeze_min=0.3)
    elif kind == "drink":
        im = gradient(W, H, (0, 120, 210), (190, 235, 255))
        d = ImageDraw.Draw(im)
        for _ in range(60):
            x, y, r = rng.uniform(0, W), rng.uniform(0, H), rng.uniform(2, 14)
            d.ellipse((x - r, y - r, x + r, y + r), fill=(255, 255, 255, 255))
        im = im.filter(ImageFilter.GaussianBlur(1.2))
        bt = Image.new("RGBA", (150, 400), (0, 0, 0, 0))
        bd = ImageDraw.Draw(bt)
        bd.rounded_rectangle((10, 90, 140, 399), radius=30, fill=(200, 235, 255, 255))
        bd.polygon([(45, 20), (105, 20), (130, 95), (20, 95)], fill=(200, 235, 255, 255))
        bd.rectangle((50, 0, 100, 22), fill=(0, 90, 200, 255))
        bd.rectangle((10, 200, 140, 300), fill=(255, 255, 255, 255))
        place(bt, text_img("富嶺", "brush", 70, (0, 90, 200, 255)), (20, 205, 130, 295))
        a = to_np(bt); xx = np.linspace(-1, 1, 150, dtype=np.float32)
        a[..., :3] *= (0.75 + 0.3 * np.sqrt(np.clip(1 - xx * xx, 0, 1)))[None, :, None]
        a[..., :3] += (np.exp(-((xx + 0.5) ** 2) / 0.008) * 0.5)[None, :, None]
        bt = from_np(a)
        im.alpha_composite(shadowed(bt, (10, 10), 8, (0, 40, 90, 140)), (720, 50))
        place(im, vtext_img("天然水", "brush", 150, (255, 255, 255, 255), 5, (0, 70, 160, 255)), (520, 30, 690, 470), squeeze_min=0.8)
        place(im, text_img("南アルプスの森から。", "mincho", 80, (255, 255, 255, 255), 3, (0, 70, 160, 255)), (40, 60, 500, 160), align="l", squeeze_min=0.5)
        place(im, text_img("富嶺の天然水", "goth_black", 110, (0, 60, 150, 255)), (40, 200, 500, 320), align="l", squeeze_min=0.5)
        place(im, text_img("550ml 新ボトル", "goth_black", 70, (255, 255, 255, 255)), (40, 340, 500, 410), align="l", squeeze_min=0.5)
    elif kind == "concert":
        im = gradient(W, H, (10, 5, 25), (60, 0, 60))
        d = ImageDraw.Draw(im)
        for i in range(12):
            x = rng.uniform(0, W)
            d.polygon([(x, 0), (x + 30, 0), (W / 2 + rng.uniform(-200, 200), H)], fill=(120, 40, 200, 255))
        im = im.filter(ImageFilter.GaussianBlur(12))
        n = text_img("NEON RIOT", "bebas", 220, (255, 60, 200, 255))
        g = n.filter(ImageFilter.GaussianBlur(10)); gn = Image.new("RGBA", n.size, (0, 0, 0, 0)); gn.alpha_composite(g); gn.alpha_composite(g); gn.alpha_composite(n)
        place(im, gn, (40, 40, W - 40, 260))
        place(im, text_img("LIVE TOUR 2026 「夜明けの残響」", "goth_black", 70, (255, 255, 255, 255)), (40, 270, W - 40, 340), squeeze_min=0.5)
        place(im, text_img("12.24 THU", "oswald", 80, (120, 220, 255, 255), weight=600), (40, 350, 400, 420), align="l", squeeze_min=0.5)
        place(im, text_img("湾岸アリーナ東京 OPEN 17:00", "goth_black", 70, (120, 220, 255, 255)), (420, 350, W - 40, 420), align="l", squeeze_min=0.5)
        place(im, text_img("チケット一般発売中  主催：ナイトウェーブ / 協力：FM東京湾", "goth_bold", 30, (200, 200, 220, 255)), (40, H - 48, W - 40, H - 18), squeeze_min=0.4)
    elif kind == "clinic":
        im = gradient(W, H, (255, 230, 238), (255, 190, 210), vertical=False)
        d = ImageDraw.Draw(im)
        d.ellipse((620, -120, 1180, 440), fill=(255, 255, 255, 255))
        d.ellipse((700, 60, 960, 320), fill=(240, 150, 180, 255))
        place(im, text_img("美しさに、近道を。", "mincho", 90, (150, 20, 70, 255)), (40, 40, 620, 140), align="l", squeeze_min=0.5)
        place(im, text_img("東京ビューティクリニック", "goth_black", 100, (200, 20, 90, 255)), (40, 160, 640, 260), align="l", squeeze_min=0.5)
        place(im, text_img("医療脱毛 全身5回 49,800円", "goth_black", 80, (40, 40, 40, 255)), (40, 280, 640, 360), align="l", squeeze_min=0.5)
        place(im, text_img("無料カウンセリング", "goth_black", 70, (200, 20, 90, 255)), (40, 380, 340, 440), align="l", squeeze_min=0.5)
        place(im, text_img("新宿・渋谷・池袋", "goth_black", 60, (200, 20, 90, 255)), (360, 385, 640, 435), align="l", squeeze_min=0.5)
        place(im, text_img("※自由診療 リスク・副作用：赤み、腫れ等が生じる場合があります。", "goth_bold", 26, (90, 40, 60, 255)), (40, H - 40, 680, H - 16), align="l", squeeze_min=0.4)
    else:  # game
        im = gradient(W, H, (5, 15, 35), (0, 60, 90))
        d = ImageDraw.Draw(im)
        for _ in range(200):
            x, y = rng.uniform(0, W), rng.uniform(0, H * 0.6)
            d.point((x, y), fill=(255, 255, 255, 255))
        d.polygon([(0, H), (300, 260), (520, 380), (760, 200), (W, 340), (W, H)], fill=(10, 20, 30, 255))
        n = text_img("ANOTHER SKY", "bebas", 200, (120, 240, 255, 255))
        g = n.filter(ImageFilter.GaussianBlur(8)); gn = Image.new("RGBA", n.size, (0, 0, 0, 0)); gn.alpha_composite(g); gn.alpha_composite(n)
        place(im, gn, (40, 30, W - 40, 220))
        place(im, text_img("アナザースカイ ―蒼穹の誓い―", "goth_black", 70, (255, 255, 255, 255)), (40, 230, W - 40, 300), squeeze_min=0.5)
        place(im, text_img("事前登録 100万人突破！", "goth_black", 90, (255, 220, 60, 255), 4, (40, 20, 0, 255)), (40, 320, W - 40, 410), squeeze_min=0.5)
        place(im, text_img("基本プレイ無料（アイテム課金あり） ©2026 SKYWORKS", "goth_bold", 28, (180, 200, 220, 255)), (40, H - 44, W - 40, H - 16), squeeze_min=0.4)
    # printed vinyl on a billboard frame: panel seams, ripples, sun fade, floodlight falloff
    a = to_np(im)
    h, w = a.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    rip = 0.05 * np.sin(xx / w * math.pi * rng.uniform(10, 18) + fbm(w, h, rng, 2, 2) * 6) * (fbm(w, h, rng, 3, 3) > 0.5)
    a[..., :3] *= (1 + rip)[..., None]
    for k in range(1, 4):
        sx = int(w * k / 4 + rng.uniform(-6, 6))
        a[:, sx:sx + 2, :3] *= 0.7
        a[:, sx + 2:sx + 3, :3] = np.minimum(1, a[:, sx + 2:sx + 3, :3] * 1.15)
    fade = rng.uniform(0.06, 0.18)
    a[..., :3] = a[..., :3] * (1 - fade) + fade * np.array([0.85, 0.88, 0.95], np.float32)
    flood = 0.82 + 0.25 * np.exp(-((1 - yy / h) ** 2) / 0.25)
    for fx in (0.2, 0.5, 0.8):
        flood += 0.12 * np.exp(-((xx / w - fx) ** 2) / 0.01) * np.exp(-((1 - yy / h)) / 0.35)
    a[..., :3] *= flood[..., None]
    im = from_np(a)
    im = grime(im, rng, 0.7, streaks=True, yellow=0.1)
    im = frame(im, rng, (120, 122, 126), px=10, screws=False)
    return im

def billboard_atlas(kinds, rng, out):
    A = Image.new("RGBA", (1024, 1024), (0, 0, 0, 255))
    for i, k in enumerate(kinds[:2]):
        A.alpha_composite(billboard(k, rng), (0, i * 512))
    A.convert("RGB").save(out)
    return A

def all_main2():
    rng = np.random.default_rng(11)
    for i in range(4):
        billboard_atlas(BILLBOARDS[i * 2:i * 2 + 2], rng, "out/billboard_%s.png" % "abcd"[i])

if __name__ == "__main__" and len(sys.argv) > 1 and sys.argv[1] == "bb":
    all_main2()
