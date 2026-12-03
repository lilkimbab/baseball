"""Builds the equipment to real sizes: fielder's glove, catcher's mitt, bat and ball.

    blender -b --python tools/blender/make_props.py -- game/assets/props

Sizes follow the playing rules and common equipment:
  ball   circumference 9 to 9 1/4 in  -> diameter 73.2 mm
  bat    33.5 in long, barrel 2.61 in at most, handle about 1 in  -> 0.851 m, 66 mm, 25 mm
  glove  12 in from heel to the tip of the index finger (a pitcher's or infielder's glove)
  mitt   catcher's mitt, 33 in pattern  -> about 0.33 m tall and 0.27 m wide

Gloves are modelled for the left hand in the hand's own frame, which is how the game places
them: origin at the knuckle of the middle finger, X across the palm (the thumb is at -X),
Y along the fingers, Z out of the palm. A hand is about 0.107 m from wrist to that knuckle
and 0.09 m from there to the fingertips, so a 12 in glove reaches some 0.11 m past them.

Shapes are built from overlapping rounded blobs that a voxel remesh fuses into one skin.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "props"
BALL_RADIUS = 0.0366
BAT_LENGTH = 0.851


def hand_to_blender(x, y, z):
    """Hand frame (across, along the fingers, out of the palm) to Blender axes, chosen so that
    the glTF exporter's Y-up conversion gives the hand frame back."""
    return Vector((x, -z, y))


def blob(bm, centre, radii):
    """An ellipsoid given in the hand frame."""
    matrix = Matrix.Translation(hand_to_blender(*centre)) @ Matrix.Diagonal((radii[0], radii[2], radii[1], 1.0))
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=1.0, matrix=matrix)


def tube(bm, start, end, r0, r1, flat=1.0, steps=7):
    """A row of blobs from start to end; flat < 1 thins it through the palm."""
    for i in range(steps + 1):
        f = i / steps
        centre = [start[k] + (end[k] - start[k]) * f for k in range(3)]
        r = r0 + (r1 - r0) * f
        blob(bm, centre, (r, r, r * flat))


def new_object(name, bm):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def fused(name, bm, pocket, length, voxel=0.0045, keep=0.22):
    """Fuses the blobs, presses the pocket in, smooths, and scales to the stated length."""
    rough = new_object(name + "Rough", bm)
    remesh = rough.modifiers.new("Fuse", 'REMESH')
    remesh.mode = 'VOXEL'
    remesh.voxel_size = voxel
    cutter = None
    if pocket:
        ball = bmesh.new()
        blob(ball, pocket[0], (pocket[1],) * 3)
        cutter = new_object(name + "Pocket", ball)
        cut = rough.modifiers.new("Pocket", 'BOOLEAN')
        cut.operation = 'DIFFERENCE'
        cut.object = cutter
    smooth = rough.modifiers.new("Smooth", 'SMOOTH')
    smooth.factor = 0.7
    smooth.iterations = 10
    thin = rough.modifiers.new("Thin", 'DECIMATE')
    thin.ratio = keep
    mesh = bpy.data.meshes.new_from_object(rough.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    mesh.name = name
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    # Heel at the wrist, tip at the stated length: scale about the origin (the knuckle).
    zs = [v.co.z for v in mesh.vertices]
    scale = length / (max(zs) - min(zs))
    for v in mesh.vertices:
        v.co *= scale
    obj = bpy.data.objects.new(name, mesh)
    obj["scale"] = scale
    bpy.context.scene.collection.objects.link(obj)
    bpy.data.objects.remove(rough)
    if cutter:
        bpy.data.objects.remove(cutter)
    print("make_props: %s  %d faces, %.3f m long, %.3f m wide, %.3f m deep" % (
        name, len(mesh.polygons), length,
        (max(v.co.x for v in mesh.vertices) - min(v.co.x for v in mesh.vertices)),
        (max(v.co.y for v in mesh.vertices) - min(v.co.y for v in mesh.vertices))))
    return obj


def material(name, colour, roughness):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*colour, 1.0)
    shader.inputs["Roughness"].default_value = roughness
    return mat


