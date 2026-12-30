"""Hollow walk and run cycles, keyframed in Blender and baked for the game.

Builds the classic R15 body as a rig, keys one stride each of the walk, jog, sprint and backpedal on it, saves
blender/out/hollow_run.blend to look at or edit, and writes every frame to
src/client/Controllers/CharacterController/Strides.luau.

    blender -b -P blender/run_anim.py                 # build from the keys below, then bake
    blender -b -P blender/run_anim.py -- --bake       # bake hollow_run.blend as you edited it by hand

In Blender: 1 unit = 1 stud, +Y is forward, +X the character's right. Frame 0 is the right foot
touching down, frame 40 the same moment one stride later. The left side is the right side half a stride
later, so key the right side and the middle; hand edits to the left side are not baked.
The feet are controls ("Foot.R"); thigh and shin follow them by IK. A foot stays down for frames 0 to
6.4 (16 in the walk) and must slide back evenly over them, because the game moves the ground under it at that pace.
"""
import math
import os
import sys

import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLEND = os.path.join(HERE, "out", "hollow_run.blend")
LUAU = os.path.join(HERE, "..", "src", "client", "Controllers", "CharacterController", "Strides.luau")
FRAMES = 40
DOWN = 0.16  # share of the stride a foot is on the ground, running
WALK_DOWN = 0.40  # and walking
LEG = 1.748  # hip to ankle

# ------------------------------------------------------------------ keys
# Each row: phase of the stride (0 to 1), then the values. Degrees and leg lengths.
def pendulum(back, front, straight, bent, out, turn, drag=0.10):
    """An arm swung from the shoulder: it never stops dead at either end, and each joint follows the one
    above it a moment later, elbow by `drag` of a stride and hand by twice that. Rows as in "arm" below."""
    rows = []
    for i in range(10):
        p = i / 10
        wave = lambda late: 0.5 - 0.5 * math.cos(math.tau * (p - 0.02 - late))  # 0 behind, 1 in front
        # a little quicker through the bottom than a plain pendulum, but always moving
        s = wave(0) + 0.05 * math.sin(2 * math.tau * (p - 0.02)) * -1
        e = wave(drag)
        rows.append((p, back + (front - back) * s, out[0] + (out[1] - out[0]) * s, turn[0] + (turn[1] - turn[0]) * e,
                     straight + (bent - straight) * e ** 1.3, -11 * math.sin(math.tau * (p - 0.02 - drag))))
    return rows


