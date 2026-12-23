"""Hollow run cycles, keyframed in Blender and baked for the game.

Builds the classic R15 body as a rig, keys one jog and one sprint stride on it, saves
blender/out/hollow_run.blend to look at or edit, and writes every frame to
src/client/Controllers/CharacterController/Strides.luau.

    blender -b -P blender/run_anim.py                 # build from the keys below, then bake
    blender -b -P blender/run_anim.py -- --bake       # bake hollow_run.blend as you edited it by hand

In Blender: 1 unit = 1 stud, +Y is forward, +X the character's right. Frame 0 is the right foot
touching down, frame 40 the same moment one stride later. The left side is the right side half a stride
later, so key the right side and the middle; hand edits to the left side are not baked.
The feet are controls ("Foot.R"); thigh and shin follow them by IK. A foot stays down for frames 0 to
6.4 and must slide back evenly over them, because the game moves the ground under it at that pace.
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
DOWN = 0.16  # share of the stride a foot is on the ground
LEG = 1.748  # hip to ankle

# ------------------------------------------------------------------ keys
# Each row: phase of the stride (0 to 1), then the values. Degrees and leg lengths.
JOG = {
    # right foot: forward, height, pitch (minus = heel up)
    "foot": [
        (0.00, 0.34, 0.00, 4), (0.08, -0.08, 0.00, 0), (0.16, -0.50, 0.13, -36), (0.22, -0.62, 0.24, -52),
        (0.30, -0.55, 0.33, -56), (0.40, -0.29, 0.36, -42), (0.50, 0.03, 0.33, -24), (0.60, 0.32, 0.29, -9),
        (0.70, 0.51, 0.22, 2), (0.80, 0.56, 0.13, 7), (0.90, 0.49, 0.05, 6),
    ],
    # hips: height, side (plus = right), pitch, yaw
    "hips": [
        (0.00, -0.040, 0.012, 3, 3), (0.07, -0.085, 0.022, 5, 2), (0.16, -0.035, 0.012, 3, -1),
        (0.28, 0.022, 0.000, 1, -3), (0.42, 0.000, -0.010, 2, -3.5),
    ],
    # chest in body space: pitch, yaw, roll
    "chest": [
        (0.00, 1, -9, 1), (0.09, 3.5, -8, 1.8), (0.20, 1, -3, 1), (0.32, -1.5, 5, 0), (0.42, -0.5, 9, -0.8),
    ],
    # right arm: swing (plus = forward), out from the ribs, turned in, elbow, wrist
    "arm": [
        (0.00, -31, 13, 1, 72, 6), (0.09, -30, 13, 1, 68, 2), (0.18, -20, 12, 2, 65, -6), (0.28, 3, 11, 5, 68, -10),
        (0.38, 24, 10, 8, 80, -6), (0.48, 33, 10, 9, 90, 3), (0.58, 32, 10, 9, 90, 8), (0.68, 21, 10, 7, 82, 9),
        (0.78, 0, 11, 4, 75, 9), (0.88, -20, 12, 2, 74, 9),
    ],
}
SPRINT = {
    "foot": [
        (0.00, 0.42, 0.00, 2), (0.08, -0.12, 0.00, -2), (0.16, -0.66, 0.19, -46), (0.22, -0.78, 0.34, -67),
        (0.30, -0.68, 0.46, -74), (0.40, -0.34, 0.51, -58), (0.50, 0.08, 0.48, -34), (0.60, 0.45, 0.42, -13),
        (0.70, 0.67, 0.32, 1), (0.80, 0.70, 0.19, 8), (0.90, 0.60, 0.07, 6),
    ],
    "hips": [
        (0.00, -0.045, 0.012, 4, 4), (0.07, -0.100, 0.024, 7, 3), (0.16, -0.040, 0.014, 4, -1),
        (0.29, 0.040, 0.000, 1, -4), (0.42, 0.010, -0.010, 2, -5),
    ],
    "chest": [
        (0.00, 1, -13, 1), (0.09, 5, -12, 2), (0.20, 1.5, -5, 1.2), (0.32, -2.5, 7, 0), (0.42, -1, 13, -0.8),
    ],
    "arm": [
        (0.00, -44, 15, 1, 80, 8), (0.09, -43, 15, 1, 74, 3), (0.18, -28, 14, 2, 70, -8), (0.28, 6, 12, 5, 74, -14),
        (0.38, 36, 11, 8, 89, -8), (0.48, 49, 11, 9, 101, 4), (0.58, 48, 11, 9, 101, 10), (0.68, 33, 11, 7, 91, 12),
        (0.78, 5, 12, 4, 81, 12), (0.88, -26, 14, 2, 79, 12),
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

    for p, m, (height, side, pitch, yaw) in both(keys["hips"]):
        for f in wrapped(p):
            key(rig, "Hips", f, (side * m * LEG, 0, height * LEG), (-pitch, 0, yaw * m))
    for p, m, (pitch, yaw, roll) in both(keys["chest"]):
        for f in wrapped(p):
            key(rig, "Chest", f, rot=(-pitch, roll * m, yaw * m))
    for s, side, shift in ((".R", 1, 0), (".L", -1, 0.5)):
        for p, along, height, pitch in keys["foot"]:
            for f in wrapped(p + shift):
                key(rig, "Foot" + s, f, (0, along * LEG, height * LEG), (pitch, 0, 0))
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
    "Swing", "Out", "In", "Elbow", "Wrist",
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
        ])
    return rows


def write(clips):
    lines = [
        "--!strict",
        "-- Jog and sprint, keyframed in Blender. Made by blender/run_anim.py: edit there, not here.",
        "-- One row per frame of a stride, frame 1 with the right foot touching down. The left side reads the",
        "-- same rows half a stride later. Lengths in thousandths of a leg, angles in tenths of a degree.",
        "local Strides = {",
        "\tDown = %g, -- share of the stride a foot is on the ground" % DOWN,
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
        for name, keys in (("Sprint", SPRINT), ("Jog", JOG)):
            animate(rig, name, keys)
        for name in ("Jog", "Sprint"):
            track = rig.animation_data.nla_tracks.new()
            track.name, track.mute = name, True
            track.strips.new(name, 0, bpy.data.actions[name])
        rig.animation_data.action = bpy.data.actions["Sprint"]
        rig.animation_data.action_slot = bpy.data.actions["Sprint"].slots[0]
        os.makedirs(os.path.dirname(BLEND), exist_ok=True)
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    write([(n, bake(rig, bpy.data.actions[n])) for n in ("Jog", "Sprint")])


main()
