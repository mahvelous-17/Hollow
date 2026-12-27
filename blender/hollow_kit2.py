# Hollow detail kit 2: small facade and street details that break up flat walls.
# Same conventions as hollow_kit.py: 1 unit = 1 stud, prop origin = bottom centre,
# front faces -Y (wall-mounted props have their back at y=0), names "<Prop>__<Role>".
import bpy, math, os, sys, random

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "/tmp/hollow_kit2.glb"
random.seed(7)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

MATS = {}
def mat(name, rgb):
    if name in MATS: return MATS[name]
    m = bpy.data.materials.new(name); m.use_nodes = True
    m.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (*rgb, 1)
    MATS[name] = m; return m

parts = {}
def add(prop, role, o, material):
    o.data.materials.clear(); o.data.materials.append(material)
    parts.setdefault((prop, role), []).append(o)

def box(prop, role, size, loc, material, bevel=0.0, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object; o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    if bevel > 0:
        md = o.modifiers.new("bev", "BEVEL"); md.width = bevel; md.segments = 2; md.limit_method = "ANGLE"
    add(prop, role, o, material); return o

def cyl(prop, role, r, depth, loc, material, verts=12, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    o = bpy.context.active_object; add(prop, role, o, material); return o

def torus(prop, role, R, r, loc, material, rot=(0, 0, 0), seg=20):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=seg, minor_segments=6, location=loc, rotation=rot)
    o = bpy.context.active_object; add(prop, role, o, material); return o

def rod(prop, role, a, b, r, material, verts=8):
    """cylinder from point a to point b"""
    ax, ay, az = a; bx, by, bz = b
    dx, dy, dz = bx - ax, by - ay, bz - az
    ln = math.sqrt(dx * dx + dy * dy + dz * dz)
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=ln, location=((ax + bx) / 2, (ay + by) / 2, (az + bz) / 2))
    o = bpy.context.active_object
    o.rotation_mode = "QUATERNION"
    from mathutils import Vector
    o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(Vector((dx, dy, dz)).normalized())
    bpy.ops.object.transform_apply(rotation=True)
    add(prop, role, o, material); return o

WHITE = mat("White", (0.78, 0.78, 0.76))
GREY  = mat("Grey", (0.35, 0.36, 0.37))
DARK  = mat("Dark", (0.04, 0.04, 0.045))
PIPE  = mat("Pipe", (0.55, 0.55, 0.52))
CONC  = mat("Concrete", (0.42, 0.41, 0.39))
BLIND = mat("Blind", (0.85, 0.83, 0.78))
CURT  = mat("Curtain", (0.55, 0.45, 0.35))
GREEN = mat("Leaf", (0.06, 0.16, 0.05))
SOIL  = mat("Soil", (0.08, 0.06, 0.04))

X = 0.0
def nextx():
    global X
    X += 40; return X

# 1. WallAC: outdoor unit on an L bracket, insulated pipe duct running up the wall
P = "WallAC"; x0 = 0.0
box(P, "Body", (3.0, 1.1, 2.1), (x0, -1.0, 1.25), WHITE, 0.1)
torus(P, "Grill", 0.7, 0.05, (x0 - 0.5, -1.57, 1.25), DARK, rot=(math.pi / 2, 0, 0))
torus(P, "Grill", 0.4, 0.04, (x0 - 0.5, -1.57, 1.25), DARK, rot=(math.pi / 2, 0, 0))
cyl(P, "Grill", 0.78, 0.06, (x0 - 0.5, -1.53, 1.25), DARK, verts=20, rot=(math.pi / 2, 0, 0))
for i in range(7):
    box(P, "Grill", (0.6, 0.04, 0.04), (x0 + 0.95, -1.57, 0.55 + i * 0.22), GREY)
for s in (-1, 1):
    box(P, "Bracket", (0.15, 1.6, 0.15), (x0 + s * 1.1, -0.8, 0.12), GREY)
    rod(P, "Bracket", (x0 + s * 1.1, -0.05, 1.2), (x0 + s * 1.1, -1.55, 0.12), 0.07, GREY, 6)
    box(P, "Bracket", (0.2, 0.1, 1.4), (x0 + s * 1.1, -0.05, 0.6), GREY)