# The everyday pace: a slow, long-striding walk, heel first. Both feet leave the ground for a blink between
# steps, too low to see: it lets the legs swing calmly at the speed the game needs. The body rides highest over the
# standing leg and lowest between steps. Tilts and sways are those of 70 recorded walks, a little larger.
WALK = {
    # right foot: forward, height, pitch (minus = heel up), side (plus = away from the middle, 0 = under the hip)
    "foot": [
        (0.00, 0.450, 0.03, 15, -0.07), (0.05, 0.304, 0.00, 1, -0.09), (0.12, 0.099, 0.00, 0, -0.10),
        (0.20, -0.135, 0.00, 0, -0.10), (0.27, -0.340, 0.01, -4, -0.10), (0.335, -0.530, 0.07, -22, -0.09),
        (0.40, -0.720, 0.18, -50, -0.07), (0.47, -0.730, 0.22, -55, -0.03), (0.56, -0.500, 0.20, -42, 0.02),
        (0.67, -0.060, 0.14, -20, 0.05), (0.79, 0.320, 0.09, 1, 0.02), (0.90, 0.490, 0.06, 13, -0.04),
    ],
    # hips: height, side (plus = right), pitch, yaw, tilt (plus = right side down)
    "hips": [
        (0.00, -0.115, 0.006, 2, 7, 2.5), (0.10, -0.092, 0.034, 2, 5, 0), (0.22, -0.070, 0.042, 1, 0, -3),
        (0.36, -0.092, 0.024, 1, -5, -3.5),
    ],
    "chest": [
        (0.00, 0.5, -7, 1.5), (0.12, 1, -6, 3), (0.25, 0, -1, 3), (0.38, 0, 5, 1),
    ],
    "arm": pendulum(-19, 13, 8, 22, (5, 10), (0, 16)),
}
# The fighting pace, with the kagune out, an easy lope: long loose arms swinging from the shoulder, the trunk turning with them.
JOG = {
    # right foot: forward, height, pitch (minus = heel up), side (plus = away from the middle, 0 = under the hip)
    "foot": [
        (0.00, 0.34, 0.00, 7, -0.08), (0.08, -0.08, 0.00, 0, -0.10), (0.16, -0.50, 0.13, -38, -0.09),
        (0.22, -0.62, 0.24, -54, -0.05), (0.30, -0.57, 0.32, -56, 0.01), (0.40, -0.30, 0.34, -40, 0.06),
        (0.50, 0.05, 0.32, -21, 0.08), (0.60, 0.35, 0.28, -7, 0.06), (0.70, 0.52, 0.21, 3, 0.02),
        (0.80, 0.56, 0.12, 9, -0.03), (0.90, 0.48, 0.04, 9, -0.06),
    ],
    # hips: height, side (plus = right), pitch, yaw, tilt (plus = right side down)
    "hips": [
        (0.00, -0.050, 0.022, 2, 6, 3), (0.08, -0.100, 0.044, 4, 4, -0.5), (0.17, -0.045, 0.030, 3, -1, -4),
        (0.29, 0.034, 0.004, 0, -6, -4.5), (0.41, 0.002, -0.016, 0, -7, -4),
    ],
    # chest in body space: pitch, yaw, roll. It folds just after the foot lands and opens in the air.
    "chest": [
        (0.00, -1, -15, 4.5), (0.10, 4, -15, 5.5), (0.20, 2.5, -7, 4), (0.31, -2, 7, 0.5), (0.42, -3, 14, -3),
    ],
    # right arm: swing (plus = forward), out from the ribs, turned in, elbow, wrist
    "arm": pendulum(-46, 36, 12, 48, (6, 15), (-2, 24)),
}
# Flat out: low and leaning, arms almost straight and thrown in long arcs, the back hand above the shoulder.
SPRINT = {
    "foot": [
        (0.00, 0.42, 0.00, 2, -0.10), (0.08, -0.12, 0.00, -2, -0.12), (0.16, -0.66, 0.20, -50, -0.10),
        (0.22, -0.80, 0.37, -72, -0.05), (0.30, -0.72, 0.50, -80, 0.02), (0.40, -0.34, 0.57, -62, 0.07),
        (0.50, 0.13, 0.59, -38, 0.09), (0.60, 0.49, 0.55, -17, 0.07), (0.70, 0.69, 0.43, -2, 0.02),
        (0.80, 0.71, 0.25, 7, -0.04), (0.90, 0.60, 0.08, 6, -0.08),
    ],
    "hips": [
        (0.00, -0.070, 0.022, 4, 8, 3.5), (0.08, -0.140, 0.046, 7, 5, -0.5), (0.17, -0.060, 0.030, 5, -1, -5),
        (0.29, 0.060, 0.004, 0, -8, -5.5), (0.41, 0.005, -0.016, 1, -9, -4.5),
    ],
    "chest": [
        (0.00, -1, -23, 5.5), (0.10, 6, -23, 6.5), (0.20, 4, -11, 4.5), (0.31, -3, 11, 0.5), (0.42, -4, 22, -3.5),
    ],
    "arm": pendulum(-74, 60, 14, 56, (12, 19), (-4, 15)),
}
# Running backward while facing a target: low, wide and square, hands loose in front. "Forward" for the foot is
# the way the body travels, so a foot lands behind the body on its ball and lifts off in front, toes last.
# The game also borrows the hips-up half of this for sidestepping square, while attacking or blocking.
BACK = {
    "foot": [
        (0.00, 0.32, 0.00, -14), (0.08, 0.03, 0.00, -3), (0.16, -0.26, 0.02, 5), (0.22, -0.36, 0.08, 12),
        (0.30, -0.36, 0.16, 10), (0.40, -0.22, 0.23, 2), (0.50, 0.00, 0.26, -8), (0.60, 0.22, 0.24, -16),
        (0.70, 0.39, 0.18, -20), (0.80, 0.47, 0.10, -20), (0.90, 0.43, 0.04, -18),
    ],
    "hips": [
        (0.00, -0.105, 0.010, 5, 2), (0.07, -0.130, 0.018, 6, 1), (0.16, -0.105, 0.010, 5, -1),
        (0.29, -0.080, 0.000, 4, -2), (0.42, -0.090, -0.008, 4, -2),
    ],
    "chest": [
        (0.00, 3, 6, 0.5), (0.09, 4, 6, 1), (0.20, 3, 3, 0.5), (0.32, 2, -3, 0), (0.42, 2, -6, -0.5),
    ],
    "arm": [
        (0.00, 22, 8, 18, 62, 4), (0.09, 22, 8, 18, 62, 4), (0.18, 19, 8, 17, 59, 2), (0.28, 12, 9, 15, 54, 0),
        (0.38, 5, 10, 13, 50, 0), (0.48, 1, 10, 12, 48, 2), (0.58, 1, 10, 12, 48, 4), (0.68, 6, 10, 13, 51, 6),
        (0.78, 13, 9, 15, 56, 6), (0.88, 20, 8, 17, 61, 5),
    ],
}

