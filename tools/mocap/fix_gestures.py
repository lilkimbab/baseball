"""Puts right two things in the recorded gestures (content-local/animations/gestures), as found
on 2026-12-05 (docs/05-art-pipeline.md, "서 있는 자세·하이파이브 녹화 바로잡기"):

  * high_five_walk and high_five_walk_left (CMU 141_22) faced 107 degrees off the way they
    walk: turned so that they walk along -Z with +X to the walker's right, as the game takes
    every clip to face. (Turned by the direction of their own travel, so running it again
    changes nothing.)
  * stand_still: a man standing and waiting with his feet planted, from CMU 124_12's still
    stretch (6.9-8.3 s), squared to face -Z. The stand_wait clip (CMU 141_20) faced backwards
    and shifted and lifted its feet by up to half a metre.

  * the celebrations (2026-12-05, a walk-off's mob had stood with both arms straight up, one
    made-up pose for all of them): cheer_jump (CMU 16_01, a hop on the spot), cheer_big_jump
    (13_39, a jump with the arms flung out), cheer_clap (80_43 "happy", clapping), cheer_wave
    (79_69 "very happy", the arms out and waving), each squared to face -Z and kept on the spot.

    python3 tools/mocap/convert_bvh.py <folder with 124_12, 16_01, 13_39, 80_43, 79_69 .bvh> <out folder>
    python3 tools/mocap/fix_gestures.py <out folder> content-local/animations/gestures
"""
import json
import math
import sys

STILL_FROM = 6.9
STILL_TO = 8.3


def turn(frames, joints, alpha):
    c, s = math.cos(alpha), math.sin(alpha)
    out = []
    for f in frames:
        f = list(f)
        for i in range(len(joints)):
            x, z = f[i * 3], f[i * 3 + 2]
            f[i * 3] = x * c - z * s
            f[i * 3 + 2] = x * s + z * c
        out.append(f)
    return out


def joint(f, joints, name):
    i = joints.index(name)
    return f[i * 3:i * 3 + 3]


def facing(frames, joints):
    """The mean angle (radians, in x-z) of the line from the left hip and shoulder to the right."""
    total = 0.0
    for f in frames:
        for a, b in (("LeftUpperLeg", "RightUpperLeg"), ("LeftUpperArm", "RightUpperArm")):
            l, r = joint(f, joints, a), joint(f, joints, b)
            total += math.atan2(r[2] - l[2], r[0] - l[0])
    return total / (2 * len(frames))


## name: (CMU clip, from s, to s, kind)
CELEBRATIONS = {
    "cheer_jump": ("16_01", 0.0, 2.68, "gesture_cycle"),
    "cheer_big_jump": ("13_39", 0.0, 2.93, "gesture_cycle"),
    "cheer_clap": ("80_43", 1.0, 7.0, "gesture_loop"),
    "cheer_wave": ("79_69", 0.8, 6.0, "gesture_loop"),
}


def cut(src, start, end, kind):
    fps = src["fps"]
    joints = src["joints"]
    frames = [list(f) for f in src["frames"][int(start * fps):int(end * fps)]]
    root = joints.index("Root")
    for f in frames:
        f[root * 3:root * 3 + 3] = [0.0, 0.0, 0.0]
    frames = turn(frames, joints, -facing(frames, joints))
    return {"kind": kind, "side": "R", "source": "cmu", "fps": fps, "ankle_height": src["ankle_height"],
            "joints": joints, "events": {}, "frames": frames}


def main():
    converted, gestures = sys.argv[1], sys.argv[2]
    still_src = "%s/124_12.json" % converted
    for name in ("high_five_walk", "high_five_walk_left"):
        path = "%s/%s.json" % (gestures, name)
        d = json.load(open(path))
        root = joint(d["frames"][-1], d["joints"], "Root")
        travel = math.atan2(root[2], root[0])
        alpha = math.atan2(-1.0, 0.0) - travel
        d["frames"] = turn(d["frames"], d["joints"], alpha)
        json.dump(d, open(path, "w"))
        print("fix_gestures: %s turned %.0f degrees" % (name, math.degrees(alpha)))
    src = json.load(open(still_src))
    fps = src["fps"]
    joints = src["joints"]
    frames = [list(f) for f in src["frames"][int(STILL_FROM * fps):int(STILL_TO * fps)]]
    root = joints.index("Root")
    for f in frames:
        f[root * 3:root * 3 + 3] = [0.0, 0.0, 0.0]
    frames = turn(frames, joints, -facing(frames, joints))
    clip = {"kind": "gesture_loop", "side": "R", "source": "cmu", "fps": fps, "ankle_height": src["ankle_height"],
            "joints": joints, "events": {}, "frames": frames}
    json.dump(clip, open("%s/stand_still.json" % gestures, "w"))
    print("fix_gestures: stand_still, %d frames" % len(frames))
    for name, (cmu, start, end, kind) in CELEBRATIONS.items():
        clip = cut(json.load(open("%s/%s.json" % (converted, cmu))), start, end, kind)
        json.dump(clip, open("%s/%s.json" % (gestures, name), "w"))
        print("fix_gestures: %s from CMU %s, %d frames" % (name, cmu, len(clip["frames"])))


main()