def laces(name, paths, scale, on=None, radius=0.0034):
    """Leather laces along `paths` (lists of hand-frame points), as one mesh: round cords swept
    along each path, scaled with the glove they are threaded through and, given the glove `on`,
    laid on its surface (each point every few millimetres put on the nearest leather, half sunk
    into it: drawn on the straight lines between the points they stood off it like wires)."""
    from mathutils.bvhtree import BVHTree
    tree = None
    if on is not None:
        tree = BVHTree.FromObject(on, bpy.context.evaluated_depsgraph_get())
    curve = bpy.data.curves.new(name, 'CURVE')
    curve.dimensions = '3D'
    curve.bevel_depth = radius * scale
    curve.bevel_resolution = 2
    for path in paths:
        points = []
        for a, b in zip(path, path[1:]):
            pa = hand_to_blender(*a) * scale
            pb = hand_to_blender(*b) * scale
            n = max(int((pb - pa).length / 0.004), 1)
            for i in range(n):
                points.append(pa.lerp(pb, i / n))
        points.append(hand_to_blender(*path[-1]) * scale)
        if tree is not None:
            laid = []
            for p in points:
                hit, normal, _, _ = tree.find_nearest(p)
                if hit is not None:
                    # (Outward: the side the point was on.)
                    if (p - hit).dot(normal) < 0.0:
                        normal = -normal
                    p = hit + normal * radius * scale * 0.55
                laid.append(p)
            points = laid
        spline = curve.splines.new('POLY')
        spline.points.add(len(points) - 1)
        for i, p in enumerate(points):
            spline.points[i].co = (*p, 1.0)
    obj = bpy.data.objects.new(name, curve)
    bpy.context.scene.collection.objects.link(obj)
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(obj)
    out = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(out)
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    return out


def join(base, extra):
    """Joins `extra` into `base`, each keeping its own material."""
    bpy.ops.object.select_all(action='DESELECT')
    base.select_set(True)
    extra.select_set(True)
    bpy.context.view_layer.objects.active = base
    bpy.ops.object.join()
    return base


# A 12 inch glove's parts in the hand frame (m): the four finger stalls (index .. little) from
# the knuckles to their tips, curling in toward the pocket, each (base, middle, tip, radius).
STALLS = (((-0.045, -0.004, 0.0), (-0.046, 0.095, 0.011), (-0.046, 0.168, 0.044), 0.0185),
          ((-0.015, -0.002, 0.0), (-0.015, 0.1, 0.012), (-0.015, 0.175, 0.046), 0.0185),
          ((0.015, -0.004, 0.0), (0.015, 0.095, 0.012), (0.016, 0.166, 0.044), 0.018),
          ((0.044, -0.01, 0.0), (0.046, 0.085, 0.011), (0.047, 0.15, 0.04), 0.0175))
THUMB = ((-0.068, -0.078, 0.004), (-0.097, -0.005, 0.016), (-0.107, 0.07, 0.034), (-0.104, 0.112, 0.05))


def curve_points(a, b, c, n):
    """n+1 points on the quadratic curve from a through (about) b to c."""
    out = []
    for i in range(n + 1):
        t = i / n
        out.append(tuple((1 - t) ** 2 * a[k] + 2 * (1 - t) * t * (2 * b[k] - 0.5 * (a[k] + c[k])) + t * t * c[k] for k in range(3)))
    return out


