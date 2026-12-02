"""Clears the hair painted on the nape and behind the ears of the head textures (the user,
2026-12-02, seen from behind: a dirty smudge on the back of the neck). The bases were moved from
Rocketbox's photo heads, whose own short hair is painted down the back of the neck; in the game the
hair is a mesh of its own, and under it that painting showed as a dark, patchy band. Where the
painting is much darker than the skin round it (and only in the corners of the head's map that are
the nape and the backs of the ears), it is filled with the skin about it — its colour from the
clean skin nearby, its grain copied from clean skin a little way off — and feathered in.

    .tools/posevenv/bin/python -I tools/face_nape.py [--dry out_dir] [--mask head_islands.png] files...

Each file is a face (the head's part of the skin texture, faces.json "rect") or a base (the whole
skin texture, its head part cleared). With --dry the results go to out_dir instead.

With --mask (the model's UV islands over the head's part of the map: build/face/head_islands.png,
the Body mesh's triangles rasterised), the hair is taken only from the head's own skin and its
edge is also padded: the texels just outside it take the colour just
inside it. Unpadded, the map's background bled into the edge where the head meets the neck (the
texture is mipmapped) and drew a brown line round the back of the neck.
"""
import os
import sys

import cv2
import numpy as np

RECT = (0.632, 0.172, 0.368, 0.746)
# The ears on the head's part of the map, from the model (its triangles standing out from the side
# of the head, rasterised and widened: build/face/head_ears.png); their folds are dark and are not hair.
EARS = "build/face/head_ears.png"


def EARS_MASK(h, w):
    m = cv2.imread(EARS, cv2.IMREAD_GRAYSCALE)
    return cv2.resize(m, (w, h), interpolation=cv2.INTER_NEAREST) > 127