box(P, "Duct", (0.45, 0.4, 0.5), (x0 + 1.7, -0.9, 1.6), WHITE, 0.05)
rod(P, "Duct", (x0 + 1.7, -0.9, 1.85), (x0 + 1.7, -0.2, 2.5), 0.17, WHITE)
box(P, "Duct", (0.4, 0.35, 3.0), (x0 + 1.7, -0.18, 4.0), WHITE, 0.05)

# 2. Drainpipe: 10 tall vertical rain pipe with wall clamps and a shoe at the bottom
P = "Drainpipe"; x0 = nextx()
cyl(P, "Pipe", 0.22, 9.6, (x0, -0.45, 5.1), PIPE, verts=12)
rod(P, "Pipe", (x0, -0.45, 0.3), (x0, -0.85, 0.0), 0.22, PIPE)
for z in (1.5, 4.5, 7.5):
    torus(P, "Clamp", 0.25, 0.04, (x0, -0.45, z), GREY, seg=12)
    box(P, "Clamp", (0.08, 0.3, 0.08), (x0, -0.15, z), GREY)

# 3. Parapet: rooftop concrete cap with a steel safety fence on top
P = "Parapet"; x0 = nextx()
box(P, "Cap", (24, 0.9, 1.6), (x0, -0.45, 0.8), CONC, 0.06)
box(P, "Cap", (24.2, 1.1, 0.18), (x0, -0.45, 1.65), CONC, 0.04)
for i in range(13):
    box(P, "Fence", (0.12, 0.12, 3.2), (x0 - 12 + i * 2, -0.45, 3.3), GREY)
for z in (2.4, 3.6, 4.85):
    box(P, "Fence", (24, 0.1, 0.1), (x0, -0.45, z), GREY)

# 4. MeterBox: gas + electric meters with conduits, mounted low on a wall
P = "MeterBox"; x0 = nextx()
for k, (dx, h) in enumerate(((-0.9, 1.1), (0.0, 1.1), (0.9, 1.1))):
    box(P, "Meter", (0.75, 0.45, h), (x0 + dx, -0.25, 3.6), WHITE if k else GREY, 0.06)
    cyl(P, "Dial", 0.22, 0.05, (x0 + dx, -0.5, 3.75), DARK, verts=12, rot=(math.pi / 2, 0, 0))
    rod(P, "Conduit", (x0 + dx, -0.2, 3.0), (x0 + dx, -0.2, 0.0), 0.07, GREY, 6)
box(P, "Meter", (1.6, 0.5, 1.3), (x0, -0.28, 1.4), mat("GasYellow", (0.7, 0.6, 0.15)), 0.05)
rod(P, "Conduit", (x0 - 1.4, -0.2, 0.0), (x0 - 1.4, -0.2, 6.0), 0.1, GREY, 8)

# 5. Bicycle (step-through city bike with front basket), 6 long, lean against nothing
P = "Bicycle"; x0 = nextx()
R = 1.05
for s in (-1, 1):
    torus(P, "Tyre", R, 0.09, (x0 + s * 1.85, 0, R + 0.09), DARK, rot=(math.pi / 2, 0, 0), seg=24)
    torus(P, "Rim", R - 0.12, 0.035, (x0 + s * 1.85, 0, R + 0.09), GREY, rot=(math.pi / 2, 0, 0), seg=24)
    for a in range(6):
        ang = a * math.pi / 3
        rod(P, "Rim", (x0 + s * 1.85, 0, R + 0.09), (x0 + s * 1.85 + math.cos(ang) * (R - 0.12), 0, R + 0.09 + math.sin(ang) * (R - 0.12)), 0.012, GREY, 4)
hub_b, hub_f = (x0 - 1.85, 0, R + 0.09), (x0 + 1.85, 0, R + 0.09)
crank = (x0 - 0.3, 0, 0.95)
seat = (x0 - 0.8, 0, 2.6)
head = (x0 + 1.25, 0, 2.55)
FR = mat("BikeFrame", (0.55, 0.57, 0.6))
for a, b in ((hub_b, crank), (hub_b, seat), (seat, crank), (crank, (x0 + 1.15, 0, 2.2)), ((x0 + 1.15, 0, 2.2), head), (head, hub_f)):
    rod(P, "Frame", a, b, 0.07, FR, 8)