# ------------------------------------------------------------------ rig
# name: (parent, joint position, block centre, block size), right side only, studs above the ground
BODY = {
    "Hips": (None, (0, 0, 2.0), (0, 0, 2.2), (2, 1, 0.4)),
    "Chest": ("Hips", (0, 0, 2.4), (0, 0, 3.2), (2, 1, 1.6)),
    "Head": ("Chest", (0, 0, 4.0), (0, 0, 4.586), (1.2, 1.2, 1.2)),
    "UpperArm.R": ("Chest", (1.0, 0, 3.763), (1.5, 0, 3.369), (1, 1, 1.17)),
    "ForeArm.R": ("UpperArm.R", (1.5, 0, 3.035), (1.5, 0, 2.776), (1, 1, 1.3)),
    "Hand.R": ("ForeArm.R", (1.5, 0, 2.276), (1.5, 0, 2.176), (1, 1, 0.3)),
    "Foot.R": (None, (0.5, 0, 0.252), (0.5, 0, 0.15), (1, 1, 0.3)),
}
HIP, KNEE, ANKLE = Vector((0.5, 0, 2.0)), Vector((0.5, 0, 1.178)), Vector((0.5, 0, 0.252))


def mirrored(name):
    return name.replace(".R", ".L")


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 60
    scene.frame_start, scene.frame_end = 0, FRAMES - 1
    arm = bpy.data.armatures.new("HollowBody")
    rig = bpy.data.objects.new("HollowBody", arm)
    scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")

    def bone(name, head, tail, parent):
        b = arm.edit_bones.new(name)
        b.head, b.tail, b.roll = head, tail, 0
        b.parent = arm.edit_bones[parent] if parent else None

    # Control bones all point forward, so their local axes are the character's axes.
    for side in (1, -1):
        for name, (parent, joint, _, _) in BODY.items():
            if side == -1 and ".R" not in name:
                continue
            n = name if side == 1 else mirrored(name)
            p = parent if side == 1 or not parent else mirrored(parent)
            head = Vector((joint[0] * side, joint[1], joint[2]))
            bone(n, head, head + Vector((0, 0.4, 0)), p)
        s, flip = (".R", ".L")[side == -1], Vector((side, 1, 1))
        # a hair of bend tells the IK which way knees go
        knee = KNEE * flip + Vector((0, 0.01, 0))
        bone("Thigh" + s, HIP * flip, knee, "Hips")
        bone("Shin" + s, knee, ANKLE * flip, "Thigh" + s)
        arm.edit_bones["Shin" + s].use_connect = True
    bpy.ops.object.mode_set(mode="OBJECT")

    for pb in rig.pose.bones:
        pb.rotation_mode = "ZXY" if pb.name[:4] in ("Hips", "Ches", "Head") else "XYZ"
    for s in (".R", ".L"):
        ik = rig.pose.bones["Shin" + s].constraints.new("IK")
        ik.target, ik.subtarget, ik.chain_count = rig, "Foot" + s, 2
        ik.use_stretch = False

    def block(name, bone_name, centre, size, colour):
        mesh = bpy.data.meshes.new(name)
        x, y, z = (v / 2 for v in size)
        mesh.from_pydata([(a, b, c) for a in (-x, x) for b in (-y, y) for c in (-z, z)], [],
                         [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])
        mat = bpy.data.materials.get(colour[0]) or bpy.data.materials.new(colour[0])
        mat.diffuse_color = colour[1]
        mesh.materials.append(mat)
        o = bpy.data.objects.new(name, mesh)
        scene.collection.objects.link(o)
        o.parent, o.parent_type, o.parent_bone = rig, "BONE", bone_name
        b = arm.bones[bone_name]
        # bone children hang from the tail
        o.matrix_parent_inverse = (b.matrix_local @ Matrix.Translation((0, b.length, 0))).inverted()
        o.matrix_basis = Matrix.Translation(centre)

    grey, right, left = ("Body", (0.7, 0.7, 0.73, 1)), ("Right", (0.9, 0.4, 0.2, 1)), ("Left", (0.25, 0.45, 0.9, 1))
    for name, (_, _, centre, size) in BODY.items():
        block(name + ".mesh", name, centre, size, right if ".R" in name else grey)
        if ".R" in name:
            block(mirrored(name) + ".mesh", mirrored(name), (-centre[0], centre[1], centre[2]), size, left)
    for s, side, colour in ((".R", 1, right), (".L", -1, left)):
        block("Thigh.mesh" + s, "Thigh" + s, (0.5 * side, 0, 1.579), (1, 1, 1.22), colour)
        block("Shin.mesh" + s, "Shin" + s, (0.5 * side, 0, 0.799), (1, 1, 1.19), colour)
    return rig


