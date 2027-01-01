"""Ratchet, the Wardens' first weapon: a folding greatsword with a motor in its hilt.

    python blender/warden/ratchet.py OUT_DIR FONT [--size 1024] [--preview] [--set=NAME]     (needs bpy, numpy, Pillow)

Writes ratchet.glb (one mesh for each moving part), parts.json and, for each set in SETS, five maps. --preview only
draws pictures. --set bakes one set, so that four processes can share the work. FONT: Shippori Mincho B1 (OFL).

Weapon space, 1 unit = 1 stud: the grip is at the origin, +Z runs up the blade, +X is the cutting edge, Y is
thickness. Moving parts: Drum and Tooth turn about Y at DRUM; BladeB folds about X at HINGE on to BladeA; Link is
one link of the chain and runs up the fuller. Numbers here are repeated in CombatController.Ratchet.
"""
import json
import math
import os
import random
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector as V

OUT, FONT = sys.argv[1:3]
SIZE = int(sys.argv[sys.argv.index("--size") + 1]) if "--size" in sys.argv else 1024
ONLY = next((a[6:] for a in sys.argv if a.startswith("--set=")), None)
os.makedirs(OUT, exist_ok=True)

DRUM = V((0.0, 0, 1.24))
HINGE = V((0, 0.34, 3.6))
TIP = V((0.1, 0, 7.35))
LINK_X, LINK_FROM, LINK_STEP, LINKS = 0.0, 1.72, 0.21, 17
SETS = {"blade": ["BladeA"], "point": ["BladeB"], "hilt": ["Housing"], "gear": ["Grip", "Drum", "Tooth", "Link"]}

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
MATS = {}


