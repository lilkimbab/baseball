"""Matches each player's head to his body where they meet round the neck (the user, 2026-12-02:
"the neck is two colours and there is a black line — a mess"). The head (the face photograph set
into its part of the map) and the body (the group's base skin, times the face's own skin gain in
the game) are two textures; at the seam round the neck their colours did not meet, and the head's
edge carried a dark rim.

For each face: along the seam (pairs of the model's edges at the same place, one on the head's
island and one on the body's: build/face/neck_seam.json), the body's colour as the game draws it
(base x gain) over the head's, a little in from the edge on each side; smoothed round the neck;
then near the seam the head's colour is replaced by the body's (fully at the seam, so the two meet
exactly; a ratio could not lift the hair painted black along the nape), easing back to its own up
the neck, its fine grain kept; and the rim at its very edge is painted over from just inside. The
group's base first has its neck evened (even_neck): the shade baked into it under the seam taken
out, its island's edge filled from inside.

    .tools/posevenv/bin/python -I tools/face_seam.py [--dry out_dir] [--regain] faces.json faces...

--regain first brings each face's skin gain (the body's tone in the game, faces.json) most of the
way to the head's own complexion, measured at the neck, and writes faces.json.

neck_seam.json: [[head uv a, head uv b, body uv a, body uv b, position], ...] in Godot's UV
(v down); neck_seam_body.json: the body's triangles round the neck, [[u, v, height] x 3, ...]; both
made from the model by tools/blender/neck_seam.py.
"""
import json
import math
import os
import sys

import cv2
import numpy as np

RECT = (0.632, 0.172, 0.368, 0.746)
SEAM = "build/face/neck_seam.json"
SEAM_BODY = "build/face/neck_seam_body.json"
SEAM_RECT = "build/face/neck_seam_rect.json"
# The body's neck (heights, m): its broad colour above the collar brought, from the first height
# fully by the second, to one colour — its own, the median between these two.
NECK_EVEN = (1.41, 1.44)
NECK_REF = (1.44, 1.53)
ISLANDS = "build/face/head_islands.png"
EARS = "build/face/head_ears.png"
# How far up the neck (head texels) the head is brought to the body's colour, and how far in
# from the edges the two are read.
REACH = 110.0
# Up to here (head texels from the seam) the neck's broad shade is lifted (lighter where it is
# darker than the skin round it), without an edge.
LIFT_REACH = 300.0
REACH_BACK = 240.0
# Along the seam the body's colour is blended over this many head texels (a Gaussian's width);
# by this far up the neck it is one colour.
SEAM_BLEND = 10.0
NECK_ONE = 60.0
INSET_HEAD = 5.0
INSET_BODY = 6.0
RIM = 4
# How far the body's tone is brought to the head's (by --regain).
REGAIN = 0.85


def to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1.0 / 2.4) - 0.055)


def sample(img, x, y):
    h, w = img.shape[:2]
    x = min(max(x, 0.0), w - 1.001)
    y = min(max(y, 0.0), h - 1.001)
    x0, y0 = int(x), int(y)
    fx, fy = x - x0, y - y0
    a = img[y0, x0] * (1 - fx) + img[y0, x0 + 1] * fx
    b = img[y0 + 1, x0] * (1 - fx) + img[y0 + 1, x0 + 1] * fx
    return a * (1 - fy) + b * fy


def local_mean(img, x, y, r=2):
    h, w = img.shape[:2]
    x0, x1 = max(int(x) - r, 0), min(int(x) + r + 1, w)
    y0, y1 = max(int(y) - r, 0), min(int(y) + r + 1, h)
    return img[y0:y1, x0:x1].reshape(-1, 3).mean(axis=0)


def neck_pairs():
    pairs = json.load(open(SEAM))
    # The neck's loop: its body side at the top of the map (the hands' and the lips' seams lie in the
    # head's part of the map too).
    return [p for p in pairs if 1.5 < p[4][2] < 1.63 and p[2][1] < 0.12 and p[3][1] < 0.12]


def head_px(uv, shape):
    h, w = shape[:2]
    return np.array([(uv[0] - RECT[0]) / RECT[2] * w, (uv[1] - RECT[1]) / RECT[3] * h])