# ------------------------------------------------------------------ keying
def key(rig, bone, frame, loc=None, rot=None):
    pb = rig.pose.bones[bone]
    if loc is not None:
        pb.location = loc
        pb.keyframe_insert("location", frame=frame)
    if rot is not None:
        pb.rotation_euler = [math.radians(v) for v in rot]
        pb.keyframe_insert("rotation_euler", frame=frame)


def animate(rig, name, keys):
    rig.animation_data_create()
    rig.animation_data.action = bpy.data.actions.new(name)
    action = rig.animation_data.action
    action.use_fake_user = True

    def both(rows):  # the middle of the body repeats mirrored after half a stride
        for row in rows:
            yield row[0], 1, row[1:]
            yield row[0] + 0.5, -1, row[1:]

    def wrapped(phase):  # a key on either side of the loop, so the curves run through it smoothly
        return [f for f in (phase * FRAMES + k * FRAMES for k in (-1, 0, 1)) if -0.6 * FRAMES <= f <= 1.6 * FRAMES]

    for p, m, (height, side, pitch, yaw, *tilt) in both(keys["hips"]):
        for f in wrapped(p):
            key(rig, "Hips", f, (side * m * LEG, 0, height * LEG), (-pitch, sum(tilt) * m, yaw * m))
    for p, m, (pitch, yaw, roll) in both(keys["chest"]):
        for f in wrapped(p):
            key(rig, "Chest", f, rot=(-pitch, roll * m, yaw * m))
    for s, side, shift in ((".R", 1, 0), (".L", -1, 0.5)):
        for p, along, height, pitch, *out in keys["foot"]:
            for f in wrapped(p + shift):
                key(rig, "Foot" + s, f, (sum(out) * side * LEG, along * LEG, height * LEG), (pitch, 0, 0))
        for p, swing, out, turn, elbow, wrist in keys["arm"]:
            for f in wrapped(p + shift):
                key(rig, "UpperArm" + s, f, rot=(swing, -out * side, turn * side))
                key(rig, "ForeArm" + s, f, rot=(elbow, 0, 0))
                key(rig, "Hand" + s, f, rot=(wrist, 0, 0))
    for layer in action.layers:
        for strip in layer.strips:
            for bag in strip.channelbags:
                for curve in bag.fcurves:
                    # Continuous acceleration: speed never changes abruptly between two keys
                    curve.auto_smoothing = "CONT_ACCEL"
                    for k in curve.keyframe_points:
                        k.interpolation = "BEZIER"
                        k.handle_left_type = k.handle_right_type = "AUTO"
                    curve.update()
    return action


