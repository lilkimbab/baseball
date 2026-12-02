"""Writes the pairs of the model's edges that meet round the neck, one on the head's island of the
UV map and one on the body's (the same place in the mesh), for tools/face_seam.py; and beside them
(neck_seam_body.json) the body's triangles round the neck — each corner's UV and height — for its
evening of the neck's shade, and (neck_seam_rect.json) every triangle in the head's part of the
map, so that what it paints round the head's island stays off the others there.

    .tools/blender-5.3.0/blender -b --python tools/blender/neck_seam.py -- game/assets/characters/player_base.glb build/face/neck_seam.json
"""
import bpy, bmesh, sys, json
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=sys.argv[-2])
body = [o for o in bpy.data.objects if o.type == 'MESH' and o.name.startswith('Body')][0]
bm = bmesh.new(); bm.from_mesh(body.data)
uv = bm.loops.layers.uv.active
RECT = (0.632, 0.172, 0.368, 0.746)
def in_head(u, v):   # Godot UV (v down)
    return RECT[0] <= u <= RECT[0] + RECT[2] and RECT[1] <= v <= RECT[1] + RECT[3]
ends = []
for e in bm.edges:
    if not e.is_boundary:
        continue
    f = e.link_faces[0]
    a, b = e.verts
    ua = [l[uv].uv.copy() for l in f.loops if l.vert == a][0]
    ub = [l[uv].uv.copy() for l in f.loops if l.vert == b][0]
    ends.append((a.co.copy(), b.co.copy(), (ua.x, 1.0 - ua.y), (ub.x, 1.0 - ub.y)))
# Pair the head's boundary edges with the body's at the same place.
pairs = []
for i, (pa, pb, ua, ub) in enumerate(ends):
    if not (in_head(*ua) and in_head(*ub)):
        continue
    for (qa, qb, va, vb) in ends:
        if in_head(*va) or in_head(*vb):
            continue
        if (pa - qa).length < 1e-4 and (pb - qb).length < 1e-4:
            pairs.append([ua, ub, va, vb, [pa.x, pa.y, pa.z]]); break
        if (pa - qb).length < 1e-4 and (pb - qa).length < 1e-4:
            pairs.append([ua, ub, vb, va, [pa.x, pa.y, pa.z]]); break
json.dump(pairs, open(sys.argv[-1], 'w'))
print("SEAM pairs", len(pairs))
# The body's island round the neck (the top of the map's middle: u 0.2..0.55, v under 0.2): its
# triangles, each corner's UV (Godot's, v down) and height (m).
tris = []
for f in bm.faces:
    corners = [((l[uv].uv.x, 1.0 - l[uv].uv.y), l.vert.co.z) for l in f.loops]
    if any(in_head(*q) for q, _ in corners):
        continue
    cu = sum(q[0] for q, _ in corners) / len(corners)
    cv = sum(q[1] for q, _ in corners) / len(corners)
    if not (0.2 < cu < 0.55 and cv < 0.2):
        continue
    for i in range(1, len(corners) - 1):
        tri = [corners[0], corners[i], corners[i + 1]]
        tris.append([[q[0], q[1], z] for q, z in tri])
json.dump(tris, open(sys.argv[-1].replace(".json", "_body.json"), "w"))
print("SEAM body triangles", len(tris))
# Every triangle with a corner in the head's part of the map (the head's island and the small ones
# beside it): each corner's UV and height.
rect_tris = []
for f in bm.faces:
    q = [(l[uv].uv.x, 1.0 - l[uv].uv.y, l.vert.co.z) for l in f.loops]
    if not any(in_head(c[0], c[1]) for c in q):
        continue
    for i in range(1, len(q) - 1):
        rect_tris.append([q[0], q[i], q[i + 1]])
json.dump(rect_tris, open(sys.argv[-1].replace(".json", "_rect.json"), "w"))
print("SEAM rect triangles", len(rect_tris))
