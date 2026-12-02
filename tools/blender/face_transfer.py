"""Moves a photographed face onto the player model's head (the user, 2026-12-02: "it does not
look like a person's face at all — find out how to make it look like a real one").

The player's head is MakeHuman's (its rig, its per-player face keys, the cap fitted to it); its
painted skin is what reads as a doll's. A face taken from photographs (Microsoft Rocketbox, MIT
licence: content-local/rocketbox) is bent onto that head and baked into its own texture:

1. Both heads are drawn from the front, flat, and MediaPipe's face landmarker finds the same 468
   points on each (tools/face_landmarks.py): the corners of the eyes, the nostrils, the lips,
   the jaw line.
2. The points are cast back onto each mesh, the photographed head is moved, turned and scaled
   onto the player's (least squares), then bent so the points meet (a thin-plate spline), and
   laid onto its surface.
3. Its colour and relief are baked into the player's own UV map, faded out down the neck.

    blender -b --python tools/blender/face_transfer.py -- <player.glb> <rocketbox avatar folder> <out folder> [--size 4096]

Writes <out>/face_albedo.png, face_normal.png, face_mask.png and before/after renders of the head.
"""
import json
import math
import os
import subprocess
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ARGS = sys.argv[sys.argv.index("--") + 1:]
PLAYER, AVATAR, OUT = ARGS[0], ARGS[1], ARGS[2]
SIZE = int(ARGS[ARGS.index("--size") + 1]) if "--size" in ARGS else 4096
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PYTHON = os.path.join(ROOT, ".tools", "posevenv", "bin", "python")
MODEL = os.path.join(ROOT, ".tools", "models", "face_landmarker.task")
os.makedirs(OUT, exist_ok=True)


def log(*words):
    print("face_transfer:", *words, flush=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# --- The player ---
bpy.ops.import_scene.gltf(filepath=PLAYER)
rig = bpy.data.objects["PlayerRig"]
rig.data.pose_position = "REST"
body = bpy.data.objects["Body"]
face_parts = [bpy.data.objects[n] for n in ("Eyes", "Eyebrows", "Eyelashes") if n in bpy.data.objects]
player_objects = {body, *face_parts}
for o in list(scene.objects):
    if o.type == "MESH" and o not in player_objects:
        o.hide_render = True
        o.hide_viewport = True
body.data.uv_layers.active = body.data.uv_layers["UVMap"]
top = max((body.matrix_world @ v.co).z for v in body.data.vertices)
head_ids = [v.index for v in body.data.vertices if (body.matrix_world @ v.co).z > top - 0.27 and abs((body.matrix_world @ v.co).x) < 0.14]
head_pts = np.array([tuple(body.matrix_world @ body.data.vertices[i].co) for i in head_ids])
log("player head", len(head_ids), "vertices, top %.3f" % top)

# --- The photographed avatar ---
name = os.path.basename(AVATAR.rstrip("/"))
before = set(bpy.data.objects)
bpy.ops.import_scene.fbx(filepath=os.path.join(AVATAR, name + ".fbx"))
avatar_objects = [o for o in set(bpy.data.objects) - before]
avatar = [o for o in avatar_objects if o.type == "MESH"][0]
textures = {f.split("_", 1)[1].rsplit(".", 1)[0]: os.path.join(AVATAR, f) for f in os.listdir(AVATAR) if f.endswith(".tga")}


def textured(kind, emit=False):
    m = bpy.data.materials.new("avatar_" + kind)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    img = nt.nodes.new("ShaderNodeTexImage")
    img.image = bpy.data.images.load(textures[kind + "_color"], check_existing=True)
    nt.links.new(img.outputs["Color"], bsdf.inputs["Base Color"])
    if kind + "_normal" in textures:
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(textures[kind + "_normal"], check_existing=True)
        n.image.colorspace_settings.name = "Non-Color"
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.uv_map = "UVChannel_1"
        nt.links.new(n.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    nt.nodes.active = img
    return m


for slot in avatar.material_slots:
    n = slot.material.name.lower() if slot.material else ""
    kind = "head" if "head" in n else ("opacity" if "opacity" in n else "body")
    slot.material = textured(kind) if kind != "opacity" else textured("body")
bpy.ops.object.select_all(action="DESELECT")
for o in avatar_objects:
    o.select_set(True)
bpy.context.view_layer.objects.active = avatar
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
# (The armature's scale applies to its child mesh only once the parent is cleared.)
mw = avatar.matrix_world.copy()
avatar.parent = None
avatar.matrix_world = mw
avatar.modifiers.clear()
bpy.context.view_layer.objects.active = avatar
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for o in avatar_objects:
    if o is not avatar:
        bpy.data.objects.remove(o, do_unlink=True)


def head_material_index(obj):
    for i, slot in enumerate(obj.material_slots):
        if slot.material and "head" in slot.material.name:
            return i
    return 0


# The avatar's head with its eyes, for finding the landmarks on (a ray through an eye opening
# with no eye in it went on to the back of the head).
whole = avatar.copy()
whole.data = avatar.data.copy()
whole.name = "AvatarWhole"
scene.collection.objects.link(whole)
bm = bmesh.new()
bm.from_mesh(whole.data)
hi = head_material_index(whole)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != hi], context="FACES")
bm.to_mesh(whole.data)
bm.free()
whole.hide_render = True

