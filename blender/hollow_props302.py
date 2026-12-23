"""Small props for apartment 302 (Hollow prologue).

Run headless:  blender -b -P blender/hollow_props302.py -- blender/out/hollow_props302.glb
(or with the `bpy` pip module: python blender/hollow_props302.py blender/out/hollow_props302.glb)

Conventions (see vault/Research/Cyberpunk buildings/16 Blender to Roblox workflow.md):
  1 Blender unit = 1 stud, sizes are the 1:1 apartment (the building is scaled 1.40x in Studio).
  Every prop is ONE mesh with ONE material: a 64x64 colour-swatch palette, each face's UVs sit in the
  centre of its colour's swatch. Origin at bottom centre (wall items: back centre), front faces -Y.
  Original designs, no logos or real brands. All props well under 2k tris.
"""
import bpy, bmesh, math, sys, os
from mathutils import Vector, Matrix

argv = sys.argv
out = argv[argv.index("--") + 1] if "--" in argv else (argv[1] if len(argv) > 1 and argv[1].endswith(".glb") else "blender/out/hollow_props302.glb")

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# ------------------------------------------------------------------ palette
PALETTE = {}
ORDER = []
def col(name, r, g, b):
    PALETTE[name] = (r / 255, g / 255, b / 255)
    ORDER.append(name)

col("white", 238, 236, 230); col("offwhite", 222, 218, 206); col("black", 22, 22, 24); col("charcoal", 52, 52, 56)
col("grey", 120, 122, 126); col("steel", 170, 172, 176); col("red", 178, 34, 32); col("darkred", 110, 26, 24)
col("cream", 236, 226, 196); col("foil", 196, 198, 200); col("gold", 196, 160, 80); col("noodle", 222, 196, 130)
col("wood", 168, 128, 84); col("darkwood", 92, 64, 44); col("navy", 40, 50, 78); col("blue", 70, 96, 140)
col("green", 70, 104, 72); col("mustard", 196, 150, 52); col("tan", 186, 160, 120); col("bagwhite", 226, 230, 232)
col("bagtie", 214, 202, 120); col("rubber", 40, 40, 42); col("lace", 230, 230, 230); col("screen", 14, 16, 22)
col("ash", 90, 90, 88); col("filter", 214, 160, 90); col("lampbase", 210, 210, 206); col("diffuser", 246, 246, 240)
col("pink", 196, 120, 128); col("paper", 240, 236, 226); col("brown", 120, 84, 56); col("ink", 30, 30, 34)

SW = 4                        # swatch size in px
GRID = 16                     # swatches per row
IMG = SW * GRID               # 64 px

def swatch_uv(name):
    i = ORDER.index(name)
    x, y = i % GRID, i // GRID
    return ((x + 0.5) * SW / IMG, 1 - (y + 0.5) * SW / IMG)

def palette_image():
    img = bpy.data.images.new("HollowPalette302", IMG, IMG, alpha=False)
    px = [0.0] * (IMG * IMG * 4)
    for name in ORDER:
        i = ORDER.index(name)
        x0, y0 = (i % GRID) * SW, IMG - ((i // GRID) + 1) * SW
        r, g, b = PALETTE[name]
        for yy in range(y0, y0 + SW):
            for xx in range(x0, x0 + SW):
                k = (yy * IMG + xx) * 4
                px[k:k + 4] = [r, g, b, 1.0]
    img.pixels[:] = px
    img.filepath_raw = "//HollowPalette302.png"
    img.file_format = "PNG"
    img.pack()
    return img

MATS = {}
def mat(name):
    if name not in MATS:
        m = bpy.data.materials.new("C_" + name)
        MATS[name] = m
    return MATS[name]

# ------------------------------------------------------------------ helpers
def _finish(o, color, smooth=False, bevel=0.0, segs=2):
    # bake every transform into the mesh so the joined prop has an identity transform
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.data.materials.append(mat(color))
    if bevel > 0:
        m = o.modifiers.new("bev", "BEVEL"); m.width = bevel; m.segments = segs; m.limit_method = "ANGLE"
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier="bev")
    if smooth:
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
        o.select_set(False)
    return o

def box(color, size, loc, rot=(0, 0, 0), bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.object; o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(o, color, bevel=bevel)

def cyl(color, r, h, loc, rot=(0, 0, 0), verts=24, r2=None, smooth=True, bevel=0.0):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=h, location=loc, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=r2, depth=h, location=loc, rotation=rot)
    return _finish(bpy.context.object, color, smooth=smooth, bevel=bevel)

def sphere(color, r, loc, scale=(1, 1, 1), segs=16, rings=10):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=r, location=loc)
    o = bpy.context.object; o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(o, color, smooth=True)

