"""Lays a face photograph (a made-up person: SFHQ, tools/face_sort.py) onto the player model's
head, in its own UV map, for a face of his own (the user, 2026-12-02: "every Korean player's
face different, and every one as real as the others").

The photograph shows the face from the front only; the sides of the head, the ears, the neck and
the scalp come from a base head made the same way for every face (a photographed head moved on
by tools/blender/face_transfer.py), so every face is finished alike.

1. The model's head is drawn from the front once and MediaPipe finds its 478 landmarks, cast back
   onto the mesh (kept in <out>/player_landmarks.json for the next photographs).
2. The photograph's landmarks (tools/face_landmarks.py) give the camera it was taken from (an
   affine camera, least squares, the points that disagree dropped) and how this face's features
   sit apart from the model's (a thin-plate spline in the picture).
3. Every vertex of the head gets the place in the photograph it is seen at; how much of the
   photograph it takes: facing the camera, inside the face's outline (feathered).
4. Baked into the model's UV map: <out>/<name>_photo.png (the photograph laid on) and
   <out>/<name>_weight.png (how much of it to use). tools/face_photo_composite.py finishes it.

    blender -b --python tools/blender/face_project.py -- <player.glb> <out folder> <photo> [photo...] [--size 4096]
"""
import json
import math
import os
import subprocess
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ARGS = sys.argv[sys.argv.index("--") + 1:]
SIZE = int(ARGS[ARGS.index("--size") + 1]) if "--size" in ARGS else 4096
ARGS = [a for i, a in enumerate(ARGS) if a != "--size" and (i == 0 or ARGS[i - 1] != "--size")]
PLAYER, OUT, PHOTOS = ARGS[0], ARGS[1], ARGS[2:]
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PYTHON = os.path.join(ROOT, ".tools", "posevenv", "bin", "python")
MODEL = os.path.join(ROOT, ".tools", "models", "face_landmarker.task")
os.makedirs(OUT, exist_ok=True)
# MediaPipe's eye openings and the inside of the lips, in order round each: the photograph's
# eyes (the white, the iris) and teeth are not laid on the lids and lips (they left white and
# coloured specks at the corners), the base head's are.
LEFT_EYE = [33, 7, 163, 144, 145, 153, 154, 155, 133, 173, 157, 158, 159, 160, 161, 246]
RIGHT_EYE = [263, 249, 390, 373, 374, 380, 381, 382, 362, 398, 384, 385, 386, 387, 388, 466]
LIPS_INSIDE = [78, 95, 88, 178, 87, 14, 317, 402, 318, 324, 308, 415, 310, 311, 312, 13, 82, 81, 80, 191]
# The brows (their upper edges): above them the forehead is the base head's (a photograph's hair
# often lies over it).
BROWS = [70, 63, 105, 66, 107, 336, 296, 334, 293, 300]
# MediaPipe's face outline (FACE_OVAL), in order round the face.
OVAL = [10, 338, 297, 332, 284, 251, 389, 356, 454, 323, 361, 288, 397, 365, 379, 378, 400, 377, 152,
        148, 176, 149, 150, 136, 172, 58, 132, 93, 234, 127, 162, 21, 54, 103, 67, 109]


def log(*words):
    print("face_project:", *words, flush=True)


def landmarks(images, json_path):
    subprocess.run([PYTHON, "-I", os.path.join(ROOT, "tools", "face_landmarks.py"), MODEL, json_path, *images], check=True)
    return json.load(open(json_path))


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
bpy.ops.import_scene.gltf(filepath=PLAYER)
bpy.data.objects["PlayerRig"].data.pose_position = "REST"
body = bpy.data.objects["Body"]
face_parts = [bpy.data.objects[n] for n in ("Eyes", "Eyebrows", "Eyelashes") if n in bpy.data.objects]
for o in list(scene.objects):
    if o.type == "MESH" and o not in (body, *face_parts):
        bpy.data.objects.remove(o, do_unlink=True)
body.data.uv_layers.active = body.data.uv_layers["UVMap"]
world = body.matrix_world
verts = np.array([tuple(world @ v.co) for v in body.data.vertices])
normals = np.array([tuple((world.to_3x3() @ v.normal).normalized()) for v in body.data.vertices])
top = verts[:, 2].max()

# --- The model's own landmarks (once) ---
cache = os.path.join(OUT, "player_landmarks.json")
if os.path.exists(cache):
    player_lm = [None if p is None else np.array(p) for p in json.load(open(cache))]
