"""Makes a seamless running loop for the motion matcher (game/match/motion_matcher.gd) out of one
stride cycle of a recorded run: a clip built from video by extract_video.py (side view), or a
CMU run too short to run on.

    python tools/mocap/run_loop.py <clip.json> <out.json> --cycle a,b --speed v --cadence c
        [--side R] [--across] [--repeat 30] [--source "video run"]

--cycle is one stride cycle of the clip (seconds: from a foot coming down to the same foot
coming down again). The loop is made from the --side limbs alone: the other side's arm and leg
are the same arm and leg half a cycle on, mirrored. (A side-on video sees the far arm behind
the body; the landmarker lost it and it drifted instead of swinging, 2026-12-08.) The trunk is
evened out the same way, and what is left between the cycle's end and its start is taken out
a little at a time over the cycle, so it repeats without a jump.

--across (for clips from side-on video): the picture has forward and up right, but how far
across the body each joint is was the landmarker's guess, and the sprint's hands swung 45 cm
out to the side and back across the chest (the user, 2026-12-08: outfielders still run
"어기적"). With it, the hips and shoulders are set square at their usual widths, and each bone
of an arm or leg goes across only as far as its length leaves over from what the picture
shows: the elbow and knee out, the hand and foot back in.

The loop is played at --cadence steps a second and travels straight ahead at --speed m/s
("Root", which the matcher reads for the pace; a run is in the air half the time, so the
planted feet do not give it).
"""
import argparse
import json
import math

import numpy as np

SIDES = ("Left", "Right")
SIDE_JOINTS = ["UpperLeg", "LowerLeg", "Foot", "UpperArm", "LowerArm", "Hand", "HandTip"]
TRUNK = ["ThoraxTop", "ThoraxBottom"]
HIP_HALF = 0.09
SHOULDER_HALF = 0.18
# Feet come down nearly under the body's middle, but never across it.
FOOT_IN = 0.03
FOOT_OUT = 0.10
KNEE_OUT = 0.03
ELBOW_OUT = 0.05
# Hands across (m from the middle): behind him, and HAND_AHEAD m in front of the shoulder.
HAND_BACK = 0.20
HAND_FRONT = 0.09
HAND_AHEAD = 0.35


def _over(frames, parent, child):
    """How far across bone parent-child goes: what its length leaves over from the picture."""
    seen = np.linalg.norm(frames[:, child, 1:] - frames[:, parent, 1:], axis=1)
    length = float(np.percentile(seen, 97))
    return np.sqrt(np.maximum(length * length - seen * seen, 0.0))


def load(path):
    with open(path) as f:
        clip = json.load(f)
    joints = clip["joints"]
    frames = np.array(clip["frames"], dtype=float).reshape(len(clip["frames"]), len(joints), 3)
    return clip, joints, frames


def resample(frames, fps, a, b, count):
    """count frames evenly from a to b seconds (b itself not included)."""
    t = a + (b - a) * np.arange(count) / count
    pos = t * fps
    i0 = np.clip(np.floor(pos).astype(int), 0, len(frames) - 1)
    i1 = np.clip(i0 + 1, 0, len(frames) - 1)
    w = (pos - i0)[:, None, None]
    return frames[i0] * (1.0 - w) + frames[i1] * w


def _arms_from(out, j, path, n, swing):
    """The arms of another loop made by this tool (its first cycle, n frames, which starts as
    this one does: the right foot coming down), each about its shoulder; the swing of the upper
    arm about its middle times `swing`, the elbow bent as recorded. (The sprint's own arms came
    from a side-on video that never saw the far arm: the near arm's swing ended and the far arm
    hung down in front of him with its elbow straight, 2026-12-08.)"""
    _, joints, frames = load(path)
    k = {name: i for i, name in enumerate(joints)}
    if len(frames) < n:
        raise SystemExit("run_loop: %s is shorter than a cycle" % path)
    src = frames[:n]
    for side in SIDES:
        sh, el, ha, tip = (side + p for p in ("UpperArm", "LowerArm", "Hand", "HandTip"))
        upper = src[:, k[el]] - src[:, k[sh]]
        fore = src[:, k[ha]] - src[:, k[el]]
        hand_tip = src[:, k[tip]] - src[:, k[ha]]
        if swing != 1.0:
            # In the plane of forward and up: the upper arm's angle from straight down, swung
            # more about its middle, the forearm and hand turned with it.
            ang = np.arctan2(upper[:, 2], -upper[:, 1])
            mid = 0.5 * (ang.max() + ang.min())
            turn = (ang - mid) * (swing - 1.0)
            upper = _turn_x(upper, turn)
            fore = _turn_x(fore, turn)
            hand_tip = _turn_x(hand_tip, turn)
        out[:, j[el]] = out[:, j[sh]] + upper
        out[:, j[ha]] = out[:, j[el]] + fore
        out[:, j[tip]] = out[:, j[ha]] + hand_tip
    return out


