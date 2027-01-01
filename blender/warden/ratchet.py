"""Ratchet, the Wardens' first weapon: a heavy folding blade with a five-toothed gear drum in its hilt.

    python blender/warden/ratchet.py OUT_DIR [--size 1024] [--preview-only | --bake-only]        (needs bpy, numpy, Pillow)

Writes ratchet.glb (one mesh for each moving part), the shared maps, parts.json and preview pictures.

Weapon space, 1 unit = 1 stud: the grip is at the origin, +Z runs up the blade, +X is the cutting edge, Y is
thickness. Moving parts: Drum and Tooth turn about Y at DRUM; BladeB folds about X at HINGE on to BladeA; Link is
one tooth of the saw chain and runs along the edge. Numbers here are repeated in CombatController.Ratchet.
"""
import json
import math
import os
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector as V
from PIL import Image

OUT = sys.argv[1]
SIZE = int(sys.argv[sys.argv.index("--size") + 1]) if "--size" in sys.argv else 1024
os.makedirs(OUT, exist_ok=True)

DRUM = V((0.02, 0, 0.98))
HINGE = V((0, 0.17, 3.12))
TIP = 5.05

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
MATS = {}


# ---------------------------------------------------------------- materials: what each pass reads
def material(name, base, rough, metal, wear, glow=0.0, grain=(6, 6, 6), dirt=0.5):
    """base colour, its roughness and metalness; wear: what shows where an edge is rubbed bare."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    n, l = t.nodes, t.links
    n.clear()
    out = n.new("ShaderNodeOutputMaterial")
    emit = n.new("ShaderNodeEmission")
    pbr = n.new("ShaderNodeBsdfPrincipled")
    bev = n.new("ShaderNodeBevel")
    bev.samples, bev.inputs["Radius"].default_value = 8, 0.022
    wide = n.new("ShaderNodeBevel")
    wide.samples, wide.inputs["Radius"].default_value = 8, 0.035
    geo = n.new("ShaderNodeNewGeometry")
    tex = n.new("ShaderNodeTexCoord")

    def math_(op, a, b=None, clamp=False):
        q = n.new("ShaderNodeMath")
        q.operation, q.use_clamp = op, clamp
        for i, x in enumerate((a, b)):
            if x is None:
                continue
            if isinstance(x, (int, float)):
                q.inputs[i].default_value = x
            else:
                l.new(x, q.inputs[i])
        return q.outputs[0]

    def noise(scale, detail, stretch=(1, 1, 1)):
        mp = n.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = stretch
        l.new(tex.outputs["Object"], mp.inputs[0])
        q = n.new("ShaderNodeTexNoise")
        q.inputs["Scale"].default_value, q.inputs["Detail"].default_value = scale, detail
        l.new(mp.outputs[0], q.inputs["Vector"])
        return q.outputs[0]

    def mix(a, b, f):
        q = n.new("ShaderNodeMix")
        q.data_type = "RGBA"
        for sock, x in ((q.inputs[6], a), (q.inputs[7], b)):
            if isinstance(x, tuple):
                sock.default_value = (*x, 1)
            else:
                l.new(x, sock)
        l.new(f, q.inputs[0])
        return q.outputs[2]

    dot = n.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    l.new(wide.outputs[0], dot.inputs[0])
    l.new(geo.outputs["Normal"], dot.inputs[1])
    edge = math_("SUBTRACT", 1, dot.outputs["Value"])
    # the paint comes off in chips, not in a line
    chips = noise(9, 6)
    worn = math_("MULTIPLY", math_("SUBTRACT", math_("ADD", math_("MULTIPLY", edge, 5.5), math_("MULTIPLY", chips, 0.9)), 0.78), 7, True)
    scratch = noise(5, 3, (1, 1, 26))
    fine = math_("MULTIPLY", math_("SUBTRACT", scratch, 0.66), 9, True)
    worn = math_("MAXIMUM", worn, math_("MULTIPLY", fine, 0.35 if metal < 0.5 else 0.5))
    ao = n.new("ShaderNodeAmbientOcclusion")
    ao.samples, ao.inputs["Distance"].default_value = 12, 0.3
    grime = math_("MULTIPLY", math_("SUBTRACT", 1, ao.outputs["AO"]), dirt * 1.7, True)
    cloud = math_("ADD", 0.84, math_("MULTIPLY", noise(2.3, 5, grain), 0.32))
    tint = n.new("ShaderNodeMix")
    tint.data_type, tint.blend_type = "RGBA", "MULTIPLY"
    tint.inputs[0].default_value = 1
    tint.inputs[6].default_value = (*base, 1)
    l.new(cloud, tint.inputs[7])
    col = mix(tint.outputs[2], wear, worn)
    col = mix(col, (0.012, 0.013, 0.016), grime)
    r = math_("ADD", math_("MULTIPLY", math_("SUBTRACT", chips, 0.5), 0.22), rough, True)
    r = math_("ADD", math_("MULTIPLY", r, math_("SUBTRACT", 1, worn)), math_("MULTIPLY", worn, 0.3), True)
    r = math_("ADD", r, math_("MULTIPLY", grime, 0.3), True)
    k = math_("MULTIPLY", math_("MAXIMUM", worn, metal), math_("SUBTRACT", 1, math_("MULTIPLY", grime, 0.7)), True)
    g = n.new("ShaderNodeValue")
    g.outputs[0].default_value = glow
    l.new(bev.outputs[0], pbr.inputs["Normal"])
    l.new(col, pbr.inputs["Base Color"])
    l.new(r, pbr.inputs["Roughness"])
    l.new(k, pbr.inputs["Metallic"])
    if glow:
        pbr.inputs["Emission Color"].default_value = (0.3, 0.62, 1, 1)
        pbr.inputs["Emission Strength"].default_value = glow * 5
    l.new(pbr.outputs[0], out.inputs[0])
    image = n.new("ShaderNodeTexImage")
    n.active = image
    MATS[name] = dict(m=m, out=out, emit=emit, pbr=pbr, image=image, color=col, rough=r, metal=k, glow=g.outputs[0])


material("Steel", (0.075, 0.085, 0.1), 0.42, 0.9, (0.42, 0.45, 0.5), grain=(1, 1, 7))
material("Edge", (0.5, 0.53, 0.58), 0.24, 1.0, (0.7, 0.73, 0.78), grain=(14, 14, 1), dirt=0.25)
material("Plate", (0.52, 0.57, 0.63), 0.5, 0.0, (0.2, 0.22, 0.25), dirt=0.75)
material("Dark", (0.028, 0.031, 0.037), 0.55, 0.6, (0.3, 0.32, 0.36))
material("Rubber", (0.018, 0.018, 0.021), 0.82, 0.0, (0.05, 0.05, 0.055))
material("Glow", (0.5, 0.56, 0.62), 0.3, 0.0, (0.5, 0.56, 0.62), glow=1.0, dirt=0)


# ---------------------------------------------------------------- shapes
def obj(bm, mat, soft=0.0, seg=1):
    me = bpy.data.meshes.new("m")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(MATS[mat]["m"])
    o = bpy.data.objects.new("o", me)
    scene.collection.objects.link(o)
    if soft:
        b = o.modifiers.new("b", "BEVEL")
        b.width, b.segments, b.limit_method, b.angle_limit = soft, seg, "ANGLE", math.radians(38)
    return o


def slab(points, y0, y1, mat, soft=0.014, holes=()):
    """An outline in X, Z pushed from y0 to y1, with holes cut through."""
    o = obj(prism(points, y0, y1), mat, 0)
    for h in holes:
        c = obj(prism(h, y0 - 0.2, y1 + 0.2), mat)
        b = o.modifiers.new("c", "BOOLEAN")
        b.operation, b.object, b.solver = "DIFFERENCE", c, "EXACT"
        bake_mods(o)
        bpy.data.objects.remove(c)
    if soft:
        b = o.modifiers.new("b", "BEVEL")
        b.width, b.segments, b.limit_method, b.angle_limit = soft, 1, "ANGLE", math.radians(38)
    return o


def prism(points, y0, y1):
    bm = bmesh.new()
    a = [bm.verts.new((x, y0, z)) for x, z in points]
    b = [bm.verts.new((x, y1, z)) for x, z in points]
    k = len(points)
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    for i in range(k):
        bm.faces.new((a[i], a[(i + 1) % k], b[(i + 1) % k], b[i]))
    return bm


def bake_mods(o):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
    o.modifiers.clear()
    o.data = me


def rod(a, b, r, mat, sides=14, soft=0.0, r2=None):
    a, b = V(a), V(b)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=r, radius2=r if r2 is None else r2, depth=(b - a).length)
    q = (b - a).to_track_quat("Z", "Y")
    bmesh.ops.transform(bm, matrix=Matrix.Translation((a + b) / 2) @ q.to_matrix().to_4x4(), verts=bm.verts)
    return obj(bm, mat, soft)


def bolt(x, z, y, r=0.04):
    s = 1 if y > 0 else -1
    return [rod((x, y - s * 0.02, z), (x, y + s * 0.016, z), r, "Edge", 6, 0.006)]


def ngon(cx, cz, r, k, turn=0.0):
    return [(cx + r * math.cos(turn + math.tau * i / k), cz + r * math.sin(turn + math.tau * i / k)) for i in range(k)]


def both(fn):
    return fn(1) + fn(-1)


def wedge(spine, edge, half, thin, mat):
    """A blade's cross-section run along pairs of points: full thickness at the spine side, `thin` at the edge."""
    bm = bmesh.new()
    rows = []
    for (sx, sz), (ex, ez) in zip(spine, edge):
        rows.append([bm.verts.new(p) for p in ((sx, -half, sz), (sx, half, sz), (ex, thin, ez), (ex, -thin, ez))])
    for p, q in zip(rows, rows[1:]):
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((p[i], p[j], q[j], q[i]))
    bm.faces.new(rows[0][::-1])
    bm.faces.new(rows[-1])
    return obj(bm, mat, 0.006)


