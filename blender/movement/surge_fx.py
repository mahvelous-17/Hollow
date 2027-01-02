"""The uppercut and the dash: everything they throw into the air, for every kagune and for Ratchet.

  python blender/movement/surge_fx.py OUT_DIR [--preview]

Shapes, with +Y up and -Z the way a dash goes (Roblox studs):
  Gyre1-4   uppercut: three torn sheets wound up round a fighter, in four lengths
  Splash    uppercut: hooked tongues flicked up out of the road
  Crack     uppercut: a flat picture for the road
  Slip      dash: thin sheets drawn off the shoulders and heels. The head is at z = 0, the tail 12 behind
  Heel      dash: a low fan thrown back by the push-off
  Cone      both: air squeezed into a torn ring, opening along -Z
The pictures are grey: SurgeFX.luau tints them. strand2-4 are strand burnt away from its old end.
Writes surge_fx.glb, fx_parts.json and the pictures.
"""
import json, math, os, sys
import numpy as np

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(23)


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Mesh:
    def __init__(s):
        s.v, s.uv, s.f = [], [], []

    def grid(s, pts, uvs, flip=False):
        r, c = pts.shape[:2]
        o = len(s.v)
        s.v += [tuple(p) for p in pts.reshape(-1, 3)]
        s.uv += [tuple(p) for p in uvs.reshape(-1, 2)]
        for i in range(r - 1):
            for j in range(c - 1):
                q = [o + i * c + j, o + i * c + j + 1, o + (i + 1) * c + j + 1, o + (i + 1) * c + j]
                s.f.append(q[::-1] if flip else q)

    def sheet(s, mid, uvs, fat=0.03):
        """A thin sheet with a belly on both sides: closed, so it shows from anywhere."""
        nrm = unit(np.cross(np.gradient(mid, axis=0), np.gradient(mid, axis=1)))
        r, c = mid.shape[:2]
        belly = fat * np.sin(np.pi * np.linspace(0, 1, c))[None, :, None] * np.sin(np.pi * np.linspace(0, 1, r))[:, None, None] + 0.004
        s.grid(mid + nrm * belly, uvs)
        s.grid(mid - nrm * belly, uvs, True)


def uvgrid(u, v):
    return np.stack(np.broadcast_arrays(u[:, None], v[None]), -1)


def gyre(reach):
    """Each sheet: start angle, turns, foot height, top, width, how far out."""
    m = Mesh()
    for a0, turns, y0, y1, wide, far in ((0.0, 1.05, -0.2, 11.2, 3.5, 1.0), (2.3, 0.85, 0.3, 8.6, 2.9, 1.1), (4.3, 0.7, -0.1, 6.2, 2.2, 0.88)):
        n, w = 56, 7
        u, v = np.linspace(0, 1, n), np.linspace(0, 1, w)
        x = u * reach
        y = y0 + (y1 - y0) * x ** 1.25
        # wide on the road, squeezed at the waist, and opening again at the top
        r = far * (3.4 - 1.25 * sstep(0, .5, x) + 1.1 * sstep(.55, 1, x) ** 1.5)
        a = a0 + turns * 2 * np.pi * x ** 0.9
        body = np.clip(np.sin(np.pi * u ** 0.85), 0, 1) ** 0.7 * (0.5 + 0.5 * reach)
        drop = (0.05 + wide * body)[:, None] * v[None]
        lean = 0.26 * drop  # the lower edge hangs outwards
        R = r[:, None] + lean
        A = a[:, None] - 0.05 * drop
        mid = np.stack([R * np.cos(A), y[:, None] - drop * 0.92, R * np.sin(A)], -1)
        m.sheet(mid, uvgrid(u, v), 0.05)
    return m