else:
    head = verts[(verts[:, 2] > top - 0.27) & (np.abs(verts[:, 0]) < 0.14)]
    lo, hi = head.min(0), head.max(0)
    centre, span = (lo + hi) * 0.5, float(hi[2] - lo[2]) * 1.05
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "FLAT"
    scene.display.shading.color_type = "TEXTURE"
    scene.render.resolution_x = scene.render.resolution_y = 1024
    cam = bpy.data.objects.new("FrontCam", bpy.data.cameras.new("FrontCam"))
    scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = span
    cam.location = (centre[0], centre[1] - 2.0, centre[2])
    cam.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    scene.camera = cam
    shot = os.path.join(OUT, "player_front.png")
    scene.render.filepath = shot
    bpy.ops.render.render(write_still=True)
    found = landmarks([shot], os.path.join(OUT, "player_landmarks_2d.json"))[shot]
    tree = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    inv = world.inverted()
    player_lm = []
    for x, y, _z in found:
        origin = Vector((centre[0] + (x - 0.5) * span, centre[1] - 2.0, centre[2] + (0.5 - y) * span))
        hit = tree.ray_cast(inv @ origin, (inv.to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized(), 4.0)
        player_lm.append(None if hit[0] is None else np.array(tuple(world @ hit[0])))
    json.dump([None if p is None else p.tolist() for p in player_lm], open(cache, "w"))
log("player landmarks", sum(p is not None for p in player_lm))

# The head's vertices only (the rest of the body never sees the photograph).
head_ids = np.nonzero((verts[:, 2] > top - 0.3) & (np.abs(verts[:, 0]) < 0.16))[0]


def tps_fit(src, dst, smooth=1e-6):
    """A thin-plate spline in the plane from src to dst (n x 2)."""
    n = len(src)
    r = np.linalg.norm(src[:, None, :] - src[None, :, :], axis=2)
    k = np.where(r > 0, r * r * np.log(np.maximum(r, 1e-12)), 0.0) + np.eye(n) * smooth
    p = np.hstack([np.ones((n, 1)), src])
    a = np.zeros((n + 3, n + 3))
    a[:n, :n] = k
    a[:n, n:] = p
    a[n:, :n] = p.T
    b = np.zeros((n + 3, 2))
    b[:n] = dst
    return src, np.linalg.solve(a, b)


def tps_apply(fit, q):
    src, coef = fit
    n = len(src)
    r = np.linalg.norm(q[:, None, :] - src[None, :, :], axis=2)
    k = np.where(r > 0, r * r * np.log(np.maximum(r, 1e-12)), 0.0)
    return k @ coef[:n] + np.hstack([np.ones((len(q), 1)), q]) @ coef[n:]


def inside_distance(points, polygon):
    """Signed distance from each point to a closed polygon's edge (positive inside)."""
    a = polygon
    b = np.roll(polygon, -1, axis=0)
    d = np.full(len(points), np.inf)
    inside = np.zeros(len(points), dtype=bool)
    for i in range(len(a)):
        ab = b[i] - a[i]
        t = np.clip(((points - a[i]) @ ab) / max(ab @ ab, 1e-12), 0.0, 1.0)
        d = np.minimum(d, np.linalg.norm(points - (a[i] + t[:, None] * ab), axis=1))
        crosses = ((a[i][1] > points[:, 1]) != (b[i][1] > points[:, 1])) & (
            points[:, 0] < (b[i][0] - a[i][0]) * (points[:, 1] - a[i][1]) / (b[i][1] - a[i][1] + 1e-12) + a[i][0])
        inside ^= crosses
    return np.where(inside, d, -d)


photo_lm = landmarks(PHOTOS, os.path.join(OUT, "photo_landmarks.json"))
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 1
summary = {}
for photo in PHOTOS:
    name = os.path.splitext(os.path.basename(photo))[0]
    found = photo_lm.get(photo) or []
    if len(found) < 468:
        log(name, "no face found")
        continue
    pts2 = np.array([[x, y] for x, y, _ in found[:468]])
    pairs = [(player_lm[i], pts2[i]) for i in range(468) if player_lm[i] is not None]
    x3 = np.array([p for p, _ in pairs])
    y2 = np.array([q for _, q in pairs])
    ids = np.array([i for i in range(468) if player_lm[i] is not None])
    # The camera (affine), twice: the second time without the points that disagree.
    keep = np.ones(len(x3), dtype=bool)
    for _ in range(2):
        a = np.hstack([x3[keep], np.ones((keep.sum(), 1))])
        cam, *_ = np.linalg.lstsq(a, y2[keep], rcond=None)
        miss = np.linalg.norm(np.hstack([x3, np.ones((len(x3), 1))]) @ cam - y2, axis=1)
        keep = miss < max(3.0 * np.median(miss), 0.004)
    projected = np.hstack([x3, np.ones((len(x3), 1))]) @ cam
    fit = tps_fit(projected[keep], y2[keep])
    # Which way the camera looked (toward the face): across the camera's two rows.
    look = np.cross(cam[:3, 0], cam[:3, 1])
    look /= np.linalg.norm(look)
    if look[1] > 0.0:
        look = -look
    yaw = math.degrees(math.atan2(look[0], -look[1]))
    pitch = math.degrees(math.asin(np.clip(look[2], -1, 1)))
    # Every head vertex: where it is in the photograph, and how much of it to take.
    hv = verts[head_ids]
    at = tps_apply(fit, np.hstack([hv, np.ones((len(hv), 1))]) @ cam)
    facing = np.clip((normals[head_ids] @ look - 0.35) / 0.35, 0.0, 1.0)
    outline = pts2[OVAL]
    centre = outline.mean(0)
    # (The outline a little inside its points: their own edge is the hair and the background.)
    outline = centre + (outline - centre) * 0.94
    feather = 0.035
    inside = np.clip(inside_distance(at, outline) / feather, 0.0, 1.0)
    holes = np.ones(len(at))
    for poly, grow in ((LEFT_EYE, 1.25), (RIGHT_EYE, 1.25), (LIPS_INSIDE, 1.15)):
        ring = pts2[poly]
        mid = ring.mean(0)
        ring = mid + (ring - mid) * grow
        holes = np.minimum(holes, np.clip(-inside_distance(at, ring) / 0.01, 0.0, 1.0))
    brow = pts2[BROWS][:, 1].mean()
    forehead = np.clip((at[:, 1] - (brow - 0.075)) / 0.045, 0.0, 1.0)
    weight = np.zeros(len(verts))
    weight[head_ids] = facing * inside * holes * forehead
    uv_photo = np.zeros((len(verts), 2))
    uv_photo[head_ids] = at
    # Into the mesh: a UV map of the photograph's places (Blender's v from the bottom), and the
    # weight as a colour.
    mesh = body.data
    layer = mesh.uv_layers.get("Photo") or mesh.uv_layers.new(name="Photo")
    mesh.uv_layers.active = mesh.uv_layers["UVMap"]
    loop_verts = np.zeros(len(mesh.loops), dtype=np.int64)
    mesh.loops.foreach_get("vertex_index", loop_verts)
    uvs = np.stack([uv_photo[loop_verts, 0], 1.0 - uv_photo[loop_verts, 1]], axis=1)
    layer.data.foreach_set("uv", uvs.ravel())
    attr = mesh.color_attributes.get("Weight") or mesh.color_attributes.new("Weight", "FLOAT_COLOR", "POINT")
    cols = np.repeat(weight[:, None], 4, axis=1)
    cols[:, 3] = 1.0
    attr.data.foreach_set("color", cols.ravel())

    def bake(label, emission):
        img = bpy.data.images.new("%s_%s" % (name, label), SIZE, SIZE, alpha=False)
        img.colorspace_settings.name = "sRGB" if label == "photo" else "Non-Color"
        mat = bpy.data.materials.new("bake_" + label)
        mat.use_nodes = True
        nt = mat.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        emit = nt.nodes.new("ShaderNodeEmission")
        nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
        emission(nt, emit)
        target = nt.nodes.new("ShaderNodeTexImage")
        target.image = img
        nt.nodes.active = target
        mesh.materials.clear()
        mesh.materials.append(mat)
        bpy.ops.object.select_all(action="DESELECT")
        body.select_set(True)
        bpy.context.view_layer.objects.active = body
        scene.render.bake.margin = 6
        bpy.ops.object.bake(type="EMIT")
        img.filepath_raw = os.path.join(OUT, "%s_%s.png" % (name, label))
        img.file_format = "PNG"
        img.save()
        bpy.data.images.remove(img)

    def photo_colour(nt, emit):
        uvmap = nt.nodes.new("ShaderNodeUVMap")
        uvmap.uv_map = "Photo"
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(photo, check_existing=True)
        tex.extension = "EXTEND"
        nt.links.new(uvmap.outputs["UV"], tex.inputs["Vector"])
        nt.links.new(tex.outputs["Color"], emit.inputs["Color"])

    def weight_colour(nt, emit):
        attr_node = nt.nodes.new("ShaderNodeAttribute")
        attr_node.attribute_name = "Weight"
        nt.links.new(attr_node.outputs["Color"], emit.inputs["Color"])

    bake("photo", photo_colour)
    bake("weight", weight_colour)
    summary[name] = {"yaw": round(yaw, 1), "pitch": round(pitch, 1), "landmarks": int(keep.sum())}
    log(name, "yaw %.1f pitch %.1f, %d landmarks" % (yaw, pitch, int(keep.sum())))
json.dump(summary, open(os.path.join(OUT, "projected.json"), "w"), indent=1)