PARTS = {}


def part(name, pieces, pivot=(0, 0, 0)):
    for o in pieces:
        bake_mods(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in pieces:
        o.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = o.data.name = name
    t = o.modifiers.new("t", "TRIANGULATE")
    t.keep_custom_normals = True
    bake_mods(o)
    PARTS[name] = o
    return o


# ---------------------------------------------------------------- the weapon
# grip: a wrapped handle, a motor under the hand, a bar over the knuckles
g = [rod((0, 0, -0.5), (0, 0, 0.52), 0.105, "Rubber", 12)]
for i in range(8):
    z = -0.42 + i * 0.115
    g.append(rod((0, 0, z), (0, 0, z + 0.07), 0.128, "Rubber", 12, 0.014))
g += [
    rod((0, 0, -0.62), (0, 0, -0.48), 0.17, "Steel", 14, 0.02),
    rod((0, 0, -0.9), (0, 0, -0.62), 0.205, "Plate", 14, 0.03),
    rod((0, 0, -0.98), (0, 0, -0.9), 0.15, "Dark", 14, 0.015),
    rod((0, 0, -0.795), (0, 0, -0.765), 0.212, "Glow", 14),
    slab([(0.1, -0.74), (0.36, -0.62), (0.46, -0.36), (0.46, 0.2), (0.36, 0.46), (0.36, 0.2), (0.35, -0.3), (0.28, -0.5), (0.1, -0.58)], -0.06, 0.06, "Steel", 0.02),
    slab([(0.4, -0.3), (0.5, -0.24), (0.5, 0.1), (0.4, 0.16)], -0.075, 0.075, "Plate", 0.018),
]
part("Grip", g)

# housing: two cheeks with the drum open to view between them
outer = [(-0.2, 0.44), (0.2, 0.44), (0.44, 0.56), (0.57, 0.86), (0.55, 1.14), (0.42, 1.36), (0.42, 1.56), (-0.4, 1.56), (-0.46, 1.3), (-0.55, 1.1), (-0.52, 0.76), (-0.4, 0.54)]
h = []
for s in (1, -1):
    y = sorted((s * 0.15, s * 0.205))
    h.append(slab(outer, *y, "Plate", 0.016, [ngon(DRUM.x, DRUM.z, 0.395, 20)]))
    h += [o for x, z in ((-0.36, 1.4), (0.3, 1.42), (-0.42, 0.72), (0.42, 0.68)) for o in bolt(x, z, s * 0.205)]
    # a bridge over the drum, off centre
    h.append(slab([(-0.5, 1.02), (-0.44, 0.9), (0.02, 0.9), (0.1, 0.98), (0.02, 1.06), (-0.44, 1.06)], *sorted((s * 0.18, s * 0.235)), "Steel", 0.012))
    h.append(rod((DRUM.x, s * 0.17, DRUM.z), (DRUM.x, s * 0.262, DRUM.z), 0.085, "Edge", 8, 0.012))
h += [
    slab([(-0.2, 0.42), (0.2, 0.42), (0.3, 0.5), (-0.3, 0.5)], -0.17, 0.17, "Steel", 0.02),
    slab([(-0.38, 1.44), (0.4, 1.44), (0.4, 1.62), (-0.38, 1.62)], -0.15, 0.15, "Steel", 0.02),
    # the pawl that clicks over the drum
    slab([(0.5, 0.98), (0.7, 1.2), (0.66, 1.34), (0.56, 1.34), (0.44, 1.12)], -0.05, 0.05, "Edge", 0.012),
    # exhaust, along the spine
    rod((-0.5, 0, 0.62), (-0.58, 0, 1.2), 0.07, "Dark", 10, 0.01),
    rod((-0.5, 0.1, 0.66), (-0.57, 0.1, 1.12), 0.045, "Steel", 8, 0.006),
    rod((-0.5, -0.1, 0.66), (-0.57, -0.1, 1.12), 0.045, "Steel", 8, 0.006),
]
part("Housing", h)

# drum: a ratchet wheel, slanted teeth outside, five seats inside
w = []
k = 15
pts = []
for i in range(k):
    a = math.tau * i / k
    pts += [(DRUM.x + 0.47 * math.cos(a), DRUM.z + 0.47 * math.sin(a)), (DRUM.x + 0.405 * math.cos(a + 0.05), DRUM.z + 0.405 * math.sin(a + 0.05)), (DRUM.x + 0.42 * math.cos(a + math.tau / k * 0.55), DRUM.z + 0.42 * math.sin(a + math.tau / k * 0.55))]
seats = []
for i in range(5):
    a = math.tau * i / 5 + math.pi / 2
    c = V((DRUM.x + 0.255 * math.cos(a), DRUM.z + 0.255 * math.sin(a)))
    seats.append(ngon(c.x, c.y, 0.088, 8, a))
w.append(slab(pts, -0.115, 0.115, "Steel", 0.01, seats))
w.append(rod((DRUM.x, -0.14, DRUM.z), (DRUM.x, 0.14, DRUM.z), 0.14, "Dark", 16, 0.015))
part("Drum", w)

# one of the five teeth, in the seat at the top
c = (DRUM.x, DRUM.z + 0.255)
part("Tooth", [slab(ngon(c[0], c[1], 0.07, 8, math.pi / 2), -0.15, 0.15, "Glow", 0.016)])

# the first half of the blade: a plated spine, a steel web with holes, a bright edge
hz = HINGE.z
web = [(-0.4, 1.5), (0.34, 1.5), (0.36, 1.9), (0.36, hz - 0.02), (-0.36, hz - 0.02), (-0.42, 2.6)]
holes = [[(-0.1, 1.86), (0.12, 1.78), (0.12, 2.12), (-0.1, 2.2)], [(-0.1, 2.3), (0.12, 2.22), (0.12, 2.52), (-0.1, 2.6)], [(-0.1, 2.7), (0.12, 2.62), (0.12, 2.86), (-0.1, 2.9)]]
a = [
    slab(web, -0.085, 0.085, "Steel", 0.014, holes),
    wedge([(0.3, 1.52), (0.32, 1.9), (0.32, hz - 0.02)], [(0.54, 1.66), (0.56, 1.95), (0.56, hz - 0.02)], 0.075, 0.012, "Edge"),
    # a light runs behind the holes
    slab([(-0.02, 1.8), (0.035, 1.8), (0.035, 2.9), (-0.02, 2.9)], -0.03, 0.03, "Glow", 0),
]
for s in (1, -1):
    ys = sorted((s * 0.08, s * 0.135))
    a.append(slab([(-0.46, 1.6), (-0.16, 1.6), (-0.16, 1.95), (-0.2, 2.02), (-0.2, 2.92), (-0.28, 3.02), (-0.42, 3.02), (-0.47, 2.6)], *ys, "Plate", 0.018))
    a.append(slab([(0.16, 1.62), (0.3, 1.62), (0.3, 2.94), (0.24, 3.0), (0.16, 2.94)], *sorted((s * 0.08, s * 0.115)), "Dark", 0.01))
    a += [o for z in (1.7, 2.32, 2.9) for o in bolt(-0.33, z, s * 0.135, 0.034)]
# the ram that throws the blade open
a += [rod((-0.5, 0, 1.56), (-0.5, 0, 2.3), 0.065, "Dark", 10, 0.01), rod((-0.5, 0, 2.3), (-0.48, 0, 3.0), 0.034, "Edge", 8)]
# hinge: two knuckles of the three
for x0, x1 in ((-0.4, -0.22), (0.16, 0.32)):
    a.append(rod((x0, HINGE.y, hz), (x1, HINGE.y, hz), 0.075, "Steel", 12, 0.01))
    a.append(slab([(x0, hz - 0.3), (x1, hz - 0.3), (x1, hz), (x0, hz)], 0.07, HINGE.y + 0.03, "Steel", 0.014))
part("BladeA", a)

# the second half: the same bones, a cleaver's point
b = [
    slab([(-0.36, hz + 0.02), (0.36, hz + 0.02), (0.34, 4.5), (0.06, 4.78), (-0.3, 4.34)], -0.08, 0.08, "Steel", 0.014,
         [[(-0.1, hz + 0.3), (0.12, hz + 0.22), (0.12, hz + 0.6), (-0.1, hz + 0.68)], [(-0.1, hz + 0.78), (0.12, hz + 0.7), (0.12, hz + 1.0), (-0.1, hz + 1.08)]]),
    wedge([(0.32, hz + 0.02), (0.3, 4.1), (0.24, 4.46), (-0.02, 4.72)], [(0.56, hz + 0.02), (0.56, 4.2), (0.53, 4.62), (0.34, TIP)], 0.072, 0.01, "Edge"),
    wedge([(-0.28, 4.3), (-0.06, 4.66), (0.04, 4.76)], [(-0.33, 4.36), (0.0, 4.82), (0.34, TIP)], 0.06, 0.01, "Edge"),
    slab([(-0.02, hz + 0.24), (0.035, hz + 0.24), (0.035, hz + 1.06), (-0.02, hz + 1.06)], -0.03, 0.03, "Glow", 0),
    rod((-0.2, HINGE.y, hz), (0.14, HINGE.y, hz), 0.073, "Edge", 12, 0.01),
    slab([(-0.18, hz), (0.12, hz), (0.12, hz + 0.3), (-0.18, hz + 0.3)], 0.07, HINGE.y + 0.03, "Steel", 0.014),
]
for s in (1, -1):
    ys = sorted((s * 0.075, s * 0.125))
    b.append(slab([(-0.42, hz + 0.1), (-0.2, hz + 0.1), (-0.2, hz + 0.9), (-0.1, hz + 1.16), (-0.18, hz + 1.24), (-0.34, hz + 1.06), (-0.42, hz + 0.7)], *ys, "Plate", 0.018))
    b += [o for z in (hz + 0.24, hz + 0.76) for o in bolt(-0.31, z, s * 0.125, 0.032)]
part("BladeB", b)

# one link of the chain: a hooked tooth, pivot where it rides
part("Link", [slab([(-0.05, -0.07), (0.035, -0.07), (0.125, 0.075), (0.02, 0.06), (-0.05, 0.07)], -0.035, 0.035, "Edge", 0.008), rod((-0.01, -0.05, 0), (-0.01, 0.05, 0), 0.03, "Dark", 6)])

# ---------------------------------------------------------------- uv, one sheet for all
for o in PARTS.values():
    o.data.uv_layers.new(name="UVMap")
    for p in o.data.polygons:
        p.use_smooth = False
bpy.ops.object.select_all(action="DESELECT")
for o in PARTS.values():
    o.select_set(True)
bpy.context.view_layer.objects.active = PARTS["BladeA"]
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=0.0, area_weight=0.2)
bpy.ops.uv.average_islands_scale()
bpy.ops.uv.pack_islands(rotate=True, margin=0.004)
bpy.ops.object.mode_set(mode="OBJECT")

