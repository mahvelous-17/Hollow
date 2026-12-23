# Builds the Myriad kagune mesh kit (armour plate, hooked blade, spearhead,
# dorsal spike) and exports one GLB per piece plus preview renders.
#
#   blender -b -P blender/myriad_kit.py -- blender/out/myriad
#   (or: python -c "import bpy" with the bpy wheel, same script)
#
# Axes (1 unit = 1 stud): every piece points along Blender +Y (the tail's
# forward direction), its dorsal side is +Z and its right side +X. Exported
# with glTF Y-up this lands in Roblox as forward = -Z (LookVector),
# up = +Y, right = +X, so a MeshPart placed with
# CFrame.fromMatrix(pos, right, up) lines up with no extra rotation.
#
# Original design for Hollow: flat, overlapping centipede-like body segments with
# raked rear points, scythe talons with a sharpened edge, a flat lance head and
# raw flesh in the gaps. Each piece is one mesh with one
# material (Roblox budget: one material per mesh, < 20k tris).
import bpy, bmesh, math, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import myriad_surface as surface

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
OUT = next((a for a in ARGS if not a.startswith("--")), "/tmp/myriad")
# --only=MyriadPlate,MyriadBlade builds and bakes just those pieces
ONLY = next((a.split("=", 1)[1].split(",") for a in ARGS if a.startswith("--only=")), None)
os.makedirs(OUT, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def smooth(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


def make_mesh(name, verts, faces, shade_smooth=True, auto_smooth_deg=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.validate()
    # every piece is a closed solid: make all faces point outward, so nothing is
    # culled in Roblox and the sculpt pushes the right way
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.update()
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    for p in me.polygons:
        p.use_smooth = shade_smooth
    if auto_smooth_deg is not None:
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        me.set_sharp_from_angle(angle=math.radians(auto_smooth_deg))
        ob.select_set(False)
    return ob


def set_attr(ob, vals, name="hi", clamp=True):
    """Per-vertex float (0..1) read by the bake material: 1 = edge / ridge light."""
    me = ob.data
    vals = list(vals) + [0.0] * (len(me.vertices) - len(vals))
    a = me.attributes.new(name, "FLOAT", "POINT")
    for i, v in enumerate(vals[:len(me.vertices)]):
        a.data[i].value = max(0.0, min(1.0, v)) if clamp else v


def loft(rings, closed_start=True, closed_end=True):
    """Rings: list of lists of (x, y, z), all the same length (closed loops).
    Returns verts, faces with caps fanned to the ring centroids."""
    n = len(rings[0])
    verts, faces = [], []
    for ring in rings:
        verts.extend(ring)
    for r in range(len(rings) - 1):
        a0, b0 = r * n, (r + 1) * n
        for i in range(n):
            j = (i + 1) % n
            faces.append((a0 + i, a0 + j, b0 + j, b0 + i))
    if closed_start:
        c = [sum(p[k] for p in rings[0]) / n for k in range(3)]
        verts.append(tuple(c))
        ci = len(verts) - 1
        for i in range(n):
            faces.append((ci, (i + 1) % n, i))
    if closed_end:
        c = [sum(p[k] for p in rings[-1]) / n for k in range(3)]
        verts.append(tuple(c))
        ci = len(verts) - 1
        base = (len(rings) - 1) * n
        for i in range(n):
            faces.append((ci, base + i, base + (i + 1) % n))
    return verts, faces


# ------------------------------------------------------------------ plate
# The body's cross-section, right half, width 1: a centipede segment. A broad,
# gently arched back plate (tergite) runs out through an angled shoulder to a
# sharp side edge; under it the softer flank is set back, then a flat belly.
EDGE, SHOULDER, CROWN = (0.50, 0.03), (0.40, 0.165), 0.235
BELLY = [(0.50, 0.03), (0.40, -0.045), (0.385, -0.15), (0.30, -0.205), (0.0, -0.215)]


def body_section(k=1):
    """Closed loop of (x, z, nx, nz, angle, lat, under), counter-clockwise from
    the right side edge. Angle runs 0..pi over the back and pi..2 pi under the
    belly in proportion to arc length; lat = 0 on the midline, 1 at the side
    edge; under = 0 on the back plate, 1 on the set-back flank, 2 on the belly.
    k multiplies the number of points."""
    top = [(EDGE[0] + (SHOULDER[0] - EDGE[0]) * i / (4 * k), EDGE[1] + (SHOULDER[1] - EDGE[1]) * i / (4 * k))
           for i in range(4 * k)]
    n = 13 * k
    for i in range(n + 1):
        x = SHOULDER[0] * (1 - (i / n)) ** 1.25  # closer together near the spine
        top.append((x, SHOULDER[1] + (CROWN - SHOULDER[1]) * (1 - (x / SHOULDER[0]) ** 2)))
    top += [(-x, z) for x, z in top[-2::-1]]
    low, und = [], []
    for (a, b), m, u in zip(zip(BELLY, BELLY[1:]), (3, 3, 2, 5), ((0.0, 1.0), (1.0, 1.0), (1.0, 2.0), (2.0, 2.0))):
        for i in range(m * k):
            f = i / (m * k)
            low.append((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f))
            und.append(u[0] + (u[1] - u[0]) * f)
    low.append(BELLY[-1]); und.append(2.0)
    # the belly runs from the left edge round to the right edge
    lowl = [(-x, z) for x, z in low] + low[-2:0:-1]
    undl = und + und[-2:0:-1]
    pts = top + lowl[1:]
    under = [0.0] * len(top) + undl[1:]

    def arc(q):
        d = [0.0]
        for a, b in zip(q, q[1:]):
            d.append(d[-1] + math.dist(a, b))
        return [v / d[-1] * math.pi for v in d]
    at = arc(top)
    ab = arc([top[-1]] + lowl[1:] + [top[0]])
    ang = at + [math.pi + v for v in ab[1:-1]]
    out, N = [], len(pts)
    for i, (x, z) in enumerate(pts):
        a, b = pts[i - 1], pts[(i + 1) % N]
        d1 = (x - a[0], z - a[1]); d2 = (b[0] - x, b[1] - z)
        l1, l2 = math.hypot(*d1), math.hypot(*d2)
        nx, nz = d1[1] / l1 + d2[1] / l2, -d1[0] / l1 - d2[0] / l2
        l = math.hypot(nx, nz)
        out.append((x, z, nx / l, nz / l, ang[i], abs(x) / EDGE[0], under[i]))
    return out


def build_plate(K=1, NT=30):
    """One body segment, unit size: length 1 along Y (-0.5 rear .. +0.5 front),
    twice as wide as tall like a centipede's. The rear of the back plate lies
    over the front of the segment before it: its lip lifts, and rakes back into
    a point at each rear corner and one tall point over the spine. The side
    edges are sharp; the talons root on them at mid length. K and NT set the
    density (the bake source is the same shape, much denser)."""
    sec = body_section(K)
    ts = sorted(set([round(k / NT, 5) for k in range(NT + 1)] + [0.07, 0.14, 0.155, 0.19, 0.225, 0.8, 0.975]))
    L = len(ts) - 1
    rings_out, rings_in = [], []
    hi, pa, pt, lat_, und_ = [], [], [], [], []

    def tri(x, w):
        return max(0.0, 1 - abs(x) / w)

    for t in ts:  # 0 = rear, 1 = front
        ring_o, ring_i = [], []
        rim = tri(t - 0.07, 0.07)
        groove = tri(t - 0.19, 0.035)
        neck = smooth((t - 0.8) / 0.2)
        for x, z, nx, nz, th, lat, under in sec:
            back = max(0.0, 1 - under)                      # 1 on the back plate
            ax = abs(x)
            point = max(0.0, 1 - ax / 0.10) ** 1.7 * max(0.0, 1 - t / 0.24) ** 1.4 * (back if z > 0 else 0)
            ridge = tri(ax, 0.055) * (1 if z > 0 else 0)
            corner = max(0.0, (lat - 0.62) / 0.38) ** 1.6 * back
            socket = tri(t - 0.45, 0.2) * max(0.0, (lat - 0.8) / 0.2) * back
            o = (0.050 * back + 0.012) * rim - 0.022 * groove * (0.3 + 0.7 * back)
            o -= 0.03 * neck
            o += 0.035 * ridge * (1 - neck)
            o += 0.03 * socket
            o += 0.05 * corner * rim
            o += 0.32 * point
            y = -0.5 + t - 0.38 * point * (1 - t) ** 4 - 0.24 * corner * max(0.0, 1 - t / 0.3) ** 1.5
            y += 0.06 * min(1.0, under) * (1 - t) ** 3      # the flank and belly stop short
            ring_o.append((x + nx * o, y, z + nz * o))
            w = o - 0.055 * (1 - 0.85 * min(1.0, point * 1.6 + 0.8 * corner * (1 - t) ** 3))
            ring_i.append((x + nx * w, y + 0.012 * (1 - t), z + nz * w))
            pa.append(th); pt.append(t); lat_.append(lat); und_.append(under / 2)
            side = max(0.0, 1 - (1 - lat) / 0.018) * (1 - neck) * (1 if under < 0.2 else 0)
            shoulder = tri(ax - SHOULDER[0], 0.02) * back
            hi.append(max(0.85 * rim ** 3 * back, 0.9 * side, 0.45 * shoulder * (1 - neck) * (1 - rim),
                          0.75 * ridge ** 3 * (1 - neck) * (1 - min(1.0, point * 4)), point ** 5))
        rings_out.append(ring_o)
        rings_in.append(ring_i)

    verts, faces = [], []
    n = len(sec)
    for ring in rings_out:
        verts.extend(ring)
    off_in = len(verts)
    for ring in rings_in:
        verts.extend(ring)
    for r in range(L):
        for i in range(n):
            j = (i + 1) % n
            a, b = r * n, (r + 1) * n
            faces.append((a + i, a + j, b + j, b + i))
            a2, b2 = off_in + r * n, off_in + (r + 1) * n
            faces.append((a2 + i, b2 + i, b2 + j, a2 + j))
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, off_in + i, off_in + j, j))
        a, b = L * n, off_in + L * n
        faces.append((a + i, a + j, b + j, b + i))
    ob = make_mesh("MyriadPlate", verts, faces, auto_smooth_deg=32)
    set_attr(ob, hi + [0.0] * len(hi))
    set_attr(ob, pa * 2, "pa", clamp=False)
    set_attr(ob, pt * 2, "pt")
    set_attr(ob, lat_ * 2, "lat")
    set_attr(ob, und_ * 2, "under")
    set_attr(ob, [0.0] * len(hi) + [1.0] * len(hi), "inner")
    return ob


# ------------------------------------------------------------------ blade
def build_sickle(name, length, width, thick, hook, sweep, spine=0.35, root_r=None, round_xs=False):
    """A flat curved blade in the XY plane (Z is its thin axis). It starts at the
    origin pointing +X and curls back toward -Y. width = in-plane chord width,
    thick = spine thickness. Cross-section is a lens with the spine biased toward
    the outer (convex) edge, so the inner edge is a sharp cutting edge."""
    S = 60   # along
    C = 20   # around the cross-section
    # centreline: angle grows faster near the tip (a hook)
    pts, tans = [], []
    x = y = 0.0
    ang = 0.0
    step = length / S
    for s in range(S + 1):
        u = s / S
        pts.append((x, y))
        tans.append((math.cos(ang), math.sin(ang)))
        dang = (sweep + hook * u ** 2.2) * step / length * 1.0
        ang -= dang  # turn clockwise: from +X toward -Y
        x += math.cos(ang) * step
        y += math.sin(ang) * step
    rings = []
    for s, ((px, py), (tx, ty)) in enumerate(zip(pts, tans)):
        u = s / S
        nx, ny = -ty, tx  # in-plane normal (toward the concave/inner side is -n)
        w = width * ((1 - u) ** 0.85) * (0.75 + 0.25 * smooth(u / 0.15))
        w = max(w, 0.004)
        th = thick * (1 - u) ** 0.7 + 0.004
        if root_r is not None and u < 0.12:
            k = smooth(1 - u / 0.12)
            w = w + (root_r * 2 - w) * k * 0.8
            th = th + (root_r * 2 - th) * k * 0.8
        ring = []
        for c in range(C):
            a = 2 * math.pi * c / C
            ca, sa = math.cos(a), math.sin(a)
            if round_xs:
                ox = ca * w * 0.5
                oz = sa * th * 0.5
            else:
                # lens: spine (thickest) toward +n (outer edge), sharp inner edge
                ox = ca * w * 0.5
                bias = spine * w * 0.5
                ox = ox + bias * (1 - ca * ca) * 0.0
                lens = (1 - abs(ca)) ** 0.9 if ca < 0 else (1 - ca ** 2) ** 0.5
                oz = sa * th * 0.5 * lens
            ring.append((px + nx * ox, py + ny * ox, oz))
        rings.append(ring)
    verts, faces = loft(rings, closed_start=True, closed_end=True)
    return make_mesh(name, verts, faces, auto_smooth_deg=60)


def build_thorn(name, length, base_w, thick, bend, knee=0.3, knee_w=0.07,
                tilt=0.2, flick=0.12, S=72, C=22, knee_frac=0.5, taper=1.35,
                sink=0.0, bias=0.18):
    """A thorn / scythe claw in the XY plane (Z is its thin axis). It grows out
    of the origin along +X from a broad, thick base, bends sharply at `knee`
    (fraction of the length) by `bend` radians toward -Y, then runs out into a
    long, needle-sharp point with a slight outward flick. Lens cross-section:
    a rounded outer spine and a crisp inner cutting edge."""
    pts, tans = [], []
    x, y = -sink, 0.0  # start a little inside the plate so the base is fused
    step = length / S
    for s in range(S + 1):
        u = s / S
        # angle: slight forward tilt, a sharp knee, a small outward flick at the tip
        ang = tilt - bend * smooth((u - knee + knee_w) / (2 * knee_w)) + flick * smooth((u - 0.7) / 0.3)
        pts.append((x, y))
        tans.append((math.cos(ang), math.sin(ang)))
        x += math.cos(ang) * step
        y += math.sin(ang) * step
    rings = []
    for s, ((px, py), (tx, ty)) in enumerate(zip(pts, tans)):
        u = s / S
        nx, ny = -ty, tx  # +n is the outer (convex) side
        # broad root that narrows to the knee, then a long concave taper
        if u < knee:
            k = u / knee
            w = base_w * (1 - (1 - knee_frac) * k ** 0.8)
            th = thick * (1 - 0.35 * k)
        else:
            v = (u - knee) / (1 - knee)
            w = base_w * knee_frac * (1 - v) ** taper
            th = thick * 0.65 * (1 - v) ** 1.1
        w = max(w, 0.003)
        th = max(th, 0.003)
        # shift the width toward the outer side so the inner edge stays crisp
        shift = bias * w
        ring = []
        for c in range(C):
            a = 2 * math.pi * c / C
            ca, sa = math.cos(a), math.sin(a)
            ox = ca * w * 0.5 + shift
            lens = (1 - ca * ca) ** 0.5 if ca > 0 else (1 - abs(ca)) ** 1.15
            oz = sa * th * 0.5 * lens
            ring.append((px + nx * ox, py + ny * ox, oz))
        rings.append(ring)
    verts, faces = loft(rings, closed_start=True, closed_end=True)
    return make_mesh(name, verts, faces, auto_smooth_deg=50)


def _bez(p0, p1, p2, p3, t):
    s = 1 - t
    return tuple(s * s * s * a + 3 * s * s * t * b + 3 * s * t * t * c + t * t * t * d
                 for a, b, c, d in zip(p0, p1, p2, p3))


def build_scythe(name, outer, inner, thick, S=64, C=14, spine=0.62, edge=0.06):
    """A flat scythe blade in the XY plane (Z is its thin axis), drawn from its
    outline: `outer` and `inner` are cubic Bezier control points (x out from
    the plate, y forward) from the root to the shared tip. The outer edge is a
    full convex arc, the inner edge a tight concave hook. The cross-section is
    a lens whose spine sits toward the outer edge (`spine` 0..1 across), so the
    inner edge stays a thin, crisp cutting edge. Rows are lofted root to tip,
    root closed so it can sink into the plate."""
    rings = []
    for s_ in range(S + 1):
        u = s_ / S
        ue = u ** 0.85  # a little more density toward the tip
        po = _bez(*outer, ue)
        pi = _bez(*inner, ue)
        th = thick * (1 - ue) ** 0.8 + 0.003
        ring = []
        # walk the section: inner edge -> top -> outer edge -> bottom
        top, bot = [], []
        for c in range(C + 1):
            v = c / C  # 0 inner edge, 1 outer edge
            x = pi[0] + (po[0] - pi[0]) * v
            y = pi[1] + (po[1] - pi[1]) * v
            # lens: zero at both edges, peak at `spine`, sharper on the inner side
            if v <= spine:
                h = (v / spine) ** 0.75
            else:
                h = ((1 - v) / (1 - spine)) ** 0.45
            h = max(h, 0.0) * (1 - edge) + edge * (1 if 0 < c < C else 0)
            z = 0.5 * th * h
            top.append((x, y, z))
            bot.append((x, y, -z))
        ring = top + bot[-2:0:-1]
        rings.append(ring)
    verts, faces = loft(rings, closed_start=True, closed_end=True)
    return make_mesh(name, verts, faces, auto_smooth_deg=40)


def _chaikin(pts, it=2, keep=()):
    """Corner-cutting smoothing; indices in `keep` stay sharp corners."""
    pts = [tuple(p) for p in pts]
    sharp = set(keep)
    for _ in range(it):
        out, sh = [pts[0]], set()
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            q = (0.75 * a[0] + 0.25 * b[0], 0.75 * a[1] + 0.25 * b[1])
            r = (0.25 * a[0] + 0.75 * b[0], 0.25 * a[1] + 0.75 * b[1])
            if i in sharp and i > 0:
                sh.add(len(out)); out.append(a)
            if i > 0:
                out.append(q)
            out.append(r) if i + 1 < len(pts) - 1 else None
        out.append(pts[-1])
        pts, sharp = out, sh
    return pts


def _resample(pts, n):
    d = [0.0]
    for i in range(1, len(pts)):
        d.append(d[-1] + math.dist(pts[i - 1], pts[i]))
    out, j = [], 0
    for k in range(n):
        t = d[-1] * k / (n - 1)
        while j < len(d) - 2 and d[j + 1] < t:
            j += 1
        f = (t - d[j]) / max(d[j + 1] - d[j], 1e-9)
        a, b = pts[j], pts[j + 1]
        out.append((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f))
    return out


NEEDLE = 1.25  # thickness falloff to the tip: >1 gives a needle point

def build_crescent(name, outer, inner, thick, heel=2, S=80, C=14, spine=0.55, bevel=0.22, smooth_it=3):
    """A scythe in the XY plane (Z thin): `outer` and `inner` are edge polylines
    from the root to the shared tip. Point `heel` of the outer edge stays a
    sharp corner (the pointed heel where the neck turns into the crescent).
    The section is a lens with a bevel band along both edges, so each edge
    catches a highlight line."""
    po = _resample(_chaikin(outer, smooth_it, keep=(heel,) if heel is not None else ()), S + 1)
    pi = _resample(_chaikin(inner, smooth_it), S + 1)
    # keep a row of vertices exactly on both bevel creases and on the spine, so
    # the creases stay straight and hard at any density
    vs = sorted(set([round(c / C, 5) for c in range(C + 1)] + [round(v, 5) for v in (bevel * spine, spine, 1 - bevel * (1 - spine))]))
    vs = [v for v in vs if v in (0, 1) or all(v == k or abs(v - k) > 0.35 / C for k in (round(bevel * spine, 5), spine, round(1 - bevel * (1 - spine), 5)))]
    C = len(vs) - 1
    rings, hi, pu, pv = [], [], [], []
    for s_ in range(S + 1):
        u = s_ / S
        th = thick * (1 - u) ** NEEDLE + 0.002
        top, bot, ht, hb = [], [], [], []
        for c in range(C + 1):
            v = vs[c]
            x = pi[s_][0] + (po[s_][0] - pi[s_][0]) * v
            y = pi[s_][1] + (po[s_][1] - pi[s_][1]) * v
            d = v / spine if v <= spine else (1 - v) / (1 - spine)
            # bevel: a steep facet near each edge, then a flatter face to the spine
            h = (d / bevel) * 0.55 if d < bevel else 0.55 + 0.45 * (d - bevel) / (1 - bevel)
            z = 0.5 * th * h
            top.append((x, y, z)); bot.append((x, y, -z))
            # thin pale edge light on the outer (convex) edge and the tip
            e = (1 - smooth(d / (bevel * 0.45))) * (1.0 if v > spine else 0.6)
            e = max(e, smooth((u - 0.88) / 0.12) * 0.6) * smooth(u / 0.12)
            ht.append(e); hb.append(e)
        rings.append(top + bot[-2:0:-1])
        hi.extend(ht + hb[-2:0:-1])
        pv.extend(vs + vs[-2:0:-1])
        pu.extend([u] * (2 * C))
    verts, faces = loft(rings, closed_start=True, closed_end=True)
    ob = make_mesh(name, verts, faces, auto_smooth_deg=35)
    set_attr(ob, hi)
    set_attr(ob, pu + [0.0, 1.0], "pu")
    set_attr(ob, pv + [0.5, 0.5], "pv")
    return ob


# ------------------------------------------------------------------ spear
def build_spear(S=64, C=40):
    """Fang spearhead along +Y from y=0 (collar) to the needle tip, unit width
    (diameter 1), length 2. A flared collar of pointed lips like the plates,
    a fat body that runs into a long concave taper with a slight ventral hook,
    and a faceted section with a raised dorsal ridge and side edges for long
    highlight lines."""
    Lh = 2.0
    rings, hi, pa, pu = [], [], [], []
    for s_ in range(S + 1):
        u = s_ / S
        y = u * Lh
        r = 0.44 + 0.08 * smooth(u / 0.14)
        lip = smooth(1 - u / 0.07)
        if u > 0.16:
            v = (u - 0.16) / 0.84
            r *= (1 - v) ** 1.6 * (1 + 0.3 * math.sin(math.pi * v * 0.7))
        r = max(r, 0.004)
        bend = -0.24 * u ** 2.2  # tip hooks a little ventrally
        ring = []
        for c in range(C):
            a = 2 * math.pi * c / C
            ca, sa = math.cos(a), math.sin(a)
            dr = math.atan2(math.sin(a - math.pi / 2), math.cos(a - math.pi / 2))
            ridge = math.exp(-(dr / 0.12) ** 2)
            pts = max(0.0, 1 - abs(dr) / 0.55) ** 1.3  # one point over the spine
            rr = r * (1 + 0.08 * lip + 0.08 * pts * lip) + 0.15 * ridge * r / 0.5 * (1 - u) ** 0.5
            px = math.copysign(abs(ca) ** 0.55, ca) * rr
            pz = math.copysign(abs(sa) ** 1.6, sa) * rr * 0.46
            ring.append((px, y - 0.3 * pts * lip, pz + bend))
            pa.append(a)
            pu.append(u)
            side = math.exp(-(math.atan2(sa, abs(ca)) / 0.08) ** 2)
            hi.append(max(ridge ** 1.5, 0.7 * side) * smooth((u - 0.06) / 0.25))
        rings.append(ring)
    verts, faces = loft(rings)
    ob = make_mesh("MyriadSpear", verts, faces, auto_smooth_deg=40)
    set_attr(ob, hi)
    set_attr(ob, pa + [0.0, 0.0], "pa", clamp=False)
    set_attr(ob, pu + [0.0, 1.0], "pu")
    return ob


# ------------------------------------------------------------------ flesh
def build_flesh(A=36, NL=8):
    """The raw flesh between the plates: a closed, slightly swollen sleeve in
    the body's flat section, width 1, length 1 along Y.
    The ends round off so neighbouring links overlap into one body on a bend.
    The sculpt repeats along Y, so a chain of links reads as one muscle."""
    rings, pa, pt = [], [], []
    for k in range(NL + 1):
        t = k / NL
        r = 0.5 * (1 - 0.07 * abs(2 * t - 1) ** 4)
        ring = []
        for ai in range(A):
            th = 2 * math.pi * ai / A
            ca, sa = math.cos(th), math.sin(th)
            # rounded slab, twice as wide as tall
            ring.append((math.copysign(abs(ca) ** 0.72, ca) * r, t - 0.5, math.copysign(abs(sa) ** 0.95, sa) * r * 0.42))
            pa.append(th)
            pt.append(t)
        rings.append(ring)
    verts, faces = loft(rings)
    ob = make_mesh("MyriadFlesh", verts, faces, auto_smooth_deg=50)
    set_attr(ob, pa + [0.0, 0.0], "pa", clamp=False)
    set_attr(ob, pt + [0.0, 1.0], "pt")
    set_attr(ob, [0.0] * len(pa) + [1.0, 1.0], "cap")
    return ob


# ------------------------------------------------------------------ build all
def edge_poly(env, default):
    return [tuple(float(a) for a in p.split(":")) for p in os.environ.get(env, default).split()]


CO = edge_poly("CO", "-0.15:0.34 0.34:0.33 0.66:0.08 0.8:-0.45 0.88:-1.05 0.9:-1.75")
CI = edge_poly("CI", "-0.15:-0.34 0.16:-0.34 0.36:-0.46 0.54:-0.8 0.72:-1.27 0.9:-1.75")
BLADE_THICK = float(os.environ.get("BT", "0.4"))
SO = [(-0.1, 0.2), (0.26, 0.2), (0.48, 0.02), (0.56, -0.35), (0.6, -0.75), (0.62, -1.1)]
SI = [(-0.1, -0.2), (0.16, -0.2), (0.3, -0.32), (0.42, -0.6), (0.52, -0.86), (0.62, -1.1)]


def blade_mesh(S=100, C=12, it=3):
    return build_crescent("MyriadBlade", CO, CI, BLADE_THICK, heel=2, S=S, C=C, spine=0.6, bevel=0.12, smooth_it=it)


def spike_mesh(S=70, C=12, it=3):
    return build_crescent("MyriadSpike", SO, SI, 0.26, heel=2, S=S, C=C, spine=0.6, bevel=0.12, smooth_it=it)


# game mesh builder, bake source builder (same shape, dense), texture size
PIECES = {
    "MyriadPlate": (build_plate, lambda: build_plate(K=6, NT=300), 1024),
    "MyriadBlade": (blade_mesh, lambda: blade_mesh(S=480, C=150, it=6), 1024),
    "MyriadSpike": (spike_mesh, lambda: spike_mesh(S=280, C=90, it=6), 512),
    "MyriadSpear": (build_spear, lambda: build_spear(S=380, C=360), 1024),
    "MyriadFlesh": (build_flesh, lambda: build_flesh(A=300, NL=100), 512),
}
BAKE = "--nobake" not in ARGS

for name, (low_fn, high_fn, size) in PIECES.items():
    if ONLY and name not in ONLY:
        continue
    low = low_fn()
    tris = sum(len(p.vertices) - 2 for p in low.data.polygons)
    co = [v.co for v in low.data.vertices]
    mn = [round(min(v[i] for v in co), 3) for i in range(3)]
    mx = [round(max(v[i] for v in co), 3) for i in range(3)]
    print("PIECE", name, "tris", tris, "min", mn, "max", mx)
    surface.unwrap(low)
    if BAKE:
        high = high_fn()
        high.name = name + "_sculpt"
        surface.sculpt_and_bake(low, high, size, OUT)
        bpy.data.objects.remove(high, do_unlink=True)
    for o in scene.objects:
        o.select_set(False)
    # the game mesh carries only positions, normals and the UV map
    for a in [a.name for a in low.data.attributes if a.name in ("hi", "pa", "pt", "pu", "pv", "inner", "cap", "lat", "under")]:
        low.data.attributes.remove(low.data.attributes[a])
    mat = bpy.data.materials.new(name + "Mat")
    low.data.materials.clear()
    low.data.materials.append(mat)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True)
    print("EXPORTED", path, flush=True)
    low.hide_render = True
