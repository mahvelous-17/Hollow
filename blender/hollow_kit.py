# Builds the Hollow prop kit in Blender and exports it as GLB.
# Units: 1 Blender unit = 1 Roblox stud (glTF metres arrive 1:1 as studs).
# Each prop sits at origin = bottom centre, front facing -Y, and is spaced along X.
# Object names are "<Prop>__<Role>" so Studio can recolour/re-material by role.
import bpy, bmesh, math, os, sys

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "/tmp/hollow_kit.glb"

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

MATS = {}
def mat(name, rgb):
    if name in MATS: return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    MATS[name] = m
    return m

parts = {}  # (prop, role) -> list of objects to join

def add(prop, role, obj, material):
    obj.data.materials.clear()
    obj.data.materials.append(material)
    parts.setdefault((prop, role), []).append(obj)

def box(prop, role, size, loc, material, bevel=0.0, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    if bevel > 0:
        md = o.modifiers.new("bev", "BEVEL"); md.width = bevel; md.segments = 2; md.limit_method = "ANGLE"
    add(prop, role, o, material)
    return o

def cyl(prop, role, r, depth, loc, material, verts=16, rot=(0, 0, 0), r2=None):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=r2, depth=depth, location=loc, rotation=rot)
    o = bpy.context.active_object
    add(prop, role, o, material)
    return o

def torus(prop, role, R, r, loc, material, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=20, minor_segments=6, location=loc, rotation=rot)
    o = bpy.context.active_object
    add(prop, role, o, material)
    return o

METAL_D = mat("MetalDark", (0.035, 0.037, 0.042))
METAL_L = mat("MetalLight", (0.42, 0.43, 0.45))
FRAME   = mat("Frame", (0.06, 0.062, 0.07))
CONC    = mat("Concrete", (0.40, 0.39, 0.37))
WHITE   = mat("White", (0.80, 0.80, 0.78))
GLASS   = mat("Glass", (0.02, 0.025, 0.035))
LAMP    = mat("Lamp", (1.0, 0.85, 0.65))
RED     = mat("Red", (0.75, 0.05, 0.03))
WOOD    = mat("Wood", (0.12, 0.07, 0.04))

X = 0.0
def nextx(w):
    global X
    X += w + 20
    return X

# 1. FloorFrame: one storey of window frame, 24 wide x 5.7 tall, sill + top ledge, mullions every 6
P = "FloorFrame"; x0 = 0.0
W, H, D = 24.0, 5.7, 0.5
box(P, "Frame", (W, D, 0.35), (x0, 0, 0.175), FRAME, 0.05)            # bottom rail
box(P, "Frame", (W, D, 0.35), (x0, 0, H - 0.175), FRAME, 0.05)         # top rail
for i in range(5):
    box(P, "Frame", (0.35, D, H), (x0 - W / 2 + i * 6 + (0.175 if i == 0 else (-0.175 if i == 4 else 0)), 0, H / 2), FRAME, 0.05)
for i in range(4):
    box(P, "Frame", (6, D * 0.6, 0.18), (x0 - W / 2 + 3 + i * 6, 0, H * 0.72), FRAME, 0.03)   # transom
box(P, "Sill", (W + 0.6, 1.0, 0.28), (x0, -0.35, -0.14), CONC, 0.06)
box(P, "Sill", (W + 0.4, 0.7, 0.4), (x0, -0.2, H + 0.2), CONC, 0.08)

# 2. Balcony: 24 wide slab + railing with balusters and top rail, divider wings
P = "Balcony"; x0 = nextx(24)
box(P, "Slab", (24, 3.6, 0.55), (x0, -1.8, 0.275), WHITE, 0.12)
box(P, "Slab", (24, 0.25, 0.25), (x0, -3.45, -0.1), CONC, 0.04)   # drip edge
box(P, "Rail", (24, 0.22, 0.22), (x0, -3.4, 3.3), METAL_L, 0.05)
box(P, "Rail", (24, 0.12, 0.12), (x0, -3.4, 0.8), METAL_L, 0.0)
n = 60
for i in range(n + 1):
    box(P, "Rail", (0.08, 0.08, 2.5), (x0 - 12 + i * 24 / n, -3.4, 2.05), METAL_L, 0.0)