info = {}
for name, o in PARTS.items():
    lo = [min(v.co[i] for v in o.data.vertices) for i in range(3)]
    hi = [max(v.co[i] for v in o.data.vertices) for i in range(3)]
    info[name] = dict(size=[round(hi[i] - lo[i], 4) for i in range(3)], center=[round((hi[i] + lo[i]) / 2, 4) for i in range(3)], tris=len(o.data.polygons))
json.dump(info, open(f"{OUT}/parts.json", "w"), indent=1)
print(json.dumps(info))


# ---------------------------------------------------------------- pictures
def look(path, eye, at, w=1400, h=500, lens=None, ortho=None, samples=24):
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    cam.location = eye
    d = V(at) - V(eye)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    if ortho:
        cam.data.type, cam.data.ortho_scale = "ORTHO", ortho
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = w, h
    scene.cycles.samples, scene.cycles.use_denoising = samples, True
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


def stage():
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.1, 0.12, 0.16, 1)
    made = []
    for loc, e, c, size in (((3, -5, 5), 420, (1, 0.95, 0.9), 3), ((-4, -3, 1), 260, (0.6, 0.75, 1), 2), ((0, 4, 4), 300, (0.8, 0.9, 1), 2)):
        li = bpy.data.lights.new("l", "AREA")
        li.energy, li.color, li.size = e, c, size
        o = bpy.data.objects.new("l", li)
        scene.collection.objects.link(o)
        o.location = loc
        o.rotation_euler = (V((0, 0, 2)) - V(loc)).to_track_quat("-Z", "Y").to_euler()
        made.append(o)
    return made