# The avatar's head alone, its skin only: the eyes, teeth and the inside of the mouth sit in the
# lower part of its texture (v under about a third) and are left behind.
head = avatar.copy()
head.data = avatar.data.copy()
head.name = "AvatarHead"
scene.collection.objects.link(head)
bm = bmesh.new()
bm.from_mesh(head.data)
uv = bm.loops.layers.uv["UVChannel_1"]
hi = head_material_index(head)
doomed = [f for f in bm.faces if f.material_index != hi or max(l[uv].uv.y for l in f.loops) < 0.33]
bmesh.ops.delete(bm, geom=doomed, context="FACES")
bm.to_mesh(head.data)
bm.free()
log("avatar head", len(head.data.vertices), "vertices")


# --- Landmarks ---
def ortho_view(objects, centre, span, path):
    """Draws the objects flat in their textures' colours, straight from the front, to a square
    picture; returns how its pixels map back (centre, span)."""
    for o in scene.objects:
        o.hide_render = o not in objects
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "FLAT"
    scene.display.shading.color_type = "TEXTURE"
    scene.render.resolution_x = scene.render.resolution_y = 1024
    scene.render.film_transparent = False
    scene.world = scene.world or bpy.data.worlds.new("w")
    cam = bpy.data.objects.get("FrontCam")
    if cam is None:
        cam = bpy.data.objects.new("FrontCam", bpy.data.cameras.new("FrontCam"))
        scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = span
    cam.location = (centre[0], centre[1] - 2.0, centre[2])
    cam.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    scene.camera = cam
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def bbox(points):
    p = np.array(points)
    return p.min(axis=0), p.max(axis=0)


avatar_head_pts = np.array([tuple(head.matrix_world @ v.co) for v in head.data.vertices])
views = {}
for label, objects, pts in (("player", player_objects, head_pts), ("avatar", {avatar}, avatar_head_pts)):
    lo, hi_ = bbox(pts)
    centre = (lo + hi_) * 0.5
    span = float(hi_[2] - lo[2]) * 1.05
    path = os.path.join(OUT, "landmarks_%s.png" % label)
    ortho_view(objects, centre, span, path)
    views[label] = (centre, span, path)
found_json = os.path.join(OUT, "landmarks.json")
subprocess.run([PYTHON, "-I", os.path.join(ROOT, "tools", "face_landmarks.py"), MODEL, found_json, views["player"][2], views["avatar"][2]], check=True)
found = json.load(open(found_json))