for s in (-1, 1):
    box(P, "Slab", (0.25, 3.4, 3.2), (x0 + s * 11.9, -1.75, 2.15), WHITE, 0.05)   # end dividers
box(P, "Frosted", (23.6, 0.06, 1.3), (x0, -3.32, 1.55), WHITE, 0.0)

# 3. Shopfront: 12 wide x 10 tall frame, fascia sign box, shutter housing, mullions, threshold
P = "Shopfront"; x0 = nextx(24)
box(P, "Frame", (12, 0.6, 0.5), (x0, -0.1, 0.25), METAL_D, 0.04)              # threshold
for s in (-1, 1):
    box(P, "Frame", (0.5, 0.7, 7.2), (x0 + s * 5.75, -0.1, 3.6), METAL_D, 0.05)  # jambs
box(P, "Frame", (12, 0.7, 0.4), (x0, -0.1, 7.0), METAL_D, 0.04)
for i in (-1, 1):
    box(P, "Frame", (0.18, 0.4, 6.5), (x0 + i * 2.4, -0.05, 3.6), METAL_D, 0.02)
box(P, "Frame", (11, 0.3, 0.12), (x0, -0.05, 1.2), METAL_D, 0.0)     # kick rail
box(P, "Shutter", (12.2, 1.1, 0.9), (x0, -0.45, 7.65), METAL_L, 0.12)   # shutter box
box(P, "Fascia", (12.4, 1.2, 2.2), (x0, -0.6, 9.2), FRAME, 0.1)       # sign box
box(P, "FasciaFace", (11.6, 0.08, 1.7), (x0, -1.22, 9.2), WHITE, 0.0) # sign face
for s in (-1, 1):
    box(P, "Frame", (0.12, 0.9, 0.12), (x0 + s * 4, -1.2, 8.15), METAL_D, 0.0)  # spot arms
    box(P, "Lamp", (0.5, 0.3, 0.2), (x0 + s * 4, -1.6, 8.1), LAMP, 0.04)

# 4. BladeSign: frame for vertical sign, 4.6 deep x 30 tall x 1.2 thick, two wall brackets
P = "BladeSign"; x0 = nextx(24)
box(P, "Face", (1.0, 4.2, 30), (x0, -2.5, 15), WHITE, 0.0)
for s in (-1, 1):
    box(P, "Frame", (1.3, 0.3, 30.2), (x0, -2.5 + s * 2.2, 15), METAL_D, 0.06)
for z in (0.1, 29.9):
    box(P, "Frame", (1.3, 4.7, 0.3), (x0, -2.5, z), METAL_D, 0.06)
for z in (4, 26):
    box(P, "Frame", (0.3, 0.6, 0.3), (x0, -0.2, z), METAL_D, 0.0)

# 5. AC outdoor unit 3 x 1.2 x 2.2 with fan grill
P = "ACUnit"; x0 = nextx(24)
box(P, "Body", (3.0, 1.2, 2.2), (x0, 0, 1.1), WHITE, 0.12)
torus(P, "Grill", 0.75, 0.06, (x0 - 0.5, -0.62, 1.1), METAL_D, rot=(math.pi / 2, 0, 0))
torus(P, "Grill", 0.45, 0.05, (x0 - 0.5, -0.62, 1.1), METAL_D, rot=(math.pi / 2, 0, 0))
cyl(P, "Grill", 0.82, 0.08, (x0 - 0.5, -0.58, 1.1), mat("Vent", (0.12, 0.12, 0.13)), verts=24, rot=(math.pi / 2, 0, 0))
for i in range(6):
    box(P, "Grill", (0.55, 0.05, 0.05), (x0 + 0.95, -0.62, 0.5 + i * 0.25), METAL_D, 0.0)
for s in (-1, 1):
    box(P, "Feet", (0.25, 1.3, 0.25), (x0 + s * 1.2, 0, -0.1), METAL_D, 0.0)