# ---------------------------------------------------------------- materials: what each pass reads
def material(name, base, rough, metal, wear, under=None, glow=0.0, dirt=0.5, hammer=0.0, grain=0.0, pits=0.0, brush=0.0, folds=0.0, chip=1.0, rust=0.0):
    """base colour, its roughness and metalness; wear: the metal where an edge is rubbed bare; under: a primer that
    shows round it. hammer, grain, pits, brush, folds: depth of the relief, in studs."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    n, l = t.nodes, t.links
    n.clear()
    out = n.new("ShaderNodeOutputMaterial")
    emit = n.new("ShaderNodeEmission")
    pbr = n.new("ShaderNodeBsdfPrincipled")
    bev = n.new("ShaderNodeBevel")
    bev.samples, bev.inputs["Radius"].default_value = 8, 0.02
    wide = n.new("ShaderNodeBevel")
    wide.samples, wide.inputs["Radius"].default_value = 8, 0.045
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

    def place(stretch, turn=(0, 0, 0)):
        mp = n.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = stretch
        mp.inputs["Rotation"].default_value = turn
        l.new(tex.outputs["Object"], mp.inputs[0])
        return mp.outputs[0]

    def noise(scale, detail, stretch=(1, 1, 1), turn=(0, 0, 0)):
        q = n.new("ShaderNodeTexNoise")
        q.inputs["Scale"].default_value, q.inputs["Detail"].default_value = scale, detail
        l.new(place(stretch, turn), q.inputs["Vector"])
        return q.outputs[0]

    def ramp(x, a, b):
        return math_("MULTIPLY", math_("SUBTRACT", x, a), 1 / (b - a), True)

    def mix(a, b, f, how="MIX"):
        q = n.new("ShaderNodeMix")
        q.data_type, q.blend_type = "RGBA", how
        for sock, x in ((q.inputs[6], a), (q.inputs[7], b)):
            if isinstance(x, tuple):
                sock.default_value = (*x, 1)
            else:
                l.new(x, sock)
        if isinstance(f, (int, float)):
            q.inputs[0].default_value = f
        else:
            l.new(f, q.inputs[0])
        return q.outputs[2]

    add = lambda a, b: math_("ADD", a, b)
    mul = lambda a, b: math_("MULTIPLY", a, b)

    dot = n.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    l.new(wide.outputs[0], dot.inputs[0])
    l.new(geo.outputs["Normal"], dot.inputs[1])
    edge = math_("SUBTRACT", 1, dot.outputs["Value"])
    ao = n.new("ShaderNodeAmbientOcclusion")
    ao.samples, ao.inputs["Distance"].default_value = 12, 0.32
    shut = math_("SUBTRACT", 1, ao.outputs["AO"])
    big, mid, fine = noise(1.7, 4), noise(7.5, 7), noise(46, 3)

    # paint leaves in chips with a ragged rim, metal is rubbed bright
    bare = add(mul(edge, 4.6), mul(mid, 1.0))
    worn = ramp(bare, 0.86 / chip, 0.93 / chip)
    rim = ramp(bare, 0.78 / chip, 0.82 / chip)
    gouge = mul(ramp(noise(4, 3, (1, 1, 30), (0.5, 0.35, 0.2)), 0.69, 0.72), ramp(big, 0.42, 0.6))
    hair = mul(ramp(noise(7, 2, (34, 34, 1), (0, 0.5, 0)), 0.66, 0.8), 0.5)
    worn = math_("MAXIMUM", worn, gouge)
    grime = mul(ramp(add(mul(shut, 1.5), mul(math_("SUBTRACT", mid, 0.5), 0.5)), 0.12, 0.9), dirt)

    # relief
    high = mul(fine, grain)
    if hammer:
        vo = n.new("ShaderNodeTexVoronoi")
        vo.feature, vo.inputs["Scale"].default_value, vo.inputs["Smoothness"].default_value = "SMOOTH_F1", 6.5, 0.35
        bent = n.new("ShaderNodeVectorMath")
        bent.operation = "ADD"
        l.new(place((1, 1, 0.8)), bent.inputs[0])
        wob = n.new("ShaderNodeTexNoise")
        wob.inputs["Scale"].default_value = 3
        l.new(tex.outputs["Object"], wob.inputs["Vector"])
        sc = n.new("ShaderNodeVectorMath")
        sc.operation, sc.inputs[3].default_value = "SCALE", 0.16
        l.new(wob.outputs[1], sc.inputs[0])
        l.new(sc.outputs[0], bent.inputs[1])
        l.new(bent.outputs[0], vo.inputs["Vector"])
        dish = vo.outputs["Distance"]
        high = add(high, mul(math_("POWER", dish, 2), hammer * 3.2))
    pit = ramp(noise(19, 5), 0.63, 0.7)
    high = math_("SUBTRACT", high, mul(pit, pits))
    lines = noise(9, 3, (1, 1, 40), (0, 0.9, 0))
    high = add(high, mul(lines, brush))
    high = math_("SUBTRACT", high, mul(gouge, 0.007))
    if under:
        high = math_("SUBTRACT", high, mul(worn, 0.012))

    cloud = add(0.72, mul(add(mul(big, 0.6), mul(mid, 0.4)), 0.56))
    col = mix(base, cloud, 1, "MULTIPLY")
    r = add(rough, mul(math_("SUBTRACT", mid, 0.5), 0.3))
    if hammer:
        col = mix(col, tuple(c * 1.9 for c in base), mul(ramp(dish, 0.35, 0.75), 0.45))
    if folds:
        # steel folded on itself: the grain flows along the blade
        wave = n.new("ShaderNodeTexWave")
        wave.inputs["Scale"].default_value, wave.inputs["Distortion"].default_value = 7.5, 16
        wave.inputs["Detail"].default_value, wave.inputs["Detail Scale"].default_value = 4, 0.9
        l.new(place((1.3, 1.3, 0.34), (0, 0.16, 0)), wave.inputs["Vector"])
        fold = mul(ramp(wave.outputs["Fac"], 0.1, 0.95), add(0.45, mul(mid, 0.9)))
        col = mix(col, tuple(min(1, c * 2.2) for c in base), mul(fold, 0.6))
        r = add(r, mul(fold, -0.12))
        high = add(high, mul(fold, folds))
        # and the colours of its temper, toward the edge
        at = n.new("ShaderNodeAttribute")
        at.attribute_name = "e"
        e = add(at.outputs["Fac"], mul(math_("SUBTRACT", big, 0.5), 0.3))
        for lo, hi, tint, much in ((0.35, 0.62, (0.05, 0.14, 0.42), 0.6), (0.62, 0.84, (0.26, 0.09, 0.36), 0.5), (0.8, 0.98, (0.85, 0.5, 0.16), 0.6)):
            col = mix(col, tint, mul(ramp(e, lo, hi), much))
    if rust:
        col = mix(col, (0.16, 0.055, 0.018), mul(ramp(add(mul(mid, 0.8), mul(shut, 0.7)), 0.52, 0.8), rust))
    if under:
        col = mix(col, under, rim)
    metalness = metal
    col = mix(col, wear, worn)
    col = mix(col, tuple(0.4 * c for c in wear), mul(hair, 0.4 if metal < 0.5 else 0.25))
    col = mix(col, (0.011, 0.011, 0.012), grime)
    r = add(mul(r, math_("SUBTRACT", 1, worn)), mul(worn, 0.28))
    r = math_("ADD", add(r, mul(grime, 0.34)), mul(pit, 0.15), True)
    k = math_("MULTIPLY", math_("MAXIMUM", worn, metalness), math_("SUBTRACT", 1, mul(grime, 0.75)), True)
    g = n.new("ShaderNodeValue")
    g.outputs[0].default_value = glow
    bump = n.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = 1, 1
    l.new(high, bump.inputs["Height"])
    l.new(bev.outputs[0], bump.inputs["Normal"])
    l.new(bump.outputs[0], pbr.inputs["Normal"])
    l.new(col, pbr.inputs["Base Color"])
    l.new(r, pbr.inputs["Roughness"])
    l.new(k, pbr.inputs["Metallic"])
    if glow:
        pbr.inputs["Emission Color"].default_value = (0.3, 0.62, 1, 1)
        pbr.inputs["Emission Strength"].default_value = glow * 3
    l.new(pbr.outputs[0], out.inputs[0])
    image = n.new("ShaderNodeTexImage")
    n.active = image
    MATS[name] = dict(m=m, out=out, emit=emit, pbr=pbr, image=image, color=col, rough=r, metal=k, glow=g.outputs[0])


# at night there is little for metal to mirror, so the metals are held below 1 to take the street's light
material("Steel", (0.085, 0.095, 0.118), 0.36, 0.75, (0.55, 0.58, 0.64), hammer=0.02, grain=0.0012, pits=0.004, rust=0.1, dirt=0.6)
material("Folded", (0.25, 0.27, 0.315), 0.27, 0.65, (0.66, 0.7, 0.76), folds=0.0013, grain=0.0005, pits=0.002, dirt=0.3)
material("Edge", (0.8, 0.84, 0.9), 0.15, 0.55, (0.95, 0.97, 1.0), brush=0.0005, pits=0.0006, glow=0.06, dirt=0.08)
material("Plate", (0.8, 0.79, 0.76), 0.3, 0.0, (0.36, 0.38, 0.42), under=(0.17, 0.045, 0.02), grain=0.0008, dirt=0.65, chip=0.97)
material("Brass", (0.78, 0.44, 0.11), 0.26, 0.7, (1.0, 0.76, 0.36), brush=0.0006, pits=0.002, dirt=0.7)
material("Dark", (0.026, 0.028, 0.033), 0.56, 0.7, (0.28, 0.3, 0.33), grain=0.0035, pits=0.004, rust=0.2)
material("Leather", (0.062, 0.026, 0.014), 0.66, 0.0, (0.17, 0.085, 0.045), grain=0.006, pits=0.004, dirt=0.9, chip=0.97)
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


def part(name, pieces):
    for o in pieces:
        bake_mods(o)
        for p in o.data.polygons:
            p.use_smooth = False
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


def line(points, step):
    """The same way, with a point at least every `step`."""
    out = [points[0]]
    for a, b in zip(points, points[1:]):
        k = max(1, round(math.dist(a, b) / step))
        out += [tuple(x + (y - x) * i / k for x, y in zip(a, b)) for i in range(1, k + 1)]
    return out


def strip(a, b, ya, yb, mat, lift=(0, 1), nick=0.0, seed=1):
    """A band of the blade's cross-section, both faces, from the line `a` (half thickness ya) to `b` (yb)."""
    rnd = random.Random(seed)
    bm = bmesh.new()
    e = bm.verts.layers.float.new("e")
    rows = []
    for i, ((ax, az), (bx, bz)) in enumerate(zip(a, b)):
        d = V((bx - ax, bz - az)).normalized()
        cut = 0
        if nick and 0 < i < len(a) - 1:
            cut = nick * (rnd.random() ** 3) * 1.0 + (nick * 2.3 if rnd.random() < 0.1 else 0)
        bx, bz = bx - d.x * cut, bz - d.y * cut
        row = [bm.verts.new(p) for p in ((ax, -ya, az), (ax, ya, az), (bx, yb, bz), (bx, -yb, bz))]
        for v, x in zip(row, (lift[0], lift[0], lift[1], lift[1])):
            v[e] = x
        rows.append(row)
    for p, q in zip(rows, rows[1:]):
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((p[i], p[j], q[j], q[i]))
    bm.faces.new(rows[0][::-1])
    bm.faces.new(rows[-1])
    return obj(bm, mat)


