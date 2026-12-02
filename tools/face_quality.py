"""Picks, from face photographs already sorted by who they look like (tools/face_sort.py), the ones
a face can be made from (tools/blender/face_project.py): looking at the camera, a still face,
the forehead clear of hair, even light, large enough.

    .tools/posevenv/bin/python -I tools/face_quality.py <model.task> <sort.json> <group> <out.json> [--max N]

Measured with MediaPipe's face landmarker (its head pose and its expression scores):
- the head turned under 10 degrees, tipped under 12;
- no smile, the mouth shut, the eyes open (blendshapes);
- the forehead (above the brows) about as light as the cheeks: no fringe over it;
- the two cheeks lit alike (within a third);
- the eyes at least 170 px apart (of 1024).
Writes the pictures that pass, best first, with their measures.
"""
import json
import math
import sys

import mediapipe as mp
import numpy as np
from PIL import Image

model, sort_path, group, out_path = sys.argv[1:5]
limit = int(sys.argv[sys.argv.index("--max") + 1]) if "--max" in sys.argv else 100000
sorted_faces = json.load(open(sort_path))
pool = [p for p, v in sorted_faces.items() if v["group"] == group and v["age"] in ("20s", "30s")
        and v["glasses"] < 0.5 and v["hat"] < 0.5 and v["smile"] < 0.6]
print("face_quality: %d %s pictures to measure" % (len(pool), group), flush=True)
options = mp.tasks.vision.FaceLandmarkerOptions(
    base_options=mp.tasks.BaseOptions(model_asset_path=model),
    num_faces=1, output_face_blendshapes=True, output_facial_transformation_matrixes=True)
FOREHEAD = [109, 10, 338, 297, 334, 296, 336, 9, 107, 66, 105, 67]
LEFT_CHEEK = [50, 101, 118, 117, 123, 187, 205, 36]
RIGHT_CHEEK = [280, 330, 347, 346, 352, 411, 425, 266]


def region_luma(img, pts):
    xs, ys = pts[:, 0], pts[:, 1]
    x0, x1, y0, y1 = int(xs.min()), int(xs.max()), int(ys.min()), int(ys.max())
    if x1 <= x0 or y1 <= y0:
        return 0.0
    patch = img[y0:y1, x0:x1]
    return float(np.median(patch @ np.array([0.2126, 0.7152, 0.0722])))


passed = []
with mp.tasks.vision.FaceLandmarker.create_from_options(options) as landmarker:
    for n, path in enumerate(pool):
        img = mp.Image.create_from_file(path)
        res = landmarker.detect(img)
        if not res.face_landmarks:
            continue
        h, w = img.height, img.width
        lm = np.array([[p.x * w, p.y * h] for p in res.face_landmarks[0]])
        m = np.array(res.facial_transformation_matrixes[0])
        yaw = math.degrees(math.atan2(m[0, 2], m[2, 2]))
        pitch = math.degrees(math.asin(-np.clip(m[1, 2], -1, 1)))
        roll = math.degrees(math.atan2(m[1, 0], m[1, 1]))
        shapes = {c.category_name: c.score for c in res.face_blendshapes[0]}
        smile = max(shapes.get("mouthSmileLeft", 0), shapes.get("mouthSmileRight", 0))
        jaw = shapes.get("jawOpen", 0)
        blink = max(shapes.get("eyeBlinkLeft", 0), shapes.get("eyeBlinkRight", 0))
        pixels = np.asarray(Image.open(path).convert("RGB"), dtype=np.float32) / 255.0
        cheeks = (region_luma(pixels, lm[LEFT_CHEEK]), region_luma(pixels, lm[RIGHT_CHEEK]))
        forehead = region_luma(pixels, lm[FOREHEAD])
        eyes = float(np.linalg.norm(lm[33] - lm[263]))
        balance = min(cheeks) / max(max(cheeks), 1e-4)
        clear = forehead / max(np.mean(cheeks), 1e-4)
        ok = (abs(yaw) < 10 and abs(pitch) < 12 and abs(roll) < 8 and smile < 0.35 and jaw < 0.12
              and blink < 0.45 and balance > 0.75 and clear > 0.75 and eyes > 170)
        if ok:
            # Best first: straightest, most evenly lit, largest.
            score = abs(yaw) + abs(pitch) * 0.5 + (1.0 - balance) * 40.0 + smile * 20.0 - eyes * 0.02
            passed.append({"path": path, "yaw": round(yaw, 1), "pitch": round(pitch, 1), "roll": round(roll, 1),
                           "smile": round(smile, 2), "jaw": round(jaw, 2), "balance": round(balance, 2),
                           "forehead": round(clear, 2), "eyes": round(eyes), "score": round(score, 2)})
        if n % 200 == 0:
            print("face_quality: %d / %d, %d passed" % (n, len(pool), len(passed)), flush=True)
passed.sort(key=lambda d: d["score"])
json.dump(passed[:limit], open(out_path, "w"), indent=1)
print("face_quality: %d of %d pass" % (len(passed), len(pool)))
