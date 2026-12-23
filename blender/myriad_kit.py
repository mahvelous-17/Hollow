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
# Original design for Hollow: heavy violet-black armour sleeves with a crown of
# swept points on the rear rim, flat sickle blades with a sharpened edge, a
# leaf-shaped spearhead with back-hooked barbs. Each piece is one mesh with one
# material (Roblox budget: one material per mesh, < 20k tris).
import bpy, bmesh, math, os, sys

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "/tmp/myriad"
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
    me.update()
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    for p in me.polygons:
        p.use_smooth = shade_smooth
    if auto_smooth_deg is not None:
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        try:
            bpy.ops.object.shade_auto_smooth(angle=math.radians(auto_smooth_deg))
        except Exception:
            pass
        ob.select_set(False)
    return ob


def set_attr(ob, vals, name="hi"):
    """Per-vertex float (0..1) read by the bake material: 1 = edge / ridge light."""
    me = ob.data
    vals = list(vals) + [0.0] * (len(me.vertices) - len(vals))
    a = me.attributes.new(name, "FLOAT", "POINT")
    for i, v in enumerate(vals[:len(me.vertices)]):
        a.data[i].value = max(0.0, min(1.0, v))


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
def build_plate():
    """Faceted armour segment, unit size: length 1 along Y (-0.5 rear .. +0.5
    front). The section is a hexagon with a corner on the spine and the belly
    and flat faces on both flanks (where the talons root), squashed so it is
    wider than tall: flat angled faces that meet at hard edges, never a pipe.
    A sharp-crested rear rim locks over the front of the segment before it;
    its lip flares out and rakes back at each corner, so the rim reads as a
    ring of points rather than a rolled band. A V groove behind the rim, a
    crisp ridge down the spine corner, faceted diamond bosses on the flanks
    and one tall point raking back over the gap."""
    A = 60  # around: a multiple of 6 so every hexagon corner is a vertex
    flat = 0.82
    SEC = math.pi / 3
    R = 0.44 / math.cos(SEC / 2)  # flank apothem stays 0.44 (talon roots)
    BOSS = 0.21  # boss angle above the flank (matches the talon roots)
    # rings along the length, with extra rings on every crease so the creases
    # are hard edges instead of being smeared between samples
    ts = sorted(set([round(k / 30, 5) for k in range(31)] +
                    [0.07, 0.14, 0.155, 0.19, 0.225, 0.29, 0.45, 0.61, 0.8, 0.975]))
    L = len(ts) - 1
    rings_out, rings_in, hi = [], [], []

    def ang(th, c):
        return math.atan2(math.sin(th - c), math.cos(th - c))

    def tri(x, w):
        return max(0.0, 1 - abs(x) / w)

    for t in ts:  # 0 = rear, 1 = front
        ring_o, ring_i = [], []
        for ai in range(A):
            th = 2 * math.pi * ai / A
            spine = ang(th, math.pi / 2)
            rel = ((th - math.pi / 2) % SEC) - SEC / 2           # -30..30 deg inside a face
            corner = (abs(rel) / (SEC / 2)) ** 6                  # 1 on a hexagon corner
            hexr = R * math.cos(SEC / 2) / math.cos(rel)
            point = max(0.0, 1 - abs(spine) / 0.3) ** 2.2 * smooth(1 - t / 0.24)
            ridge = tri(spine, 0.21)
            boss = 0.0
            for c in (BOSS, math.pi - BOSS):
                boss = max(boss, tri(ang(th, c), 0.315) * tri(t - 0.45, 0.16))
            rim = tri(t - 0.07, 0.07)                            # sharp-crested rear rim
            groove = tri(t - 0.19, 0.035)                        # V groove behind it
            neck = smooth((t - 0.8) / 0.2)                       # front steps in under the next rim
            r = hexr
            r += (0.09 + 0.07 * corner) * rim - 0.035 * groove   # the rim flares at the corners
            r -= 0.035 * neck
            r += 0.05 * ridge * (1 - neck)
            r += 0.07 * boss
            r += 0.34 * point
            r -= 0.04 * smooth((t - 0.975) / 0.025)
            # the point and the corner lips rake back over the gap
            y = -0.5 + t - 0.38 * point * (1 - t) ** 4 - 0.07 * corner * rim * (1 - t) ** 2
            ring_o.append((math.cos(th) * r, y, math.sin(th) * r * flat))
            ri = r - 0.075
            ring_i.append((math.cos(th) * ri, y + 0.015 * (1 - t), math.sin(th) * ri * flat))
            # pale edge light on every hard edge: rim crest, hexagon corners,
            # the spine ridge, the boss crowns and the point
            edge = (abs(rel) / (SEC / 2)) ** 24                   # only the corner itself
            hi.append(max(0.85 * rim ** 3, 0.5 * edge * (1 - neck) * (1 - rim),
                          0.75 * ridge ** 3 * (1 - neck), 0.3 * boss ** 6, point ** 2))
        rings_out.append(ring_o)
        rings_in.append(ring_i)

    verts, faces = [], []
    n = A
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
    return ob