def glove_body_padded(bm, s=1.0):
    """A padded fielder's glove (the user, 2026-12-04: "투수 글러브 퀄리티 제대로 업그레이드"; the
    one before was a thin plate with stubs of fingers, a centimetre thick from the side): a
    padded back and palm round the hand, four round finger stalls sewn side by side (they
    touch, so a groove runs between each two) that curl in at the tips, a thumb curling in
    over the pocket, a closed two-piece web between thumb and index finger (a pitcher hides
    his grip), the rolled heel, the welted edge down the little finger's side and a wrist
    strap across the back. `s` lengthens the fingers, thumb and web (an outfielder's)."""
    blob(bm, (0.0, -0.035, -0.012), (0.074, 0.088, 0.027))                       # padded back
    blob(bm, (-0.004, -0.05, 0.012), (0.066, 0.064, 0.018))                      # palm lining
    tube(bm, (-0.062, -0.106, 0.006), (0.061, -0.11, 0.004), 0.025, 0.024, 0.85, steps=20)  # heel roll
    for base, mid, tip, r in STALLS:
        tip = (tip[0], tip[1] * s, tip[2])
        mid = (mid[0], mid[1] * s, mid[2])
        for i, p in enumerate(curve_points(base, mid, tip, 28)):
            f = i / 28
            blob(bm, p, (r * (1.0 - 0.04 * f), r, r * 0.72))
        blob(bm, tip, (r * 0.98, r * 1.05, r * 0.72))
    tube(bm, (0.064, -0.075, 0.004), (0.065, 0.07 * s, 0.01), 0.012, 0.011, 0.9, steps=24)  # welt, little-finger side
    thumb = [(p[0], p[1] * (s if p[1] > 0 else 1.0), p[2]) for p in THUMB]
    pts = curve_points(thumb[0], thumb[1], thumb[2], 20) + curve_points(thumb[2], thumb[2], thumb[3], 8)[1:]
    for i, p in enumerate(pts):
        r = 0.023 - 0.007 * i / (len(pts) - 1)
        blob(bm, p, (r, r, r * 0.85))
    for k in range(22):                                                          # closed web
        y = (0.03 + 0.133 * k / 21.0) * s
        blob(bm, (-0.079 - 0.004 * (k / 21.0), y, 0.034 + 0.012 * (k / 21.0)), (0.027, 0.012, 0.0075))
    tube(bm, (-0.04, -0.082, -0.036), (0.04, -0.082, -0.034), 0.013, 0.013, 0.42, steps=16)  # wrist strap
    blob(bm, (0.0, -0.088, -0.044), (0.024, 0.012, 0.004))                       # its patch


def glove_laces(s=1.0):
    """The laces of glove_body_padded: over the finger tips from stall to stall, round the web
    and across it, down the thumb's inner edge, and round the heel."""
    paths = []
    tips = []
    for base, mid, tip, r in STALLS:
        t = (tip[0], tip[1] * s + r * 0.9, tip[2] + 0.004)
        tips.append(t)
    # Over the tips and dipping between them, as a finger lacing does.
    over = []
    for i, t in enumerate(tips):
        over.append(t)
        if i + 1 < len(tips):
            n = tips[i + 1]
            over.append(((t[0] + n[0]) * 0.5, (t[1] + n[1]) * 0.5 - 0.012, (t[2] + n[2]) * 0.5 - 0.004))
    paths.append(over)
    # Each tip's loop over its end, front to back.
    for t in tips:
        paths.append([(t[0], t[1] - 0.012, t[2] + 0.016), (t[0], t[1] + 0.003, t[2]), (t[0], t[1] - 0.012, t[2] - 0.018)])
    # Round the web's top and down its inner edge; three across it.
    web_top = 0.03 + 0.019 * 7
    paths.append([(-0.104, 0.112 * s, 0.056), (-0.093, web_top * s + 0.012, 0.054), (-0.068, web_top * s + 0.008, 0.052), (-0.055, 0.158 * s, 0.05)])
    for y in (0.06, 0.09, 0.12):
        paths.append([(-0.101, y * s, 0.044 + 0.1 * (y - 0.06)), (-0.079, y * s, 0.043 + 0.1 * (y - 0.06)), (-0.058, y * s, 0.032 + 0.1 * (y - 0.06))])
    paths.append([(-0.09, -0.02, 0.036), (-0.098, 0.03 * s, 0.045), (-0.101, 0.08 * s, 0.054)])
    # Round the heel: loops over the roll.
    for x in (-0.05, -0.025, 0.0, 0.025, 0.05):
        paths.append([(x, -0.1, 0.032), (x, -0.128, 0.006), (x, -0.105, -0.022)])
    return paths