# ------------------------------------------------------------------ bake
CHANNELS = [
    "Along", "Raise", "FootPitch", "HipY", "HipX", "HipPitch", "HipYaw", "ChestPitch", "ChestYaw", "ChestRoll",
    "Swing", "Out", "In", "Elbow", "Wrist", "FootOut", "HipRoll",
]


def bake(rig, action):
    scene, rows = bpy.context.scene, []
    rig.animation_data.action = action
    rig.animation_data.action_slot = action.slots[0]
    for f in range(FRAMES):
        scene.frame_set(f)
        bpy.context.view_layer.update()
        pb = rig.pose.bones

        def rot(name):
            return [math.degrees(v) for v in pb[name].rotation_euler]

        foot, hips = pb["Foot.R"].location / LEG, pb["Hips"].location / LEG
        chest, arm = rot("Chest"), rot("UpperArm.R")
        rows.append([
            foot.y * 1000, foot.z * 1000, rot("Foot.R")[0] * 10,
            hips.z * 1000, hips.x * 1000, -rot("Hips")[0] * 10, rot("Hips")[2] * 10,
            -chest[0] * 10, chest[2] * 10, chest[1] * 10,
            arm[0] * 10, -arm[1] * 10, arm[2] * 10, rot("ForeArm.R")[0] * 10, rot("Hand.R")[0] * 10,
            foot.x * 1000, rot("Hips")[1] * 10,
        ])
    return rows


def write(clips):
    lines = [
        "--!strict",
        "-- Walk, jog, sprint and backpedal, keyframed in Blender. Made by blender/run_anim.py: edit there, not here.",
        "-- One row per frame of a stride, frame 1 with the right foot touching down. The left side reads the",
        "-- same rows half a stride later. Lengths in thousandths of a leg, angles in tenths of a degree.",
        "local Strides = {",
        "\tDown = %g, -- share of the stride a foot is on the ground, running" % DOWN,
        "\tWalkDown = %g, -- and walking" % WALK_DOWN,
        "\tChannels = {",
    ]
    lines += ["\t\t%s = %d," % (c, i + 1) for i, c in enumerate(CHANNELS)]
    lines.append("\t},")
    for name, rows in clips:
        lines.append("\t%s = {" % name)
        lines += ["\t\t{ %s }," % ", ".join(str(round(v)) for v in row) for row in rows]
        lines.append("\t} :: { { number } },")
    lines += ["}", "", "return Strides", ""]
    with open(LUAU, "w", newline="\n") as f:
        f.write("\n".join(lines))


def main():
    if "--bake" in sys.argv:
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        rig = bpy.data.objects["HollowBody"]
    else:
        rig = build()
        for name, keys in (("Sprint", SPRINT), ("Walk", WALK), ("Jog", JOG), ("Back", BACK)):
            animate(rig, name, keys)
        for name in ("Walk", "Jog", "Sprint", "Back"):
            track = rig.animation_data.nla_tracks.new()
            track.name, track.mute = name, True
            track.strips.new(name, 0, bpy.data.actions[name])
        rig.animation_data.action = bpy.data.actions["Sprint"]
        rig.animation_data.action_slot = bpy.data.actions["Sprint"].slots[0]
        os.makedirs(os.path.dirname(BLEND), exist_ok=True)
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    write([(n, bake(rig, bpy.data.actions[n])) for n in ("Walk", "Jog", "Sprint", "Back")])


main()