def between(a, b, f):
    return [(x + (u - x) * f, z + (w - z) * f) for (x, z), (u, w) in zip(a, b)]


def tube(points, r, mat, sides=10):
    """A hose through points, smooth."""
    pts = [V(p) for p in points]
    p = [2 * pts[0] - pts[1]] + pts + [2 * pts[-1] - pts[-2]]
    way = []
    for i in range(1, len(p) - 2):
        for k in range(6):
            t = k / 6
            way.append(0.5 * (2 * p[i] + (p[i + 1] - p[i - 1]) * t + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t * t + (3 * p[i] - p[i - 1] - 3 * p[i + 1] + p[i + 2]) * t ** 3))
    way.append(pts[-1])
    bm = bmesh.new()
    rows = []
    up = V((0.3, 1, 0.1)).normalized()
    for i, c in enumerate(way):
        d = (way[min(i + 1, len(way) - 1)] - way[max(i - 1, 0)]).normalized()
        x = d.cross(up).normalized()
        y = d.cross(x)
        rr = r * (1.0 if i % 2 else 0.88)  # ribbed
        rows.append([bm.verts.new(c + (x * math.cos(a) + y * math.sin(a)) * rr) for a in (math.tau * k / sides for k in range(sides))])
    for a, b in zip(rows, rows[1:]):
        for k in range(sides):
            j = (k + 1) % sides
            bm.faces.new((a[k], a[j], b[j], b[k]))
    bm.faces.new(rows[0][::-1])
    bm.faces.new(rows[-1])
    return obj(bm, mat)


def lathe(rings, mat, sides=16, turn=0.0, tilt=0.0):
    """Rings of (z, radius) round the grip. tilt: slanted, for the wrap."""
    bm = bmesh.new()
    rows = []
    for z, r in rings:
        rows.append([bm.verts.new((r * math.cos(a) * 1.12, r * math.sin(a), z + tilt * math.cos(a))) for a in (turn + math.tau * k / sides for k in range(sides))])
    for a, b in zip(rows, rows[1:]):
        for k in range(sides):
            j = (k + 1) % sides
            bm.faces.new((a[k], a[j], b[j], b[k]))
    bm.faces.new(rows[0][::-1])
    bm.faces.new(rows[-1])
    return obj(bm, mat)


def ring(cx, cz, r0, r1, y0, y1, mat, k=32, soft=0.01, teeth=0):
    """A flat ring facing out of the side; teeth: notches round its rim."""
    bm = bmesh.new()
    rows = []
    for i in range(k):
        a = math.tau * i / k
        r = r1 - (0.022 if teeth and i % 4 in (0, 1) else 0)
        c, s = math.cos(a), math.sin(a)
        rows.append([bm.verts.new((cx + q * c, y, cz + q * s)) for q, y in ((r0, y0), (r0, y1), (r, y1), (r, y0))])
    for i in range(k):
        p, q = rows[i], rows[(i + 1) % k]
        for j in range(4):
            w = (j + 1) % 4
            bm.faces.new((p[j], p[w], q[w], q[j]))
    return obj(bm, mat, soft)


def nut(x, z, y, r=0.05, mat="Brass"):
    """A washer and a six-sided head."""
    s = 1 if y > 0 else -1
    return [rod((x, y - s * 0.02, z), (x, y + s * 0.01, z), r * 1.35, "Dark", 14, 0.004), rod((x, y, z), (x, y + s * 0.034, z), r, mat, 6, 0.008)]