def make_padded_glove(name, s, pocket, length):
    bm = bmesh.new()
    glove_body_padded(bm, s)
    glove = fused(name, bm, pocket, length, voxel=0.0032, keep=0.3)
    glove.data.materials.append(material("Leather", (0.33, 0.18, 0.08), 0.6))
    cords = laces(name + "Laces", glove_laces(s), glove["scale"], glove)
    cords.data.materials.append(material("Lace", (0.72, 0.52, 0.3), 0.6))
    glove = join(glove, cords)
    # The stated length over everything, the laces over the tips included.
    zs = [v.co.z for v in glove.data.vertices]
    k = length / (max(zs) - min(zs))
    for v in glove.data.vertices:
        v.co *= k
    print("make_props: %s with laces, %d faces, %.3f m long" % (name, len(glove.data.polygons), length))
    return glove


def glove_body(bm, s=1.0, web_top=0.175):
    """A fielder's glove's shape, `s` times the 12 inch one's length past the palm. The finger
    stalls lie side by side and touch, nearly parallel, their tips cupped in toward the pocket;
    the thumb runs up the side of the pocket alongside the index finger; the web is a thin
    laced panel from the thumb to the index finger, up near the tips. (It was four sausage
    fingers fanned out with a stub of a thumb out to the side, like a hand in a rubber glove:
    the user, 2026-12-04, "투수 글러브 모양을 좀 더 리얼하게".)"""
    blob(bm, (0.0, -0.045, 0.0), (0.07, 0.072, 0.027))                          # palm and back of the hand
    stalls = ((-0.036, -0.044, 0.198, 0.016), (-0.012, -0.013, 0.205, 0.016),
              (0.012, 0.017, 0.197, 0.016), (0.035, 0.045, 0.177, 0.0155))       # index .. little
    for x0, x1, y1, r in stalls:
        mid = ((x0 + x1) * 0.5, y1 * 0.6 * s, 0.018)
        tube(bm, (x0, 0.0, 0.0), mid, r + 0.0025, r + 0.001, 0.72, steps=6)
        tube(bm, mid, (x1, y1 * s, 0.05), r + 0.001, r - 0.002, 0.72, steps=5)
    tube(bm, (-0.056, -0.07, 0.004), (-0.088, 0.05, 0.03), 0.023, 0.02, 0.75, steps=6)        # thumb
    tube(bm, (-0.088, 0.05, 0.03), (-0.096, 0.125 * s, 0.048), 0.02, 0.016, 0.75, steps=5)
    for y in (0.06, 0.09, 0.12, 0.15, web_top):                                 # web
        blob(bm, (-0.074, y * s, 0.04 + 0.03 * (y - 0.06)), (0.026, 0.022, 0.009))
    tube(bm, (-0.06, -0.097, 0.012), (0.058, -0.097, 0.012), 0.021, 0.021)      # rolled heel


def make_glove():
    """A 12 inch fielder's glove (a pitcher's or an infielder's): glove_body_padded, the pocket
    pressed in where a caught ball sits (SkinnedPuppet.POCKET)."""
    return make_padded_glove("Glove", 1.0, ((-0.03, 0.05, 0.07), 0.046), 0.305)


