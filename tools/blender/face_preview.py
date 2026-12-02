"""Renders the player's head with a skin texture in place of his own, before and after a face
transfer (tools/blender/face_transfer.py), front and turned, under a key light and a rim light.

    blender -b --python tools/blender/face_preview.py -- <player.glb> <skin.png> <out prefix> [--brows]
"""
import math
import sys

import bpy

ARGS = sys.argv[sys.argv.index("--") + 1:]
PLAYER, SKIN, OUT = ARGS[0], ARGS[1], ARGS[2]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
bpy.ops.import_scene.gltf(filepath=PLAYER)
bpy.data.objects["PlayerRig"].data.pose_position = "REST"
shown = {"Body", "Eyes", "Eyelashes", "Cap", "CapButton"}
if "--brows" in ARGS:
    shown.add("Eyebrows")
if "--bare" in ARGS:
    shown -= {"Cap", "CapButton"}
for o in scene.objects:
    if o.type == "MESH":
        o.hide_render = o.name not in shown
body = bpy.data.objects["Body"]
skin = bpy.data.images.load(SKIN)
# A plain skin of its own (the model's materials arrive marked see-through).
mat = bpy.data.materials.new("PreviewSkin")
mat.use_nodes = True
nt = mat.node_tree
bsdf = nt.nodes["Principled BSDF"]
tex = nt.nodes.new("ShaderNodeTexImage")
tex.image = skin
nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 0.5
if "Subsurface Weight" in bsdf.inputs:
    bsdf.inputs["Subsurface Weight"].default_value = 0.15
    bsdf.inputs["Subsurface Radius"].default_value = (1.0, 0.35, 0.2)
    bsdf.inputs["Subsurface Scale"].default_value = 0.01
for slot in body.material_slots:
    if slot.material and slot.material.name in ("Skin", "Hands"):
        slot.material = mat
for name in ("Eyes", "Eyelashes", "Eyebrows"):
    o = bpy.data.objects.get(name)
    if o is None:
        continue
    for slot in o.material_slots:
        m = slot.material
        if m is not None and hasattr(m, "surface_render_method"):
            m.surface_render_method = "DITHERED"
scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
scene.render.resolution_x = 900
scene.render.resolution_y = 1000
scene.view_settings.view_transform = "AgX"
world = bpy.data.worlds.new("w")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.25, 0.27, 0.3, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.5
scene.world = world
for name, rot, energy in (("key", (55, 0, -35), 3.0), ("rim", (60, 0, 150), 2.0)):
    d = bpy.data.lights.new(name, "SUN")
    d.energy = energy
    o = bpy.data.objects.new(name, d)
    o.rotation_euler = tuple(math.radians(a) for a in rot)
    scene.collection.objects.link(o)
top = max((body.matrix_world @ v.co).z for v in body.data.vertices)
cam_data = bpy.data.cameras.new("c")
cam_data.lens = 85
cam = bpy.data.objects.new("c", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
for label, yaw in (("front", 0.0), ("quarter", 30.0)):
    dist = 1.0
    cam.location = (math.sin(math.radians(yaw)) * dist, -math.cos(math.radians(yaw)) * dist, top - 0.13)
    cam.rotation_euler = (math.radians(90), 0, math.radians(yaw))
    scene.render.filepath = "%s_%s.png" % (OUT, label)
    bpy.ops.render.render(write_still=True)
    print("face_preview:", scene.render.filepath)