def neck_ratio(head_srgb, base_srgb, gain, island, pairs):
    """How much lighter the body's neck is than the head's (luminance, the median round the
    seam), as the game draws them now."""
    head = to_linear(head_srgb)
    base = to_linear(base_srgb) * np.array(gain[::-1], np.float32)
    bh, bw = base.shape[:2]
    grey = cv2.cvtColor((base_srgb * 255.0).astype(np.uint8), cv2.COLOR_BGR2GRAY).astype(np.float32)
    busy = cv2.blur((grey - cv2.blur(grey, (5, 5))) ** 2, (5, 5))
    lum = np.array([0.0722, 0.7152, 0.2126], np.float32)
    ratios = []
    for p in pairs:
        ha, hb = head_px(p[0], head.shape), head_px(p[1], head.shape)
        hp = (ha + hb) * 0.5
        hn = np.array([-(hb - ha)[1], (hb - ha)[0]])
        hn /= max(np.linalg.norm(hn), 1e-6)
        probe = hp + hn * 12.0
        if island[int(min(max(probe[1], 0), island.shape[0] - 1)), int(min(max(probe[0], 0), island.shape[1] - 1))] == 0:
            hn = -hn
        ba = np.array([p[2][0] * bw, p[2][1] * bh])
        bb = np.array([p[3][0] * bw, p[3][1] * bh])
        bp = (ba + bb) * 0.5
        bn = np.array([-(bb - ba)[1], (bb - ba)[0]])
        bn /= max(np.linalg.norm(bn), 1e-6)
        p1, p2 = bp + bn * 12.0, bp - bn * 12.0
        def busy_at(q):
            return busy[int(min(max(q[1], 0), bh - 1)), int(min(max(q[0], 0), bw - 1))]
        bq = p1 if busy_at(p1) >= busy_at(p2) else p2
        # (Read well in from the edges, where the head is its photograph's own skin.)
        hc = float(local_mean(head, *(hp + hn * 12.0), r=3) @ lum)
        bc = float(local_mean(base, *bq, r=3) @ lum)
        if hc > 0.05:
            ratios.append(bc / hc)
    return float(np.median(ratios)) if ratios else 1.0


_OCCUPIED = {}


def occupied(shape):
    """Every texel of the head's crop that some triangle of the model uses (its island and the
    small ones beside it), at this size."""
    key = shape[:2]
    if key not in _OCCUPIED:
        h, w = key
        out = np.zeros((h, w), np.uint8)
        for tri in json.load(open(SEAM_RECT)):
            pts = np.array([[(c[0] - RECT[0]) / RECT[2] * w, (c[1] - RECT[1]) / RECT[3] * h] for c in tri])
            cv2.fillConvexPoly(out, np.round(pts * 4).astype(np.int32), 1, lineType=cv2.LINE_8, shift=2)
        _OCCUPIED[key] = out
    return _OCCUPIED[key]


