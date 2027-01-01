"""Ratchet, the Wardens' first weapon: a white greatsword with a golden ring turning at its hilt.

    python blender/warden/ratchet.py OUT_DIR [--size 1024] [--preview] [--set=NAME]     (needs bpy, numpy)

Writes ratchet.glb (one mesh for each moving part), parts.json and, for each set in SETS, five maps. --preview only
draws pictures. --set bakes one set, so that several processes can share the work.

Weapon space, 1 unit = 1 stud: the grip is at the origin, +Z runs up the blade, +X is the cutting edge, Y is
thickness. Nothing folds. Moving parts: Wheel (the ring) and Tooth turn about Y at DRUM; Fang1 to Fang5, four plates
of the blade and its point, slide out along SLIDE, one for each tooth wound, and show the light under them; Link is one
bead of light in the slot down the middle. Clasp is what it hangs from on the back.
Numbers here are repeated in CombatController.Ratchet.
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

OUT = sys.argv[1]
SIZE = int(sys.argv[sys.argv.index("--size") + 1]) if "--size" in sys.argv else 1024
ONLY = next((a[6:] for a in sys.argv if a.startswith("--set=")), None)
os.makedirs(OUT, exist_ok=True)

DRUM = V((0.0, 0, 2.35))
TIP = V((0.0, 0, 8.5))
SLIDE = {1: (0.2, 0.1), 2: (-0.2, 0.1), 3: (0.22, 0.14), 4: (-0.22, 0.14), 5: (0.0, 0.34)}
LINK_X, LINK_FROM, LINK_STEP, LINKS = 0.0, 3.0, 0.3, 10
SETS = {"fangs": ["Fang1", "Fang2", "Fang3", "Fang4"], "point": ["Fang5", "Spine", "Link"], "hub": ["Hub", "Grip", "Clasp"], "gear": ["Wheel", "Tooth"]}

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
        col = mix(col, (0.3, 0.33, 0.39), mul(math_("POWER", fold, 3), 0.3))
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
        pbr.inputs["Emission Color"].default_value = (1, 0.56, 0.12, 1)
        pbr.inputs["Emission Strength"].default_value = glow * 3
    l.new(pbr.outputs[0], out.inputs[0])
    image = n.new("ShaderNodeTexImage")
    n.active = image
    MATS[name] = dict(m=m, out=out, emit=emit, pbr=pbr, image=image, color=col, rough=r, metal=k, glow=lit)


# at night there is little for metal to mirror, so the metals are held below 1 to take the street's light
material("Pearl", (0.72, 0.73, 0.76), 0.2, 0.25, (0.95, 0.78, 0.45), under=(0.5, 0.32, 0.1), grain=0.0003, brush=0.0003, dirt=0.45, chip=0.86)
material("Silver", (0.5, 0.53, 0.58), 0.22, 0.7, (0.95, 0.97, 1.0), brush=0.0006, pits=0.001, dirt=0.4)
material("Keen", (0.9, 0.93, 0.98), 0.07, 0.4, (0.97, 0.98, 1.0), brush=0.0002, dirt=0.0, keen=0.8)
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


def between(a, b, f):
    return [(x + (u - x) * f, z + (w - z) * f) for (x, z), (u, w) in zip(a, b)]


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


SIDES = (1, -1)


def feather(root, mid, tip, wide, half, mat, n=14):
    """A curved blade from a root out to a point, ground to an edge on both sides. wide < 0: bent the other way."""
    c = bez([root, mid, tip], n)
    edge, back = [], []
    for i, p in enumerate(c):
        q = (V(c[min(i + 1, n)]) - V(c[max(i - 1, 0)])).normalized()
        t = i / n
        k = wide * (1 - t) ** 0.7 * (0.75 + 1.8 * t * (1 - t))
        edge.append((p[0] + q.y * k, p[1] - q.x * k))
        back.append((p[0] - q.y * k * 0.55, p[1] + q.x * k * 0.55))
    fat = [half * (1 - i / n) ** 0.6 + 0.003 for i in range(n + 1)]
    mid_ = [0.55 * y for y in fat]
    return [
        band(c, between(c, edge, 0.55), fat, mid_, mat, (0, 0.9), (0, 2)), band(between(c, edge, 0.55), edge, mid_, [0.003] * (n + 1), "Keen", walls=(0,)),
        band(c, between(c, back, 0.5), fat, mid_, mat, (0, 0.9), (0, 2)), band(between(c, back, 0.5), back, mid_, [0.003] * (n + 1), "Keen", walls=(0,)),
    ]


def inlay(points, wide, s, y, mat="Brass", high=0.014):
    """A thin raised line let into a face, along a way; it thins to nothing at its end."""
    n = len(points) - 1
    a, b = [], []
    for i, p in enumerate(points):
        q = (V(points[min(i + 1, n)]) - V(points[max(i - 1, 0)])).normalized()
        k = wide * (1 - 0.75 * (i / n) ** 3)
        a.append((p[0] + q.y * k, p[1] - q.x * k))
        b.append((p[0] - q.y * k, p[1] + q.x * k))
    bm = bmesh.new()
    rows = [[bm.verts.new(c) for c in ((u[0], s * (y - 0.03), u[1]), (u[0], s * (y + high), u[1]), (w[0], s * (y + high), w[1]), (w[0], s * (y - 0.03), w[1]))] for u, w in zip(a, b)]
    for p, q in zip(rows, rows[1:]):
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((p[i], p[j], q[j], q[i]))
    bm.faces.new(rows[0][::-1])
    bm.faces.new(rows[-1])
    return obj(bm, mat)


def scroll(x, z, r, turn, way, n=22, rounds=1.35):
    """A tendril: it runs in and curls up."""
    return [(x + way * r * (1 - 0.82 * i / n) * math.cos(turn + math.tau * rounds * i / n), z + r * (1 - 0.82 * i / n) * math.sin(turn + math.tau * rounds * i / n)) for i in range(n + 1)]


# ---------------------------------------------------------------- the grip: leather over steel, and a shard of light set in gold
g = [lathe([(-1.02, 0.115), (0.5, 0.125)], "Dark", 12)]
for i in range(13):
    z = -0.93 + i * 0.1
    r = 0.15 + 0.012 * math.sin(i / 12 * math.pi)
    g.append(lathe([(z, r - 0.02), (z + 0.018, r), (z + 0.075, r + 0.004), (z + 0.1, r - 0.022)], "Leather", 14, tilt=0.045))
for z in (-1.1, 0.34):  # collars, milled round the rim
    c = rod((0, 0, z), (0, 0, z + 0.1), 0.2, "Brass", 28, 0)
    for v in c.data.vertices:
        k = round((math.atan2(v.co.y, v.co.x) % math.tau) / math.tau * 28) % 28
        f = (0.205 if k % 2 else 0.188) / 0.2
        v.co.x, v.co.y = v.co.x * f, v.co.y * f
    g += [c, lathe([(z - 0.03, 0.15), (z - 0.03, 0.18), (z + 0.13, 0.18), (z + 0.13, 0.15)], "Pearl", 18)]
g += [
    lathe([(-1.42, 0.12), (-1.38, 0.2), (-1.22, 0.25), (-1.16, 0.25), (-1.1, 0.18)], "Pearl", 8, math.pi / 8),
    lathe([(-1.3, 0.2), (-1.28, 0.262), (-1.22, 0.275), (-1.19, 0.2)], "Brass", 8, math.pi / 8),
    lathe([(-1.47, 0.1), (-1.45, 0.17), (-1.39, 0.17), (-1.37, 0.1)], "Brass", 8, math.pi / 8),
    lathe([(-2.0, 0.004), (-1.6, 0.13), (-1.46, 0.1), (-1.4, 0.04)], "Glow", 6),
]
for i in range(4):  # gold leaves round the shard
    o = feather((0.13, -1.38), (0.24, -1.6), (0.06, -1.9), 0.06, 0.045, "Brass", 6)
    for q in o:
        q.data.transform(Matrix.Rotation(math.pi / 2 * i + math.pi / 4, 4, "Z"))
    g += o
part("Grip", g)

# ---------------------------------------------------------------- the ring: gold on both faces of the blade, hooked like a sun, and it turns
CX, CZ = DRUM.x, DRUM.z
polar = lambda r, a: (CX + r * math.cos(a), CZ + r * math.sin(a))
NEAR, FAR = 0.2, 0.3  # between these depths it runs, clear of the blade it turns over
RAYS = 15
w = []
for s in SIDES:
    d = lambda a, b: sorted((s * a, s * b))
    w.append(ring(CX, CZ, 1.1, 1.36, *d(NEAR, 0.285), "Brass", 50, 0.014))
    w.append(ring(CX, CZ, 1.29, 1.4, *d(NEAR + 0.015, FAR + 0.005), "Brass", 80, 0.006, teeth=1))
    w.append(ring(CX, CZ, 1.085, 1.135, *d(NEAR + 0.01, FAR), "Brass", 50, 0.01))
    w.append(ring(CX, CZ, 1.185, 1.235, *d(0.27, 0.296), "Glow", 50, 0))
    w.append(ring(CX, CZ, 0.95, 1.1, *d(NEAR + 0.02, 0.262), "Pearl", 50, 0.012))
    w.append(ring(CX, CZ, 0.925, 0.965, *d(NEAR + 0.01, 0.275), "Brass", 50, 0.008))
    for i in range(5):
        a = math.tau * (i + 0.5) / 5
        w.append(ring(*polar(1.1, a), 0.105, 0.165, *d(NEAR, 0.335), "Brass", 20, 0.01))
        for j in range(1, 6):  # marks between one stone and the next
            b = a + math.tau / 5 * j / 6
            w.append(slab([polar(0.985, b - 0.014), polar(1.065, b - 0.014), polar(1.065, b + 0.014), polar(0.985, b + 0.014)], *d(0.25, 0.276), "Brass", 0.004))
    for i in range(RAYS):
        a = math.tau * i / RAYS
        long = (0.5, 0.3, 0.38)[i % 3]
        for q in feather(polar(1.36, a), polar(1.4 + long * 0.7, a + 0.05), polar(1.38 + long, a + 0.36), -0.13, 0.045, "Silver", 5):
            q.data.transform(Matrix.Translation((0, s * 0.25, 0)))
            w.append(q)
        w += [rod((polar(1.325, a + 0.08)[0], s * 0.29, polar(1.325, a + 0.08)[1]), (polar(1.325, a + 0.08)[0], s * 0.322, polar(1.325, a + 0.08)[1]), 0.022, "Pearl", 6)]
part("Wheel", w)
seat = polar(1.1, math.tau * 0.5 / 5)
t = []
for s in SIDES:
    t.append(rod((seat[0], s * 0.22, seat[1]), (seat[0], s * 0.375, seat[1]), 0.108, "Glow", 8, 0, 0.055))
part("Tooth", t)

# ---------------------------------------------------------------- the blade's outline, and the one ridge everything stands on
N = 60
RIM = bez([(0.42, 0.74), (0.34, 2.9), (1.5, 4.8), (1.2, 6.5), (TIP.x, TIP.z)], N)


def rim_at(z):
    for (x0, z0), (x1, z1) in zip(RIM, RIM[1:]):
        if z0 <= z <= z1:
            return x0 + (x1 - x0) * (z - z0) / (z1 - z0)
    return 0.0


def leaf(s, rows, fat, hook=0.0, flat=0.62):
    """One side of the blade between heights: pearl, then a bevel ground to nothing. hook: its lower corner runs out to a barb."""
    n = len(rows) - 1
    edge = [(s * (rim_at(z) + hook * (1 - j / n) ** 2.6), z - 0.9 * hook * (1 - j / n) ** 3 - 0.3 * hook) for j, z in enumerate(rows)]
    inner = [(s * INNER, z) for z in rows]
    at = between(inner, edge, flat)
    y1 = [0.72 * f for f in fat]
    got = [band(inner, at, fat, y1, "Pearl", (0, 0.5), (2,)), band(at, edge, y1, [0.0025] * (n + 1), "Keen", (0.6, 1), (0,))]
    for m in SIDES:  # gold where they meet
        bm_ = inlay(at, 0.022, m, sum(y1) / len(y1), "Brass", 0.012) if max(y1) - min(y1) < 0.004 else None
        if bm_:
            got.append(bm_)
    return got, inner, edge


INNER = 0.24
steps = lambda a, b, n: [a + (b - a) * i / n for i in range(n + 1)]
h = []
# the foot of the blade, inside the ring: it does not move
for s in SIDES:
    got, inner, edge = leaf(s, steps(0.78, 3.66, 20), [0.17] * 21)
    h += got
    for m in SIDES:
        c = between(inner, edge, 0.32)
        h.append(inlay(c[13:20], 0.012, m, 0.16, "Brass"))
# the ridge: two gold ribs with a slot between them that the light runs up
for s in SIDES:
    rib = [(s * 0.075, 0.74), (s * 0.25, 0.74), (s * 0.25, 5.95), (s * 0.2, 6.1), (s * 0.075, 6.1)]
    h.append(slab(rib, -0.19, 0.19, "Brass", 0.016))
    h.append(slab([(s * 0.13, 0.8), (s * 0.2, 0.8), (s * 0.2, 5.95), (s * 0.13, 6.0)], -0.215, 0.215, "Pearl", 0.01))
    h.append(slab([(s * 0.082, 2.9), (s * 0.1, 2.9), (s * 0.1, 6.05), (s * 0.082, 6.05)], -0.204, 0.204, "Glow", 0))
    # the light the plates cover, and the gold flames that stand between them
    glow_ = [(s * 0.22, 3.6), *[(s * (rim_at(z) * 0.62), z) for z in steps(3.66, 6.05, 12)], (s * 0.22, 6.15)]
    h.append(slab(glow_, -0.05, 0.05, "Glow", 0))
    for z, k in ((3.68, 1.0), (4.78, 1.15), (5.84, 1.1)):
        x = rim_at(z)
        h += feather((s * 0.24, z - 0.12), (s * (x + 0.05), z - 0.3), (s * (x + 0.42 * k), z + 0.5 * k), s * 0.15, 0.085, "Brass", 12)
for z in (0.82, 1.1, 3.75, 4.6, 5.4):  # bridges across the slot
    h.append(slab([(-0.09, z), (0.09, z), (0.09, z + 0.07), (-0.09, z + 0.07)], -0.17, 0.17, "Brass", 0.008))
part("Spine", h)

# ---------------------------------------------------------------- four plates and the point: each slides out when its tooth is wound, and shows the light
def side(s, z0, z1, seed):
    n = 14
    rows = steps(z0 + 0.03, z1 - 0.03, n)
    o, inner, edge = leaf(s, rows, [0.165] * (n + 1), 0.17)
    f = lambda u, v_: tuple(V(between(inner, edge, u)[int(v_ * n)]))
    for m in SIDES:
        y = 0.15
        # a gold border, a tendril, and a cut of light
        box = [f(0.07, 0.07), f(0.5, 0.1), f(0.53, 0.5), f(0.5, 0.93), f(0.07, 0.93)]
        for p, q in zip(box, box[1:] + box[:1]):
            o.append(inlay([tuple(V(p).lerp(V(q), i / 4)) for i in range(5)], 0.011, m, y, "Brass"))
        c = V(f(0.29, 0.5))
        r = 0.62 * abs(f(0.5, 0.5)[0] - f(0.07, 0.5)[0]) / 2
        o.append(inlay(scroll(c.x, c.y + 0.22, r, -math.pi / 2, s), 0.017, m, y))
        o.append(inlay(scroll(c.x, c.y - 0.22, r * 0.86, math.pi / 2, -s, rounds=-1.2), 0.015, m, y))
        o.append(slab([(c.x, c.y - 0.1), (c.x + 0.055, c.y), (c.x, c.y + 0.1), (c.x - 0.055, c.y)], *sorted((m * 0.14, m * 0.195)), "Glow", 0.006))
        o.append(slab([(c.x, c.y - 0.14), (c.x + 0.085, c.y), (c.x, c.y + 0.14), (c.x - 0.085, c.y)], *sorted((m * 0.13, m * 0.172)), "Brass", 0.006))
    for v_ in (0.25, 0.75):  # the pins it slides on
        z = rows[int(v_ * n)]
        o.append(rod((s * 0.02, 0, z), (s * 0.3, 0, z), 0.05, "Brass", 10))
    return o


for i, (s, z0, z1) in enumerate(((1, 3.68, 4.78), (-1, 3.68, 4.78), (1, 4.78, 5.84), (-1, 4.78, 5.84)), 1):
    part(f"Fang{i}", side(s, z0, z1, i))
n = 22
o = []
rows = [5.88 + (TIP.z - 5.88) * (1 - (1 - i / n) ** 1.3) for i in range(n + 1)]
fat = [0.17 * (1 - i / n) ** 0.55 + 0.003 for i in range(n + 1)]
for s in SIDES:
    edge = [(s * (rim_at(z) + 0.18 * (1 - j / n) ** 5), z - 0.2 * (1 - j / n) ** 5 - 0.06 * (1 - j / n)) for j, z in enumerate(rows)]
    edge[-1] = (TIP.x, TIP.z)
    inner = [(TIP.x, z) for z in rows]
    a, b = between(inner, edge, 0.14), between(inner, edge, 0.62)
    y1 = [0.72 * f + 0.001 for f in fat]
    o += [band(inner, a, [f + 0.02 for f in fat], fat, "Brass", (0, 0.2)), band(a, b, fat, y1, "Pearl", (0, 0.5), (2,)), band(b, edge, y1, [0.0025] * (n + 1), "Keen", (0.6, 1), (0,))]
    y = lambda f0: [q * (1 - 0.28 * (f0 - 0.14) / 0.48) + 0.011 for q in fat]
    o.append(band(between(inner, edge, 0.6), between(inner, edge, 0.645), y(0.6), y(0.64), "Brass"))
    o.append(band(between(inner, edge, 0.25)[:16], between(inner, edge, 0.3)[:16], y(0.25)[:16], y(0.3)[:16], "Brass"))
for m in SIDES:
    o.append(slab([(0, 6.1), (0.1, 6.36), (0, 7.05), (-0.1, 6.36)], *sorted((m * 0.14, m * 0.235)), "Glow", 0.01))
    o.append(slab([(0, 5.98), (0.16, 6.35), (0, 7.25), (-0.16, 6.35)], *sorted((m * 0.13, m * 0.205)), "Brass", 0.01))
o.append(slab([(-0.05, 5.7), (0.05, 5.7), (0.05, 6.1), (-0.05, 6.1)], -0.06, 0.06, "Brass", 0.01))
part("Fang5", o)

# ---------------------------------------------------------------- the hilt: the stone the ring turns about, and the guard's wings
hub = []
for s in SIDES:
    d = lambda a, b: sorted((s * a, s * b))
    hub.append(ring(CX, CZ, 0.27, 0.42, *d(0.14, 0.33), "Brass", 40, 0.014))
    hub.append(ring(CX, CZ, 0.4, 0.5, *d(0.14, 0.27), "Brass", 50, 0.008, teeth=1))
    hub.append(ring(CX, CZ, 0.5, 0.56, *d(0.14, 0.22), "Pearl", 40, 0.01))
    hub.append(rod((CX, s * 0.1, CZ), (CX, s * 0.4, CZ), 0.28, "Glow", 8, 0, 0.15))
    for i in range(8):
        a = math.pi / 8 + i * math.pi / 4
        hub.append(slab([polar(0.38, a - 0.11), polar(0.2, a), polar(0.38, a + 0.11)], *d(0.3, 0.385), "Brass", 0.008))
    for i in range(4):  # four points of a compass
        a = i * math.pi / 2
        k = 0.34 if i % 2 else 0.2
        hub.append(slab([polar(0.5, a - 0.13), polar(0.5 + k, a), polar(0.5, a + 0.13)], *d(0.16, 0.25), "Brass", 0.01))
    # the collar at the foot of the blade
    hub.append(slab([(-0.5, 0.5), (0.5, 0.5), (0.58, 0.7), (0.4, 0.9), (0.12, 0.8), (0, 0.98), (-0.12, 0.8), (-0.4, 0.9), (-0.58, 0.7)], *d(0.1, 0.24), "Brass", 0.02))
    hub.append(slab([(-0.4, 0.55), (0.4, 0.55), (0.46, 0.69), (0.36, 0.79), (0.1, 0.7), (0, 0.84), (-0.1, 0.7), (-0.36, 0.79), (-0.46, 0.69)], *d(0.2, 0.262), "Pearl", 0.012))
    hub += [slab([(0, 0.54), (0.06, 0.65), (0, 0.78), (-0.06, 0.65)], *d(0.24, 0.295), "Glow", 0.006)]
    for m in SIDES:
        hub += nut(m * 0.3, 0.655, s * 0.262, 0.026)
hub.append(slab([(-0.34, 0.36), (0.34, 0.36), (0.44, 0.54), (-0.44, 0.54)], -0.21, 0.21, "Brass", 0.024))
for s in SIDES:
    hub += feather((s * 0.3, 0.52), (s * 1.0, 0.56), (s * 1.62, -0.1), s * 0.17, 0.11, "Silver")
    hub += feather((s * 0.3, 0.6), (s * 0.8, 0.84), (s * 1.28, 0.5), s * 0.11, 0.08, "Brass")
    hub += feather((s * 0.28, 0.44), (s * 0.66, 0.3), (s * 0.92, -0.2), s * 0.1, 0.075, "Brass")
part("Hub", hub)

# ---------------------------------------------------------------- what it hangs from: a plate on the back, and claws that reach through the ring
q = [slab([(-0.5, 2.5), (0.5, 2.5), (0.66, 2.7), (0.66, 3.35), (0.5, 3.55), (-0.5, 3.55), (-0.66, 3.35), (-0.66, 2.7)], -0.5, -0.38, "Dark", 0.03)]
q.append(slab([(-0.4, 2.62), (0.4, 2.62), (0.54, 2.76), (0.54, 3.29), (0.4, 3.43), (-0.4, 3.43), (-0.54, 3.29), (-0.54, 2.76)], -0.54, -0.48, "Brass", 0.02))
for s in SIDES:
    q.append(slab([(s * 0.5, 2.96), (s * 0.7, 2.96), (s * 0.7, 3.1), (s * 0.5, 3.1)], -0.48, 0.1, "Brass", 0.016))
part("Clasp", q)

# ---------------------------------------------------------------- one bead of the light that runs up the slot
k = [slab([(0, 0.13), (0.055, 0.0), (0, -0.13), (-0.055, 0.0)], -0.12, 0.12, "Glow", 0.008)]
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
    shots = {"side": ((0.1, -12, 3.1), (0.1, 0, 3.1), 560, 1300, 11), "hilt": ((1.8, -5.4, 2.6), (0.0, 0, 1.7), 1000, 900, None), "point": ((2.4, -5.6, 4.6), (0.3, 0, 5.6), 800, 900, None), "back": ((-3.2, -4.6, 3.4), (-0.2, 0, 3.2), 800, 1000, None)}
    for name, (eye, at, wide, high, ortho) in shots.items():
        if not ONLY or name == ONLY:
            look(f"{OUT}/{name}.png", eye, at, wide, high, ortho, 12)
    sys.exit()

# ---------------------------------------------------------------- bake
scene.render.bake.margin = 6
apart = {"Fang1": 6, "Fang2": -6, "Fang3": 2, "Fang4": -2, "Fang5": 5, "Link": -4, "Grip": -6, "Clasp": 6, "Tooth": 6}  # off one another while the shade is baked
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
