# Preview renders for the Myriad kit: imports the exported GLBs, lays them out
# and renders a few angles (Workbench for shape, Cycles for the material look).
#   python blender/myriad_preview.py <glb dir> <out png prefix> [cycles]
import bpy, math, os, sys

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
SRC, OUTP = args[0], args[1]
CYCLES = len(args) > 2 and args[2] == "cycles"

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

layout = {
    "MyriadPlate": (0, 0, 0),
    "MyriadBlade": (1.2, -0.2, 0),
    "MyriadSpike": (-1.9, 0, 0),
    "MyriadSpear": (3.6, -1.2, 0),
}
for name, loc in layout.items():
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, name + ".glb"))
    ob = bpy.context.selected_objects[0]
    ob.location = loc

cam_data = bpy.data.cameras.new("cam")
cam = bpy.data.objects.new("cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
cam_data.lens = 50

if CYCLES:
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.device = "CPU"
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.25, 0.28, 0.35, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    scene.world = world
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.5
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(50), 0, math.radians(30))
    scene.collection.objects.link(so)
else:
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.shading.show_cavity = True

scene.render.resolution_x = 1100
scene.render.resolution_y = 620
scene.render.film_transparent = False

views = {
    "top": ((1.2, -0.4, 7.5), (1.2, -0.4, 0)),
    "persp": ((6.5, -6.0, 4.2), (1.0, -0.3, 0)),
    "front": ((1.0, -7.5, 0.8), (1.0, 0, 0)),
}
import mathutils
for vname, (pos, tgt) in views.items():
    cam.location = pos
    d = mathutils.Vector(tgt) - mathutils.Vector(pos)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = f"{OUTP}_{vname}.png"
    bpy.ops.render.render(write_still=True)
    print("RENDERED", scene.render.filepath)