def splash(seed=5, count=13):
    m = Mesh()
    g = np.random.default_rng(seed)
    for k in range(count):
        a0 = 2 * np.pi * (k + g.uniform(-.3, .3)) / count
        tall = (2.0, 4.4, 2.9)[k % 3] * g.uniform(.8, 1.2)
        n, w = 18, 5
        u, v = np.linspace(0, 1, n), np.linspace(-1, 1, w)
        # leaves the road flat, then hooks up and round
        r = 1.5 + tall * (0.5 * u + 0.12 * u ** 3)
        y = tall * u ** 1.9 - 0.15
        a = a0 + 1.0 * u ** 1.4
        half = tall * 0.17 * np.sin(np.pi * np.clip(u * .9 + .1, 0, 1)) ** 0.8 + 0.01
        out = np.stack([np.cos(a), 0 * a, np.sin(a)], -1)
        side = np.stack([-np.sin(a), 0 * a, np.cos(a)], -1)
        mid = (out * r[:, None] + np.array([0, 1.0, 0])[None] * y[:, None])[:, None] + side[:, None] * (half[:, None] * v[None])[..., None] - out[:, None] * (0.35 * half[:, None] * v[None] ** 2)[..., None]
        m.sheet(mid, uvgrid(0.12 + 0.86 * u, 0.03 + 0.46 * (v + 1)), 0.05)
    return m


LONG = 12.0


def slip():
    """Sheets that start on the body and run straight back, each bent round the line of the dash."""
    m = Mesh()
    # angle, height of the line, out from it, width in radians, length, twist
    for a0, y0, r0, arc, long, twist in ((0.35, .7, 1.45, .95, 1.0, .55), (2.75, .7, 1.45, .95, .92, -.5), (1.57, .9, 1.8, .6, .66, .2), (-.75, -.9, 1.7, .74, .84, -.35), (-2.4, -.9, 1.7, .74, .76, .4)):
        n, w = 40, 6
        u, v = np.linspace(0, 1, n), np.linspace(-.5, .5, w)
        back = 1 - u  # u = 1 is the head
        r = r0 * (1 - 0.30 * sstep(0, .25, u) * 0 - 0.42 * back ** 1.3) * (0.72 + 0.28 * sstep(0, .22, back))
        half = arc * (np.sin(np.pi * np.clip(u, 0, 1) ** 0.9) ** 0.75 * 0.95 + 0.03)
        A = a0 + twist * back[:, None] + half[:, None] * v[None] * 2
        R = r[:, None] * (1 + 0.1 * (v[None] * 2) ** 2)
        wave = 0.16 * np.sin(back * 7 + a0 * 3) * back
        mid = np.stack([R * np.cos(A), y0 * (1 - .35 * back)[:, None] + R * np.sin(A) * .9 + wave[:, None], np.broadcast_to((LONG * long * back)[:, None], R.shape)], -1)
        m.sheet(mid, uvgrid(u, v + .5), 0.035)
    return m


def heel(seed=2):
    m = Mesh()
    g = np.random.default_rng(seed)
    for k in range(7):
        a = (k - 3) * 0.3 + g.uniform(-.08, .08)
        tall = (4.4 if k % 2 else 6.0) * (1 - .1 * abs(k - 3)) * g.uniform(.85, 1.1)
        n, w = 20, 5
        u, v = np.linspace(0, 1, n), np.linspace(-1, 1, w)
        bend = a * (1 + .25 * u) + .3 * u ** 2 * (1 if k % 2 else -1)
        out = np.stack([np.sin(bend), 0 * bend, np.cos(bend)], -1)
        side = np.stack([np.cos(bend), 0 * bend, -np.sin(bend)], -1)
        r = 0.2 + tall * u
        y = 0.1 + tall * .36 * u ** 2.1
        half = tall * .13 * np.sin(np.pi * np.clip(u * .9 + .1, 0, 1)) ** .8 + .01
        mid = (out * r[:, None] + np.array([0, 1.0, 0])[None] * y[:, None])[:, None] + side[:, None] * (half[:, None] * v[None])[..., None] + np.array([0, 1.0, 0])[None, None] * (.5 * half[:, None] * v[None] ** 2)[..., None]
        m.sheet(mid, uvgrid(1 - .9 * u, .03 + .46 * (v + 1)), .04)
    return m


