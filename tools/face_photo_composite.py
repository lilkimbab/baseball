"""Finishes a face laid on by tools/blender/face_project.py: the photograph's own light taken out,
the face set into the base head (the sides, ears, neck and scalp every face shares) without a
seam, and the whole skin brought to this face's complexion.

    .tools/posevenv/bin/python -I tools/face_photo_composite.py <base skin.png> <name_photo.png> <name_weight.png> <out.png> <out.json>

- Light: a photograph carries the light it was taken in (a brighter side, a shaded cheek). Its
  broad and middling shading (a blur of about a twentieth of the face: a brow ridge's shade from a lamp above crossed the bridge of the nose as a dark band) is divided out and the base head's
  broad colour put in its place, at this face's own complexion: the photograph keeps its
  features and grain, the base its even, shadowless colour.
- Complexion: the base head and the body are brought to how light or dark the photograph's skin
  is (one gain, held within about a fifth: a photograph's colour is as much its light's;
  written to <out.json> as "body_gain" for the body's skin in the game).
- Where the photograph fades out (the edge of the face, the sides turning away), the two have the
  same broad colour already, so no line shows.
"""
import json
import sys

import numpy as np
from PIL import Image

base_path, photo_path, weight_path, out_path, json_path = sys.argv[1:6]
# How light the group's photographs are against their base, on the middle one (the group's
# median, from --measure runs): each face is lighter or darker than that, within about a sixth.
CENTRE = float(sys.argv[sys.argv.index("--centre") + 1]) if "--centre" in sys.argv else 1.0
MEASURE = "--measure" in sys.argv
base_img = Image.open(base_path).convert("RGB")
size = base_img.size


def load(path, mode="RGB"):
    img = Image.open(path).convert(mode)
    if img.size != size:
        img = img.resize(size, Image.LANCZOS)
    return np.asarray(img, dtype=np.float32) / 255.0


def linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1.0 / 2.4) - 0.055)


def blur(a, radius):
    h, w = a.shape[:2]
    small = (max(int(w / radius), 1), max(int(h / radius), 1))
    if a.ndim == 2:
        return np.asarray(Image.fromarray(np.ascontiguousarray(a)).resize(small, Image.BOX).resize((w, h), Image.BICUBIC), dtype=np.float32)
    return np.stack([blur(a[..., i], radius) for i in range(a.shape[2])], axis=-1)


base = linear(load(base_path))
photo = linear(load(photo_path))
weight = load(weight_path, "L")
core = weight > 0.85
# Near the face's edge (the temples, the jaw), hair and highlights of the photograph that are not
# skin are left out: their colour far from the face's own skin (a temple's lock came out as an
# orange smudge). Inside the face (brows, lips) everything is kept.
skin_core = core & (photo.max(axis=2) > 0.02)
if skin_core.sum() > 1000:
    ref = np.median(photo[skin_core], axis=0)
    ref_lum = float(ref @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32))
    plum = photo @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    off_lum = np.abs(np.log(np.maximum(plum, 1e-4) / max(ref_lum, 1e-4)))
    chroma = photo / np.maximum(plum[..., None], 1e-4)
    off_hue = np.abs(np.log(np.maximum(chroma, 1e-3) / np.maximum(ref / max(ref_lum, 1e-4), 1e-3))).max(axis=2)
    unlike = np.clip((off_lum - 0.5) / 0.5, 0.0, 1.0) + np.clip((off_hue - 0.35) / 0.35, 0.0, 1.0)
    edge = 1.0 - np.clip((weight - 0.6) / 0.35, 0.0, 1.0)
    weight = weight * (1.0 - np.clip(unlike, 0.0, 1.0) * edge)
if core.sum() < 1000:
    raise SystemExit("face_photo_composite: no face in %s" % photo_path)
# Skin only for the statistics (not the brows, the eyes' lashes, the lips' line, the nostrils).
lum = photo @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
skin = core & (lum > np.percentile(lum[core], 25))
tone_photo = np.median(photo[skin], axis=0)
tone_base = np.median(base[skin], axis=0)
# Only how light or dark the skin is, and within reason: a photograph's colour is as much its
# light's (a warm lamp, a cold shade) as the skin's, and the game gives each man his own
# complexion on top (SkinnedPuppet: tone).
luma = np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
ratio = (tone_photo @ luma) / max(float(tone_base @ luma), 1e-4)
if MEASURE:
    print("face_photo_composite: ratio %.4f" % ratio)
    sys.exit(0)
# (A photograph's exposure says less about the skin than it seems: the ratio softened.)
g = float(np.clip((ratio / CENTRE) ** 0.4, 0.88, 1.12))
gain = np.array([g, g, g], dtype=np.float32)

# The photograph's broad light out, the base's broad colour in (at this face's complexion).
face_px = np.sqrt(core.sum())
radius = max(face_px / 20.0, 4.0)
w3 = weight[..., None]
photo_low = blur(photo * w3, radius) / np.maximum(blur(np.repeat(w3, 3, axis=2), radius), 1e-3)
base_toned = base * gain
base_low = blur(base_toned, radius)
# Light and colour apart (a channel divided by itself where it is near nothing, the blue of a
# warm-lit nostril or eye corner, flared to purple): how much lighter or darker each point is
# than its surroundings, and how much redder or bluer, each held within what skin does.
lum_photo = np.maximum(photo @ luma, 1e-4)
lum_low = np.maximum(photo_low @ luma, 1e-4)
lighter = np.clip(lum_photo / lum_low, 0.12, 2.2)[..., None]
hue = (photo / lum_photo[..., None]) / np.maximum(photo_low / lum_low[..., None], 1e-3)
hue = np.clip(hue, 0.75, 1.3)
delit = base_low * lighter * hue
out = base_toned * (1.0 - w3) + delit * w3
Image.fromarray((srgb(out) * 255.0 + 0.5).astype(np.uint8)).save(out_path)
json.dump({"body_gain": [round(float(g), 4) for g in gain], "tone": [round(float(t), 4) for t in tone_photo]}, open(json_path, "w"))
print("face_photo_composite: %s gain %s" % (out_path, np.round(gain, 3)))