def glyph(text, x, z, size, y, mat="Brass", fine=1):
    """Raised lettering, read from outside on either face."""
    s = 1 if y > 0 else -1
    cu = bpy.data.curves.new("t", "FONT")
    cu.body, cu.size, cu.align_x, cu.align_y = text, size, "CENTER", "CENTER"
    cu.font = bpy.data.fonts.load(FONT, check_existing=True)
    cu.extrude, cu.resolution_u = 0.012, fine
    o = bpy.data.objects.new("t", cu)
    me = bpy.data.meshes.new_from_object(o)
    bpy.data.objects.remove(o)
    me.materials.clear()
    me.materials.append(MATS[mat]["m"])
    face = Matrix.Rotation(math.pi / 2, 4, "X") if s < 0 else Matrix.Rotation(math.pi, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X")
    me.transform(Matrix.Translation((x, y, z)) @ face)
    o = bpy.data.objects.new("o", me)
    scene.collection.objects.link(o)
    return o


def inset(points, d):
    """The outline drawn in by d (points run one way round)."""
    k = len(points)
    area = sum(points[i][0] * points[(i + 1) % k][1] - points[(i + 1) % k][0] * points[i][1] for i in range(k))
    sgn = 1 if area > 0 else -1
    out = []
    for i in range(k):
        a, b, c = (V(points[(i + j) % k]) for j in (-1, 0, 1))
        n0, n1 = (b - a).normalized(), (c - b).normalized()
        p0, p1 = V((-n0.y, n0.x)) * sgn, V((-n1.y, n1.x)) * sgn
        m = (p0 + p1).normalized()
        out.append(tuple(b + m * d / max(0.45, m.dot(p0))))
    return out


def armour(points, s, y0, y1, trim=True, bolts=(), rim=0.055):
    """A shell of white enamel on a brass bed that shows all round it, with a raised middle."""
    got = [slab(points, *sorted((s * y0, s * y1)), "Plate", 0.02), slab(inset(points, rim), *sorted((s * (y1 - 0.01), s * (y1 + 0.022))), "Plate", 0.012)]
    if trim:
        got.append(slab(inset(points, -0.022), *sorted((s * (y0 - 0.02), s * (y0 + (y1 - y0) * 0.45))), "Brass", 0.008))
    for x, z in bolts:
        got += nut(x, z, s * (y1 + 0.022), 0.034)
    return got


SIDES = (1, -1)

# ---------------------------------------------------------------- the grip: leather over steel, and a pommel to balance it
g = [lathe([(-1.02, 0.115), (0.46, 0.125)], "Dark", 12)]
for i in range(13):
    z = -0.93 + i * 0.1
    r = 0.15 + 0.012 * math.sin(i / 12 * math.pi)
    g.append(lathe([(z, r - 0.02), (z + 0.018, r), (z + 0.075, r + 0.004), (z + 0.1, r - 0.022)], "Leather", 14, tilt=0.045))
for z in (-1.1, 0.36):  # collars, milled round the rim
    bm_pts = [(0.205 if k % 2 else 0.188) for k in range(28)]
    c = rod((0, 0, z), (0, 0, z + 0.1), 0.2, "Brass", 28, 0)
    for v in c.data.vertices:
        k = round((math.atan2(v.co.y, v.co.x) % math.tau) / math.tau * 28) % 28
        f = bm_pts[k] / 0.2
        v.co.x, v.co.y = v.co.x * f, v.co.y * f
    g += [c, lathe([(z - 0.03, 0.15), (z - 0.03, 0.18), (z + 0.13, 0.18), (z + 0.13, 0.15)], "Steel", 18)]
# the pommel: eight faces, a band of light, a ring
g += [
    lathe([(-1.64, 0.13), (-1.58, 0.21), (-1.4, 0.275), (-1.36, 0.275)], "Steel", 8, math.pi / 8),
    lathe([(-1.36, 0.235), (-1.31, 0.235)], "Glow", 16),
    lathe([(-1.31, 0.275), (-1.25, 0.275), (-1.13, 0.2)], "Steel", 8, math.pi / 8),
    lathe([(-1.72, 0.07), (-1.7, 0.1), (-1.63, 0.15), (-1.6, 0.15)], "Brass", 8, math.pi / 8),
]
for k in range(4):
    a = k * math.pi / 2 + math.pi / 4
    g.append(rod((0.25 * math.cos(a) * 1.1, 0.24 * math.sin(a), -1.49), (0.3 * math.cos(a) * 1.1, 0.29 * math.sin(a), -1.47), 0.04, "Brass", 6, 0.006))
bm = bmesh.new()
rows = []
for i in range(20):
    a = math.tau * i / 20
    c, d = V((math.cos(a) * 0.12, 0, math.sin(a) * 0.12 - 1.82)), V((math.cos(a), 0, math.sin(a)))
    rows.append([bm.verts.new(c + d * 0.032 * math.cos(b) + V((0, 1, 0)) * 0.032 * math.sin(b)) for b in (math.tau * k / 8 for k in range(8))])
for i in range(20):
    for k in range(8):
        p, q, j = rows[i], rows[(i + 1) % 20], (k + 1) % 8
        bm.faces.new((p[k], p[j], q[j], q[k]))
g.append(obj(bm, "Edge"))
part("Grip", g)

# ---------------------------------------------------------------- the hilt: a guard like an anvil, and the motor over it
h = []
core = [(-0.62, 0.62), (0.62, 0.62), (0.74, 1.0), (0.72, 1.5), (0.56, 1.84), (-0.62, 1.84), (-0.76, 1.5), (-0.76, 1.0)]
for s in SIDES:
    h.append(slab(core, *sorted((s * 0.2, s * 0.275)), "Steel", 0.02, [ngon(DRUM.x, DRUM.z, 0.5, 32)]))
    h.append(ring(DRUM.x, DRUM.z, 0.47, 0.585, *sorted((s * 0.25, s * 0.325)), "Brass", 64, 0.008, teeth=1))
    h.append(ring(DRUM.x, DRUM.z, 0.455, 0.5, *sorted((s * 0.2, s * 0.34)), "Dark", 32, 0.006))
    # four shells round the opening
    h += armour([(0.4, 0.74), (0.66, 0.86), (0.76, 1.04), (0.76, 1.24), (0.655, 1.24), (0.58, 0.96)], s, 0.26, 0.315, rim=0.03)
    h += armour([(0.655, 1.3), (0.74, 1.3), (0.72, 1.52), (0.57, 1.86), (0.3, 1.86), (0.3, 1.76), (0.5, 1.6)], s, 0.26, 0.315, bolts=[(0.5, 1.765)], rim=0.03)
    h += armour([(-0.655, 1.3), (-0.79, 1.3), (-0.78, 1.54), (-0.66, 1.86), (-0.3, 1.86), (-0.3, 1.76), (-0.5, 1.6)], s, 0.26, 0.315, bolts=[(-0.56, 1.765)], rim=0.03)
    h += armour([(-0.4, 0.74), (-0.68, 0.86), (-0.79, 1.04), (-0.79, 1.24), (-0.655, 1.24), (-0.58, 0.96)], s, 0.26, 0.315, rim=0.03)
    # the bridge that carries the axle
    h.append(slab([(-0.6, 1.3), (-0.6, 1.18), (-0.14, 1.12), (0.0, 1.08), (0.12, 1.14), (0.16, 1.24), (0.12, 1.34), (0.0, 1.4), (-0.14, 1.36)], *sorted((s * 0.3, s * 0.365)), "Steel", 0.016))
    h.append(rod((DRUM.x, s * 0.2, DRUM.z), (DRUM.x, s * 0.4, DRUM.z), 0.105, "Brass", 6, 0.014))
    h.append(rod((DRUM.x, s * 0.38, DRUM.z), (DRUM.x, s * 0.42, DRUM.z), 0.05, "Edge", 12, 0.01))
    h += nut(-0.5, 1.24, s * 0.365, 0.04)
    # the guard
    guard = [(-1.08, 0.6), (-0.98, 0.46), (-0.3, 0.38), (0.3, 0.38), (1.0, 0.5), (1.3, 0.78), (1.22, 0.86), (0.96, 0.78), (0.62, 0.8), (-0.62, 0.8), (-1.0, 0.76)]
    h += armour([(-0.94, 0.62), (-0.9, 0.53), (-0.34, 0.46), (-0.28, 0.55), (-0.3, 0.72), (-0.86, 0.7)], s, 0.3, 0.36, bolts=[(-0.8, 0.62)])
    h += armour([(0.94, 0.56), (1.1, 0.68), (1.0, 0.71), (0.62, 0.73), (0.3, 0.72), (0.28, 0.55), (0.34, 0.46)], s, 0.3, 0.36, bolts=[(0.84, 0.64)])
    h.append(slab([(-0.24, 0.42), (0.24, 0.42), (0.28, 0.6), (0.2, 0.78), (-0.2, 0.78), (-0.28, 0.6)], *sorted((s * 0.3, s * 0.37)), "Dark", 0.016))
    h.append(glyph("\u5b88", 0, 0.6, 0.27, s * 0.375, fine=3))
h += [
    slab(guard, -0.31, 0.31, "Steel", 0.03),
    slab([(1.06, 0.58), (1.2, 0.6), (1.5, 1.02), (1.28, 0.9), (1.02, 0.76)], -0.17, 0.17, "Edge", 0.02),
    slab([(-1.02, 0.5), (-1.16, 0.54), (-1.2, 0.68), (-1.12, 0.8), (-0.98, 0.76)], -0.25, 0.25, "Brass", 0.024),
    slab([(-0.3, 0.3), (0.3, 0.3), (0.4, 0.42), (-0.4, 0.42)], -0.25, 0.25, "Brass", 0.02),
    # between the cheeks, in the dark behind the drum
    slab([(-0.7, 0.7), (-0.54, 0.7), (-0.56, 1.8), (-0.7, 1.8)], -0.22, 0.22, "Dark", 0.01),
    slab([(0.56, 0.74), (0.68, 0.84), (0.68, 1.5), (0.56, 1.6)], -0.22, 0.22, "Dark", 0.01),
    slab([(-0.6, 1.76), (0.56, 1.76), (0.5, 1.95), (-0.56, 1.95)], -0.235, 0.235, "Steel", 0.02, [[(-0.15, 1.6), (0.15, 1.6), (0.15, 2.1), (-0.15, 2.1)]]),
    # the pawl
    slab([(0.66, 1.42), (0.96, 1.66), (0.94, 1.86), (0.84, 1.88), (0.8, 1.72), (0.58, 1.56)], -0.09, 0.09, "Brass", 0.016),
]
# fins that cool the motor, and its two pipes
for i in range(7):
    z = 0.92 + i * 0.085
    h.append(slab([(-0.74, z), (-0.92 + 0.012 * abs(i - 3), z + 0.02), (-0.92 + 0.012 * abs(i - 3), z + 0.058), (-0.74, z + 0.045)], -0.19, 0.19, "Dark", 0.006))
for s in SIDES:
    h.append(tube([(-0.72, s * 0.1, 1.62), (-0.9, s * 0.12, 1.66), (-0.98, s * 0.12, 1.86), (-0.96, s * 0.11, 2.12)], 0.062, "Brass", 10))
    h.append(rod((-0.962, s * 0.11, 2.1), (-0.95, s * 0.11, 2.26), 0.062, "Dark", 12, 0.01, 0.088))
part("Housing", h)

# ---------------------------------------------------------------- the drum: a ratchet wheel with five seats
w = []
k = 20
pts = []
for i in range(k):
    a = math.tau * i / k
    pts += [(DRUM.x + 0.455 * math.cos(a), DRUM.z + 0.455 * math.sin(a)), (DRUM.x + 0.395 * math.cos(a + 0.04), DRUM.z + 0.395 * math.sin(a + 0.04)), (DRUM.x + 0.415 * math.cos(a + math.tau / k * 0.5), DRUM.z + 0.415 * math.sin(a + math.tau / k * 0.5))]
seat = lambda i: (DRUM.x + 0.275 * math.cos(math.tau * i / 5 + math.pi / 2), DRUM.z + 0.275 * math.sin(math.tau * i / 5 + math.pi / 2))
w.append(slab(pts, -0.16, 0.16, "Steel", 0.01, [ngon(*seat(i), 0.096, 14) for i in range(5)]))
for s in SIDES:
    for i in range(5):
        w.append(ring(*seat(i), 0.092, 0.122, *sorted((s * 0.14, s * 0.19)), "Brass", 20, 0.006))
        a = math.tau * (i + 0.5) / 5 + math.pi / 2
        w.append(rod((DRUM.x + 0.3 * math.cos(a), s * 0.15, DRUM.z + 0.3 * math.sin(a)), (DRUM.x + 0.3 * math.cos(a), s * 0.18, DRUM.z + 0.3 * math.sin(a)), 0.038, "Dark", 6, 0.006))
    w.append(ring(DRUM.x, DRUM.z, 0.1, 0.165, *sorted((s * 0.14, s * 0.205)), "Edge", 24, 0.01))
w.append(rod((DRUM.x, -0.17, DRUM.z), (DRUM.x, 0.17, DRUM.z), 0.13, "Dark", 16))
part("Drum", w)

# one of the five teeth: a cell of light in a steel cage
c = seat(0)
t = [rod((c[0], -0.185, c[1]), (c[0], 0.185, c[1]), 0.068, "Glow", 16, 0.014)]
for s in SIDES:
    t.append(ring(*c, 0.058, 0.086, *sorted((s * 0.12, s * 0.2)), "Steel", 16, 0.006))
    t.append(slab([(c[0] - 0.07, c[1] - 0.011), (c[0] + 0.07, c[1] - 0.011), (c[0] + 0.07, c[1] + 0.011), (c[0] - 0.07, c[1] + 0.011)], *sorted((s * 0.17, s * 0.205)), "Steel", 0.004))
part("Tooth", t)

# ---------------------------------------------------------------- the blade. A thick back, a fuller the chain runs in, and one long edge
HALF, MID, SLOT, GAP = 0.2, 0.1, 0.145, 0.008
hz = HINGE.z


def blade(shoulder, edge, seed):
    """From the flat to the edge: folded steel, a thread of light, then a ground edge with the nicks of use."""
    a, b = [shoulder[0]], [edge[0]]
    for p, q, u, w in zip(shoulder, shoulder[1:], edge, edge[1:]):
        k = max(1, round(max(math.dist(p, q), math.dist(u, w)) / 0.12))
        a += [tuple(x + (y - x) * i / k for x, y in zip(p, q)) for i in range(1, k + 1)]
        b += [tuple(x + (y - x) * i / k for x, y in zip(u, w)) for i in range(1, k + 1)]
    for _ in range(12):  # one sweep, no corners
        b = [b[0]] + [tuple((x + 2 * y + z) / 4 for x, y, z in zip(*b[i - 1:i + 2])) for i in range(1, len(b) - 1)] + [b[-1]]
    at = lambda f: HALF + (MID - HALF) * f / 0.6
    return [
        strip(a, between(a, b, 0.6), HALF, MID, "Folded", (0, 0.92)),
        strip(between(a, b, 0.575), between(a, b, 0.625), at(0.575) + 0.007, at(0.625) + 0.007, "Glow"),
        strip(between(a, b, 0.6), b, MID, 0.003, "Edge", nick=0.006, seed=seed),
    ]


def spine(points, seed):
    """The thick back: stepped, darker, with a proud rib."""
    return [slab(points, -0.225, 0.225, "Steel", 0.03)]


a = [
    slab([(-0.7, 1.7), (0.44, 1.7), (0.46, hz - GAP), (-0.7, hz - GAP)], -HALF, HALF, "Steel", 0.012, [[(-SLOT, 1.5), (SLOT, 1.5), (SLOT, hz + 0.2), (-SLOT, hz + 0.2)]]),
    *blade([(0.42, 1.9), (0.42, 2.3), (0.45, hz - GAP)], [(0.84, 1.96), (1.1, 2.26), (1.14, hz - GAP)], 3),
    *spine([(-0.84, 1.96), (-0.5, 1.9), (-0.5, hz - GAP), (-0.8, hz - GAP), (-0.86, 3.3), (-0.8, 2.7), (-0.88, 2.5)], 1),
    # the bare root of the edge: a hook that catches another blade
    slab([(0.3, 1.78), (0.84, 1.84), (1.1, 2.04), (1.02, 2.12), (0.8, 2.02), (0.3, 2.06)], -0.13, 0.13, "Brass", 0.016),
]
for s in SIDES:
    # rails of the fuller, lit from inside
    for x in (-SLOT, SLOT):
        o = 1 if x > 0 else -1
        a.append(slab([(x + o * 0.005, 1.8), (x + o * 0.05, 1.8), (x + o * 0.05, hz - 0.3), (x + o * 0.005, hz - 0.3)], *sorted((s * 0.15, s * 0.218)), "Brass", 0.01))
        a.append(slab([(x - o * 0.034, 1.9), (x + o * 0.02, 1.9), (x + o * 0.02, hz - 0.32), (x - o * 0.034, hz - 0.32)], *sorted((s * 0.03, s * 0.12)), "Glow", 0))
    a += armour([(-0.9, 2.02), (-0.56, 1.98), (-0.44, 2.1), (-0.44, 2.44), (-0.56, 2.56), (-0.92, 2.5)], s, 0.2, 0.262, bolts=[(-0.67, 2.13), (-0.67, 2.42)])
    a += armour([(-0.82, 2.58), (-0.56, 2.64), (-0.44, 2.54), (-0.44, 2.96), (-0.56, 3.1), (-0.84, 3.06)], s, 0.2, 0.25, bolts=[(-0.66, 2.94)])
    # bolts through the flat, between fuller and bevel
    a += [o for z in (2.2, 2.75, 3.16) for o in nut(0.31, z, s * HALF, 0.026, "Edge")]
    a += [glyph(ch, -0.32, 2.2 + 0.24 * i, 0.19, s * 0.19) for i, ch in enumerate("\u4eba\u5b88\u53f0\u9727\u591c")]
# the hinge: two knuckles of three, and a clamp behind
for x0, x1 in ((-0.78, -0.42), (0.2, 0.44)):
    a.append(rod((x0, HINGE.y, hz), (x1, HINGE.y, hz), 0.1, "Steel", 14, 0.014))
    a.append(slab([(x0, hz - 0.42), (x1, hz - 0.42), (x1, hz - 0.01), (x0, hz - 0.01)], 0.16, 0.33, "Steel", 0.03))
    a += nut((x0 + x1) / 2, hz - 0.27, 0.33, 0.045)
    a.append(slab([(x0, hz - 0.4), (x1, hz - 0.4), (x1, hz - 0.01), (x0, hz - 0.01)], -0.3, -0.16, "Steel", 0.03))
    a += nut((x0 + x1) / 2, hz - 0.2, -0.3, 0.05)
a.append(rod((-0.82, HINGE.y, hz), (-0.77, HINGE.y, hz), 0.075, "Brass", 6, 0.01))
a.append(rod((0.43, HINGE.y, hz), (0.48, HINGE.y, hz), 0.075, "Brass", 6, 0.01))
# hoses that feed the far half
for s in SIDES:
    a.append(tube([(-0.9, s * 0.08, 1.9), (-0.97, s * 0.1, 2.4), (-0.95, s * 0.08, 2.9), (-0.9, s * 0.07, 3.3), (-0.8, s * 0.06, 3.5)], 0.038, "Dark", 8))
part("BladeA", a)

b = [
    slab([(-0.7, hz + GAP), (0.46, hz + GAP), (0.43, 4.7), (0.38, 5.1), (0.28, 5.45), (0.14, 5.8), (0.0, 6.1), (-0.2, 5.85), (-0.5, 5.4), (-0.7, 5.3)], -HALF, HALF, "Steel", 0.012, [[(-SLOT, hz - 0.3), (SLOT, hz - 0.3), (SLOT, 5.12), (-SLOT, 5.12)]]),
    *blade([(0.45, hz + GAP), (0.43, 4.7), (0.38, 5.1), (0.28, 5.45), (0.14, 5.8), (0.0, 6.1)], [(1.14, hz + GAP), (1.14, 4.7), (1.09, 5.25), (0.93, 5.85), (0.63, 6.5), (TIP.x, TIP.z)], 8),
    # the clipped back, ground to a second edge
    *blade([(0.0, 6.1), (-0.2, 5.85), (-0.5, 5.4)], [(TIP.x, TIP.z), (-0.34, 6.38), (-0.76, 5.48)], 5),
    *spine([(-0.8, hz + GAP), (-0.5, hz + GAP), (-0.5, 5.3), (-0.72, 5.46), (-0.86, 5.3), (-0.78, 4.7), (-0.86, 4.5)], 2),
    rod((-0.4, HINGE.y, hz), (0.18, HINGE.y, hz), 0.098, "Brass", 14, 0.014),
    slab([(-0.38, hz + 0.01), (0.16, hz + 0.01), (0.16, hz + 0.34), (-0.38, hz + 0.34)], 0.16, 0.33, "Steel", 0.03),
    slab([(-0.38, hz + 0.01), (0.16, hz + 0.01), (0.16, hz + 0.34), (-0.38, hz + 0.34)], -0.3, -0.16, "Steel", 0.03),
    *nut(-0.11, hz + 0.19, 0.33, 0.06), *nut(-0.11, hz + 0.18, -0.3, 0.06),
]
for s in SIDES:
    for x in (-SLOT, SLOT):
        o = 1 if x > 0 else -1
        b.append(slab([(x + o * 0.005, hz + 0.3), (x + o * 0.05, hz + 0.3), (x + o * 0.05, 5.02), (x + o * 0.005, 5.02)], *sorted((s * 0.15, s * 0.218)), "Brass", 0.01))
        b.append(slab([(x - o * 0.034, hz + 0.34), (x + o * 0.02, hz + 0.34), (x + o * 0.02, 5.0), (x - o * 0.034, 5.0)], *sorted((s * 0.03, s * 0.12)), "Glow", 0))
    # the wheel the chain turns at
    b.append(slab([(-0.24, 4.98), (-0.1, 4.9), (0.1, 4.9), (0.24, 4.98), (0.24, 5.2), (0.1, 5.34), (-0.1, 5.34), (-0.24, 5.2)], *sorted((s * 0.14, s * 0.26)), "Steel", 0.022))
    b.append(ring(0, 5.12, 0.07, 0.15, *sorted((s * 0.24, s * 0.285)), "Brass", 24, 0.008))
    b.append(rod((0, s * 0.22, 5.12), (0, s * 0.29, 5.12), 0.05, "Edge", 6, 0.008))
    b += armour([(-0.84, 3.98), (-0.56, 3.92), (-0.44, 4.04), (-0.44, 4.36), (-0.56, 4.48), (-0.9, 4.5)], s, 0.2, 0.262, bolts=[(-0.66, 4.06), (-0.66, 4.36)])
    b += armour([(-0.82, 4.58), (-0.56, 4.56), (-0.44, 4.46), (-0.44, 5.0), (-0.56, 5.24), (-0.74, 5.38), (-0.88, 5.26), (-0.8, 4.9)], s, 0.2, 0.25, bolts=[(-0.64, 5.1)])
    b += [o for z in (4.05, 4.55, 4.9) for o in nut(0.31, z, s * HALF, 0.026, "Edge")]
part("BladeB", b)

# one link of the chain: two plates, two pins, a cutter between
def eight(r, waist):
    d = LINK_STEP / 2
    up = [(r * math.cos(q), d * 0.9 + r * math.sin(q)) for q in (math.pi * i / 8 for i in range(9))]
    down = [(-x, -z) for x, z in up]
    return up + [(-waist, 0)] + down + [(waist, 0)]


k = []
for s in SIDES:
    k.append(slab(eight(0.092, 0.06), *sorted((s * 0.1, s * 0.14)), "Edge", 0.008))
    for z in (-0.095, 0.095):
        k.append(rod((0, s * 0.1, z), (0, s * 0.158, z), 0.042, "Brass", 10, 0.01))
k.append(rod((0, -0.12, -0.095), (0, 0.12, -0.095), 0.05, "Dark", 10))
k.append(slab([(-0.1, -0.05), (0.1, -0.05), (0.1, 0.03), (0.02, 0.07), (-0.1, 0.05)], -0.085, 0.085, "Edge", 0.012))
part("Link", k)

# ---------------------------------------------------------------- uv, one sheet for a set
for names in SETS.values():
    bpy.ops.object.select_all(action="DESELECT")
    for name in names:
        PARTS[name].data.uv_layers.new(name="UVMap")
        PARTS[name].select_set(True)
    bpy.context.view_layer.objects.active = PARTS[names[0]]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=0.0, area_weight=0.2)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(rotate=True, margin=0.003)
    bpy.ops.object.mode_set(mode="OBJECT")