def match(head_srgb, base_srgb, gain, island, pairs):
    """head_srgb, base_srgb: float32 BGR 0..1 (the head's crop, the whole base map)."""
    head = to_linear(head_srgb)
    base = to_linear(base_srgb) * np.array(gain[::-1], np.float32)
    bh, bw = base.shape[:2]
    grey = cv2.cvtColor((base_srgb * 255.0).astype(np.uint8), cv2.COLOR_BGR2GRAY).astype(np.float32)
    busy = cv2.blur((grey - cv2.blur(grey, (5, 5))) ** 2, (5, 5))
    points, ratios, angles, body_colours = [], [], [], []
    for p in pairs:
        ha, hb = head_px(p[0], head.shape), head_px(p[1], head.shape)
        ba = np.array([p[2][0] * bw, p[2][1] * bh])
        bb = np.array([p[3][0] * bw, p[3][1] * bh])
        for t in (0.25, 0.5, 0.75):
            hp = ha + (hb - ha) * t
            bp = ba + (bb - ba) * t
            # In from each edge: the head's side is where its island is; the body's, where its
            # texture is busy (its own skin), not the flat bare map.
            hn = np.array([-(hb - ha)[1], (hb - ha)[0]])
            hn /= max(np.linalg.norm(hn), 1e-6)
            probe = hp + hn * INSET_HEAD
            if island[int(min(max(probe[1], 0), island.shape[0] - 1)), int(min(max(probe[0], 0), island.shape[1] - 1))] == 0:
                hn = -hn
            bn = np.array([-(bb - ba)[1], (bb - ba)[0]])
            bn /= max(np.linalg.norm(bn), 1e-6)
            p1, p2 = bp + bn * INSET_BODY, bp - bn * INSET_BODY
            def busy_at(q):
                return busy[int(min(max(q[1], 0), bh - 1)), int(min(max(q[0], 0), bw - 1))]
            bq = p1 if busy_at(p1) >= busy_at(p2) else p2
            hc = local_mean(head, *(hp + hn * INSET_HEAD))
            bc = local_mean(base, *bq)
            body_colours.append(bc)
            points.append(hp)
            ratios.append(np.clip(bc / np.maximum(hc, 1e-4), 0.55, 1.8))
            angles.append(math.atan2(p[4][0], p[4][1]))
    if not points:
        return head_srgb, 0.0
    # Smoothed round the neck (each point by its neighbours in angle).
    order = np.argsort(angles)
    pts = np.array(points)[order]
    rat = np.array(ratios)[order]
    n = len(rat)
    k = 5
    smooth = np.array([np.median(rat[[(i + j) % n for j in range(-k, k + 1)]], axis=0) for i in range(n)])
    # The colour the body has at each seam point (as the game draws it), smoothed round the neck.
    body_at = np.array(body_colours)[order]
    body_smooth = np.array([np.median(body_at[[(i + j) % n for j in range(-k, k + 1)]], axis=0) for i in range(n)])
    # The seam drawn as its line (drawn as dots, the rim was left in dashes), each piece in the
    # body's colour at its nearest sample.
    h, w = head.shape[:2]
    seeds = np.full((h, w), 255, np.uint8)
    line_colour = np.zeros((h, w, 3), np.float32)
    line_mask = np.zeros((h, w), np.float32)
    for p in pairs:
        ha, hb = head_px(p[0], head.shape), head_px(p[1], head.shape)
        for t in np.linspace(0.0, 1.0, 9):
            q = ha + (hb - ha) * t
            x, y = int(round(q[0])), int(round(q[1]))
            if 0 <= x < w and 0 <= y < h:
                nearest_sample = int(np.argmin(((pts - q) ** 2).sum(axis=1)))
                cv2.circle(seeds, (x, y), 1, 0, -1)
                cv2.circle(line_colour, (x, y), 1, [float(c) for c in body_smooth[nearest_sample]], -1)
                cv2.circle(line_mask, (x, y), 1, 1.0, -1)
    dist = cv2.distanceTransform(seeds, cv2.DIST_L2, 5)
    # The colour the head is brought to: at the seam the body's own there, its colours along the
    # seam blended into one another (so the two meet exactly); up the neck one colour, the body's
    # round the whole neck. (Each texel had taken its nearest seam point's colour all the way up:
    # the neck was drawn in patches with straight edges, each a little lighter or darker than the
    # next — a brown patch down the side of the neck, the user, 2026-12-02.)
    along = cv2.GaussianBlur(line_colour, (0, 0), SEAM_BLEND)
    weight_along = cv2.GaussianBlur(line_mask, (0, 0), SEAM_BLEND)
    whole = np.median(body_smooth, axis=0).astype(np.float32)
    along = np.where(weight_along[..., None] > 1e-4, along / np.maximum(weight_along, 1e-4)[..., None], whole)
    up = np.clip((dist - 4.0) / (NECK_ONE - 4.0), 0.0, 1.0)
    up = up * up * (3.0 - 2.0 * up)
    field = along * (1.0 - up[..., None]) + whole * up[..., None]
    # Near the seam the head's own colour is replaced by the body's — fully at the seam, so the
    # two meet exactly (a ratio could not lift the hair painted black along the nape) — easing
    # back to the head's own colour up the neck. Further up at the back (the nape's corners of
    # the map, cut in several pieces there): the cuts' two sides each took their own colour and
    # showed as pale lines; brought to the one colour of the neck, they meet.
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    v = ys / h
    # (The back and the sides of the neck: the map's corners down to the ears' level, where the
    # base had shade and hair painted; the front, under the jaw, keeps the photograph's own shade.)
    back = np.clip(np.maximum((0.36 - v) / 0.05, (v - 0.552) / 0.05), 0.0, 1.0)
    back = cv2.GaussianBlur(back, (0, 0), 12)
    reach = REACH + (REACH_BACK - REACH) * back
    # Whole up to six tenths of the way, then easing out: the photograph's shade under the jaw
    # (a brown patch down the side of the neck, its edge where the photograph was faded in) is
    # taken over too; the neck's shape is the light's and the shade's in the game.
    weight = np.clip((reach - dist) / (0.6 * reach), 0.0, 1.0)
    weight = (weight * weight * (3.0 - 2.0 * weight)) * (island > 0)
    # (Never over the ears: their own colours and folds.)
    ears = cv2.resize(cv2.imread(EARS, cv2.IMREAD_GRAYSCALE), (w, h), interpolation=cv2.INTER_NEAREST).astype(np.float32) / 255.0
    ears = cv2.GaussianBlur(ears, (0, 0), 6)
    weight = weight * (1.0 - ears)
    # The edge itself and the bare map beyond it are the body's colour outright: the head's last
    # texels were baked dark, and the margin beyond them had been padded from them — read with the
    # edge as the texture is filtered and mipmapped, they drew a thin dark line round the neck.
    edge_band = ((dist < RIM + 1.0) & (island > 0)) | ((dist < 24.0) & (island == 0))
    weight = np.where(edge_band, 1.0, weight)
    # The grain: the head's own, softened (its larger marks — the hair's leavings, the cuts'
    # lines — are not grain).
    low = cv2.GaussianBlur(head, (0, 0), 6)
    grain = np.clip(head / np.maximum(low, 1e-4), 0.92, 1.08)
    # (Brought to one on average — held at its ends it came out a little dark where the hair had
    # been, and the edge, drawn without it, showed as a pale line round the nape — and fainter
    # at the back, where it is the strands of the hair taken off: they showed as a faint net.)
    grain = grain / np.maximum(cv2.GaussianBlur(grain, (0, 0), 8), 1e-4)
    grain = 1.0 + (np.clip(grain, 0.92, 1.08) - 1.0) * (1.0 - 0.7 * back)[..., None]
    target = field * np.where(edge_band[..., None], 1.0, grain)
    out = head * (1.0 - weight[..., None]) + target * weight[..., None]
    # Above that, the broad shade of the neck lifted (the photograph's shadow under the jaw came
    # down the side of the neck as a brown patch): where the skin is darker than the skin round it
    # at a hand's scale, it is brought most of the way up, smoothly, fading out by LIFT_REACH.
    lum_w = np.array([0.0722, 0.7152, 0.2126], np.float32)
    skin_w = (island > 0).astype(np.float32)
    lum = (out @ lum_w) * skin_w
    near = cv2.GaussianBlur(lum, (0, 0), 10) / np.maximum(cv2.GaussianBlur(skin_w, (0, 0), 10), 1e-3)
    broad = cv2.GaussianBlur(lum, (0, 0), 45) / np.maximum(cv2.GaussianBlur(skin_w, (0, 0), 45), 1e-3)
    lift = np.clip(broad / np.maximum(near, 1e-4), 1.0, 1.7) ** 0.8
    band = np.clip((LIFT_REACH - dist) / (0.4 * LIFT_REACH), 0.0, 1.0) * skin_w
    band = band * band * (3.0 - 2.0 * band)
    # (The front and the sides under the jaw only: at the back are the ears, whose folds are shade.)
    band = band * (1.0 - back) * (1.0 - ears)
    out = out * (1.0 + (lift - 1.0) * band)[..., None]
    # The bare map round the island (beyond its cuts as well as beyond the seam) in the island's
    # new colours: it had been padded from the old ones, and read with the edge as the texture
    # is filtered and mipmapped it drew the cuts on the nape as pale lines.
    inside = (island > 0).astype(np.float32)
    # (Not over the other islands beside it: the inside of the mouth, the eyes' corners.)
    # (The model's own outline of the head's island runs a texel or two outside the mask's: those
    # are the head's.)
    others = (occupied(island.shape) > 0) & (cv2.dilate(island, np.ones((3, 3), np.uint8), iterations=5) == 0)
    margin = (cv2.dilate(island, np.ones((3, 3), np.uint8), iterations=20) > 0) & (island == 0) & ~edge_band & ~others
    fill = None
    for sigma in (12.0, 5.0, 2.0):
        a = cv2.GaussianBlur(out * inside[..., None], (0, 0), sigma)
        n = cv2.GaussianBlur(inside, (0, 0), sigma)
        here = a / np.maximum(n, 1e-6)[..., None]
        fill = here if fill is None else np.where((n > 0.05)[..., None], here, fill)
    out[margin] = fill[margin]
    out = to_srgb(out)
    out8 = np.round(out * 255.0).astype(np.uint8)
    return out8.astype(np.float32) / 255.0, float(np.abs(smooth - 1.0).mean())