lights = stage()
extra = []
for i in range(1, 5):
    o = bpy.data.objects.new("t", PARTS["Tooth"].data)
    o.matrix_world = Matrix.Translation(DRUM) @ Matrix.Rotation(math.tau * i / 5, 4, "Y") @ Matrix.Translation(-DRUM)
    scene.collection.objects.link(o)
    extra.append(o)
for i in range(17):
    o = bpy.data.objects.new("k", PARTS["Link"].data)
    o.location = (0.56, 0, 1.72 + i * 0.165)
    scene.collection.objects.link(o)
    extra.append(o)
PARTS["Link"].hide_render = True
if "--bake-only" not in sys.argv:
    look(f"{OUT}/side.png", (0.05, -12, 2.05), (0.05, 0, 2.05), 560, 1500, ortho=6.4)
    look(f"{OUT}/three.png", (2.6, -4.2, 0.2), (0.05, 0, 1.5), 1000, 1000)
PARTS["Link"].hide_render = False
if "--preview-only" in sys.argv:
    sys.exit()
for o in extra + lights:
    bpy.data.objects.remove(o)

# ---------------------------------------------------------------- bake
bpy.ops.object.select_all(action="DESELECT")
for o in PARTS.values():
    o.select_set(True)
bpy.context.view_layer.objects.active = PARTS["BladeA"]
scene.render.bake.margin = 6
PARTS["Link"].location = (3, 0, 0)  # off the grip while the shade is baked
IMAGES = {}
for name, kind, samples in (("color", "EMIT", 12), ("rough", "EMIT", 6), ("metal", "EMIT", 6), ("glow", "EMIT", 1), ("normal", "NORMAL", 12)):
    img = bpy.data.images.new(name, SIZE, SIZE, float_buffer=False, is_data=name != "color")
    IMAGES[name] = img
    for m in MATS.values():
        m["image"].image = img
        l = m["m"].node_tree.links
        if kind == "EMIT":
            l.new(m[name], m["emit"].inputs[0])
            l.new(m["emit"].outputs[0], m["out"].inputs[0])
        else:
            l.new(m["pbr"].outputs[0], m["out"].inputs[0])
    scene.cycles.samples = samples
    bpy.ops.object.bake(type=kind)
    img.filepath_raw = f"{OUT}/ratchet_{name}.png"
    img.file_format = "PNG"
    img.save()
    print("baked", name, flush=True)