rod(P, "Frame", head, (head[0] - 0.15, 0, 3.15), 0.06, FR)
rod(P, "Frame", (head[0] - 0.15, -0.8, 3.15), (head[0] - 0.15, 0.8, 3.15), 0.05, FR)
box(P, "Seat", (0.9, 0.45, 0.18), (seat[0], 0, 2.75), DARK, 0.06)
box(P, "Basket", (1.0, 1.1, 0.7), (head[0] + 0.45, 0, 2.75), GREY, 0.03)
cyl(P, "Frame", 0.35, 0.08, crank, GREY, verts=12, rot=(math.pi / 2, 0, 0))
box(P, "Guard", (1.9, 0.35, 0.06), (x0 - 1.7, 0, R + 1.2), FR, 0.02, rot=(0, -0.25, 0))

# 6. Guardrail: Japanese pedestrian guard fence segment, 8 long
P = "Guardrail"; x0 = nextx()
for s in (-1, 1):
    cyl(P, "Post", 0.14, 3.0, (x0 + s * 3.9, 0, 1.5), WHITE, verts=10)
    cyl(P, "Post", 0.17, 0.12, (x0 + s * 3.9, 0, 3.0), WHITE, verts=10)
for z in (2.7, 1.0):
    rod(P, "Rail", (x0 - 4, 0, z), (x0 + 4, 0, z), 0.1, WHITE, 10)
for i in range(13):
    rod(P, "Rail", (x0 - 3.6 + i * 0.6, 0, 1.0), (x0 - 3.6 + i * 0.6, 0, 2.7), 0.04, WHITE, 6)

# 7. Blinds A/B/C: 24 wide x 5.7 tall, 4 panes of 6; each pane gets a slatted roller
#    blind pulled to a different depth or a pair of curtains. Sits just behind the
#    FloorFrame (back at y=0), so lit window glass only shows below the blinds.
for variant in "ABC":
    P = "Blinds" + variant; x0 = nextx()
    for i in range(4):
        cx = x0 - 9 + i * 6
        kind = random.random()
        if kind < 0.6:
            drop = random.choice((0.2, 0.35, 0.5, 0.7, 0.9))
            h = 5.2 * drop
            box(P, "Blind", (5.5, 0.08, h), (cx, -0.08, 5.45 - h / 2), BLIND)
            n = max(2, int(h / 0.32))
            for k in range(n):
                box(P, "Slat", (5.5, 0.12, 0.04), (cx, -0.15, 5.45 - (k + 0.5) * h / n), GREY)
            box(P, "Slat", (5.6, 0.2, 0.12), (cx, -0.15, 5.5), GREY)
        elif kind < 0.85:
            open_ = random.choice((0.6, 1.2, 2.0))
            for s in (-1, 1):
                w = (5.5 - open_) / 2
                for f in range(4):
                    box(P, "Curtain", (w / 4 + 0.05, 0.08 + 0.06 * (f % 2), 5.2), (cx + s * (5.5 / 2 - w / 2) + (f - 1.5) * w / 4, -0.1 - 0.06 * (f % 2), 2.85), CURT)
        # else: pane left bare

# 8. Planter: concrete box with a clipped shrub
P = "Planter"; x0 = nextx()
box(P, "Box", (5, 2, 1.6), (x0, 0, 0.8), CONC, 0.08)
box(P, "Soil", (4.6, 1.6, 0.1), (x0, 0, 1.5), SOIL)
for k in range(9):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=random.uniform(0.6, 0.95), location=(x0 - 1.8 + k * 0.45, random.uniform(-0.3, 0.3), 1.9 + random.uniform(0, 0.5)))
    add(P, "Shrub", bpy.context.active_object, GREEN)

# join per role, parent under prop empties
for (prop, role), objs in parts.items():
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True); bpy.context.view_layer.objects.active = o
        for md in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=md.name)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1: bpy.ops.object.join()
    j = bpy.context.active_object; j.name = f"{prop}__{role}"; j.data.name = j.name
props = sorted(set(p for p, _ in parts))
for prop in props:
    e = bpy.data.objects.new(prop, None); scene.collection.objects.link(e)
    for o in list(scene.objects):
        if o.type == "MESH" and o.name.startswith(prop + "__"): o.parent = e
dg = bpy.context.evaluated_depsgraph_get(); tri = {}
for o in scene.objects:
    if o.type == "MESH":
        me = o.evaluated_get(dg).to_mesh(); me.calc_loop_triangles(); tri[o.name] = len(me.loop_triangles)
print("TRIS", sum(tri.values()), tri)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=False, export_apply=True, export_yup=True)
print("EXPORTED", OUT, os.path.getsize(OUT))