def torus(color, R, r, loc, rot=(0, 0, 0), maj=32, mn=10):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=maj, minor_segments=mn, location=loc, rotation=rot)
    return _finish(bpy.context.object, color, smooth=True)

def jitter(o, amount, seed=1):
    """lumpy organic surface (trash bags) without a texture"""
    import random
    rnd = random.Random(seed)
    for v in o.data.vertices:
        n = v.co.normalized() if v.co.length > 0 else Vector((0, 0, 1))
        v.co += n * rnd.uniform(-amount, amount)

def prop(name, parts, pivot="bottom"):
    """join parts into one mesh, palette-UV it, single material, origin at pivot"""
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name; o.data.name = name
    # palette UVs
    me = o.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv = me.uv_layers.active.data
    for poly in me.polygons:
        cname = o.material_slots[poly.material_index].material.name[2:]
        u, v = swatch_uv(cname)
        for li in poly.loop_indices:
            uv[li].uv = (u, v)
    o.data.materials.clear()
    o.data.materials.append(PAL_MAT)
    # origin
    xs = [v.co.x for v in me.vertices]; ys = [v.co.y for v in me.vertices]; zs = [v.co.z for v in me.vertices]
    if pivot == "back":       # wall-mounted: back face centre (+Y is the wall side)
        piv = Vector(((min(xs) + max(xs)) / 2, max(ys), (min(zs) + max(zs)) / 2))
    elif pivot == "top":      # ceiling-mounted: top centre
        piv = Vector(((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, max(zs)))
    else:
        piv = Vector(((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, min(zs)))
    me.transform(Matrix.Translation(-piv))
    o.location = (0, 0, 0)
    bpy.ops.object.select_all(action="DESELECT")
    return o

# single palette material
PAL_IMG = palette_image()
PAL_MAT = bpy.data.materials.new("HollowPalette302")
PAL_MAT.use_nodes = True
nt = PAL_MAT.node_tree
bsdf = nt.nodes.get("Principled BSDF")
tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = PAL_IMG; tex.interpolation = "Closest"
nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 0.6

made = []

# ------------------------------------------------------------------ wall clock (reads 2:45)
def wall_clock():
    R, T = 0.72, 0.16
    rx = math.radians(90)
    p = []
    # case: rim ring (torus) + back plate; face sits slightly recessed
    p.append(torus("black", R - 0.05, 0.06, (0, 0, 0), rot=(rx, 0, 0), maj=48, mn=10))
    p.append(cyl("charcoal", R - 0.02, T * 0.6, (0, T * 0.2, 0), rot=(rx, 0, 0), verts=48))
    p.append(cyl("white", R - 0.08, 0.02, (0, -0.02, 0), rot=(rx, 0, 0), verts=48))
    # hour ticks (12), 4 cardinal ones thicker
    for i in range(12):
        a = i * math.tau / 12
        big = i % 3 == 0
        r = R - 0.17
        L = 0.11 if big else 0.06
        w = 0.035 if big else 0.018
        x, z = math.sin(a) * r, math.cos(a) * r
        p.append(box("ink", (w, 0.01, L), (x, -0.035, z), rot=(0, a, 0)))
    # minute dots
    for i in range(60):
        if i % 5 == 0:
            continue
        a = i * math.tau / 60
        r = R - 0.13
        p.append(box("grey", (0.008, 0.008, 0.022), (math.sin(a) * r, -0.033, math.cos(a) * r), rot=(0, a, 0)))
    # hour numerals (real mesh from Blender text, so they stay sharp up close)
    for n in range(1, 13):
        a = n * math.tau / 12
        r = R - 0.3
        bpy.ops.object.text_add(location=(math.sin(a) * r, -0.032, math.cos(a) * r), rotation=(math.radians(90), 0, 0))
        t = bpy.context.object
        t.data.body = str(n)
        t.data.size = 0.13
        t.data.align_x = "CENTER"; t.data.align_y = "CENTER"
        t.data.extrude = 0.004
        bpy.ops.object.convert(target="MESH")
        p.append(_finish(bpy.context.object, "ink"))
    # hands at 2:45 (hour hand between 2 and 3, minute hand on 9)
    def hand(color, length, width, angle, y, tail=0.08):
        L = length + tail
        cz = (length - tail) / 2
        return box(color, (width, 0.012, L), (math.sin(angle) * cz, y, math.cos(angle) * cz), rot=(0, angle, 0))
    p.append(hand("ink", 0.30, 0.045, math.tau * (2.75 / 12), -0.05))
    p.append(hand("ink", 0.46, 0.03, math.tau * (45 / 60), -0.062))
    p.append(hand("red", 0.50, 0.012, math.tau * (12 / 60), -0.074, tail=0.12))
    p.append(cyl("red", 0.03, 0.03, (0, -0.08, 0), rot=(rx, 0, 0), verts=12))
    # brand-free maker plate: a small cream rectangle under 12
    p.append(box("cream", (0.16, 0.006, 0.05), (0, -0.032, 0.25)))
    return prop("PRP_WallClock", p, pivot="back")

# ------------------------------------------------------------------ cup noodles
def cup_noodle(peeled=True, name="PRP_CupNoodle"):
    H, rb, rt = 0.46, 0.15, 0.215
    p = []
    p.append(cyl("white", rb, H, (0, 0, H / 2), r2=rt, verts=28))
    # printed band and a thin stripe
    p.append(cyl("red", rb + (rt - rb) * 0.45 + 0.004, 0.12, (0, 0, H * 0.48), r2=rb + (rt - rb) * 0.72 + 0.004, verts=28))
    p.append(cyl("gold", rb + (rt - rb) * 0.75 + 0.004, 0.02, (0, 0, H * 0.78), r2=rb + (rt - rb) * 0.8 + 0.004, verts=28))
    # rim lip
    p.append(torus("offwhite", rt, 0.012, (0, 0, H), maj=28, mn=6))
    if peeled:
        # broth surface + noodles, lid peeled back and curled
        p.append(cyl("noodle", rt - 0.015, 0.01, (0, 0, H - 0.05), verts=28))
        for i in range(5):
            a = i * 1.1
            p.append(torus("cream", 0.05 + 0.01 * i, 0.006, (math.cos(a) * 0.06, math.sin(a) * 0.06, H - 0.04), maj=10, mn=4))
        lid = cyl("foil", rt + 0.01, 0.006, (0, rt * 0.9, H + 0.11), rot=(math.radians(-62), 0, 0), verts=28)
        p.append(lid)
        p.append(cyl("red", rt * 0.6, 0.007, (0, rt * 0.9 - 0.003, H + 0.11), rot=(math.radians(-62), 0, 0), verts=20))
    else:
        p.append(cyl("foil", rt + 0.01, 0.008, (0, 0, H + 0.004), verts=28))
        p.append(cyl("red", rt * 0.6, 0.004, (0, 0, H + 0.01), verts=20))
        p.append(box("foil", (0.06, 0.05, 0.004), (0, -rt - 0.02, H + 0.004)))   # pull tab
    return prop(name, p)

# ------------------------------------------------------------------ chopsticks (disposable pair, split)
def chopsticks():
    p = []
    for s in (-1, 1):
        p.append(cyl("tan", 0.012, 0.92, (s * 0.018, 0, 0.012), rot=(0, math.radians(90), math.radians(s * 2)), verts=6, r2=0.007, smooth=False))
    p.append(box("paper", (0.12, 0.05, 0.03), (0, 0.33, 0.015)))   # paper sleeve bunched at one end
    return prop("PRP_Chopsticks", p)

# ------------------------------------------------------------------ smartphone (face up)
def phone():
    p = []
    p.append(box("charcoal", (0.4, 0.82, 0.035), (0, 0, 0.0175), bevel=0.04))
    p.append(box("screen", (0.37, 0.76, 0.004), (0, 0, 0.037)))
    p.append(box("charcoal", (0.08, 0.012, 0.004), (0, 0.36, 0.039)))  # earpiece slot
    p.append(cyl("black", 0.035, 0.01, (0.12, 0.33, -0.004), verts=12))  # camera bump underneath
    return prop("PRP_Phone", p)

# ------------------------------------------------------------------ books (a stack of four)
def books():
    p = []
    z = 0
    specs = [("navy", 0.9, 1.2, 0.16), ("darkred", 0.82, 1.12, 0.12), ("green", 0.86, 1.18, 0.2), ("mustard", 0.7, 1.0, 0.1)]
    for i, (c, w, d, t) in enumerate(specs):
        a = math.radians((-4, 6, -2, 9)[i])
        p.append(box(c, (w, d, t), (0.02 * i, 0, z + t / 2), rot=(0, 0, a), bevel=0.01))
        # page block on three sides (slightly inset, paper colour)
        p.append(box("paper", (w - 0.06, d - 0.04, t - 0.03), (0.02 * i + 0.035 * math.cos(a), 0.035 * math.sin(a), z + t / 2), rot=(0, 0, a)))
        z += t
    return prop("PRP_Books", p)

# ------------------------------------------------------------------ trash bags (lumpy, tied)
def trash_bag(r=0.7, seed=3, name="PRP_TrashBag"):
    p = []
    b = sphere("bagwhite", r, (0, 0, r * 0.9), scale=(1, 0.92, 0.9), segs=20, rings=12)
    jitter(b, r * 0.08, seed)
    p.append(b)
    p.append(cyl("bagwhite", r * 0.14, r * 0.35, (0, 0, r * 1.78), r2=r * 0.05, verts=10))
    for s in (-1, 1):  # knot ears
        e = sphere("bagwhite", r * 0.12, (s * r * 0.15, 0, r * 1.95), scale=(1.6, 0.6, 0.9), segs=10, rings=6)
        p.append(e)
    p.append(torus("bagtie", r * 0.07, r * 0.025, (0, 0, r * 1.72), maj=12, mn=4))
    return prop(name, p)

# ------------------------------------------------------------------ sneakers (pair)
def sneakers():
    p = []
    for s, ang in ((-1, -6), (1, 9)):
        x = s * 0.26
        a = math.radians(ang)
        rot = (0, 0, a)
        p.append(box("white", (0.36, 1.06, 0.1), (x, 0, 0.05), rot=rot, bevel=0.04))           # sole
        up = sphere("charcoal", 0.5, (x, -0.06, 0.2), scale=(0.33, 0.96, 0.3), segs=16, rings=8)  # upper
        up.data.transform(Matrix.Translation((x, -0.06, 0.2)) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Translation((-x, 0.06, -0.2)))
        p.append(up)
        p.append(cyl("black", 0.11, 0.02, (x + math.sin(-a) * 0.2, 0.2 * math.cos(a), 0.36), verts=14))  # opening
        for k in range(4):  # laces
            yy = -0.05 - k * 0.09
            p.append(box("lace", (0.18, 0.02, 0.02), (x + math.sin(-a) * yy, yy * math.cos(a), 0.37 - k * 0.025), rot=rot))
        p.append(box("red", (0.04, 0.3, 0.06), (x + s * 0.17, -0.1, 0.18), rot=rot))   # side stripe
    return prop("PRP_Sneakers", p)

# ------------------------------------------------------------------ closed umbrella leaning (vertical, pivot at tip)
def umbrella():
    p = []
    p.append(cyl("steel", 0.02, 0.18, (0, 0, 0.09), verts=8))                      # ferrule
    p.append(cyl("navy", 0.015, 2.2, (0, 0, 0.18 + 1.1), r2=0.11, verts=8, smooth=False))  # folded canopy
    p.append(torus("navy", 0.1, 0.02, (0, 0, 1.0), maj=16, mn=4))                   # strap
    p.append(cyl("steel", 0.016, 0.9, (0, 0, 2.38 + 0.45), verts=8))                # shaft
    # J handle
    p.append(cyl("darkwood", 0.035, 0.5, (0, 0, 3.28 + 0.25), verts=12))
    p.append(torus("darkwood", 0.13, 0.035, (0.13, 0, 3.78), rot=(math.radians(90), 0, 0), maj=20, mn=8))
    return prop("PRP_Umbrella", p)

# ------------------------------------------------------------------ round ceiling light (flush mount, pivot top)
def ceiling_light():
    p = []
    p.append(cyl("lampbase", 1.3, 0.12, (0, 0, -0.06), verts=48))
    d = sphere("diffuser", 1.25, (0, 0, -0.12), scale=(1, 1, 0.16), segs=40, rings=12)
    # keep only the lower half of the dome
    bpy.context.view_layer.objects.active = d
    bm = bmesh.new(); bm.from_mesh(d.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z > 0.001], context="VERTS")
    bm.to_mesh(d.data); bm.free()
    p.append(d)
    p.append(torus("steel", 1.27, 0.02, (0, 0, -0.12), maj=48, mn=6))
    p.append(cyl("charcoal", 0.012, 0.9, (0.6, 0, -0.55), verts=6))     # pull cord
    p.append(cyl("cream", 0.05, 0.12, (0.6, 0, -1.04), verts=10))        # cord pull
    return prop("PRP_CeilingLight", p, pivot="top")

# ------------------------------------------------------------------ mug (on the table)
def mug():
    p = []
    p.append(cyl("blue", 0.16, 0.36, (0, 0, 0.18), verts=24))
    p.append(cyl("brown", 0.145, 0.01, (0, 0, 0.3), verts=24))           # cold coffee
    p.append(torus("blue", 0.11, 0.03, (0.2, 0, 0.19), rot=(math.radians(90), 0, 0), maj=16, mn=8))
    return prop("PRP_Mug", p)

# ------------------------------------------------------------------ ashtray with butts
def ashtray():
    p = []
    p.append(cyl("steel", 0.3, 0.08, (0, 0, 0.04), verts=24, r2=0.34))
    p.append(cyl("ash", 0.27, 0.01, (0, 0, 0.07), verts=24))
    for i, (x, y, a) in enumerate(((0.08, 0.05, 20), (-0.1, 0.02, 140), (0.0, -0.12, 260))):
        p.append(cyl("filter", 0.022, 0.1, (x, y, 0.09), rot=(0, math.radians(80), math.radians(a)), verts=8))
        p.append(cyl("paper", 0.022, 0.06, (x + math.cos(math.radians(a)) * 0.08, y + math.sin(math.radians(a)) * 0.08, 0.09), rot=(0, math.radians(80), math.radians(a)), verts=8))
    return prop("PRP_Ashtray", p)

for f in (wall_clock, lambda: cup_noodle(True), lambda: cup_noodle(False, "PRP_CupNoodleSealed"), chopsticks, phone, books,
          trash_bag, lambda: trash_bag(0.58, 7, "PRP_TrashBagSmall"), sneakers, umbrella, ceiling_light, mug, ashtray):
    made.append(f())

# lay them out in a row for the preview / Studio import (origins kept at the props' pivots)
x = 0
for o in made:
    o.location = (x, 0, 0)
    w = o.dimensions.x
    x += w + 1.0

tri = 0
for o in made:
    n = sum(len(p.vertices) - 2 for p in o.data.polygons)
    tri += n
    print(f"{o.name}: {n} tris, dims {tuple(round(d, 2) for d in o.dimensions)}")
print("total tris", tri)

os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format="GLB", use_selection=False, export_apply=True)
print("wrote", out)