def cone():
    """Four torn arcs of a ring, radius about 2.4, each slipping back from its front edge."""
    m = Mesh()
    for a0, arc, wide, r0 in ((0.2, 1.85, 1.25, 2.3), (2.05, 1.3, .95, 2.55), (3.3, 1.7, 1.4, 2.2), (4.95, 1.25, .9, 2.6)):
        n, w = 30, 5
        u, v = np.linspace(0, 1, n), np.linspace(0, 1, w)
        body = np.sin(np.pi * u) ** .6 * wide + .02
        A = (a0 + arc * u)[:, None] + 0 * v[None]
        R = r0 + .22 * np.sin(u * 3 + a0)[:, None] - .42 * body[:, None] * v[None]
        mid = np.stack([R * np.cos(A), R * np.sin(A), 1.25 * body[:, None] * v[None] + .25 * (u - .5)[:, None]], -1)
        m.sheet(mid, uvgrid(u, v), .03)
    return m


def plane(r):
    m = Mesh()
    x = np.linspace(-r, r, 3)
    X, Z = np.meshgrid(x, x, indexing="ij")
    mid = np.stack([X, 0 * X, Z], -1)
    uv = np.stack([.5 + X / (2 * r), .5 + Z / (2 * r)], -1)
    m.grid(mid + np.array([0, .01, 0]), uv, True)
    m.grid(mid - np.array([0, .01, 0]), uv)
    return m


def parts():
    p = {f"Gyre{i + 1}": (gyre(r), "strand") for i, r in enumerate((.45, .65, .84, 1.0))}
    p |= {"Splash": (splash(), "strand"), "Slip": (slip(), "strand"), "Heel": (heel(), "strand"), "Cone": (cone(), "strand"), "Crack": (plane(5.0), "crack")}
    return p


# ------------------------------------------------------------------ pictures
def noise(h, w, sy, sx):
    f = np.fft.rfft2(rng.standard_normal((h, w)))
    fy, fx = np.fft.fftfreq(h)[:, None], np.fft.rfftfreq(w)[None]
    f *= np.exp(-2 * np.pi ** 2 * ((fy * sy) ** 2 + (fx * sx) ** 2))
    a = np.fft.irfft2(f, (h, w))
    return 0.5 + 0.5 * np.tanh((a - a.mean()) / a.std() * 0.8)


def save(name, g, a=None):
    from PIL import Image
    g = (np.clip(g, 0, 1) * 255).astype(np.uint8)
    x = np.dstack([g, g, g] + ([] if a is None else [(np.clip(a, 0, 1) * 255).astype(np.uint8)]))
    Image.fromarray(x).save(os.path.join(OUT, name + ".png"))