# 6. WaterTank on stand with ladder
P = "WaterTank"; x0 = nextx(24)
cyl(P, "Tank", 2.6, 5, (x0, 0, 5.8), mat("TankBlue", (0.30, 0.38, 0.44)), verts=24)
cyl(P, "Tank", 2.0, 0.6, (x0, 0, 8.6), mat("TankBlue", (0.30, 0.38, 0.44)), verts=24, r2=1.2)
for z in (4.0, 7.5):
    torus(P, "Band", 2.62, 0.08, (x0, 0, z), METAL_D)
for a in range(4):
    ang = a * math.pi / 2 + math.pi / 4
    box(P, "Stand", (0.3, 0.3, 3.3), (x0 + math.cos(ang) * 2, math.sin(ang) * 2, 1.65), METAL_D, 0.0)
box(P, "Stand", (4.4, 4.4, 0.25), (x0, 0, 3.3), METAL_D, 0.0)
for s in (-1, 1):
    box(P, "Stand", (0.1, 0.1, 8.5), (x0 + s * 0.4, -2.75, 4.5), METAL_D, 0.0)
for i in range(16):
    box(P, "Stand", (0.8, 0.08, 0.08), (x0, -2.75, 0.6 + i * 0.5), METAL_D, 0.0)

# 7. VendingMachine 4 x 3 x 7
P = "VendingMachine"; x0 = nextx(24)
box(P, "Body", (4, 3, 7), (x0, 0, 3.5), WHITE, 0.15)
box(P, "Display", (3.3, 0.1, 3.6), (x0, -1.52, 4.7), LAMP, 0.0)
for i in range(3):
    box(P, "Shelf", (3.3, 0.18, 0.12), (x0, -1.58, 3.4 + i * 1.2), FRAME, 0.0)
    for j in range(6):
        cyl(P, "Cans", 0.18, 0.7, (x0 - 1.35 + j * 0.54, -1.62, 3.85 + i * 1.2), mat("Can", (0.7, 0.1, 0.1)), verts=8)
box(P, "Panel", (3.3, 0.15, 1.6), (x0, -1.55, 1.9), FRAME, 0.04)
box(P, "Slot", (2.6, 0.3, 0.6), (x0, -1.45, 0.75), mat("Slot", (0.01, 0.01, 0.01)), 0.05)
for i in range(6):
    box(P, "Buttons", (0.25, 0.1, 0.15), (x0 - 1.25 + i * 0.5, -1.6, 2.4), LAMP, 0.0)
box(P, "Roof", (4.2, 3.2, 0.25), (x0, 0, 7.1), METAL_D, 0.05)

# 8. UtilityPole: tapered concrete pole 26 tall, crossarms, insulators, transformer, step bolts
P = "UtilityPole"; x0 = nextx(24)
cyl(P, "Pole", 0.65, 26, (x0, 0, 13), CONC, verts=14, r2=0.45)
for z, w in ((23.5, 7), (21.5, 5)):
    box(P, "Arm", (w, 0.35, 0.35), (x0, 0, z), METAL_D, 0.0)
    for k in (-1, 0, 1):
        cyl(P, "Insulator", 0.15, 0.6, (x0 + k * (w / 2 - 0.4), 0, z + 0.45), WHITE, verts=8)
cyl(P, "Transformer", 1.1, 2.6, (x0, -1.4, 18.5), METAL_L, verts=16)
cyl(P, "Transformer", 1.15, 0.2, (x0, -1.4, 19.9), METAL_D, verts=16)
box(P, "Arm", (0.25, 1.0, 0.25), (x0, -0.8, 19.6), METAL_D, 0.0)
box(P, "Arm", (0.25, 1.0, 0.25), (x0, -0.8, 17.4), METAL_D, 0.0)
for i in range(10):
    s = 1 if i % 2 == 0 else -1
    box(P, "Arm", (0.6, 0.1, 0.1), (x0 + s * 0.55, 0, 8 + i * 1.2), METAL_D, 0.0)