def cast(points, centre, span, obj):
    """Each landmark (x, y in the picture) as the point on the mesh straight behind it."""
    deps = bpy.context.evaluated_depsgraph_get()
    tree = BVHTree.FromObject(obj, deps)
    out = []
    for x, y, _z in points:
        origin = Vector((centre[0] + (x - 0.5) * span, centre[1] - 2.0, centre[2] + (0.5 - y) * span))
        # (The tree is in the object's own space.)
        local = obj.matrix_world.inverted() @ origin
        hit = tree.ray_cast(local, (obj.matrix_world.inverted().to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized(), 4.0)
        out.append(tuple(obj.matrix_world @ hit[0]) if hit[0] is not None else None)
    return out


player_lm = cast(found[views["player"][2]][:468], views["player"][0], views["player"][1], body)
avatar_lm = cast(found[views["avatar"][2]][:468], views["avatar"][0], views["avatar"][1], whole)
pairs = [(a, p) for a, p in zip(avatar_lm, player_lm) if a is not None and p is not None]
log("landmarks: player %d, avatar %d, pairs %d" % (sum(p is not None for p in player_lm), sum(a is not None for a in avatar_lm), len(pairs)))
if len(pairs) < 100:
    raise SystemExit("face_transfer: too few landmarks matched")
src = np.array([a for a, _ in pairs])
dst = np.array([p for _, p in pairs])
np.savez(os.path.join(OUT, "pairs.npz"), src=src, dst=dst)

# --- Moved, turned and scaled onto the player's (Umeyama), twice: the second time without
# the points that disagree with the rest (a landmark found on the wrong surface) ---
def umeyama(src, dst):
    mu_s, mu_d = src.mean(0), dst.mean(0)
    xs, xd = src - mu_s, dst - mu_d
    cov = xd.T @ xs / len(src)
    u_, d_, vt = np.linalg.svd(cov)
    sign = np.eye(3)
    if np.linalg.det(u_) * np.linalg.det(vt) < 0:
        sign[2, 2] = -1.0
    rot = u_ @ sign @ vt
    scale = np.trace(np.diag(d_) @ sign) / (xs ** 2).sum(1).mean()
    return rot, scale, mu_d - scale * rot @ mu_s


rot, scale, trans = umeyama(src, dst)
miss = np.linalg.norm(scale * (rot @ src.T).T + trans - dst, axis=1)
keep = miss < max(3.0 * np.median(miss), 0.006)
log("dropped %d landmarks that disagree" % int((~keep).sum()))
src, dst = src[keep], dst[keep]
rot, scale, trans = umeyama(src, dst)
log("similarity: scale %.3f, residual %.1f mm" % (scale, 1000.0 * np.sqrt(((scale * (rot @ src.T).T + trans - dst) ** 2).sum(1).mean())))


def similar(p):
    return scale * (rot @ np.asarray(p).T).T + trans


# --- Bent so the points meet (a thin-plate spline in 3D, a little smoothed) ---
moved = similar(src)
n = len(moved)
dist = np.linalg.norm(moved[:, None, :] - moved[None, :, :], axis=2)
k = dist + np.eye(n) * 1e-5
p = np.hstack([np.ones((n, 1)), moved])
a = np.zeros((n + 4, n + 4))
a[:n, :n] = k
a[:n, n:] = p
a[n:, :n] = p.T
rhs = np.zeros((n + 4, 3))
rhs[:n] = dst - moved
coef = np.linalg.solve(a, rhs)


def bend(points):
    q = np.asarray(points)
    r = np.linalg.norm(q[:, None, :] - moved[None, :, :], axis=2)
    return q + r @ coef[:n] + np.hstack([np.ones((len(q), 1)), q]) @ coef[n:]


verts = np.array([tuple(head.matrix_world @ v.co) for v in head.data.vertices])
bent = bend(similar(verts))
inv = head.matrix_world.inverted()
for v, co in zip(head.data.vertices, bent):
    v.co = inv @ Vector(co)
head.data.update()
log("bent: landmark error after %.1f mm" % (1000.0 * np.sqrt(((bend(similar(src)) - dst) ** 2).sum(1).mean())))

# Laid onto the player's surface.
wrap = head.modifiers.new("onto", "SHRINKWRAP")
wrap.target = body
wrap.wrap_method = "NEAREST_SURFACEPOINT"
bpy.context.view_layer.objects.active = head
bpy.ops.object.select_all(action="DESELECT")
head.select_set(True)
bpy.ops.object.modifier_apply(modifier="onto")

# --- Baked into the player's UV map ---
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 1
target = body.copy()
target.data = body.data.copy()
target.name = "BakeTarget"
scene.collection.objects.link(target)
target.data.materials.clear()
target.data.uv_layers.active = target.data.uv_layers["UVMap"]


def bake_into(image_name, kind, colourspace="sRGB", emit_mask=None):
    img = bpy.data.images.new(image_name, SIZE, SIZE, alpha=True, float_buffer=False)
    img.colorspace_settings.name = colourspace
    img.generated_color = (0.0, 0.0, 0.0, 0.0)
    m = bpy.data.materials.new("bake_" + image_name)
    m.use_nodes = True
    node = m.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = img
    m.node_tree.nodes.active = node
    target.data.materials.clear()
    target.data.materials.append(m)
    saved = [s.material for s in head.material_slots]
    if emit_mask is not None:
        for s in head.material_slots:
            s.material = emit_mask
    bpy.ops.object.select_all(action="DESELECT")
    head.select_set(True)
    target.select_set(True)
    bpy.context.view_layer.objects.active = target
    for o in scene.objects:
        o.hide_render = o not in (head, target)
    settings = scene.render.bake
    settings.use_selected_to_active = True
    settings.cage_extrusion = 0.004
    settings.max_ray_distance = 0.012
    settings.margin = 4
    if kind == "DIFFUSE":
        bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_selected_to_active=True)
    elif kind == "NORMAL":
        bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True)
    else:
        bpy.ops.object.bake(type="EMIT", use_selected_to_active=True)
    for s, mat in zip(head.material_slots, saved):
        s.material = mat
    img.filepath_raw = os.path.join(OUT, image_name + ".png")
    img.file_format = "PNG"
    img.save()
    log("baked", img.filepath_raw)
    return img


