"""Sorts synthetic face photographs (SFHQ: made-up people, 1024 px) for the players' faces:
who each looks like (East Asian, white, Black, Latino ...), man or woman, age, and whether the
picture can be laid on a head at all (no glasses, no hat, mouth closed, not smiling), by
OpenCLIP's zero-shot scores against short descriptions.

    .tools/clipvenv/bin/python tools/face_sort.py <out.json> <image folder> [more folders...]

Writes {path: {"group": best group, "groups": {...}, "age": ..., "glasses": p, "hat": p,
"smile": p}} for every picture.
"""
import glob
import json
import os
import sys

import open_clip
import torch
from PIL import Image

out_path, folders = sys.argv[1], sys.argv[2:]
torch.set_num_threads(os.cpu_count() or 4)
model, _, preprocess = open_clip.create_model_and_transforms("ViT-B-32", pretrained="laion2b_s34b_b79k")
tokenizer = open_clip.get_tokenizer("ViT-B-32")
model.eval()

GROUPS = {
    "east_asian": "a portrait photo of a Korean man",
    "east_asian_2": "a portrait photo of an East Asian man",
    "white": "a portrait photo of a white European man",
    "black": "a portrait photo of a Black man",
    "latino": "a portrait photo of a Hispanic Latino man",
    "south_asian": "a portrait photo of a South Asian Indian man",
    "middle_eastern": "a portrait photo of a Middle Eastern man",
    "woman": "a portrait photo of a woman",
    "child": "a portrait photo of a child",
}
AGES = {"20s": "a man in his twenties", "30s": "a man in his thirties", "40s": "a man in his forties", "old": "an old man over sixty"}
BINARY = {
    "glasses": ("a person wearing glasses", "a person without glasses"),
    "hat": ("a person wearing a hat or cap", "a person with bare head"),
    "smile": ("a smiling person showing teeth", "a person with a neutral expression and closed mouth"),
}


def encode_text(texts):
    with torch.no_grad():
        t = model.encode_text(tokenizer(texts))
    return t / t.norm(dim=-1, keepdim=True)


group_keys = list(GROUPS)
group_t = encode_text([GROUPS[k] for k in group_keys])
age_keys = list(AGES)
age_t = encode_text([AGES[k] for k in age_keys])
binary_t = {k: encode_text(list(v)) for k, v in BINARY.items()}

paths = sorted(p for f in folders for p in glob.glob(os.path.join(f, "*.jpg")) + glob.glob(os.path.join(f, "*.png")))
found = {}
if os.path.exists(out_path):
    found = json.load(open(out_path))
todo = [p for p in paths if p not in found]
batch = 32
for start in range(0, len(todo), batch):
    chunk = todo[start:start + batch]
    images = torch.stack([preprocess(Image.open(p).convert("RGB")) for p in chunk])
    with torch.no_grad():
        f = model.encode_image(images)
    f = f / f.norm(dim=-1, keepdim=True)
    g = (100.0 * f @ group_t.T).softmax(dim=-1)
    a = (100.0 * f @ age_t.T).softmax(dim=-1)
    bins = {k: (100.0 * f @ t.T).softmax(dim=-1)[:, 0] for k, t in binary_t.items()}
    for i, p in enumerate(chunk):
        groups = {k: float(g[i, j]) for j, k in enumerate(group_keys)}
        groups["east_asian"] += groups.pop("east_asian_2")
        found[p] = {
            "group": max(groups, key=groups.get),
            "groups": {k: round(v, 3) for k, v in groups.items()},
            "age": age_keys[int(a[i].argmax())],
            **{k: round(float(v[i]), 3) for k, v in bins.items()},
        }
    if start // batch % 20 == 0:
        print("face_sort: %d / %d" % (start + len(chunk), len(todo)), flush=True)
        json.dump(found, open(out_path, "w"))
json.dump(found, open(out_path, "w"))
counts = {}
for v in found.values():
    counts[v["group"]] = counts.get(v["group"], 0) + 1
print("face_sort: done", counts)
