"""Finds the 478 face landmarks (MediaPipe Face Landmarker, Apache 2.0) in pictures of a head
seen from the front, for tools/blender/face_transfer.py: the same points on two different heads
tell how to bend one face onto the other.

    .tools/posevenv/bin/python -I tools/face_landmarks.py <model.task> <out.json> <image> [image...]

Writes {image: [[x, y, z], ...]} with x and y as fractions of the picture's width and height
(from the top left), or an empty list where no face was found.
"""
import json
import sys

import mediapipe as mp

model, out, images = sys.argv[1], sys.argv[2], sys.argv[3:]
options = mp.tasks.vision.FaceLandmarkerOptions(
    base_options=mp.tasks.BaseOptions(model_asset_path=model),
    num_faces=1,
    min_face_detection_confidence=0.2,
    min_face_presence_confidence=0.2,
)
found = {}
with mp.tasks.vision.FaceLandmarker.create_from_options(options) as landmarker:
    for path in images:
        result = landmarker.detect(mp.Image.create_from_file(path))
        points = result.face_landmarks[0] if result.face_landmarks else []
        found[path] = [[p.x, p.y, p.z] for p in points]
        print("face_landmarks: %s %d points" % (path, len(points)))
with open(out, "w") as f:
    json.dump(found, f)
