"""Renders the game's player model in Blender under plain studio light, for the engine
comparison (the design review, 2026-12-01: is what looks lacking the mesh, the materials or the
engine's light?). The same lights as the game's figure_shots tool — a key from above in front at
the left, a cool fill from behind at the right, a grey ambient — and the same grey floor and
background, so the Godot pictures can be set beside these.

    blender -b --python tools/blender/render_compare.py -- <model.glb> <out prefix> [--size 960]

Writes <out prefix>_front.png and <out prefix>_quarter.png (the figure from in front and turned
35 degrees), the whole figure and the head and shoulders, rendered with Eevee.
"""
import math
import sys

import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
model, out = args[0], args[1]
size = int(args[args.index("--size") + 1]) if "--size" in args else 960

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=model)
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
scene.render.resolution_x = size
scene.render.resolution_y = size
scene.view_settings.view_transform = "AgX" if "AgX" in [v.identifier for v in scene.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
scene.view_settings.exposure = 0.15

# The figure's height and middle.
meshes = [o for o in scene.objects if o.type == "MESH"]
lo = Vector((1e9, 1e9, 1e9))
hi = Vector((-1e9, -1e9, -1e9))
for o in meshes:
    for corner in o.bound_box:
        w = o.matrix_world @ Vector(corner)
        lo = Vector((min(lo.x, w.x), min(lo.y, w.y), min(lo.z, w.z)))
        hi = Vector((max(hi.x, w.x), max(hi.y, w.y), max(hi.z, w.z)))
height = hi.z - lo.z
centre = (lo + hi) * 0.5

# Grey world and floor, as the game's figure studio.
world = bpy.data.worlds.new("studio")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.7 * 0.4, 0.74 * 0.4, 0.82 * 0.4, 1.0)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.7
scene.world = world
bpy.ops.mesh.primitive_plane_add(size=30.0, location=(0.0, 0.0, lo.z))
floor = bpy.context.active_object
mat = bpy.data.materials.new("floor")
mat.use_nodes = True
mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.2, 0.21, 0.24, 1.0)
mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.95
floor.data.materials.append(mat)

# The game's figure_shots lights: sun at (-48, -32) degrees, fill from behind at (-15, 140).
def sun(name, pitch, yaw, energy, colour):
    data = bpy.data.lights.new(name, "SUN")
    data.energy = energy
    data.color = colour
    obj = bpy.data.objects.new(name, data)
    # Godot's -Z forward, Y up; Blender's sun points down its -Z, Z up.
    obj.rotation_euler = (math.radians(90.0 + pitch), 0.0, math.radians(yaw))
    scene.collection.objects.link(obj)

sun("key", -48.0, -32.0, 3.0, (1.0, 0.96, 0.9))
sun("fill", -15.0, 140.0, 1.0, (0.75, 0.84, 1.0))

cam_data = bpy.data.cameras.new("camera")
cam_data.type = "ORTHO"
cam = bpy.data.objects.new("camera", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam

# The figure faces -Y in Blender after the glTF import (Godot's +Z toward the viewer).
for label, turn in (("front", 0.0), ("quarter", 35.0)):
    for o in scene.objects:
        if o.type == "ARMATURE" or (o.type == "MESH" and o.parent is None):
            o.rotation_euler.z = math.radians(turn)
    for frame, (tall, mid) in (("full", (height * 1.1, centre.z)), ("head", (height * 0.3, hi.z - height * 0.12))):
        cam_data.ortho_scale = tall
        cam.location = (0.0, -8.0, mid)
        cam.rotation_euler = (math.radians(90.0), 0.0, 0.0)
        scene.render.filepath = "%s_%s_%s.png" % (out, label, frame)
        bpy.ops.render.render(write_still=True)
        print("render_compare:", scene.render.filepath)
