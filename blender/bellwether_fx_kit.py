# The shapes Bellwether's fire is hung on. Each is a few thin shells that wear one frame of the
# simulated flame strip (tools/ui_art/bellwether_flames.py): U runs along the burning edge and tiles,
# V from the edge (0, white hot) to the tips (1, clear).
#
#   python blender/bellwether_fx_kit.py <out dir>
#
#   Arc     what a swinging fist leaves: 150 degrees of a circle of radius 1 in the XZ plane, its head
#           75 to the right of -Z. It burns inward from the rim, fullest just behind the head.
#   Ring    fire blown outward off a circle of radius 1, square to Y
#   Pillar  a column of fire, radius 1 at the foot and 1 tall
#   Char    a flat 2 x 2 patch of road
# FxKit.json holds each mesh's centre and size in Roblox axes, as its MeshPart has them.
import json, math, os, sys
import bpy

OUT = sys.argv[-1]; os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
info = {}


def mesh(name, sheets):
    """sheets: (nu, nv, fn(a, b) -> ((x, y, z), (u, v))), a and b in 0..1, Roblox axes."""
    V, F, UV = [], [], []
    for nu, nv, fn in sheets:
        o = len(V)
        for j in range(nv + 1):
            for i in range(nu + 1): p, t = fn(i / nu, j / nv); V.append(p); UV.append(t)
        for j in range(nv):
            for i in range(nu): a = o + j * (nu + 1) + i; F.append((a, a + 1, a + nu + 2, a + nu + 1))
    me = bpy.data.meshes.new(name); me.from_pydata([(x, -z, y) for x, y, z in V], [], F); me.update()
    lay = me.uv_layers.new(name="UVMap")
    for l in me.loops: lay.data[l.index].uv = UV[l.vertex_index]
    for p in me.polygons: p.use_smooth = True
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
    lo, hi = [min(v[k] for v in V) for k in range(3)], [max(v[k] for v in V) for k in range(3)]
    info[name] = {"center": [round((a + b) / 2, 4) for a, b in zip(lo, hi)], "size": [round(b - a, 4) for a, b in zip(lo, hi)], "tris": len(F) * 2}


def arc(tilt, deep, slip, off):
    def fn(a, b):
        th = math.radians(75 - 150 * a)                                          # from the head back
        full = min(1, .35 + a / .22) * (1 - a) ** .6                             # quick to its full depth, slow to run out
        thin = .85 * max(0, 1 - a / .16) ** 1.4 + .55 * max(0, (a - .62) / .38)  # both ends are only tips of flame, not an edge
        back = math.radians(20) * b * full                                       # the tongues are left behind
        r = 1 - deep * full * b * math.cos(tilt); y = deep * full * b * math.sin(tilt) + .05 * full * math.sin(b * 3.1) * (1 if tilt >= 0 else -1)
        th -= back
        return (r * math.sin(th), y, -r * math.cos(th)), (a * 2.0 + slip * b + off, min(.985, b * .97 + .015 + thin))
    return 56, 8, fn


def ring(out, up, off, rep, twist=.25):
    def fn(a, b):
        th = 2 * math.pi * a + twist * b; r = 1 + out * b ** 1.15
        return (r * math.cos(th), up * math.sin(b * math.pi / 2), r * math.sin(th)), (a * rep + off, b * .97 + .015)
    return 64, 6, fn


def pillar(r0, waist, r1, off, rep, twist):
    def fn(a, b):
        th = 2 * math.pi * a + twist * b; r = r0 + (waist - r0) * math.sin(min(b / .4, 1) * math.pi / 2) + (r1 - waist) * max(0, (b - .4) / .6) ** 1.5
        return (r * math.cos(th), b, r * math.sin(th)), (a * rep + off, b * .97 + .015)
    return 40, 10, fn


mesh("Arc", [arc(0, .52, .10, 0), arc(.62, .46, .14, .37), arc(-.62, .46, .14, .71)])
mesh("Ring", [ring(.62, .10, 0, 4), ring(.40, .34, .4, 4, .35), ring(.10, .46, .7, 3, .5)])
mesh("Pillar", [pillar(1, .74, 1.05, 0, 2, .9), pillar(.62, .46, .70, .5, 1, -1.1)])
mesh("Char", [(1, 1, lambda a, b: ((a * 2 - 1, 0, 1 - b * 2), (a, b)))])
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "BellFx.glb"), export_format="GLB", export_materials="NONE")
json.dump(info, open(os.path.join(OUT, "FxKit.json"), "w"), indent=1); print(json.dumps(info))