def make_outfield_glove():
    """An outfielder's glove: 12.75 inches, longer finger stalls and a deeper web than an
    infielder's 12 inch one, for reach."""
    return make_padded_glove("OutfieldGlove", 1.08, ((-0.03, 0.055, 0.07), 0.048), 0.324)


def make_first_base_mitt():
    """A first baseman's mitt: 12.5 inches long, no separate fingers, a long scoop with a
    wide web, palm no wider than 8 inches."""
    bm = bmesh.new()
    blob(bm, (0.0, 0.02, -0.004), (0.085, 0.15, 0.022))
    for i in range(14):
        a = math.tau * i / 14
        blob(bm, (math.cos(a) * 0.08, 0.03 + math.sin(a) * 0.145, 0.018), (0.028, 0.03, 0.028))
    tube(bm, (-0.045, -0.105, 0.0), (0.045, -0.105, 0.0), 0.026, 0.026, 0.8)
    mitt = fused("FirstBaseMitt", bm, ((-0.005, 0.06, 0.09), 0.075), 0.3175, keep=0.2)
    mitt.data.materials.append(material("Leather", (0.33, 0.18, 0.08), 0.6))
    return mitt


def make_mitt():
    """A catcher's mitt: a thick padded rim round a deep pocket, with no separate fingers; the
    rim one even roll (thicker at the thumb and the heel), a web across the gap between the
    thumb and the fingers, the crease it folds on across the heel."""
    bm = bmesh.new()
    blob(bm, (-0.01, 0.04, -0.008), (0.112, 0.132, 0.02))                   # back and pocket floor
    for i in range(54):                                                     # padded rim
        a = math.tau * i / 54
        # Thicker down the thumb side and round the heel; a notch where the web is.
        thick = 0.031 + 0.006 * max(math.cos(a - math.radians(200.0)), 0.0) + 0.004 * max(math.cos(a - math.radians(270.0)), 0.0)
        if abs(math.atan2(math.sin(a - math.radians(128.0)), math.cos(a - math.radians(128.0)))) < math.radians(13.0):
            thick *= 0.55
        blob(bm, (-0.01 + math.cos(a) * 0.106, 0.04 + math.sin(a) * 0.13, 0.018), (thick, thick, thick * 0.92))
    # The web: a flat panel inside the rim at the notch.
    blob(bm, (-0.01 + math.cos(math.radians(128.0)) * 0.082, 0.04 + math.sin(math.radians(128.0)) * 0.1, 0.012), (0.034, 0.04, 0.009))
    tube(bm, (-0.05, -0.1, 0.0), (0.05, -0.1, 0.0), 0.03, 0.03, 0.8)        # heel, where the hand goes in
    mitt = fused("Mitt", bm, ((-0.012, 0.05, 0.1), 0.085), 0.33, voxel=0.0036, keep=0.2)
    mitt.data.materials.append(material("Leather", (0.3, 0.17, 0.08), 0.78))
    return mitt


