"""Packs finished faces for the game (game/assets/faces, FaceLibrary): each face's head cut out of
the skin texture (the head's part of the model's UV map, RECT) at 768 x 1536 (the body texture's own density), and each group's
base skin (the body and the head every face of the group is set into) at 2048, with their import
settings, and faces.json listing them. Kept as JPEG (quality 92, about 0.3 MB a face in the
repository); imported VRAM-compressed (about 0.8 MB a face in the game's pack and on the graphics
card; Basis Universal came out larger, 2 MB a face).

    .tools/posevenv/bin/python -I tools/face_pack.py face <skin.png> <id> <group> <gain json> [source]
    .tools/posevenv/bin/python -I tools/face_pack.py base <skin.png> <group>
"""
import json
import os
import sys

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
OUT = os.path.join(ROOT, "game", "assets", "faces")
# The head's island in the model's UV map (Godot's UV: from the top left), with a margin:
# tools/blender measurements of the head's faces, 2026-12-02.
RECT = (0.632, 0.172, 0.368, 0.746)
FACE_SIZE = (768, 1536)
BASE_SIZE = 2048
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://assets/faces/{name}"

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
process/fix_alpha_border=true
process/premult_alpha=false
process/size_limit=0
detect_3d/compress_to=0
"""


def save(img, name):
    os.makedirs(OUT, exist_ok=True)
    img.convert("RGB").save(os.path.join(OUT, name), "JPEG", quality=92, subsampling=0, optimize=True)
    with open(os.path.join(OUT, name + ".import"), "w") as f:
        f.write(IMPORT.format(name=name))


def index():
    path = os.path.join(OUT, "faces.json")
    if os.path.exists(path):
        return json.load(open(path))
    return {"rect": list(RECT), "bases": {}, "faces": []}


def write_index(data):
    data["faces"].sort(key=lambda f: f["id"])
    with open(os.path.join(OUT, "faces.json"), "w") as f:
        json.dump(data, f, indent=1)


kind = sys.argv[1]
skin = Image.open(sys.argv[2]).convert("RGB")
w, h = skin.size
data = index()
if kind == "face":
    face_id, group, gain_path = sys.argv[3], sys.argv[4], sys.argv[5]
    source = sys.argv[6] if len(sys.argv) > 6 else "sfhq"
    box = (round(RECT[0] * w), round(RECT[1] * h), round((RECT[0] + RECT[2]) * w), round((RECT[1] + RECT[3]) * h))
    save(skin.crop(box).resize(FACE_SIZE, Image.LANCZOS), face_id + ".jpg")
    gain = json.load(open(gain_path)).get("body_gain", [1.0, 1.0, 1.0])
    data["faces"] = [f for f in data["faces"] if f["id"] != face_id]
    data["faces"].append({"id": face_id, "group": group, "gain": gain, "source": source})
    print("face_pack: face", face_id, group, gain)
else:
    group = sys.argv[3]
    save(skin.resize((BASE_SIZE, BASE_SIZE), Image.LANCZOS), "base_%s.jpg" % group)
    data["bases"][group] = "base_%s.jpg" % group
    print("face_pack: base", group)
write_index(data)