def _turn_x(v, angle):
    """Vectors turned about the across (X) axis by angle (radians, + toward +Z: behind)."""
    c, s = np.cos(angle), np.sin(angle)
    y = v[:, 1] * c + v[:, 2] * s
    z = -v[:, 1] * s + v[:, 2] * c
    return np.stack([v[:, 0], y, z], axis=1)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("clip")
    ap.add_argument("out")
    ap.add_argument("--cycle", required=True)
    ap.add_argument("--speed", type=float, required=True)
    ap.add_argument("--cadence", type=float, required=True)
    ap.add_argument("--side", default="R", choices=["L", "R"])
    ap.add_argument("--across", action="store_true")
    ap.add_argument("--repeat", type=int, default=30)
    ap.add_argument("--per-cycle", type=int, default=48)
    ap.add_argument("--source", default="")
    ap.add_argument("--arms-from", default="")
    ap.add_argument("--arm-swing", type=float, default=1.0)
    args = ap.parse_args()

    clip, joints, frames = load(args.clip)
    j = {name: i for i, name in enumerate(joints)}
    fps = float(clip["fps"])
    a, b = [float(v) for v in args.cycle.split(",")]
    n = args.per_cycle
    # The cycle, and the frame at its end (to even out what does not come back to the start).
    cyc = resample(frames, fps, a, b, n)
    end = resample(frames, fps, b, b + 1.0 / fps, 1)[0]

    # About the hips: across and forward from the hips' middle (up stays from the ground).
    def centred(f):
        hips = (f[..., j["LeftUpperLeg"], :] + f[..., j["RightUpperLeg"], :]) * 0.5
        out = f.copy()
        out[..., [0, 2]] -= hips[..., None, [0, 2]]
        return out

    cyc = centred(cyc)
    end = centred(end[None])[0]
    # What is left between the end of the cycle and its start, taken out a little at a time.
    drift = end - cyc[0]
    drift[j["Root"]] = 0.0
    kept = [j[n] for n in TRUNK] + [j[("Right" if args.side == "R" else "Left") + part] for part in SIDE_JOINTS]
    seam = float(np.linalg.norm(drift[kept], axis=1).max())
    cyc = cyc - drift[None] * (np.arange(n) / n)[:, None, None]

    ref = "Right" if args.side == "R" else "Left"
    other = "Left" if ref == "Right" else "Right"
    half = n // 2
    if n % 2:
        raise SystemExit("run_loop: --per-cycle must be even")
    out = cyc.copy()
    for part in SIDE_JOINTS:
        r = j[ref + part]
        o = j[other + part]
        out[:, o] = np.roll(cyc[:, r], -half, axis=0) * np.array([-1.0, 1.0, 1.0])
    for part in TRUNK:
        t = j[part]
        mirrored = np.roll(cyc[:, t], -half, axis=0) * np.array([-1.0, 1.0, 1.0])
        out[:, t] = (cyc[:, t] + mirrored) * 0.5

    if args.across:
        for side in SIDES:
            sign = 1.0 if side == "Right" else -1.0
            out[:, j[side + "UpperLeg"], 0] = sign * HIP_HALF
        for t in TRUNK:
            out[:, j[t], 0] = 0.0
        top = out[:, j["ThoraxTop"]]
        for side in SIDES:
            sign = 1.0 if side == "Right" else -1.0
            s = j[side + "UpperArm"]
            # (Forward and up as the picture has them, square across.)
            out[:, s, 0] = top[:, 0] + sign * SHOULDER_HALF
        for side in SIDES:
            sign = 1.0 if side == "Right" else -1.0
            hip, knee, foot = j[side + "UpperLeg"], j[side + "LowerLeg"], j[side + "Foot"]
            shoulder, elbow, hand, tip = j[side + "UpperArm"], j[side + "LowerArm"], j[side + "Hand"], j[side + "HandTip"]
            # The knee a little out from the hip, the foot back in under him: what each bone's
            # length leaves over from the picture, held to a runner's narrow track.
            thigh = _over(out, hip, knee)
            out[:, knee, 0] = out[:, hip, 0] + sign * np.minimum(thigh, KNEE_OUT)
            shin = _over(out, knee, foot)
            out[:, foot, 0] = sign * np.clip(sign * out[:, knee, 0] - shin, FOOT_IN, FOOT_OUT)
            # The elbow close by the body; the hand at the shoulder's width behind him and in
            # toward the middle of his chest as it comes forward, as a runner's does.
            upper = _over(out, shoulder, elbow)
            out[:, elbow, 0] = out[:, shoulder, 0] + sign * np.minimum(upper, ELBOW_OUT)
            ahead = np.clip(-(out[:, hand, 2] - out[:, shoulder, 2]) / HAND_AHEAD, 0.0, 1.0)
            old = out[:, hand, 0].copy()
            out[:, hand, 0] = sign * (HAND_BACK - (HAND_BACK - HAND_FRONT) * ahead)
            out[:, tip, 0] += out[:, hand, 0] - old

    if args.arms_from:
        out = _arms_from(out, j, args.arms_from, n, args.arm_swing)

    # Repeated, travelling straight ahead (-Z) at the speed.
    step_fps = n / 2.0 * args.cadence
    total = n * args.repeat
    rows = []
    for i in range(total):
        f = out[i % n].copy()
        root = np.array([0.0, 0.0, -args.speed * i / step_fps])
        row = []
        for name in joints:
            v = root if name == "Root" else f[j[name]]
            row.extend([round(float(v[0]), 4), round(float(v[1]), 4), round(float(v[2]), 4)])
        rows.append(row)
    result = {"kind": "locomotion", "side": "R", "source": args.source or clip.get("source", ""), "fps": round(step_fps, 3),
              "ankle_height": clip.get("ankle_height", 0.08), "joints": joints, "events": {}, "frames": rows}
    with open(args.out, "w") as f:
        json.dump(result, f)
    print("run_loop: %s, %d frames at %.1f fps (%.2f steps/s, %.2f m/s, %.2f m a step), %d cycles; seam %.3f m" % (
        args.out, total, step_fps, args.cadence, args.speed, args.speed / args.cadence, args.repeat, seam))


if __name__ == "__main__":
    main()
