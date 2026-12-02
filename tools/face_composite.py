"""Lays a face baked by tools/blender/face_transfer.py into the player's skin texture without a
seam (the user, 2026-12-02: "what matters most is that it does not look pasted on").

    .tools/posevenv/bin/python -I tools/face_composite.py <skin.png> <face_albedo.png> <face_mask.png> <skin_detail.png> <out.png> <body_out.png>

- The photographed face is brought to the body's skin colour: one gain per channel, from the
  two over the cheeks and the neck (linear light), so the face and the arms are one man's.
- Across the neck, where the face fades into the body, the broad colour is the body's and the
  fine grain the face's (the two split by a blur, the coarse part blended first), so no line
  shows where one skin ends; inside the face it is the face's own throughout.
- Where the face's mesh missed (inside the ears), the body's skin stays.
"""
import sys

import numpy as np
from PIL import Image

skin_path, face_path, mask_path, detail_path, out_path, body_out = sys.argv[1:7]
# How far the complexion goes toward the face's own (1: the body takes the face's; 0.5 halfway,
# for a face photographed in warm light).
TOWARD_FACE = float(sys.argv[sys.argv.index("--toward") + 1]) if "--toward" in sys.argv else 0.5
face_img = Image.open(face_path).convert("RGB")
size = face_img.size
skin = np.asarray(Image.open(skin_path).convert("RGB").resize(size, Image.LANCZOS), dtype=np.float32) / 255.0
face = np.asarray(face_img, dtype=np.float32) / 255.0
mask = np.asarray(Image.open(mask_path).convert("L"), dtype=np.float32) / 255.0
# The scalp (the skin detail map's alpha: 1 - half the scalp's hair): the game draws each
# player's own cropped hair there, in his colour, so the photographed hair is left out.
detail_a = np.asarray(Image.open(detail_path).convert("RGBA").resize(size, Image.BILINEAR), dtype=np.float32)[..., 3] / 255.0
scalp = np.clip((1.0 - detail_a) * 2.0, 0.0, 1.0)


def linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1.0 / 2.4) - 0.055)


def blur(a, radius):
    """A soft copy of an image (each channel): shrunk to one texel per `radius` and grown back."""
    h, w = a.shape[:2]
    small = (max(int(w / radius), 1), max(int(h / radius), 1))
    chans = [np.asarray(Image.fromarray(np.ascontiguousarray(a[..., i])).resize(small, Image.BOX).resize((w, h), Image.BICUBIC), dtype=np.float32) for i in range(a.shape[2])]
    return np.stack(chans, axis=-1)


skin_l, face_l = linear(skin), linear(face)
hit = (face.max(axis=2) > 0.02) & (mask > 0.02)
lum = face_l @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
skin_like = hit & (lum > 0.06) & (face_l[..., 0] > face_l[..., 2] * 1.15) & (mask > 0.5) & (scalp < 0.05)
face_mean = np.median(face_l[skin_like], axis=0)
body_mean = np.median(skin_l[skin_like], axis=0)
# One complexion for the face and the body: each brought halfway (geometric mean) toward the
# other, so neither the photographed face nor the painted body is pushed far from itself.
target = face_mean ** TOWARD_FACE * body_mean ** (1.0 - TOWARD_FACE)
face_l = face_l * (target / np.maximum(face_mean, 1e-4))
skin_l = skin_l * (target / np.maximum(body_mean, 1e-4))
print("face_composite: face gain %s, body gain %s" % (np.round(target / face_mean, 3), np.round(target / body_mean, 3)))

fade = np.where(hit, mask, 0.0).astype(np.float32) * (1.0 - scalp)
radius = size[0] / 160.0
coarse_face = blur(face_l * fade[..., None], radius) / np.maximum(blur(np.repeat(fade[..., None], 3, axis=2), radius), 1e-3)
coarse_skin = blur(skin_l, radius)
inner = np.clip((fade - 0.5) / 0.4, 0.0, 1.0)[..., None]
face_l = face_l + (coarse_skin - coarse_face) * (1.0 - inner)
out = skin_l * (1.0 - fade[..., None]) + face_l * fade[..., None]
Image.fromarray((srgb(out) * 255.0 + 0.5).astype(np.uint8)).save(out_path)
# The body's own skin in the same complexion (for the other builds and for checking).
Image.fromarray((srgb(skin_l) * 255.0 + 0.5).astype(np.uint8)).save(body_out)
print("face_composite: wrote", out_path)