def make_bat():
    """A wooden bat turned from its profile: knob, thin handle, taper, barrel, rounded end.
    It lies along the up axis, centred, with the knob at the bottom."""
    profile = [  # distance from the knob end, radius (m)
        (0.000, 0.000), (0.000, 0.021), (0.004, 0.0252), (0.014, 0.0252), (0.022, 0.017), (0.034, 0.0127),
        (0.20, 0.0125), (0.30, 0.0132), (0.40, 0.0158), (0.48, 0.0198), (0.56, 0.0255), (0.63, 0.0305),
        (0.70, 0.0328), (0.80, 0.0331), (0.832, 0.0318), (0.845, 0.026), (0.851, 0.014), (0.851, 0.000),
    ]
    sides = 20
    bm = bmesh.new()
    rings = []
    for along, radius in profile:
        z = along - BAT_LENGTH * 0.5
        if radius == 0.0:
            rings.append([bm.verts.new((0.0, 0.0, z))])
        else:
            rings.append([bm.verts.new((math.cos(math.tau * k / sides) * radius, math.sin(math.tau * k / sides) * radius, z)) for k in range(sides)])
    for lower, upper in zip(rings, rings[1:]):
        for k in range(sides):
            j = (k + 1) % sides
            if len(lower) == 1:
                bm.faces.new((lower[0], upper[j], upper[k]))
            elif len(upper) == 1:
                bm.faces.new((lower[k], lower[j], upper[0]))
            else:
                bm.faces.new((lower[k], lower[j], upper[j], upper[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for face in bm.faces:
        face.smooth = True
    bat = new_object("Bat", bm)
    bat.data.materials.append(material("Wood", (0.72, 0.55, 0.34), 0.45))
    print("make_props: Bat  %d faces, %.3f m long, barrel %.1f mm, handle %.1f mm" % (len(bat.data.polygons), BAT_LENGTH, 66.2, 25.0))
    return bat


def make_ball_texture(path, width=1024, height=512):
    """White leather with the two-piece cover's seam and its red stitches, as a picture that
    wraps round a sphere (longitude across, latitude down)."""
    # The seam is one closed curve on the sphere. This form stays exactly on the unit sphere.
    a, b = 0.7, 0.3
    c = 2.0 * math.sqrt(a * b)
    t = np.linspace(0.0, math.tau, 1440, endpoint=False)
    curve = np.stack([a * np.cos(t) + b * np.cos(3 * t), c * np.sin(2 * t), a * np.sin(t) - b * np.sin(3 * t)], axis=1)
    step = np.linalg.norm(np.roll(curve, -1, axis=0) - curve, axis=1)
    along_mm = np.cumsum(step) * BALL_RADIUS * 1000.0

    lon = (np.arange(width) + 0.5) / width * math.tau
    pixels = np.empty((height, width, 4), dtype=np.float32)
    leather = np.array([0.93, 0.92, 0.88, 1.0], dtype=np.float32)
    thread = np.array([0.72, 0.07, 0.07, 1.0], dtype=np.float32)
    crease = np.array([0.70, 0.69, 0.65, 1.0], dtype=np.float32)
    for row in range(height):
        lat = math.pi * 0.5 - (row + 0.5) / height * math.pi
        points = np.stack([math.cos(lat) * np.cos(lon), np.full(width, math.sin(lat)), math.cos(lat) * np.sin(lon)], axis=1)
        dots = points @ curve.T
        nearest = dots.argmax(axis=1)
        away_mm = np.arccos(np.clip(dots.max(axis=1), -1.0, 1.0)) * BALL_RADIUS * 1000.0
        line = np.tile(leather, (width, 1))
        # Stitches: short red threads either side of the seam, 108 pairs round the ball.
        stitch = (away_mm > 0.5) & (away_mm < 4.2) & ((along_mm[nearest] % (along_mm[-1] / 108.0)) < along_mm[-1] / 108.0 * 0.42)
        line[stitch] = thread
        line[away_mm <= 0.5] = crease
        pixels[height - 1 - row] = line  # image rows run bottom to top
    image = bpy.data.images.new("Ball", width, height, alpha=False)
    image.pixels.foreach_set(pixels.ravel())
    image.filepath_raw = path
    image.file_format = 'PNG'
    image.save()
    bpy.data.images.remove(image)
    print("make_props: ball texture", path)


def export(obj, name):
    for other in bpy.context.scene.objects:
        other.select_set(other == obj)
    bpy.context.view_layer.objects.active = obj
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=False,
                              export_yup=True, export_skins=False, export_animations=False, export_morph=False)
    print("make_props: wrote", path)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    export(make_glove(), "glove")
    export(make_mitt(), "mitt")
    export(make_outfield_glove(), "outfield_glove")
    export(make_first_base_mitt(), "first_base_mitt")
    export(make_bat(), "bat")
    make_ball_texture(os.path.join(os.path.abspath(OUT), "ball.png"))


main()