def pictures():
    H, W = 512, 1024
    U, V = np.meshgrid((np.arange(W) + .5) / W, (np.arange(H) + .5) / H)
    # Burning cloth, never a row of lines: a whole body, hot along the front edge, with filaments that wander and
    # cross in it, and a back edge torn into licks that lie back along the way it went.
    def bent(n, amount, sy, sx):
        """n, pulled about by something slower, so that nothing in it runs straight."""
        y = np.clip(np.arange(H)[:, None] + amount * (noise(H, W, sy, sx) - .5), 0, H - 1).astype(int)
        return n[y, np.arange(W)[None]]

    def ridge(n, k):
        return np.clip(1 - np.abs(2 * n - 1), 0, 1) ** k

    # leans: the further back, the further behind
    lag = (np.arange(W)[None] + (V * 190).astype(int)) % W
    rows = np.arange(H)[:, None]
    fold = bent(noise(H, W, 26, 110), 120, 60, 130)[rows, lag]
    thread = ridge(bent(noise(H, W, 9, 80), 110, 50, 100), 5)[rows, lag]
    hair = ridge(bent(noise(H, W, 4, 46), 90, 40, 80), 4)[rows, lag]
    lick = bent(noise(H, W, 17, 78), 70, 40, 90)[rows, lag]
    edge = np.exp(-((V - .07 - .03 * (fold - .5)) / .055) ** 2)
    light = np.clip(.95 * edge + (.62 * thread + .34 * hair) * (1.1 - .75 * V) + .42 * (fold - .38) * (1.1 - V), 0, 1)
    light *= .5 + .5 * sstep(0, .5, U)
    # how much cloth there is left here
    full = 1.02 - 1.0 * V ** 1.15 - .75 * sstep(.38, 0, U) ** 1.4 - .6 * sstep(.8, 1, U) ** 1.5 + .95 * (lick - .5) - .3 * (1 - hair) * sstep(.3, .9, V)
    a = sstep(.1, .34, full) * sstep(0, .03, V) * sstep(1, .93, V) * sstep(0, .03, U) * sstep(1, .985, U)
    a *= np.clip(.5 + .3 * fold + .9 * light - .22 * V, 0, 1)
    deep = .26 + .26 * fold  # its emission is multiplied by this, so it cannot be near black
    save("strand", deep + (1 - deep) * light, a)
    eat = .30 * (1 - lick) + .22 * (1 - fold) + .30 * (1 - U) + .18 * V
    lo, hi = np.percentile(eat, 2), np.percentile(eat, 99)
    eat = (eat - lo) / (hi - lo)
    for i, k in enumerate((.60, .41, .25)):
        left = sstep(0, .07, k - eat)
        lip = np.exp(-((k - eat - .05) / .05) ** 2)
        save(f"strand{i + 2}", deep + (1 - deep) * np.clip(light * (.95 - .12 * i) + .55 * lip, 0, 1), a * left)
    # the whole cloth burns, or at night only its bright threads are left: a row of lines again
    save("strand_glow", np.clip(.16 + .34 * fold * (1.1 - .6 * V) + .62 * light ** 1.2, 0, 1))

    from PIL import Image, ImageDraw, ImageFilter
    S = 1024
    img, soot = Image.new("L", (S, S)), Image.new("L", (S, S))
    d, d2 = ImageDraw.Draw(img), ImageDraw.Draw(soot)

    def run(px, py, way, left, wide, depth):
        while left > 0:
            step = rng.uniform(10, 30)
            way += rng.normal(0, .24)
            nx, ny = px + math.cos(way) * step, py + math.sin(way) * step
            d.line([px, py, nx, ny], fill=255, width=max(1, round(wide)))
            d2.line([px, py, nx, ny], fill=255, width=max(3, round(wide * 2.4 + 5)))
            px, py, left = nx, ny, left - step
            wide *= .93
            if depth and rng.random() < .24:
                run(px, py, way + rng.choice([-1, 1]) * rng.uniform(.5, 1.1), left * rng.uniform(.35, .7), wide * .7, depth - 1)

    for k in range(13):
        w0 = 2 * math.pi * (k + rng.uniform(-.35, .35)) / 13
        q = rng.uniform(20, 90)
        run(S / 2 + q * math.cos(w0), S / 2 + q * math.sin(w0), w0, rng.uniform(200, 440), rng.uniform(6, 12), 2)
    b = lambda im, k: np.asarray(im.filter(ImageFilter.GaussianBlur(k)), float) / 255
    y, x = np.meshgrid((np.arange(S) + .5) / S * 2 - 1, (np.arange(S) + .5) / S * 2 - 1, indexing="ij")
    r = np.hypot(x, y)
    hot, halo, dark = b(img, 1), b(img, 14), b(soot, 3)
    fall = sstep(0, .6, 1 - r)
    heat = np.clip(hot * (1.1 - .6 * r) + .4 * halo, 0, 1) * (.25 + .75 * fall)
    save("crack", heat, np.clip(.8 * dark + 1.3 * halo * fall, 0, 1) * sstep(0, .06, .98 - r))
    save("crack_glow", heat)