PARTS["Link"].location = (0, 0, 0)

# ---------------------------------------------------------------- one plain material for the file
final = bpy.data.materials.new("Ratchet")
final.use_nodes = True
n, l = final.node_tree.nodes, final.node_tree.links
p = n["Principled BSDF"]
for name, sock in (("color", "Base Color"), ("rough", "Roughness"), ("metal", "Metallic")):
    t = n.new("ShaderNodeTexImage")
    t.image = IMAGES[name]
    l.new(t.outputs[0], p.inputs[sock])
t, q = n.new("ShaderNodeTexImage"), n.new("ShaderNodeNormalMap")
t.image = IMAGES["normal"]
l.new(t.outputs[0], q.inputs["Color"])
l.new(q.outputs[0], p.inputs["Normal"])
for o in PARTS.values():
    o.data.materials.clear()
    o.data.materials.append(final)
# the meshes go out bare: the maps are put on in Studio
plain = bpy.data.materials.new("Plain")
for o in PARTS.values():
    o.data.materials[0] = plain
bpy.ops.export_scene.gltf(filepath=f"{OUT}/ratchet.glb", export_format="GLB", use_selection=True, export_yup=True, export_apply=True, export_tangents=False)
for o in PARTS.values():
    o.data.materials[0] = final
print("done", flush=True)