def neck_map(shape, tris):
    """The body's island round the neck on a map of this size: where it is (0/1) and the height
    (m) of each texel on the model, from its triangles (build/face/neck_seam_body.json)."""
    h, w = shape[:2]
    where = np.zeros((h, w), np.float32)
    height = np.zeros((h, w), np.float32)
    for tri in tris:
        p = np.array([[c[0] * w, c[1] * h] for c in tri], np.float64)
        z = np.array([c[2] for c in tri], np.float64)
        x0, y0 = int(np.floor(p[:, 0].min())), int(np.floor(p[:, 1].min()))
        x1, y1 = int(np.ceil(p[:, 0].max())) + 1, int(np.ceil(p[:, 1].max())) + 1
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, w), min(y1, h)
        if x1 <= x0 or y1 <= y0:
            continue
        ys, xs = np.mgrid[y0:y1, x0:x1].astype(np.float64) + 0.5
        d = (p[1, 1] - p[2, 1]) * (p[0, 0] - p[2, 0]) + (p[2, 0] - p[1, 0]) * (p[0, 1] - p[2, 1])
        if abs(d) < 1e-12:
            continue
        a = ((p[1, 1] - p[2, 1]) * (xs - p[2, 0]) + (p[2, 0] - p[1, 0]) * (ys - p[2, 1])) / d
        b = ((p[2, 1] - p[0, 1]) * (xs - p[2, 0]) + (p[0, 0] - p[2, 0]) * (ys - p[2, 1])) / d
        c = 1.0 - a - b
        inside = (a >= -0.02) & (b >= -0.02) & (c >= -0.02)
        where[y0:y1, x0:x1][inside] = 1.0
        height[y0:y1, x0:x1][inside] = (a * z[0] + b * z[1] + c * z[2])[inside]
    return where, height