def main():
    import bpy
    pictures()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    info = {}
    for name, (m, pic) in parts().items():
        v = np.array(m.v)
        me = bpy.data.meshes.new(name)
        me.from_pydata([(p[0], -p[2], p[1]) for p in v], [], m.f)
        uv = me.uv_layers.new(name="UV")
        for loop in me.loops:
            a = m.uv[loop.vertex_index]
            uv.data[loop.index].uv = (a[0], 1 - a[1])
        for p in me.polygons:
            p.use_smooth = True
        me.validate()
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        lo, hi = v.min(0), v.max(0)
        info[name] = {"center": [round(float(c), 4) for c in (lo + hi) / 2], "size": [round(float(c), 4) for c in hi - lo], "pic": pic, "tris": 2 * len(m.f)}
    json.dump(info, open(os.path.join(OUT, "fx_parts.json"), "w"), indent=1)
    print({k: p["tris"] for k, p in info.items()})
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "surge_fx.glb"), export_format="GLB", export_materials="NONE", export_yup=True)
    if "--preview" in sys.argv:
        preview(bpy, info)


def preview(bpy, info):
    from mathutils import Vector
    from PIL import Image
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples, sc.cycles.use_denoising, sc.cycles.transparent_max_bounces = 8, False, 24
    sc.render.resolution_x, sc.render.resolution_y = 480, 400
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.01, .012, .02, 1)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 28
    mats = {}

    def mat(pic):
        if pic not in mats:
            mt = bpy.data.materials.new(pic)
            mt.use_nodes = True
            nt = mt.node_tree
            nt.nodes.clear()
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = bpy.data.images.load(os.path.join(OUT, pic + ".png"))
            rmp, em, tr, mx, o = (nt.nodes.new("ShaderNode" + k) for k in ("ValToRGB", "Emission", "BsdfTransparent", "MixShader", "OutputMaterial"))
            e = rmp.color_ramp.elements
            e[0].color, e[1].color = (.1, 0, .003, 1), (1, .75, .7, 1)
            e.new(.6).color = (.9, .02, .04, 1)
            em.inputs[1].default_value = 1.5
            nt.links.new(tex.outputs[0], rmp.inputs[0])
            nt.links.new(rmp.outputs[0], em.inputs[0])
            nt.links.new(tex.outputs[1], mx.inputs[0])
            nt.links.new(tr.outputs[0], mx.inputs[1])
            nt.links.new(em.outputs[0], mx.inputs[2])
            nt.links.new(mx.outputs[0], o.inputs[0])
            mats[pic] = mt
        return mats[pic]

    views = {"Gyre2": ((0, -16, 7), (0, 0, 4.5)), "Gyre4": ((0, -16, 7), (0, 0, 4.5)), "Splash": ((0, -12, 5), (0, 0, 1.5)), "Slip": ((11, -9, 4), (0, -5, 0)), "Heel": ((7, -8, 4), (0, -2, .5)), "Cone": ((4, -8, 2), (0, 0, 0)), "Crack": ((0, -7, 9), (0, 0, 0))}
    shots = [(n, info[n]["pic"], v) for n, v in views.items()] + [("Gyre4", "strand3", views["Gyre4"]), ("Slip", "strand3", views["Slip"]), ("Slip", "strand", ((0, -17, 4), (0, 0, 0)))]
    tiles = []
    for i, (name, pic, (e, t)) in enumerate(shots):
        for o in sc.objects:
            if o.type == "MESH":
                o.hide_render = o.name != name
        me = bpy.data.objects[name].data
        me.materials.clear()
        me.materials.append(mat(pic))
        e, t = Vector(e), Vector(t)
        cam.location = e
        cam.rotation_euler = (t - e).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(OUT, f"pv_{i}.png")
        bpy.ops.render.render(write_still=True)
        tiles.append(Image.open(sc.render.filepath).convert("RGB"))
    sheet = Image.new("RGB", (480 * 4, 400 * 3))
    for i, t in enumerate(tiles):
        sheet.paste(t, (480 * (i % 4), 400 * (i // 4)))
    sheet.save(os.path.join(OUT, "preview.png"))


main()