def clean(head, island=None):
    """head: float32 BGR 0..1, the head's part of the map (x across, y down); island: 1 where the
    head's own skin is (the rest is the map's bare background, a flat lighter tan: let into the
    fill, it left a pale patch down the side of the neck)."""
    h, w = head.shape[:2]
    skin = np.ones((h, w), np.float32) if island is None else island.astype(np.float32)
    lum = head @ np.array([0.114, 0.587, 0.299], np.float32)
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    u, v = xs / w, ys / h
    # The nape and the backs of the ears: the two corners on the neck's side of the map.
    # (The map is symmetric about v 0.456, the mouth's line; the ears themselves are left alone,
    # their folds are dark too; so is the inside of the mouth, painted at the foot of the map.)
    ears = EARS_MASK(h, w)
    corner = ((u > 0.38) & ((v < 0.3) | ((v > 0.612) & ((v < 0.88) | (u > 0.62)))) & ~ears).astype(np.float32)
    corner = cv2.GaussianBlur(corner, (0, 0), 8)
    # The skin about it: a broad local level, with dark pixels left out of it.
    level = cv2.GaussianBlur(lum * skin, (0, 0), 40) / np.maximum(cv2.GaussianBlur(skin, (0, 0), 40), 1e-3)
    for _ in range(2):
        keep = (lum > level * 0.8).astype(np.float32) * skin
        level = cv2.GaussianBlur(lum * keep, (0, 0), 40) / np.maximum(cv2.GaussianBlur(keep, (0, 0), 40), 1e-3)
    # (By the island's edge the local level is mostly the hair itself: never below most of the
    # head's skin.)
    level = np.maximum(level, np.median(lum[skin > 0]) * 0.85)
    dark = ((lum < level * 0.72) & (corner > 0) & (skin > 0)).astype(np.uint8)
    # Hair is a field of strands: join them up, drop specks, and take a margin round them.
    dark = cv2.morphologyEx(dark, cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8))
    count, labels, stats, _ = cv2.connectedComponentsWithStats(dark)
    for i in range(1, count):
        if stats[i, cv2.CC_STAT_AREA] < 0.0004 * h * w:
            dark[labels == i] = 0
    mask = cv2.dilate(dark, np.ones((15, 15), np.uint8)).astype(np.float32)
    mask = cv2.GaussianBlur(mask, (0, 0), 6) * corner
    mask = np.clip(mask * 1.4, 0.0, 1.0)
    if mask.max() <= 0.0:
        return head, 0.0
    # The colour: the clean skin round it, spread in.
    source = (1.0 - mask) * skin
    clear = (1.0 - mask)[..., None]
    fill = cv2.GaussianBlur(head * source[..., None], (0, 0), 22) / np.maximum(cv2.GaussianBlur(source, (0, 0), 22)[..., None], 1e-3)
    fill = np.where(clear > 0.97, head, fill)
    # The grain: the fine detail of a patch of clean skin on the crown (the left of the map),
    # laid over and over.
    fine = head - cv2.GaussianBlur(head, (0, 0), 3)
    patch = fine[int(0.34 * h):int(0.58 * h), int(0.06 * w):int(0.28 * w)]
    reps = (h // patch.shape[0] + 1, w // patch.shape[1] + 1, 1)
    grain = np.tile(patch, reps)[:h, :w]
    patched = fill + grain * 0.8
    m = mask[..., None]
    return np.clip(head * (1.0 - m) + patched * m, 0.0, 1.0), float(mask.mean())


def neck_rim(img):
    """The body's edge round the neck (the top of the torso's island, u 0.2..0.6 and v 0..0.12 of
    the whole map) came out of the move with a dark rim baked along it: a brown line round the
    neck where it meets the head. It is filled in from the skin beside it."""
    h, w = img.shape[:2]
    y1, x0, x1 = int(0.12 * h), int(0.2 * w), int(0.6 * w)
    part = img[:y1, x0:x1]
    lum = part @ np.array([0.114, 0.587, 0.299], np.float32)
    level = cv2.GaussianBlur(lum, (0, 0), 12)
    for _ in range(2):
        keep = (lum > level * 0.92).astype(np.float32)
        level = cv2.GaussianBlur(lum * keep, (0, 0), 12) / np.maximum(cv2.GaussianBlur(keep, (0, 0), 12), 1e-3)
    dark = (lum < level * 0.9).astype(np.uint8)
    dark = cv2.morphologyEx(dark, cv2.MORPH_OPEN, np.ones((2, 2), np.uint8))
    mask = cv2.GaussianBlur(cv2.dilate(dark, np.ones((5, 5), np.uint8)).astype(np.float32), (0, 0), 1.5)
    mask = np.clip(mask * 1.5, 0.0, 1.0)
    clear = 1.0 - mask
    # Filled from the torso's own skin: the map's bare background beside it (flat, the colour of
    # its top-left corner) is left out.
    bare_colour = part[2, 2]
    grey = lum * 255.0
    flat = cv2.blur((grey - cv2.blur(grey, (5, 5))) ** 2, (5, 5)) < 4.0
    bare = flat & (np.abs(part - bare_colour).sum(axis=2) < 0.05)
    source = clear * (~bare).astype(np.float32)
    fill = cv2.GaussianBlur(part * source[..., None], (0, 0), 6) / np.maximum(cv2.GaussianBlur(source, (0, 0), 6)[..., None], 1e-3)
    fine = part - cv2.GaussianBlur(part, (0, 0), 2)
    out = part * (1.0 - mask[..., None]) + (fill + fine * 0.5 * clear[..., None]) * mask[..., None]
    img[:y1, x0:x1] = np.clip(out, 0.0, 1.0)
    return float(mask.mean())


def pad(head, island):
    """Spreads the colour just inside the head's edge out past it (island: 1 inside, 0 outside)."""
    inner = cv2.erode(island, np.ones((5, 5), np.uint8)).astype(np.float32)
    out = head.copy()
    known = inner.copy()
    filled = head * inner[..., None]
    for radius in (2, 4, 8, 16, 32):
        blur = cv2.GaussianBlur(filled, (0, 0), radius)
        weight = cv2.GaussianBlur(known, (0, 0), radius)
        spread = blur / np.maximum(weight[..., None], 1e-4)
        take = (known < 0.5) & (weight > 0.02)
        filled[take] = spread[take]
        known[take] = 1.0
    # The island's own texels as they were, but for a dark rim along its edge (baked there: a
    # brown line round the neck), which takes the colour just inside. (Replacing the whole edge
    # drew a pale line down every cut inside the head's map instead.)
    lum = head @ np.array([0.114, 0.587, 0.299], np.float32)
    spread_lum = filled @ np.array([0.114, 0.587, 0.299], np.float32)
    rim = (island > 0) & (inner < 0.5) & (lum < spread_lum * 0.88)
    rim = cv2.dilate(rim.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool) & (island > 0) & (inner < 0.5)
    keep = (island.astype(np.float32) * (~rim).astype(np.float32))[..., None]
    # Outside the islands within 10 texels: the spread colour; the islands as they were.
    # (The islands are the model's own — the hands' and the mouth's too — so all else near them is
    # bare map, hair painted off the head's edge included.)
    near = cv2.dilate(island, np.ones((21, 21), np.uint8)).astype(np.float32)[..., None]
    out = head * keep + filled * (1.0 - keep)
    return out * near + head * (1.0 - near)


def head_island(mask_path, shape):
    """The model's own UV islands over the head's part of the map (white where a face of the mesh
    is painted), at this image's size. Made from the model's UVs: the Body mesh's triangles
    rasterised over RECT (build/face/head_islands.png, 768 x 1536)."""
    crop = cv2.imread(mask_path, cv2.IMREAD_GRAYSCALE)
    crop = cv2.resize(crop, (shape[1], shape[0]), interpolation=cv2.INTER_AREA)
    return (crop > 127).astype(np.uint8)


def main():
    args = sys.argv[1:]
    out_dir = None
    mask_path = None
    while args and args[0].startswith("--"):
        if args[0] == "--dry":
            out_dir = args[1]
            os.makedirs(out_dir, exist_ok=True)
        elif args[0] == "--mask":
            mask_path = args[1]
        args = args[2:]
    for path in args:
        img = cv2.imread(path, cv2.IMREAD_COLOR).astype(np.float32) / 255.0
        H, W = img.shape[:2]
        base = os.path.basename(path).startswith("base_")
        if base:
            x0, y0 = round(RECT[0] * W), round(RECT[1] * H)
            x1, y1 = round((RECT[0] + RECT[2]) * W), round((RECT[1] + RECT[3]) * H)
            island = head_island(mask_path, img[y0:y1, x0:x1].shape) if mask_path else None
            head, share = clean(img[y0:y1, x0:x1].copy(), island)
            if mask_path:
                head = pad(head, island)
            img[y0:y1, x0:x1] = head
            rim = neck_rim(img)
            print("face_nape: %s neck rim %.2f%%" % (os.path.basename(path), rim * 100.0))
        else:
            island = head_island(mask_path, img.shape) if mask_path else None
            img, share = clean(img, island)
            if mask_path:
                img = pad(img, island)
        target = os.path.join(out_dir, os.path.basename(path)) if out_dir else path
        cv2.imwrite(target, np.round(img * 255.0).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 92])
        print("face_nape: %s %.1f%% cleared" % (os.path.basename(path), share * 100.0))


main()