def even_neck(base_srgb, tris):
    """The body's neck as the game lights it (the user, 2026-12-02: "the neck is two colours"): the
    base skin's neck, under the seam, had the photographed head's shade baked into it — a darker
    brown band, its sides straight, that showed down the side of the neck under the ear. Its
    broad colour is brought to the neck's own lower down (its grain kept), and the island's edge
    and the bare map beyond it (its last texels baked dark: read with the edge as the texture is
    filtered and mipmapped, a line round the neck) are filled from just inside."""
    lin = to_linear(base_srgb)
    where, height = neck_map(lin.shape, tris)
    def spread(img, weight, sigma):
        return cv2.GaussianBlur(img * weight[..., None], (0, 0), sigma), cv2.GaussianBlur(weight, (0, 0), sigma)
    # (Read from in from its edge: its last texels are baked dark, and taken in, the broad colour
    # beside them was read too dark and lifted too far, yellow.)
    inner = cv2.erode(where, np.ones((3, 3), np.uint8), iterations=4)
    a, n = spread(lin, inner, 14)
    low = a / np.maximum(n, 1e-4)[..., None]
    # One colour for the whole neck (its shape is the light's and the shade's in the game): a
    # colour read from lower down and spread up it had kept the band's edge, and the baked
    # highlight down the throat and the shade at its sides showed as lighter and darker bands
    # across the neck (the user, 2026-12-02).
    below = where * (height > NECK_REF[0]) * (height < NECK_REF[1])
    ref = np.median(low[below > 0], axis=0).astype(np.float32)
    # The broad colour replaced by the neck's own lower down, the grain kept (as a ratio to the
    # broad colour, held to an eighth either way: a ratio of the colours themselves, held where the
    # band was darkest, left it yellow there).
    grain = np.clip(lin / np.maximum(low, 1e-4), 0.88, 1.12)
    up = np.clip((height - NECK_EVEN[0]) / (NECK_EVEN[1] - NECK_EVEN[0]), 0.0, 1.0)
    up = up * up * (3.0 - 2.0 * up) * cv2.GaussianBlur(where, (0, 0), 1.5)
    out = lin * (1.0 - up[..., None]) + ref * grain * up[..., None]
    edge = (cv2.dilate(where, np.ones((3, 3), np.uint8), iterations=24) > 0) & (inner == 0)
    # (Near the edge from the texels just inside; further out, where those are few, wider.)
    fill = None
    for sigma in (20.0, 8.0, 3.0):
        a, n = spread(out, inner, sigma)
        here = a / np.maximum(n, 1e-6)[..., None]
        fill = here if fill is None else np.where((n > 0.05)[..., None], here, fill)
    out[edge] = fill[edge]
    return to_srgb(out)