info = {}
for name, o in PARTS.items():
    lo = [min(v.co[i] for v in o.data.vertices) for i in range(3)]
    hi = [max(v.co[i] for v in o.data.vertices) for i in range(3)]
    info[name] = dict(size=[round(hi[i] - lo[i], 4) for i in range(3)], center=[round((hi[i] + lo[i]) / 2, 4) for i in range(3)], tris=len(o.data.polygons))
json.dump(info, open(f"{OUT}/parts.json", "w"), indent=1)
print(json.dumps(info))


# ---------------------------------------------------------------- pictures
def look(path, eye, at, w, h, ortho=None, samples=24, lens=50):
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    cam.location = eye
    cam.rotation_euler = (V(at) - V(eye)).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    if ortho:
        cam.data.type, cam.data.ortho_scale = "ORTHO", ortho
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = w, h
    scene.cycles.samples, scene.cycles.use_denoising = samples, True
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


if "--preview" in sys.argv:
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.13, 0.15, 0.19, 1)
    scene.view_settings.view_transform = "Standard"
    for loc, e, c, size in (((3, -5, 6), 620, (1, 0.95, 0.9), 3), ((-4, -3, 1), 340, (0.6, 0.75, 1), 2), ((0, 4, 4), 300, (0.8, 0.9, 1), 2)):
        li = bpy.data.lights.new("l", "AREA")
        li.energy, li.color, li.size = e, c, size
        o = bpy.data.objects.new("l", li)
        scene.collection.objects.link(o)
        o.location = loc
        o.rotation_euler = (V((0, 0, 2)) - V(loc)).to_track_quat("-Z", "Y").to_euler()
    for i in range(1, 5):
        o = bpy.data.objects.new("t", PARTS["Tooth"].data)
        o.matrix_world = Matrix.Translation(DRUM) @ Matrix.Rotation(math.tau * i / 5, 4, "Y") @ Matrix.Translation(-DRUM)
        scene.collection.objects.link(o)
    for i in range(LINKS):
        o = bpy.data.objects.new("k", PARTS["Link"].data)
        o.location = (LINK_X, 0, LINK_FROM + i * LINK_STEP)
        scene.collection.objects.link(o)
    PARTS["Link"].hide_render = True
    shots = {"side": ((0.05, -12, 2.72), (0.05, 0, 2.72), 480, 1500, 9.5), "hilt": ((1.6, -4.2, 2.3), (0.0, 0, 1.15), 1000, 900, None), "point": ((1.9, -4.6, 4.6), (0.1, 0, 5.6), 800, 900, None), "back": ((-2.6, 4.2, 2.6), (0, 0, 2.3), 800, 1000, None)}
    for name, (eye, at, wide, high, ortho) in shots.items():
        if not ONLY or name == ONLY:
            look(f"{OUT}/{name}.png", eye, at, wide, high, ortho, 20)
    sys.exit()