def build_core_hex():
    """Sleeve over the flesh core, the same squashed hexagon as the plates so
    the red in a gap follows the armour's shape instead of reading as a tube.
    Width 1 across the flats, length 1 along Y, open ends. In game it is a
    half-see-through dark red shell around a thin bright core, so each gap is
    bright down its middle and falls off to dark red at the edges."""
    A = 6
    SEC = math.pi / 3
    R = 0.5 / math.cos(SEC / 2)
    flat = 0.82
    ring = [(math.cos(math.pi / 2 + k * SEC) * R, math.sin(math.pi / 2 + k * SEC) * R * flat) for k in range(A)]
    rings = [[(x, y, z) for x, z in ring] for y in (-0.5, 0.5)]
    verts, faces = loft(rings, closed_start=False, closed_end=False)
    ob = make_mesh("MyriadCoreHex", verts, faces, auto_smooth_deg=20)
    # outward winding
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    return ob


def build_seam():
    """Dark crack network that sits on the glowing joint band (a cylinder of
    diameter 1, length 1): zig-zag fissures running across the band with a few
    forks, so the glow reads as cracked flesh."""
    import random
    rnd = random.Random(7)
    flat = 1.0
    verts, faces = [], []

    def surf(th, y, lift):
        r = 0.5 + lift
        return (math.cos(th) * r, y, math.sin(th) * r * flat)

    def ribbon(poly, w):
        base = len(verts)
        for th, y in poly:
            for dth, lift in ((-w, 0.004), (w, 0.004), (w, 0.022), (-w, 0.022)):
                verts.append(surf(th + dth, y, lift))
        for k in range(len(poly) - 1):
            a, b = base + 4 * k, base + 4 * (k + 1)
            for q in range(4):
                q2 = (q + 1) % 4
                faces.append((a + q, a + q2, b + q2, b + q))
        faces.append((base + 3, base + 2, base + 1, base))
        e = base + 4 * (len(poly) - 1)
        faces.append((e, e + 1, e + 2, e + 3))

    K = 13
    for k in range(K):
        th = 2 * math.pi * (k + rnd.uniform(-0.3, 0.3)) / K
        poly, y = [], -0.5
        while y < 0.5:
            poly.append((th, y))
            th += rnd.uniform(-0.22, 0.22)
            y += rnd.uniform(0.09, 0.15)
        poly.append((th, 0.5))
        ribbon(poly, rnd.uniform(0.03, 0.05))
        if rnd.random() < 0.6:
            th2, y2 = poly[len(poly) // 2]
            fork = [(th2, y2)]
            for _ in range(3):
                th2 += rnd.choice((-1, 1)) * rnd.uniform(0.12, 0.25)
                y2 += rnd.uniform(-0.1, 0.1)
                fork.append((th2, max(-0.5, min(0.5, y2))))
            ribbon(fork, 0.025)
    return make_mesh("MyriadSeam", verts, faces, shade_smooth=False)


def build_joint():
    """The glowing flesh between two plates: a spindle, diameter 1 at the
    middle tapering to half at both ends, length 1 along Y. Only the widest
    middle shows in the gap (a narrow V-shaped band); the thin ends tuck into
    the plates, so a hard bend never shows a round end."""
    A = 24
    rings = [[(math.cos(2 * math.pi * a / A) * r, y, math.sin(2 * math.pi * a / A) * r) for a in range(A)]
             for y, r in ((-0.5, 0.26), (-0.25, 0.38), (0.0, 0.5), (0.25, 0.38), (0.5, 0.26))]
    verts, faces = loft(rings)
    return make_mesh("MyriadJoint", verts, faces, auto_smooth_deg=60)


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

def build_crescent(name, outer, inner, thick, heel=2, S=80, C=14, spine=0.55, bevel=0.22):
    """A scythe in the XY plane (Z thin): `outer` and `inner` are edge polylines
    from the root to the shared tip. Point `heel` of the outer edge stays a
    sharp corner (the pointed heel where the neck turns into the crescent).
    The section is a lens with a bevel band along both edges, so each edge
    catches a highlight line."""
    po = _resample(_chaikin(outer, 3, keep=(heel,) if heel is not None else ()), S + 1)
    pi = _resample(_chaikin(inner, 3), S + 1)
    rings, hi = [], []
    for s_ in range(S + 1):
        u = s_ / S
        th = thick * (1 - u) ** NEEDLE + 0.002
        top, bot, ht, hb = [], [], [], []
        for c in range(C + 1):
            v = c / C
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
    verts, faces = loft(rings, closed_start=True, closed_end=True)
    ob = make_mesh(name, verts, faces, auto_smooth_deg=35)
    set_attr(ob, hi)
    return ob


# ------------------------------------------------------------------ spear
def build_spear():
    """Fang spearhead along +Y from y=0 (collar) to the needle tip, unit width
    (diameter 1), length 2. A flared collar of pointed lips like the plates,
    a fat body that runs into a long concave taper with a slight ventral hook,
    and a faceted section with a raised dorsal ridge and side edges for long
    highlight lines."""
    Lh = 2.0
    S = 64
    C = 40
    rings, hi = [], []
    for s_ in range(S + 1):
        u = s_ / S
        y = u * Lh
        r = 0.44 + 0.08 * smooth(u / 0.14)
        lip = smooth(1 - u / 0.07)
        if u > 0.16:
            v = (u - 0.16) / 0.84
            r *= (1 - v) ** 1.6 * (1 + 0.3 * math.sin(math.pi * v * 0.7))
        r = max(r, 0.004)
        bend = -0.32 * u ** 2.2  # tip hooks a little ventrally
        ring = []
        for c in range(C):
            a = 2 * math.pi * c / C
            ca, sa = math.cos(a), math.sin(a)
            dr = math.atan2(math.sin(a - math.pi / 2), math.cos(a - math.pi / 2))
            ridge = math.exp(-(dr / 0.12) ** 2)
            pts = max(0.0, 1 - abs(dr) / 0.55) ** 1.3  # one point over the spine
            rr = r * (1 + 0.08 * lip + 0.08 * pts * lip) + 0.12 * ridge * r / 0.5 * (1 - u) ** 0.5
            px = math.copysign(abs(ca) ** 0.55, ca) * rr
            pz = math.copysign(abs(sa) ** 1.6, sa) * rr * 0.7
            ring.append((px, y - 0.3 * pts * lip, pz + bend))
            side = math.exp(-(math.atan2(sa, abs(ca)) / 0.08) ** 2)
            hi.append(max(ridge ** 1.5, 0.7 * side) * smooth((u - 0.06) / 0.25))
        rings.append(ring)
    verts, faces = loft(rings)
    ob = make_mesh("MyriadSpear", verts, faces, auto_smooth_deg=40)
    # the loft's caps wind inward here; a closed solid, so recalc them outward
    # (an inward collar cap is culled and the head reads as an empty cup)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    set_attr(ob, hi)
    return ob


# ------------------------------------------------------------------ build all
def apply_and_center(ob):
    bpy.context.view_layer.objects.active = ob
    for o in scene.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def material(name, rgb, rough):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = rough
    return m


import os as _os
plate = build_plate()
BO = [tuple(float(a) for a in p.split(":")) for p in _os.environ.get("BO", "-0.15:0.36 1.0:0.42 1.0:-0.5 0.4:-1.6").split()]
BI = [tuple(float(a) for a in p.split(":")) for p in _os.environ.get("BI", "-0.15:-0.4 0.3:-0.4 0.62:-0.8 0.4:-1.6").split()]
CO = [tuple(float(a) for a in p.split(":")) for p in _os.environ.get("CO", "-0.15:0.34 0.34:0.33 0.66:0.08 0.8:-0.45 0.88:-1.05 0.9:-1.75").split()]
CI = [tuple(float(a) for a in p.split(":")) for p in _os.environ.get("CI", "-0.15:-0.34 0.16:-0.34 0.36:-0.46 0.54:-0.8 0.72:-1.27 0.9:-1.75").split()]
# chunky talon: a thick root out of the plate, a hard bend, a tapering hook
blade = build_crescent("MyriadBlade", CO, CI, float(_os.environ.get("BT", "0.4")), heel=2, S=56, C=12, spine=0.6, bevel=0.12)
spike = build_crescent("MyriadSpike", [(-0.1, 0.2), (0.26, 0.2), (0.48, 0.02), (0.56, -0.35), (0.6, -0.75), (0.62, -1.1)],
                       [(-0.1, -0.2), (0.16, -0.2), (0.3, -0.32), (0.42, -0.6), (0.52, -0.86), (0.62, -1.1)], 0.26,
                       heel=2, S=40, C=12, spine=0.6, bevel=0.12)
spear = build_spear()
seam = build_seam()
corehex = build_core_hex()
joint = build_joint()

ARMOR = material("Armor", (0.06, 0.012, 0.04), 0.32)
BLADEM = material("Blade", (0.02, 0.005, 0.012), 0.28)
for ob, m in ((plate, ARMOR), (blade, BLADEM), (spike, BLADEM), (spear, ARMOR), (seam, BLADEM), (joint, BLADEM), (corehex, BLADEM)):
    ob.data.materials.clear()
    ob.data.materials.append(m)

stats = {}
for ob in (plate, blade, spike, spear, seam, joint, corehex):
    apply_and_center(ob)
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    bb = [ob.matrix_world @ __import__("mathutils").Vector(c) for c in ob.bound_box]
    mn = [min(v[i] for v in bb) for i in range(3)]
    mx = [max(v[i] for v in bb) for i in range(3)]
    stats[ob.name] = (tris, [round(a, 3) for a in mn], [round(a, 3) for a in mx])
    print("PIECE", ob.name, "tris", tris, "min", stats[ob.name][1], "max", stats[ob.name][2])

# ------------------------------------------------------------------ textures
# Procedural look baked to images for a Roblox SurfaceAppearance: dark violet
# armour with a mottled sheen, thin red vein cracks on the armour, long streaks
# on the blades, and a normal map with the crack grooves and fine grain.
BAKE = "--nobake" not in sys.argv
TEX = {"MyriadPlate": 1024, "MyriadSpear": 1024, "MyriadBlade": 1024, "MyriadSpike": 512}


def nodes_material(name, veins, streaks, shine=None, rough=(0.2, 0.45), tone=((0.022, 0.004, 0.02), (0.085, 0.016, 0.065)),
                   hi=None, grain_strength=0.35):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    N, Lk = nt.nodes, nt.links
    bsdf = N.get("Principled BSDF")
    tc = N.new("ShaderNodeTexCoord")
    # mottled base
    noise = N.new("ShaderNodeTexNoise"); noise.inputs["Scale"].default_value = 3.5
    noise.inputs["Detail"].default_value = 6
    Lk.new(tc.outputs["Object"], noise.inputs["Vector"])
    ramp = N.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (*tone[0], 1)
    ramp.color_ramp.elements[1].color = (*tone[1], 1)
    Lk.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    base = ramp.outputs["Color"]
    height = None
    if veins:
        # veins: True for the old bright network, or (mask_lo, mask_hi, rgb, width)
        v_lo, v_hi, v_rgb, v_w = veins if isinstance(veins, tuple) else (0.5, 0.62, (0.75, 0.015, 0.04), 0.035)
        vor = N.new("ShaderNodeTexVoronoi"); vor.feature = "DISTANCE_TO_EDGE"
        vor.inputs["Scale"].default_value = 5.5
        Lk.new(tc.outputs["Object"], vor.inputs["Vector"])
        edge = N.new("ShaderNodeMapRange")
        edge.inputs["From Min"].default_value = 0.0
        edge.inputs["From Max"].default_value = v_w
        edge.inputs["To Min"].default_value = 1.0
        edge.inputs["To Max"].default_value = 0.0
        Lk.new(vor.outputs["Distance"], edge.inputs["Value"])
        # only some of the cell edges crack
        mask_n = N.new("ShaderNodeTexNoise"); mask_n.inputs["Scale"].default_value = 2.2
        Lk.new(tc.outputs["Object"], mask_n.inputs["Vector"])
        mask = N.new("ShaderNodeMapRange")
        mask.inputs["From Min"].default_value = v_lo
        mask.inputs["From Max"].default_value = v_hi
        Lk.new(mask_n.outputs["Fac"], mask.inputs["Value"])
        crack = N.new("ShaderNodeMath"); crack.operation = "MULTIPLY"
        Lk.new(edge.outputs["Result"], crack.inputs[0]); Lk.new(mask.outputs["Result"], crack.inputs[1])
        mix = N.new("ShaderNodeMix"); mix.data_type = "RGBA"
        mix.inputs["B"].default_value = (*v_rgb, 1)
        Lk.new(crack.outputs["Value"], mix.inputs["Factor"])
        Lk.new(base, mix.inputs["A"])
        base = mix.outputs["Result"]
        inv = N.new("ShaderNodeMath"); inv.operation = "SUBTRACT"
        inv.inputs[0].default_value = 1.0
        Lk.new(crack.outputs["Value"], inv.inputs[1])
        height = inv.outputs["Value"]
    if streaks:
        wave = N.new("ShaderNodeTexWave"); wave.wave_type = "BANDS"
        wave.inputs["Scale"].default_value = 9
        wave.inputs["Distortion"].default_value = 6
        Lk.new(tc.outputs["Object"], wave.inputs["Vector"])
        mix = N.new("ShaderNodeMix"); mix.data_type = "RGBA"
        mix.inputs["B"].default_value = (0.004, 0.001, 0.003, 1)
        fac = N.new("ShaderNodeMath"); fac.operation = "MULTIPLY"; fac.inputs[1].default_value = 0.7
        Lk.new(wave.outputs["Fac"], fac.inputs[0])
        Lk.new(fac.outputs["Value"], mix.inputs["Factor"])
        Lk.new(base, mix.inputs["A"])
        base = mix.outputs["Result"]
        height = wave.outputs["Fac"]
    if shine is not None:
        # long, thin light streaks running down the length (anime-style sheen)
        sw = N.new("ShaderNodeTexWave"); sw.wave_type = "BANDS"; sw.bands_direction = "X"
        sw.inputs["Scale"].default_value = 1.1
        sw.inputs["Distortion"].default_value = 0.8
        sw.inputs["Detail"].default_value = 1.0
        Lk.new(tc.outputs["Object"], sw.inputs["Vector"])
        sp = N.new("ShaderNodeMath"); sp.operation = "POWER"; sp.inputs[1].default_value = 24.0
        Lk.new(sw.outputs["Fac"], sp.inputs[0])
        mixs = N.new("ShaderNodeMix"); mixs.data_type = "RGBA"
        mixs.inputs["B"].default_value = (*shine, 1)
        Lk.new(sp.outputs["Value"], mixs.inputs["Factor"])
        Lk.new(base, mixs.inputs["A"])
        base = mixs.outputs["Result"]
    if hi is not None:
        at = N.new("ShaderNodeAttribute"); at.attribute_name = "hi"
        mixh = N.new("ShaderNodeMix"); mixh.data_type = "RGBA"
        mixh.inputs["B"].default_value = (*hi, 1)
        Lk.new(at.outputs["Fac"], mixh.inputs["Factor"])
        Lk.new(base, mixh.inputs["A"])
        base = mixh.outputs["Result"]
    Lk.new(base, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.3
    rough_n = N.new("ShaderNodeTexNoise"); rough_n.inputs["Scale"].default_value = 9
    Lk.new(tc.outputs["Object"], rough_n.inputs["Vector"])
    rr = N.new("ShaderNodeMapRange")
    rr.inputs["To Min"].default_value = rough[0]; rr.inputs["To Max"].default_value = rough[1]
    Lk.new(rough_n.outputs["Fac"], rr.inputs["Value"])
    Lk.new(rr.outputs["Result"], bsdf.inputs["Roughness"])
    grain = N.new("ShaderNodeTexNoise"); grain.inputs["Scale"].default_value = 40
    Lk.new(tc.outputs["Object"], grain.inputs["Vector"])
    bump = N.new("ShaderNodeBump"); bump.inputs["Strength"].default_value = grain_strength
    bump.inputs["Distance"].default_value = 0.02
    if height is not None:
        add = N.new("ShaderNodeMath"); add.operation = "ADD"
        g2 = N.new("ShaderNodeMath"); g2.operation = "MULTIPLY"; g2.inputs[1].default_value = 0.15
        Lk.new(grain.outputs["Fac"], g2.inputs[0])
        Lk.new(height, add.inputs[0]); Lk.new(g2.outputs["Value"], add.inputs[1])
        Lk.new(add.outputs["Value"], bump.inputs["Height"])
    else:
        Lk.new(grain.outputs["Fac"], bump.inputs["Height"])
    Lk.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def bake_piece(ob, size, out_dir, kinds=("color", "normal", "rough"), suffix=""):
    for o in scene.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    if not ob.data.uv_layers:  # variant bakes reuse the first unwrap
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.01)
        bpy.ops.object.mode_set(mode="OBJECT")
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 4
    nt = ob.active_material.node_tree
    results = {}
    for kind, btype, colorspace in (("color", "DIFFUSE", "sRGB"), ("normal", "NORMAL", "Non-Color"),
                                    ("rough", "ROUGHNESS", "Non-Color")):
        if kind not in kinds:
            continue
        img = bpy.data.images.new(f"{ob.name}{suffix}_{kind}", size, size)
        img.colorspace_settings.name = colorspace
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = img
        nt.nodes.active = node
        if btype == "DIFFUSE":
            scene.render.bake.use_pass_direct = False
            scene.render.bake.use_pass_indirect = False
            scene.render.bake.use_pass_color = True
        scene.render.bake.margin = 8
        bpy.ops.object.bake(type=btype)
        path = os.path.join(out_dir, f"{ob.name}{suffix}_{kind}.png")
        img.filepath_raw = path
        img.file_format = "PNG"
        img.save()
        results[kind] = path
        nt.nodes.remove(node)
        print("BAKED", path)
    return results


if BAKE:
    looks = {
        # clean glossy plum armour (front lengths): a few faint dark-red cracks
        "MyriadPlate": nodes_material("ArmorBake", veins=(0.7, 0.75, (0.14, 0.005, 0.018), 0.014), streaks=False,
                                      rough=(0.04, 0.1), tone=((0.012, 0.003, 0.012), (0.075, 0.018, 0.06)),
                                      hi=(0.7, 0.5, 0.72)),
        "MyriadSpear": nodes_material("SpearBake", veins=(0.7, 0.75, (0.14, 0.005, 0.018), 0.014), streaks=False,
                                      rough=(0.03, 0.09), tone=((0.014, 0.004, 0.014), (0.085, 0.02, 0.07)),
                                      hi=(0.8, 0.6, 0.85)),
        # near-black talons with a thin pale violet edge light
        # clean surface: almost no grain, even roughness, so highlights read as smooth hard lines
        "MyriadBlade": nodes_material("BladeBake", veins=False, streaks=False, rough=(0.1, 0.12),
                                      tone=((0.008, 0.002, 0.012), (0.014, 0.004, 0.02)), hi=(0.85, 0.7, 0.95), grain_strength=0.03),
        "MyriadSpike": nodes_material("SpikeBake", veins=False, streaks=False, rough=(0.1, 0.12),
                                      tone=((0.008, 0.002, 0.012), (0.014, 0.004, 0.02)), hi=(0.85, 0.7, 0.95), grain_strength=0.03),
    }
    for ob in (plate, blade, spike, spear):
        ob.data.materials.clear()
        ob.data.materials.append(looks[ob.name])
        bake_piece(ob, TEX[ob.name], OUT)
    # the far lengths of each tail: same plate, a denser dark-red cracking
    cracked = nodes_material("ArmorCrackedBake", veins=(0.5, 0.6, (0.22, 0.007, 0.024), 0.022), streaks=False,
                             rough=(0.06, 0.16), tone=((0.01, 0.003, 0.01), (0.065, 0.016, 0.052)),
                             hi=(0.42, 0.24, 0.38))
    plate.data.materials.clear()
    plate.data.materials.append(cracked)
    bake_piece(plate, TEX["MyriadPlate"], OUT, kinds=("color",), suffix="Cracked")

# one GLB per piece
for ob in (plate, blade, spike, spear, seam, joint, corehex):
    for o in scene.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    path = os.path.join(OUT, ob.name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True)
    print("EXPORTED", path)
