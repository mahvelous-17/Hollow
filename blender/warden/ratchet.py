"""Ratchet, the Wardens' first weapon: five blades on one spine, over an open saw wheel.

    python blender/warden/ratchet.py OUT_DIR FONT [--size 1024] [--preview] [--set=NAME]     (needs bpy, numpy, Pillow)

Writes ratchet.glb (one mesh for each moving part), parts.json and, for each set in SETS, five maps. --preview only
draws pictures. --set bakes one set, so that four processes can share the work. FONT: Shippori Mincho B1 (OFL).

Weapon space, 1 unit = 1 stud: the grip is at the origin, +Z runs up the blade, +X is the cutting edge, Y is
thickness. Nothing folds. Moving parts: Wheel and Tooth turn about Y at DRUM; Fang1 to Fang5 slide out along SLIDE, one
for each tooth wound, and bare the light behind them; Link is one link of the chain inside the spine. Clasp is what it
hangs from on the back. Numbers here are repeated in CombatController.Ratchet.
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

DRUM = V((0.0, 0, 1.5))
TIP = V((0.06, 0, 7.7))
SLIDE = {1: (0.13, 0.05), 2: (0.13, 0.06), 3: (0.12, 0.07), 4: (0.11, 0.09), 5: (0.05, 0.16)}
LINK_X, LINK_FROM, LINK_STEP, LINKS = -0.33, 2.62, 0.21, 14
SETS = {"fangs": ["Fang1", "Fang2", "Fang3"], "point": ["Fang4", "Fang5"], "spine": ["Spine"], "hub": ["Hub", "Grip", "Clasp"], "gear": ["Wheel", "Tooth", "Link"]}

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
MATS = {}


# ---------------------------------------------------------------- materials: what each pass reads
def material(name, base, rough, metal, wear, under=None, glow=0.0, dirt=0.5, hammer=0.0, grain=0.0, pits=0.0, brush=0.0, folds=0.0, chip=1.0, rust=0.0, keen=0.0):
    """base colour, its roughness and metalness; wear: the metal where an edge is rubbed bare; under: a primer that
    shows round it. keen: how far it is lit toward the cutting edge, as polished steel is by a street. hammer, grain, pits, brush, folds: depth of the relief, in studs."""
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
        col = mix(col, (0.3, 0.33, 0.39), mul(math_("POWER", fold, 3), 0.5))
        r = add(r, mul(fold, -0.12))
        high = add(high, mul(fold, folds))
        # and a breath of blue from its temper, toward the edge
        at = n.new("ShaderNodeAttribute")
        at.attribute_name = "e"
        e = add(at.outputs["Fac"], mul(math_("SUBTRACT", big, 0.5), 0.3))
        col = mix(col, (0.03, 0.07, 0.2), mul(ramp(e, 0.5, 0.95), 0.55))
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
    lit = g.outputs[0]
    if keen:
        at = n.new("ShaderNodeAttribute")
        at.attribute_name = "e"
        e = at.outputs["Fac"]
        # long soft streaks of light on the polish, and the edge itself, a hard bright line
        streak = ramp(noise(1.5, 2, (1, 1, 1), (0, 0.6, 0)), 0.5, 0.68)
        lit = mul(math_("MAXIMUM", mul(math_("POWER", ramp(e, 0.8, 0.93), 2), 1.0), mul(mul(streak, add(0.25, mul(e, 0.75))), 0.3)), keen)
        col = mix(tuple(0.5 * c for c in base), col, ramp(add(e, mul(streak, 0.5)), 0.0, 0.5))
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
    MATS[name] = dict(m=m, out=out, emit=emit, pbr=pbr, image=image, color=col, rough=r, metal=k, glow=lit)


# at night there is little for metal to mirror, so the metals are held below 1 to take the street's light
material("Steel", (0.085, 0.095, 0.118), 0.36, 0.75, (0.55, 0.58, 0.64), hammer=0.02, grain=0.0012, pits=0.004, rust=0.1, dirt=0.6)
material("Folded", (0.03, 0.034, 0.045), 0.3, 0.75, (0.66, 0.7, 0.76), folds=0.0013, grain=0.0005, pits=0.002, dirt=0.3)
material("Edge", (0.8, 0.84, 0.9), 0.15, 0.55, (0.95, 0.97, 1.0), brush=0.0005, pits=0.0006, glow=0.06, dirt=0.08)
material("Keen", (0.9, 0.93, 0.98), 0.07, 0.4, (0.97, 0.98, 1.0), brush=0.0002, dirt=0.0, keen=0.8)
material("Lacquer", (0.019, 0.042, 0.26), 0.2, 0.0, (0.82, 0.5, 0.15), under=(0.42, 0.2, 0.05), grain=0.0004, dirt=0.35, chip=0.9)
material("Brass", (0.78, 0.44, 0.11), 0.26, 0.7, (1.0, 0.76, 0.36), brush=0.0006, pits=0.002, dirt=0.7)
material("Dark", (0.026, 0.028, 0.033), 0.56, 0.7, (0.28, 0.3, 0.33), grain=0.0035, pits=0.004, rust=0.2)
material("Leather", (0.062, 0.026, 0.014), 0.66, 0.0, (0.17, 0.085, 0.045), grain=0.006, pits=0.004, dirt=0.9, chip=0.97)
material("Glow", (0.5, 0.56, 0.62), 0.3, 0.0, (0.5, 0.56, 0.62), glow=1.0, dirt=0)


# ---------------------------------------------------------------- shapes
def obj(bm, mat, soft=0.0, seg=1, hidden=()):
    me = bpy.data.meshes.new("m")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0:  # it guesses wrong on thin shapes that end in a point
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    for f in hidden:
        bm.faces.remove(f)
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
    """A shell of blue lacquer on a brass bed that shows all round it, with a raised middle."""
    got = [slab(points, *sorted((s * y0, s * y1)), "Lacquer", 0.02), slab(inset(points, rim), *sorted((s * (y1 - 0.01), s * (y1 + 0.022))), "Lacquer", 0.012)]
    if trim:
        got.append(slab(inset(points, -0.022), *sorted((s * (y0 - 0.02), s * (y0 + (y1 - y0) * 0.45))), "Brass", 0.008))
    for x, z in bolts:
        got += nut(x, z, s * (y1 + 0.022), 0.034)
    return got


SIDES = (1, -1)

def bez(points, n=22):
    """A Bezier curve through its control points."""
    def at(t):
        q = [V(p) for p in points]
        while len(q) > 1:
            q = [u.lerp(v, t) for u, v in zip(q, q[1:])]
        return tuple(q[0])
    return [at(i / n) for i in range(n + 1)]


def band(a, b, ya, yb, mat, lift=(0, 1), walls=()):
    """As strip, but the half thickness is given row by row: a leaf thins toward its point. walls: the sides
    (0 for `a`, 2 for `b`) that another band covers; they are left out."""
    hidden = []
    bm = bmesh.new()
    e = bm.verts.layers.float.new("e")
    rows = []
    for (ax, az), (bx, bz), p, q in zip(a, b, ya, yb):
        row = [bm.verts.new(c) for c in ((ax, -p, az), (ax, p, az), (bx, q, bz), (bx, -q, bz))]
        for v, x in zip(row, (lift[0], lift[0], lift[1], lift[1])):
            v[e] = x
        rows.append(row)
    for p, q in zip(rows, rows[1:]):
        for i in range(4):
            j = (i + 1) % 4
            f = bm.faces.new((p[i], p[j], q[j], q[i]))
            if i in walls:
                hidden.append(f)
    bm.faces.new(rows[0][::-1])
    bm.faces.new(rows[-1])
    return obj(bm, mat, hidden=hidden)


def leaf(edge, ridge, back, half, seed, thread=True):
    """One curved blade: a ridge, ground down to an edge on both sides, all three meeting in a point."""
    rnd = random.Random(seed)
    n = len(edge)
    fat = [half * max(0.0, 1 - i / (n - 1)) ** 0.6 + 0.002 for i in range(n)]
    nicked = []
    for i, (p, r) in enumerate(zip(edge, ridge)):
        cut = 0.012 * rnd.random() ** 4 if 2 < i < n - 3 else 0
        nicked.append(tuple(V(p) + (V(r) - V(p)) * cut))
    f, g = 0.56, 0.5
    mid = [0.5 * y for y in fat]
    got = [
        band(ridge, between(ridge, edge, f), fat, mid, "Folded", (0, 0.92), (0, 2)),
        band(between(ridge, edge, f), nicked, mid, [0.0025] * n, "Keen", walls=(0,)),
        band(ridge, between(ridge, back, g), fat, mid, "Folded", (0, 0.92), (0, 2)),
        band(between(ridge, back, g), back, mid, [0.0025] * n, "Keen", walls=(0,)),
    ]
    if thread:
        at = lambda q: [y * (1 - 0.5 * q / f) + 0.006 for y in fat]
        got.append(band(between(ridge, edge, f - 0.035), between(ridge, edge, f + 0.03), at(f - 0.035), at(f + 0.03), "Glow"))
    return got


SIDES = (1, -1)

# ---------------------------------------------------------------- the grip: leather over steel, and a claw to balance it
g = [lathe([(-1.02, 0.115), (0.46, 0.125)], "Dark", 12)]
for i in range(13):
    z = -0.93 + i * 0.1
    r = 0.15 + 0.012 * math.sin(i / 12 * math.pi)
    g.append(lathe([(z, r - 0.02), (z + 0.018, r), (z + 0.075, r + 0.004), (z + 0.1, r - 0.022)], "Leather", 14, tilt=0.045))
for z in (-1.1, 0.34):  # collars, milled round the rim
    bm_pts = [(0.205 if k % 2 else 0.188) for k in range(28)]
    c = rod((0, 0, z), (0, 0, z + 0.1), 0.2, "Brass", 28, 0)
    for v in c.data.vertices:
        k = round((math.atan2(v.co.y, v.co.x) % math.tau) / math.tau * 28) % 28
        f = bm_pts[k] / 0.2
        v.co.x, v.co.y = v.co.x * f, v.co.y * f
    g += [c, lathe([(z - 0.03, 0.15), (z - 0.03, 0.18), (z + 0.13, 0.18), (z + 0.13, 0.15)], "Steel", 18)]
g += [
    lathe([(-1.56, 0.12), (-1.5, 0.2), (-1.38, 0.25), (-1.34, 0.25)], "Lacquer", 8, math.pi / 8),
    lathe([(-1.34, 0.215), (-1.29, 0.215)], "Glow", 16),
    lathe([(-1.29, 0.25), (-1.24, 0.25), (-1.13, 0.19)], "Lacquer", 8, math.pi / 8),
    lathe([(-1.6, 0.14), (-1.58, 0.17), (-1.53, 0.17), (-1.51, 0.14)], "Brass", 8, math.pi / 8),
    *leaf(bez([(0.17, -1.5), (0.3, -1.8), (0.1, -2.1), (-0.28, -2.28)], 12), bez([(0.0, -1.5), (0.1, -1.8), (-0.02, -2.05), (-0.28, -2.28)], 12), bez([(-0.15, -1.5), (-0.06, -1.75), (-0.1, -2.0), (-0.28, -2.28)], 12), 0.1, 9, False),
]
part("Grip", g)

# ---------------------------------------------------------------- the wheel: saw teeth, a brass rim, five bent spokes, and light between them
CX, CZ = DRUM.x, DRUM.z
polar = lambda r, a: (CX + r * math.cos(a), CZ + r * math.sin(a))
w = []
k = 15
for y0, y1, lo, hi, mat in ((-0.055, 0.055, 0.8, 1.02, "Edge"), (-0.085, 0.085, 0.78, 0.9, "Steel")):
    pts = []
    for i in range(k):
        a = math.tau * i / k
        pts += [polar(hi, a), polar(hi - 0.1, a + 0.022), polar(lo, a + 0.07), polar(lo + 0.03, a + 0.2), polar(lo + (hi - lo) * 0.55, a + 0.31)]
    w.append(slab(pts, y0, y1, mat, 0.01, [ngon(CX, CZ, 0.72, 40)]))
for s in SIDES:
    w.append(ring(CX, CZ, 0.66, 0.79, *sorted((s * 0.02, s * 0.115)), "Brass", 60, 0.012, teeth=1))
    w += [o for i in range(k) for o in [rod((*polar(0.725, math.tau * (i + 0.3) / k)[:1], s * 0.1, polar(0.725, math.tau * (i + 0.3) / k)[1]), (polar(0.725, math.tau * (i + 0.3) / k)[0], s * 0.128, polar(0.725, math.tau * (i + 0.3) / k)[1]), 0.022, "Dark", 6)]]
    w.append(ring(CX, CZ, 0.13, 0.24, *sorted((s * 0.02, s * 0.13)), "Brass", 30, 0.012))
for i in range(5):  # spokes
    a = math.tau * i / 5
    out_, in_ = [polar(r, a + 0.55 * (r - 0.2) ** 1.0 + 0.13 / (1 + 2 * r)) for r in (0.2, 0.34, 0.5, 0.7)], [polar(r, a + 0.55 * (r - 0.2) - 0.13 / (1 + 2 * r) - 0.06 * (r < 0.3)) for r in (0.7, 0.5, 0.34, 0.2)]
    w.append(slab(out_ + in_, -0.08, 0.08, "Steel", 0.014))
seat = lambda i: polar(0.47, math.tau * (i + 0.5) / 5 + 0.15)
for i in range(5):
    w.append(ring(*seat(i), 0.105, 0.15, -0.1, 0.1, "Brass", 20, 0.01))
    for r in (0.3, 0.64):  # what holds the seat between hub and rim
        q = math.tau * (i + 0.5) / 5 + 0.15
        a0, a1 = polar(r - 0.1, q), polar(r + 0.06, q)
        w.append(rod((a0[0], 0, a0[1]), (a1[0], 0, a1[1]), 0.045, "Dark", 8))
part("Wheel", w)

c = seat(0)
t = [rod((c[0], -0.085, c[1]), (c[0], 0.085, c[1]), 0.108, "Glow", 18, 0.02)]
for s in SIDES:
    for d in (-1, 1):
        q = math.radians(45)
        ux, uz = math.cos(q) * 0.108, math.sin(q) * 0.108 * d
        nx, nz = -uz * 0.13, ux * 0.13
        t.append(slab([(c[0] - ux - nx, c[1] - uz - nz), (c[0] + ux - nx, c[1] + uz - nz), (c[0] + ux + nx, c[1] + uz + nz), (c[0] - ux + nx, c[1] - uz + nz)], *sorted((s * 0.07, s * 0.1)), "Steel", 0.003))
part("Tooth", t)

# ---------------------------------------------------------------- the frame: a crescent that carries the wheel, and a spine open like a bridge
h, hub = [], []


def arc(r, a0, a1, n):
    return [polar(r, math.radians(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]


BACK = [(-0.94, 2.5), (-0.8, 3.2), (-0.7, 3.9), (-0.64, 4.6), (-0.6, 5.2), (-0.52, 5.62)]  # the line of its back
back_at = lambda z: next(a[0] + (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) for a, b in zip(BACK, BACK[1:]) if z <= b[1])
plate = [(-0.02, 2.5), *[(-0.02, z) for z in (5.3,)], (-0.12, 5.62), (-0.34, 5.86), *BACK[::-1]]
# windows: a truss, so that the chain shows and the street shows past it
win = []
zs = [3.72, 4.06, 4.4, 4.74, 5.08, 5.42]
for i, (z0, z1) in enumerate(zip(zs, zs[1:])):
    l0, l1, r = back_at(z0) + 0.1, back_at(z1) + 0.1, -0.13
    win.append([(l0, z0 + 0.045), (r, z0 + 0.045), (l1, z1 - 0.0)] if i % 2 == 0 else [(l0 + 0.0, z0 + 0.0), (r, z1 - 0.045), (l1, z1 - 0.045)])
for s in SIDES:
    # the crescent
    hub.append(slab(arc(1.2, 74, 262, 30) + arc(0.6, 262, 74, 24), *sorted((s * 0.145, s * 0.235)), "Steel", 0.02))
    for a0, a1 in ((80, 124), (129, 174), (186, 218), (223, 256)):
        hub += armour(arc(1.15, a0, a1, 8) + arc(0.7, a1, a0, 7), s, 0.2, 0.275, bolts=[polar(1.05, math.radians(a0 + 6)), polar(1.05, math.radians(a1 - 6))], rim=0.045)
    hub.append(slab(arc(0.64, 76, 260, 26) + arc(0.58, 260, 76, 26), *sorted((s * 0.15, s * 0.29)), "Brass", 0.008))
    # the arm to the axle, and the axle
    hub.append(slab([(-1.24, 1.62), (-1.24, 1.38), (-0.6, 1.4), (-0.1, 1.34), (0.12, 1.42), (0.15, 1.5), (0.12, 1.58), (-0.1, 1.66), (-0.6, 1.6)], *sorted((s * 0.15, s * 0.3)), "Steel", 0.02))
    hub.append(ring(CX, CZ, 0.1, 0.19, *sorted((s * 0.28, s * 0.34)), "Brass", 30, 0.01))
    hub.append(rod((CX, s * 0.28, CZ), (CX, s * 0.37, CZ), 0.095, "Edge", 6, 0.014))
    hub += nut(-1.08, 1.5, s * 0.3, 0.045)
    hub += nut(-0.48, 1.5, s * 0.3, 0.032)
    # the spine's two sides
    h.append(slab(plate, *sorted((s * 0.17, s * 0.25)), "Steel", 0.016, win))
    h += armour([(-0.1, 2.72), (-0.1, 3.5), (-0.22, 3.62), (-0.68, 3.62), (-0.79, 3.0), (-0.82, 2.72)], s, 0.23, 0.285, bolts=[(-0.17, 2.8), (-0.18, 3.48), (-0.66, 3.52)])
    h += [glyph(ch, -0.44, 2.98 + 0.33 * i, 0.3, s * 0.31, fine=2) for i, ch in enumerate("\u4eba\u5b88")]
    h += armour([(-0.16, 5.5), (-0.34, 5.76), (-0.48, 5.6), (-0.52, 5.48)], s, 0.23, 0.275, rim=0.035)
    for i, z in enumerate(zs):  # a bolt at each joint of the truss
        h += nut(-0.075 if i % 2 else back_at(z) + 0.06, z, s * 0.25, 0.03)
        h += nut(back_at(z) + 0.06 if i % 2 else -0.075, z, s * 0.25, 0.022, "Edge")
# between the two sides: walls, and the light the fangs cover
h += [
    slab([(-0.1, 2.5), (-0.03, 2.5), (-0.03, 5.34), (-0.1, 5.4)], -0.2, 0.2, "Dark", 0.008),
    slab([(-0.04, 2.56), (0.03, 2.56), (0.03, 5.24), (-0.04, 5.24)], -0.12, 0.12, "Glow", 0),
    slab([(-0.12, 5.3), (0.0, 5.3), (-0.1, 5.6), (-0.33, 5.82), (-0.5, 5.6), (-0.5, 5.5), (-0.32, 5.66), (-0.16, 5.5)], -0.13, 0.13, "Glow", 0),
    slab([*BACK, *[(x + 0.09, z) for x, z in BACK[::-1]]], -0.2, 0.2, "Dark", 0.01),
    slab([*[(x + 0.085, z) for x, z in BACK[1:5]], *[(x + 0.115, z) for x, z in BACK[4:0:-1]]], -0.1, 0.1, "Glow", 0),
    slab([(-0.94, 2.36), (-0.02, 2.5), (-0.02, 2.66), (-0.9, 2.66)], -0.2, 0.2, "Dark", 0.01),
]
hub += [
    # the crescent's back, and where the grip goes in
    slab(arc(1.19, 96, 250, 24) + arc(1.08, 250, 96, 24), -0.18, 0.18, "Dark", 0.01),
    slab([(-0.28, 0.3), (0.2, 0.3), (0.24, 0.42), (0.1, 0.5), (-0.3, 0.46)], -0.24, 0.24, "Brass", 0.024),
    # a horn over the fingers
    slab(bez([(0.14, 0.31), (0.6, 0.26), (1.05, 0.38), (1.36, 0.86)], 10) + bez([(1.36, 0.86), (1.0, 0.6), (0.62, 0.46), (0.14, 0.47)], 10), -0.14, 0.14, "Steel", 0.03),
    slab(bez([(0.9, 0.38), (1.12, 0.46), (1.28, 0.62), (1.42, 1.0)], 6) + bez([(1.42, 1.0), (1.2, 0.76), (1.06, 0.64), (0.9, 0.54)], 6), -0.1, 0.1, "Edge", 0.02),
]
# four short pipes down the back: what drives the swing
for z, r in ((2.98, 0.125), (3.66, 0.115), (4.34, 0.105), (5.02, 0.095)):
    x = back_at(z)
    d = V((-0.94, 0, -0.34)).normalized()
    p = V((x + 0.04, 0, z))
    h += [
        rod(p, p + d * 0.2, r * 1.15, "Steel", 12, 0.012),
        rod(p + d * 0.16, p + d * 0.42, r * 0.86, "Dark", 14, 0.008, r * 1.1),
        rod(p + d * 0.38, p + d * 0.46, r * 1.22, "Brass", 16, 0.014),
        rod(p + d * 0.44, p + d * 0.468, r * 0.82, "Glow", 14),
    ]
    h.append(slab([(x + 0.06, z + 0.16), (back_at(min(z + 0.5, 5.6)) + 0.06, z + 0.5), (x - 0.03, z + 0.4), (x - 0.08, z + 0.2)], -0.13, 0.13, "Brass", 0.016))
part("Spine", h)
part("Hub", hub)

# ---------------------------------------------------------------- the five fangs
def side_fang(zc, reach, up, half, seed, base=0.44):
    tip = (reach, zc + up)
    n = 20
    o = leaf(
        bez([(-0.02, zc - base * 0.84), (reach * 0.62, zc - base * 0.8), (reach, zc + up * 0.12), tip], n),
        bez([(-0.02, zc - base * 0.1), (reach * 0.45, zc - 0.04), (reach * 0.8, zc + up * 0.3), tip], n),
        bez([(-0.02, zc + base * 0.78), (reach * 0.35, zc + base * 0.72), (reach * 0.72, zc + up * 0.55), tip], n), half, seed)
    # the shoe it slides on
    o.append(slab([(-0.06, zc - 0.33), (0.1, zc - 0.33), (0.17, zc - 0.24), (0.17, zc + 0.22), (0.1, zc + 0.31), (-0.06, zc + 0.31)], -0.215, 0.215, "Steel", 0.02))
    for z in (zc - 0.17, zc + 0.15):  # the pins it slides on
        o.append(rod((-0.24, 0, z), (0.0, 0, z), 0.055, "Brass", 12))
    for s in SIDES:
        o.append(slab([(0.0, zc - 0.25), (0.09, zc - 0.25), (0.13, zc - 0.2), (0.13, zc + 0.18), (0.09, zc + 0.23), (0.0, zc + 0.23)], *sorted((s * 0.2, s * 0.24)), "Brass", 0.01))
        o += nut(0.065, zc - 0.13, s * 0.24, 0.03, "Edge") + nut(0.065, zc + 0.11, s * 0.24, 0.03, "Edge")
    return o


for i, (zc, reach, up, half) in enumerate(((2.9, 1.5, 0.98, 0.17), (3.6, 1.44, 1.04, 0.168), (4.28, 1.34, 1.08, 0.165), (4.94, 1.2, 1.12, 0.16)), 1):
    part(f"Fang{i}", side_fang(zc, reach, up, half, i))
TX, TZ = TIP.x, TIP.z
o = leaf(
    bez([(-0.04, 5.24), (1.0, 5.2), (0.92, 6.3), (TX, TZ)], 30),
    bez([(-0.14, 5.48), (0.1, 5.7), (0.36, 6.3), (TX, TZ)], 30),
    bez([(-0.5, 5.64), (-0.64, 5.95), (-0.3, 6.5), (TX, TZ)], 30), 0.18, 7)
o += [rod((-0.22 + d, 0, 5.3 + d), (-0.12 + d, 0, 5.75 + d), 0.06, "Brass", 12) for d in (0.0,)]
o.append(slab([(-0.06, 5.28), (0.06, 5.26), (0.14, 5.4), (-0.02, 5.74), (-0.3, 6.02), (-0.54, 5.78), (-0.5, 5.64), (-0.34, 5.86), (-0.12, 5.64)], -0.22, 0.22, "Steel", 0.02))
for s in SIDES:
    o += nut(-0.03, 5.56, s * 0.22, 0.035) + nut(-0.34, 5.92, s * 0.22, 0.035)
part("Fang5", o)

# ---------------------------------------------------------------- what it hangs from: a plate on the back and two claws
q = [slab([(-0.78, 2.66), (0.02, 2.66), (0.1, 2.8), (0.1, 3.42), (0.02, 3.56), (-0.66, 3.56), (-0.78, 3.4)], -0.46, -0.33, "Dark", 0.03)]
q.append(slab([(-0.66, 2.78), (-0.06, 2.78), (-0.02, 2.86), (-0.02, 3.36), (-0.06, 3.44), (-0.58, 3.44), (-0.66, 3.34)], -0.5, -0.44, "Brass", 0.02))
for z in (2.72, 3.42):
    q.append(slab([(-1.0, z), (-0.7, z), (-0.7, z + 0.12), (-1.0, z + 0.12)], -0.46, -0.35, "Brass", 0.016))
    q.append(slab([(-1.02, z), (-0.9, z), (-0.9, z + 0.12), (-1.02, z + 0.12)], -0.46, 0.1, "Brass", 0.016))
part("Clasp", q)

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
    PARTS["Link"].hide_render = PARTS["Clasp"].hide_render = True
    if "--open" in sys.argv:
        for i, (x, z) in SLIDE.items():
            PARTS[f"Fang{i}"].location = (x, 0, z)
    shots = {"side": ((0.1, -12, 2.72), (0.1, 0, 2.72), 500, 1200, 10.2), "hilt": ((1.8, -4.4, 2.5), (0.0, 0, 1.75), 1000, 900, None), "point": ((2.2, -5.2, 4.6), (0.3, 0, 5.3), 800, 900, None), "back": ((-3.2, -4.6, 3.4), (-0.2, 0, 3.2), 800, 1000, None)}
    for name, (eye, at, wide, high, ortho) in shots.items():
        if not ONLY or name == ONLY:
            look(f"{OUT}/{name}.png", eye, at, wide, high, ortho, 12)
    sys.exit()

# ---------------------------------------------------------------- bake
scene.render.bake.margin = 6
apart = {"Link": 3, "Tooth": 5, "Grip": -6, "Wheel": 8, "Clasp": -10, "Hub": 0, "Fang1": 3, "Fang3": -4, "Fang4": 4}  # off one another while the shade is baked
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