# ---------------------------------------------------------------- bake
scene.render.bake.margin = 6
apart = {"Link": 3, "Tooth": 5, "Grip": -6, "Drum": 8}  # off one another while the shade is baked
PASSES = (("color", "EMIT", 10), ("rough", "EMIT", 5), ("metal", "EMIT", 5), ("glow", "EMIT", 1), ("normal", "NORMAL", 10))
for which, names in SETS.items():
    if ONLY and which != ONLY:
        continue
    bpy.ops.object.select_all(action="DESELECT")
    for o in PARTS.values():
        o.hide_render = o.name not in names
    for name in names:
        PARTS[name].select_set(True)
    bpy.context.view_layer.objects.active = PARTS[names[0]]
    for name, x in apart.items():
        PARTS[name].location.x = x
    bpy.context.view_layer.update()
    for name, kind, samples in PASSES:
        img = bpy.data.images.new(f"{which}_{name}", SIZE, SIZE, float_buffer=False, is_data=name != "color")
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
        img.filepath_raw = f"{OUT}/ratchet_{which}_{name}.png"
        img.file_format = "PNG"
        img.save()
        print("baked", which, name, flush=True)
    for name in apart:
        PARTS[name].location.x = 0

# ---------------------------------------------------------------- the meshes go out bare: the maps are put on in Studio
if not ONLY or ONLY == "gear":
    plain = bpy.data.materials.new("Plain")
    bpy.ops.object.select_all(action="DESELECT")
    for o in PARTS.values():
        o.hide_render = False
        o.data.materials.clear()
        o.data.materials.append(plain)
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/ratchet.glb", export_format="GLB", use_selection=True, export_yup=True, export_apply=True, export_tangents=False)
print("done", flush=True)