def main():
    args = sys.argv[1:]
    out_dir = None
    regain = False
    while args and args[0].startswith("--"):
        if args[0] == "--dry":
            out_dir = args[1]
            os.makedirs(out_dir, exist_ok=True)
            args = args[2:]
        elif args[0] == "--regain":
            regain = True
            args = args[1:]
    index = json.load(open(args[0]))
    faces = {f["id"]: f for f in index["faces"]}
    pairs = neck_pairs()
    body_tris = json.load(open(SEAM_BODY))
    island_full = cv2.imread(ISLANDS, cv2.IMREAD_GRAYSCALE)
    folder = os.path.dirname(args[0])
    bases = {}
    for path in args[1:]:
        key = os.path.splitext(os.path.basename(path))[0]
        if key not in faces:
            continue
        face = faces[key]
        group = face["group"]
        if group not in bases:
            base_path = os.path.join(folder, index["bases"][group])
            bases[group] = even_neck(cv2.imread(base_path, cv2.IMREAD_COLOR).astype(np.float32) / 255.0, body_tris)
            target = os.path.join(out_dir, os.path.basename(base_path)) if out_dir else base_path
            cv2.imwrite(target, np.round(bases[group] * 255.0).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 92])
        head = cv2.imread(path, cv2.IMREAD_COLOR).astype(np.float32) / 255.0
        island = (cv2.resize(island_full, (head.shape[1], head.shape[0]), interpolation=cv2.INTER_AREA) > 127).astype(np.uint8)
        gain = face.get("gain", [1.0, 1.0, 1.0])
        if regain:
            # The body brought most of the way to the head's own complexion (its skin gain, the
            # whole body's tone): a man with a darker face has darker arms; what is left of the
            # difference is eased in up the neck below.
            ratio = neck_ratio(head, bases[group], gain, island, pairs)
            k = min(max((1.0 / ratio) ** REGAIN, 0.6), 1.4)
            gain = [round(min(max(g * k, 0.55), 1.3), 4) for g in gain]
            face["gain"] = gain
        out, change = match(head, bases[group], gain, island, pairs)
        target = os.path.join(out_dir, os.path.basename(path)) if out_dir else path
        cv2.imwrite(target, np.round(out * 255.0).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 92])
        print("face_seam: %s %s gain %s, %.1f%% off on average" % (key, group, gain[0], change * 100.0))
    if regain:
        index_out = os.path.join(out_dir, "faces.json") if out_dir else args[0]
        with open(index_out, "w") as f:
            json.dump(index, f, indent=1)


main()