# A mask: white on the face, fading out down the neck (from the jaw to the collar).
mask_mat = bpy.data.materials.new("mask")
mask_mat.use_nodes = True
nt = mask_mat.node_tree
nt.nodes.clear()
out_node = nt.nodes.new("ShaderNodeOutputMaterial")
emit = nt.nodes.new("ShaderNodeEmission")
geo = nt.nodes.new("ShaderNodeNewGeometry")
sep = nt.nodes.new("ShaderNodeSeparateXYZ")
ramp = nt.nodes.new("ShaderNodeMapRange")
nt.links.new(geo.outputs["Position"], sep.inputs["Vector"])
nt.links.new(sep.outputs["Z"], ramp.inputs["Value"])
chin = float(np.min(dst[:, 2]))
# Where the ears begin across the head: just outside the outermost landmarks (the jaw line at
# the cheeks).
EAR_FROM = float(np.max(np.abs(dst[:, 0]))) + 0.004
ramp.inputs["From Min"].default_value = chin - 0.07
ramp.inputs["From Max"].default_value = chin - 0.01
ramp.inputs["To Min"].default_value = 0.0
ramp.inputs["To Max"].default_value = 1.0
# The ears are left to the player's own skin: the photographed head's ears are shaped and
# placed otherwise, and its hair lies over them (they came out black).
absx = nt.nodes.new("ShaderNodeMath")
absx.operation = "ABSOLUTE"
nt.links.new(sep.outputs["X"], absx.inputs[0])
ears = nt.nodes.new("ShaderNodeMapRange")
ears.inputs["From Min"].default_value = EAR_FROM
ears.inputs["From Max"].default_value = EAR_FROM + 0.008
ears.inputs["To Min"].default_value = 1.0
ears.inputs["To Max"].default_value = 0.0
nt.links.new(absx.outputs["Value"], ears.inputs["Value"])
both = nt.nodes.new("ShaderNodeMath")
both.operation = "MULTIPLY"
nt.links.new(ramp.outputs["Result"], both.inputs[0])
nt.links.new(ears.outputs["Result"], both.inputs[1])
nt.links.new(both.outputs["Value"], emit.inputs["Color"])
nt.links.new(emit.outputs["Emission"], out_node.inputs["Surface"])

albedo = bake_into("face_albedo", "DIFFUSE")
normal = bake_into("face_normal", "NORMAL", "Non-Color")
mask = bake_into("face_mask", "EMIT", "Non-Color", emit_mask=mask_mat)
log("done")