box(P, "Sign", (0.9, 0.1, 2.4), (x0, -0.6, 7), mat("PoleSign", (0.85, 0.75, 0.15)), 0.02)
box(P, "Arm", (0.15, 1.8, 0.15), (x0, -0.9, 14.6), METAL_D, 0.0)
box(P, "LampHead", (0.8, 1.4, 0.35), (x0, -1.8, 14.5), METAL_D, 0.05)
box(P, "Lamp", (0.6, 1.2, 0.08), (x0, -1.8, 14.3), LAMP, 0.0)

# 9. StreetLight: tapered pole 19 tall, curved arm, LED head (arm reaches -Y)
P = "StreetLight"; x0 = nextx(24)
cyl(P, "Pole", 0.5, 18, (x0, 0, 9), METAL_D, verts=12, r2=0.3)
cyl(P, "Pole", 0.75, 1.2, (x0, 0, 0.6), METAL_D, verts=12)
segs = 8
prev = (x0, 0, 18)
for i in range(1, segs + 1):
    t = i / segs
    ang = t * math.pi / 2
    p = (x0, -t * 6.5, 18 + math.sin(t * math.pi * 0.8) * 1.4)
    mx, my, mz = (prev[0] + p[0]) / 2, (prev[1] + p[1]) / 2, (prev[2] + p[2]) / 2
    dy, dz = p[1] - prev[1], p[2] - prev[2]
    ln = math.hypot(dy, dz)
    box(P, "Pole", (0.3, ln + 0.1, 0.3), (mx, my, mz), METAL_D, 0.0, rot=(math.atan2(dz, dy), 0, 0))
    prev = p
box(P, "Head", (1.4, 3.2, 0.5), (x0, prev[1] - 1.2, prev[2] - 0.1), METAL_D, 0.12)
box(P, "Lamp", (1.1, 2.6, 0.1), (x0, prev[1] - 1.2, prev[2] - 0.38), LAMP, 0.0)

# 10. Lantern (chochin): ribbed, with caps
P = "Lantern"; x0 = nextx(24)
bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=0.7, location=(x0, 0, 1.0))
o = bpy.context.active_object
o.scale = (1, 1, 1.35)
bpy.ops.object.transform_apply(scale=True)
add(P, "Paper", o, RED)
for z in (0.12, 1.88):
    cyl(P, "Cap", 0.42, 0.22, (x0, 0, z), mat("Black", (0.01, 0.01, 0.01)), verts=12)
for z in (0.55, 0.85, 1.15, 1.45):
    rr = 0.7 * math.sqrt(max(0.05, 1 - ((z - 1.0) / 0.95) ** 2))
    torus(P, "Cap", rr + 0.01, 0.025, (x0, 0, z), mat("Black", (0.01, 0.01, 0.01)))

# 11. RoofUnit: louvred rooftop equipment box
P = "RoofUnit"; x0 = nextx(24)
box(P, "Body", (6, 4, 3), (x0, 0, 1.5), METAL_L, 0.1)
for i in range(8):
    box(P, "Louvre", (5.2, 0.12, 0.12), (x0, -2.05, 0.5 + i * 0.3), METAL_D, 0.0)
cyl(P, "Fan", 1.2, 0.3, (x0 + 1.5, 0.5, 3.1), METAL_D, verts=16)
cyl(P, "Fan", 1.3, 0.12, (x0 - 1.5, 0.5, 3.05), METAL_D, verts=16)

# join objects per (prop, role) and parent each prop under an Empty
for (prop, role), objs in parts.items():
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        # apply bevels before join
        for md in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=md.name)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    j = bpy.context.active_object
    j.name = f"{prop}__{role}"
    j.data.name = j.name

props = sorted(set(p for p, _ in parts))
for prop in props:
    e = bpy.data.objects.new(prop, None)
    scene.collection.objects.link(e)
    for o in list(scene.objects):
        if o.type == "MESH" and o.name.startswith(prop + "__"):
            o.parent = e

tri = {}
dg = bpy.context.evaluated_depsgraph_get()
for o in scene.objects:
    if o.type == "MESH":
        me = o.evaluated_get(dg).to_mesh()
        me.calc_loop_triangles()
        tri[o.name] = len(me.loop_triangles)
print("TRIS", tri)
print("PROPS", props)

bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=False, export_apply=True, export_yup=True)
print("EXPORTED", OUT, os.path.getsize(OUT))
