"""Turns a player in a video into one of the game's joint clips (game/match/joint_clip.gd):
fielding, throwing, sliding, catching and umpiring motion that no free motion-capture library
has (the user, 2026-12-01: "take all the key poses out and use real motion").

    python tools/mocap/extract_video.py detect <video> <out.npz> [--start s] [--end s] [--pick x,y]
        [--crop x0,y0,x1,y1] [--upscale k] [--repeat grey]
    python tools/mocap/extract_video.py sheet <video> <out.png> [--count 24] [--start s] [--end s]
    python tools/mocap/extract_video.py overlay <video> <in.npz> <out.png> [--count 24]
    python tools/mocap/extract_video.py build <in.npz> <out.json> --slow 4 [--kind fielding]
        [--side R] [--mirror] [--events catch=12.3,release=14.0] [--face 12.3] [--trim 11.5,15.2]
        [--ground-all] [--side-view [--ground-px y]] [--front-view]

detect runs MediaPipe's pose landmarker (the heavy model in .tools/models) over the frames
from --start to --end (seconds of the video) and keeps one person: the one nearest --pick (x,y
as fractions of the frame) at the start, then whoever is nearest where he was. It stores the
33 landmarks per frame, on the picture and in metres about the hips.

build makes the clip from those: the landmarks in metres are turned into the game's axes (+X
the player's right, +Y up, -Z the way he faces at --face), smoothed, held to one length per
bone, scaled to legs LEG_M long, set on the ground by the lower foot, and given the ground he
covers ("Root", as in the CMU clips) by holding the planted foot still: while a foot is down
the body moves over it. --slow is how many times slower than life the footage plays (slow
motion recorded at 120 frames a second and shown at 30 is 4). Times given to build (events,
face, trim) are seconds of the video; the events are written as seconds of the clip.
--mirror swaps left and right (a left-handed thrower's motion stored as a right-hander's,
like the OBP clips).

overlay draws the landmarks kept by detect over frames of the video in a grid, to check that
the right person was followed and his joints found.
"""
import argparse
import json
import math
import os
import sys

import cv2
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MODEL = os.path.join(ROOT, ".tools", "models", "pose_landmarker_heavy.task")
LEG_M = 0.87
ANKLE = 0.08
# A frame that differs from the one before by less than this (mean grey level) is a repeat.
REPEAT = 0.8

# MediaPipe pose landmark numbers.
NOSE = 0
L_SHOULDER, R_SHOULDER = 11, 12
L_ELBOW, R_ELBOW = 13, 14
L_WRIST, R_WRIST = 15, 16
L_PINKY, R_PINKY = 17, 18
L_INDEX, R_INDEX = 19, 20
L_HIP, R_HIP = 23, 24
L_KNEE, R_KNEE = 25, 26
L_ANKLE, R_ANKLE = 27, 28
L_HEEL, R_HEEL = 29, 30
L_TOE, R_TOE = 31, 32
SWAP = [0, 4, 5, 6, 1, 2, 3, 8, 7, 10, 9, 12, 11, 14, 13, 16, 15, 18, 17, 20, 19, 22, 21,
        24, 23, 26, 25, 28, 27, 30, 29, 32, 31]
BONES = [(0, 0)]
DRAW = [(11, 12), (11, 13), (13, 15), (12, 14), (14, 16), (11, 23), (12, 24), (23, 24),
        (23, 25), (25, 27), (27, 29), (29, 31), (27, 31), (24, 26), (26, 28), (28, 30), (30, 32), (28, 32)]


def detect(args):
    import mediapipe as mp
    from mediapipe.tasks import python as mpt
    from mediapipe.tasks.python import vision

    options = vision.PoseLandmarkerOptions(
        base_options=mpt.BaseOptions(model_asset_path=MODEL),
        running_mode=vision.RunningMode.VIDEO, num_poses=args.num,
        min_pose_detection_confidence=0.4, min_pose_presence_confidence=0.4, min_tracking_confidence=0.4)
    landmarker = vision.PoseLandmarker.create_from_options(options)
    cap = cv2.VideoCapture(args.video)
    fps = cap.get(cv2.CAP_PROP_FPS)
    first = int(args.start * fps)
    last = int(args.end * fps) if args.end > 0 else int(cap.get(cv2.CAP_PROP_FRAME_COUNT)) - 1
    cap.set(cv2.CAP_PROP_POS_FRAMES, first)
    pick = np.array([float(v) for v in args.pick.split(",")]) if args.pick else None
    image_pts, world_pts, seen, times, change = [], [], [], [], []
    where = pick
    last_grey = None
    crop = [float(v) for v in args.crop.split(",")]
    for f in range(first, last + 1):
        ok, bgr = cap.read()
        if not ok:
            break
        rgb = cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB)
        # How much the picture changed from the last frame: slow motion made by showing each
        # frame several times repeats them unchanged. (Within the crop: a small figure before a
        # still background changed the whole frame too little, and every frame of a run but a
        # few was taken for a repeat, 2026-12-03.)
        h_img, w_img = bgr.shape[:2]
        grey = cv2.cvtColor(bgr[int(crop[1] * h_img):int(crop[3] * h_img), int(crop[0] * w_img):int(crop[2] * w_img)], cv2.COLOR_BGR2GRAY).astype(np.float32)
        change.append(float(np.abs(grey - last_grey).mean()) if last_grey is not None else 1e9)
        last_grey = grey
        if change[-1] < args.repeat and image_pts:
            image_pts.append(image_pts[-1])
            world_pts.append(world_pts[-1])
            seen.append(seen[-1])
            times.append(f / fps)
            continue
        view = _to_view(rgb, crop, args.rotate, args.upscale)
        result = landmarker.detect_for_video(mp.Image(image_format=mp.ImageFormat.SRGB, data=view), int(f * 1000.0 / fps))
        best, best_d = None, 1e9
        for i, marks in enumerate(result.pose_landmarks):
            pts = _from_view(np.array([[m.x, m.y] for m in marks]), crop, args.rotate)
            centre = (pts[L_HIP] + pts[R_HIP]) * 0.5
            size = np.linalg.norm(pts[L_SHOULDER] - pts[L_ANKLE])
            d = np.linalg.norm(centre - where) if where is not None else -size
            if d < best_d:
                best, best_d = i, d
        times.append(f / fps)
        if best is None or (where is not None and best_d > 0.25):
            image_pts.append(np.full((33, 3), np.nan))
            world_pts.append(np.full((33, 3), np.nan))
            seen.append(False)
            continue
        marks = result.pose_landmarks[best]
        flat = _from_view(np.array([[m.x, m.y] for m in marks]), crop, args.rotate)
        image_pts.append(np.column_stack([flat, [m.visibility for m in marks]]))
        world = np.array([[m.x, m.y, m.z] for m in result.pose_world_landmarks[best]])
        # Turned back with the picture: the landmarks in metres are in the camera's axes.
        if args.rotate == 90:
            world[:, :2] = np.column_stack([world[:, 1], -world[:, 0]])
        elif args.rotate == -90:
            world[:, :2] = np.column_stack([-world[:, 1], world[:, 0]])
        world_pts.append(world)
        seen.append(True)
        where = (image_pts[-1][L_HIP, :2] + image_pts[-1][R_HIP, :2]) * 0.5
    landmarker.close()
    np.savez(args.out, image=np.array(image_pts), world=np.array(world_pts), seen=np.array(seen),
             times=np.array(times), change=np.array(change), repeat=args.repeat, fps=fps, size=np.array([cap.get(cv2.CAP_PROP_FRAME_WIDTH), cap.get(cv2.CAP_PROP_FRAME_HEIGHT)]))
    print("extract_video: %d frames, %d with the player, %.2f-%.2f s" % (len(seen), sum(seen), times[0], times[-1]))


def _to_view(rgb, crop, rotate, upscale):
    """The part of the frame the landmarker is shown: cropped (fractions x0,y0,x1,y1), turned a
    quarter (90 clockwise, -90 the other way: someone lying along the picture stood up, as the
    landmarker finds people best) and enlarged."""
    h, w = rgb.shape[:2]
    view = rgb[int(crop[1] * h):int(crop[3] * h), int(crop[0] * w):int(crop[2] * w)]
    if rotate == 90:
        view = cv2.rotate(view, cv2.ROTATE_90_CLOCKWISE)
    elif rotate == -90:
        view = cv2.rotate(view, cv2.ROTATE_90_COUNTERCLOCKWISE)
    if upscale != 1.0:
        view = cv2.resize(view, None, fx=upscale, fy=upscale, interpolation=cv2.INTER_CUBIC)
    return np.ascontiguousarray(view)


def _from_view(pts, crop, rotate):
    """Points on the view (fractions of it) back on the whole frame (fractions of it)."""
    x, y = pts[:, 0], pts[:, 1]
    if rotate == 90:
        x, y = y, 1.0 - x
    elif rotate == -90:
        x, y = 1.0 - y, x
    return np.column_stack([crop[0] + x * (crop[2] - crop[0]), crop[1] + y * (crop[3] - crop[1])])


def sheet(args):
    """Frames spread over a stretch of a video in a grid, each with its time: to find the
    moments worth extracting before running detect."""
    cap = cv2.VideoCapture(args.video)
    fps = cap.get(cv2.CAP_PROP_FPS)
    total = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))
    w, h = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH)), int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))
    a = int(args.start * fps)
    b = total - 1 if args.end < 0 else int(args.end * fps)
    tiles = []
    for i in range(args.count):
        f = a + (b - a) * i // max(args.count - 1, 1)
        cap.set(cv2.CAP_PROP_POS_FRAMES, f)
        ok, img = cap.read()
        if not ok:
            continue
        img = cv2.resize(img, (320, int(320 * h / w)))
        cv2.putText(img, "%.2f" % (f / fps), (5, 20), cv2.FONT_HERSHEY_SIMPLEX, 0.6, (0, 255, 255), 2)
        tiles.append(img)
    while len(tiles) % 6:
        tiles.append(np.zeros_like(tiles[0]))
    cv2.imwrite(args.out, np.vstack([np.hstack(tiles[i:i + 6]) for i in range(0, len(tiles), 6)]))
    print("extract_video: sheet %s, %.2f fps, %.1f s, %dx%d" % (args.out, fps, total / fps, w, h))


def overlay(args):
    data = np.load(args.npz)
    image, times = data["image"], data["times"]
    cap = cv2.VideoCapture(args.video)
    fps = float(data["fps"])
    n = min(args.count, len(times))
    tiles = []
    for k in range(n):
        i = (len(times) - 1) * k // max(n - 1, 1)
        cap.set(cv2.CAP_PROP_POS_FRAMES, int(round(times[i] * fps)))
        ok, bgr = cap.read()
        if not ok:
            continue
        h, w = bgr.shape[:2]
        pts = image[i]
        if not np.isnan(pts[0, 0]):
            for a, b in DRAW:
                pa = (int(pts[a, 0] * w), int(pts[a, 1] * h))
                pb = (int(pts[b, 0] * w), int(pts[b, 1] * h))
                left = a % 2 == 1 and b % 2 == 1
                cv2.line(bgr, pa, pb, (0, 200, 255) if left else (255, 120, 0), 2)
            xs, ys = pts[:, 0] * w, pts[:, 1] * h
            x0, x1 = max(int(xs.min()) - 60, 0), min(int(xs.max()) + 60, w)
            y0, y1 = max(int(ys.min()) - 60, 0), min(int(ys.max()) + 60, h)
            crop = bgr[y0:y1, x0:x1]
        else:
            crop = bgr
        crop = cv2.resize(crop, (240, 300))
        cv2.putText(crop, "%.2f" % times[i], (4, 18), cv2.FONT_HERSHEY_SIMPLEX, 0.55, (0, 255, 255), 2)
        tiles.append(crop)
    cols = 8
    while len(tiles) % cols:
        tiles.append(np.zeros_like(tiles[0]))
    cv2.imwrite(args.out, np.vstack([np.hstack(tiles[i:i + cols]) for i in range(0, len(tiles), cols)]))
    print("extract_video: overlay", args.out)


def _fill(track):
    """Fills frames where the player was not found by straight lines between those where he was."""
    out = track.copy()
    good = ~np.isnan(out[:, 0, 0])
    idx = np.arange(len(out))
    for j in range(out.shape[1]):
        for c in range(out.shape[2]):
            out[:, j, c] = np.interp(idx, idx[good], out[good, j, c])
    return out


def _fill_each(track):
    """Fills each landmark's missing frames on its own (a straight line between known ones)."""
    out = track.copy()
    idx = np.arange(len(out))
    for j in range(out.shape[1]):
        good = ~np.isnan(out[:, j, 0])
        if good.sum() < 2:
            continue
        for c in range(out.shape[2]):
            out[:, j, c] = np.interp(idx, idx[good], out[good, j, c])
    return out


def _smooth(x, sigma):
    """Gaussian smoothing along time (axis 0), sigma in frames; the ends are held."""
    if sigma <= 0.0:
        return x
    r = int(math.ceil(sigma * 3))
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    pad = np.concatenate([np.repeat(x[:1], r, 0), x, np.repeat(x[-1:], r, 0)], 0)
    out = np.zeros_like(x)
    for i, w in enumerate(k):
        out += w * pad[i:i + len(x)]
    return out


def _resample(track, at):
    """Catmull-Rom through the frames of track (axis 0) at fractional frame numbers `at`."""
    n = len(track)
    i = np.clip(np.floor(at).astype(int), 0, n - 1)
    f = (at - i)[:, None, None]
    p0 = track[np.clip(i - 1, 0, n - 1)]
    p1 = track[i]
    p2 = track[np.clip(i + 1, 0, n - 1)]
    p3 = track[np.clip(i + 2, 0, n - 1)]
    return 0.5 * ((2 * p1) + (-p0 + p2) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f ** 2 + (-p0 + 3 * p1 - 3 * p2 + p3) * f ** 3)


def build(args):
    data = np.load(args.npz)
    world, times, fps_video = data["world"], data["times"], float(data["fps"])
    if args.side_view:
        # Seen from the side, the picture itself has his forward and up right: the landmarks
        # on the picture (about the hips, in pixels; scaled to the legs below) for those two,
        # the model's depth only across him. (The depth the model guesses for a man on the
        # ground had a slide's lead foot half a metre in the air, where the picture has it
        # on the ground: 2026-12-02.)
        image = data["image"]
        width, height = [float(v) for v in data["size"]]
        px = image[..., :2] * np.array([width, height])
        hips_px = (px[:, L_HIP] + px[:, R_HIP]) * 0.5
        # Pixels to metres by the trunk (hips to shoulders), which a side view shows whole:
        # the depth stays in the model's metres, so the two must agree.
        trunk_px = np.linalg.norm((px[:, L_SHOULDER] + px[:, R_SHOULDER]) * 0.5 - hips_px, axis=1)
        trunk_m = np.linalg.norm((world[:, L_SHOULDER] + world[:, R_SHOULDER]) * 0.5 - (world[:, L_HIP] + world[:, R_HIP]) * 0.5, axis=1)
        metres = float(np.nanmedian(trunk_m) / max(float(np.nanmedian(trunk_px)), 1e-6))
        world = world.copy()
        world[..., 0] = (px[..., 0] - hips_px[:, None, 0]) * metres
        world[..., 1] = (px[..., 1] - hips_px[:, None, 1]) * metres
        if args.ground_px is not None:
            # The ground under him where the picture has it (a fixed camera; --ground-px: its
            # height in the picture, in pixels, where his feet were planted), carried through
            # as one more point: a man in the air (a dive) is off it, where lowest-foot-down
            # had his trailing foot on the grass and the rest of him sunk in (2026-12-03).
            mark = np.zeros((len(world), 1, 3))
            mark[:, 0, 1] = (args.ground_px - hips_px[:, 1]) * metres
            world = np.concatenate([world, mark], axis=1)
    if args.front_view:
        # Seen from in front (or behind), the picture has his across and up right and the
        # model's depth is the guess: a runner in his lead, knees bent and hips down, came out
        # bent over at the waist with straight legs and his head hanging (2026-12-03). Across
        # and up from the picture (about the hips; pixels to metres by the shoulders' and hips'
        # widths, which a front view shows whole), and each bone's depth what its length leaves
        # over, on the side the model has it.
        image = data["image"]
        width, height = [float(v) for v in data["size"]]
        px = image[..., :2] * np.array([width, height])
        hips_px = (px[:, L_HIP] + px[:, R_HIP]) * 0.5
        # (Scaled so each long bone, at the frame where the picture shows it longest, lies in the
        # picture: a scale a little short gave bones lying across the picture a depth they do
        # not have, and his feet stood one in front of the other.)
        ratios = []
        for a, b in ((L_HIP, L_KNEE), (R_HIP, R_KNEE), (L_KNEE, L_ANKLE), (R_KNEE, R_ANKLE), (L_SHOULDER, L_ELBOW), (R_SHOULDER, R_ELBOW), (L_ELBOW, L_WRIST), (R_ELBOW, R_WRIST)):
            seen_px = np.nanpercentile(np.linalg.norm(px[:, b] - px[:, a], axis=1), 95)
            length_m = np.nanmedian(np.linalg.norm(world[:, b] - world[:, a], axis=1))
            if seen_px > 1.0:
                ratios.append(length_m / seen_px)
        metres = float(np.median(ratios))
        flat = (px - hips_px[:, None]) * metres
        guess = world.copy()
        world = world.copy()
        world[..., 0] = flat[..., 0]
        world[..., 1] = flat[..., 1]

        def bone(a, b):
            return float(np.nanmedian(np.linalg.norm(guess[:, b] - guess[:, a], axis=1)))

        def down(parent, child, length=None):
            ln = bone(parent, child) if length is None else length
            dx = world[:, child, 0] - world[:, parent, 0]
            dy = world[:, child, 1] - world[:, parent, 1]
            dz = np.sqrt(np.maximum(ln * ln - dx * dx - dy * dy, 0.0))
            sign = np.sign(guess[:, child, 2] - guess[:, parent, 2])
            world[:, child, 2] = world[:, parent, 2] + np.where(sign == 0, 1.0, sign) * dz

        # The hips as the model has them about their middle; the trunk to the shoulders' middle.
        mid_guess = (guess[:, L_SHOULDER] + guess[:, R_SHOULDER]) * 0.5
        trunk = float(np.nanmedian(np.linalg.norm(mid_guess - (guess[:, L_HIP] + guess[:, R_HIP]) * 0.5, axis=1)))
        mid = (world[:, L_SHOULDER] + world[:, R_SHOULDER]) * 0.5
        hips_z = (guess[:, L_HIP, 2] + guess[:, R_HIP, 2]) * 0.5
        lean = np.sqrt(np.maximum(trunk * trunk - mid[:, 0] ** 2 - mid[:, 1] ** 2, 0.0))
        sign = np.sign(mid_guess[:, 2] - hips_z)
        mid_z = hips_z + np.where(sign == 0, -1.0, sign) * lean
        for j in (L_SHOULDER, R_SHOULDER):
            world[:, j, 2] = mid_z + (guess[:, j, 2] - mid_guess[:, 2])
        for j in range(0, 11):
            world[:, j, 2] = mid_z + (guess[:, j, 2] - mid_guess[:, 2])
        for chain in ((L_HIP, L_KNEE, L_ANKLE), (R_HIP, R_KNEE, R_ANKLE), (L_SHOULDER, L_ELBOW, L_WRIST), (R_SHOULDER, R_ELBOW, R_WRIST)):
            for a, b in zip(chain, chain[1:]):
                down(a, b)
        for ankle, ends in ((L_ANKLE, (L_HEEL, L_TOE)), (R_ANKLE, (R_HEEL, R_TOE)), (L_WRIST, (L_PINKY, L_INDEX, 21)), (R_WRIST, (R_PINKY, R_INDEX, 22))):
            for e in ends:
                world[:, e, 2] = world[:, ankle, 2] + (guess[:, e, 2] - guess[:, ankle, 2])
    # Spans the landmarker got wrong (--gap a,b;c,d: seconds of the video) are left out and
    # drawn between the frames either side (a catcher going down to a knee had his mitt taken
    # for his foot for half a second, and kicked his leg up, 2026-12-03).
    if args.gap:
        world = world.copy()
        for span in args.gap.split(";"):
            a, b = [float(v) for v in span.split(",")]
            world[(times >= a) & (times <= b)] = np.nan
    # Arms and legs found with little confidence (blurred in a fast throw, hidden behind the
    # body) are dropped and drawn between the frames either side.
    seen = data["image"][..., 2]
    raw = _fill(world.copy())
    world = world.copy()
    limbs = [L_ELBOW, R_ELBOW, L_WRIST, R_WRIST, L_PINKY, R_PINKY, L_INDEX, R_INDEX, 21, 22, L_KNEE, R_KNEE, L_ANKLE, R_ANKLE, L_HEEL, R_HEEL, L_TOE, R_TOE]
    hands = {L_ELBOW: [L_WRIST, L_PINKY, L_INDEX, 21], R_ELBOW: [R_WRIST, R_PINKY, R_INDEX, 22], L_WRIST: [L_PINKY, L_INDEX, 21], R_WRIST: [R_PINKY, R_INDEX, 22]}
    for j in limbs:
        weak = seen[:, j] < args.confidence
        world[weak, j] = np.nan
        for k in hands.get(j, []):
            world[weak, k] = np.nan
    world = _fill_each(world)
    # A landmark found with confidence in fewer than two frames is kept as found.
    world = np.where(np.isnan(world), raw, world)
    # Only the frames that are new pictures (slow motion repeats each one several times).
    repeat = float(data["repeat"]) if "repeat" in data else REPEAT
    fresh = data["change"] >= repeat if "change" in data and not args.every_frame else np.ones(len(times), bool)
    fresh[0] = True
    world, times = world[fresh], times[fresh]
    if args.trim:
        a, b = [float(v) for v in args.trim.split(",")]
        keep = (times >= a - 1e-6) & (times <= b + 1e-6)
        world, times = world[keep], times[keep]
    start = times[0]
    life = (times - start) / args.slow
    fps = args.fps
    out_t = np.arange(0.0, life[-1] + 1e-9, 1.0 / fps)
    world = _resample(world, np.interp(out_t, life, np.arange(len(life), dtype=float)))
    times = start + out_t * args.slow
    # MediaPipe: x to the picture's right, y down, z away from the camera. Game: y up.
    pts = np.stack([world[..., 0], -world[..., 1], -world[..., 2]], -1)
    if args.mirror:
        pts = pts[:, list(SWAP) + list(range(33, pts.shape[1]))] * np.array([-1.0, 1.0, 1.0])
    # Smoothed: the trunk and legs more than the arms, which move fastest in a throw.
    real = 1.0 / fps
    arms = [L_ELBOW, R_ELBOW, L_WRIST, R_WRIST, L_PINKY, R_PINKY, L_INDEX, R_INDEX, 21, 22]
    body = [j for j in range(33) if j not in arms]
    if pts.shape[1] > 33:
        body = body + [33]
    pts[:, body] = _smooth(pts[:, body], args.body_smooth / real)
    pts[:, arms] = _smooth(pts[:, arms], args.arm_smooth / real)

    # Facing at --face: across the hips is to the right.
    i_face = int(np.argmin(np.abs(times - args.face))) if args.face is not None else 0
    right = pts[i_face, R_HIP] - pts[i_face, L_HIP]
    right[1] = 0.0
    if args.front_view:
        # Facing the camera then: his right is straight across the picture.
        right[2] = 0.0
    right /= np.linalg.norm(right)
    up = np.array([0.0, 1.0, 0.0])
    forward = np.cross(up, right)
    basis = np.stack([right, up, -forward])
    pts = pts @ basis.T

    # One length per bone, the median over the clip; out from the hips and shoulders.
    chains = [(L_HIP, L_KNEE, L_ANKLE), (R_HIP, R_KNEE, R_ANKLE), (L_SHOULDER, L_ELBOW, L_WRIST), (R_SHOULDER, R_ELBOW, R_WRIST)]
    for chain in chains:
        for a, b in zip(chain, chain[1:]):
            length = np.median(np.linalg.norm(pts[:, b] - pts[:, a], axis=1))
            d = pts[:, b] - pts[:, a]
            fixed = pts[:, a] + d / np.linalg.norm(d, axis=1, keepdims=True) * length
            shift = fixed - pts[:, b]
            moved = [b]
            if b in (L_ANKLE, R_ANKLE):
                moved += [L_HEEL, L_TOE] if b == L_ANKLE else [R_HEEL, R_TOE]
            if b in (L_ELBOW, R_ELBOW):
                moved += [L_WRIST, L_PINKY, L_INDEX] if b == L_ELBOW else [R_WRIST, R_PINKY, R_INDEX]
            if b in (L_WRIST, R_WRIST):
                moved += [L_PINKY, L_INDEX] if b == L_WRIST else [R_PINKY, R_INDEX]
            for m in moved:
                pts[:, m] += shift
    leg = np.median(np.linalg.norm(pts[:, L_KNEE] - pts[:, L_HIP], axis=1) + np.linalg.norm(pts[:, L_ANKLE] - pts[:, L_KNEE], axis=1))
    pts *= LEG_M / leg

    # On the ground: the lowest point of either foot (heel or toe) at ground level.
    feet = {"L": [L_ANKLE, L_HEEL, L_TOE], "R": [R_ANKLE, R_HEEL, R_TOE]}
    low = {s: pts[:, ids, 1].min(axis=1) for s, ids in feet.items()}
    ground = np.minimum(low["L"], low["R"])
    if args.ground_all:
        # Lying (a slide, a dive): whatever of him is lowest is on the ground, a wrist's or knee's
        # width above it (the landmarks are inside the body).
        # (Not the arms: a hand put down behind him, nearer the camera, sits lower in the
        # picture than the ground under him, and lifted the whole slide off it.)
        body = [j for j in range(33) if j < 13 or j > 22]
        ground = np.minimum(ground, pts[:, body, 1].min(axis=1) - 0.04)
    if args.seat > 0.0:
        # Sitting on the ground (a slide): the model puts the hips of a man down on one hip a
        # good way above the leg folded under him, and the whole of him floated; once his hips
        # are as low as a man's sitting, they are on the ground at `seat`, and no leg goes
        # into it (2026-12-02).
        hips_y = (pts[:, L_HIP, 1] + pts[:, R_HIP, 1]) * 0.5
        up = hips_y - ground
        down = np.clip((0.62 - up) / 0.15, 0.0, 1.0)
        ground = ground + np.maximum(up - args.seat, 0.0) * down
    ground = _smooth(ground, 0.03 / real)
    if pts.shape[1] > 33:
        # (The picture's ground: see --ground-px.)
        ground = pts[:, 33, 1].copy()
        pts = pts[:, :33]
    pts[..., 1] -= ground[:, None]
    if args.seat > 0.0:
        legs = [L_KNEE, R_KNEE, L_ANKLE, R_ANKLE, L_HEEL, R_HEEL, L_TOE, R_TOE]
        pts[:, legs, 1] = np.maximum(pts[:, legs, 1], 0.04)
    for s in feet:
        low[s] = low[s] - ground

    # Ground covered: while a foot is down it stays where it is, and the body moves over it.
    n = len(pts)
    root = np.zeros((n, 3))
    foot_at = {s: pts[:, feet[s]].mean(axis=1) for s in feet}
    vel = np.zeros(3)
    for i in range(1, n):
        weights = {}
        for s in feet:
            speed = np.linalg.norm((foot_at[s][i] - foot_at[s][i - 1])[[0, 2]]) * fps
            h = 0.5 * (low[s][i] + low[s][i - 1])
            weights[s] = math.exp(-(h / 0.04) ** 2) * math.exp(-(speed / 2.5) ** 2)
        total = sum(weights.values())
        if total > 0.05:
            step = -sum(w * (foot_at[s][i] - foot_at[s][i - 1]) for s, w in weights.items()) / total
            step[1] = 0.0
            vel = step * fps
        root[i] = root[i - 1] + vel / fps
    root = _smooth(root, 0.05 / real)

    names = {"LeftUpperLeg": L_HIP, "LeftLowerLeg": L_KNEE, "LeftFoot": L_ANKLE,
             "RightUpperLeg": R_HIP, "RightLowerLeg": R_KNEE, "RightFoot": R_ANKLE,
             "LeftUpperArm": L_SHOULDER, "LeftLowerArm": L_ELBOW, "LeftHand": L_WRIST,
             "RightUpperArm": R_SHOULDER, "RightLowerArm": R_ELBOW, "RightHand": R_WRIST}
    order = ["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
             "LeftUpperArm", "LeftLowerArm", "LeftHand", "LeftHandTip", "RightUpperArm", "RightLowerArm",
             "RightHand", "RightHandTip", "ThoraxTop", "ThoraxBottom", "Root"]
    rows = []
    for i in range(n):
        p = pts[i]
        hips = (p[L_HIP] + p[R_HIP]) * 0.5
        shoulders = (p[L_SHOULDER] + p[R_SHOULDER]) * 0.5
        at = {k: p[v] for k, v in names.items()}
        at["LeftHandTip"] = (p[L_INDEX] + p[L_PINKY]) * 0.5
        at["RightHandTip"] = (p[R_INDEX] + p[R_PINKY]) * 0.5
        at["ThoraxTop"] = shoulders
        at["ThoraxBottom"] = hips + (shoulders - hips) * 0.55
        at["Root"] = root[i]
        row = []
        for k in order:
            v = at[k]
            row.extend([round(float(v[0]), 4), round(float(v[1]), 4), round(float(v[2]), 4)])
        rows.append(row)
    events = {}
    for part in (args.events or "").split(","):
        if "=" in part:
            k, v = part.split("=")
            events[k] = round((float(v) - times[0]) / args.slow, 4)
    clip = {"kind": args.kind, "side": args.side, "source": args.source, "fps": round(fps, 3),
            "ankle_height": ANKLE, "joints": order, "events": events, "frames": rows}
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, "w") as f:
        json.dump(clip, f)
    dist = np.linalg.norm(root[-1] - root[0])
    print("extract_video: %s %d frames %.2f s (life), went %.2f m, events %s" % (args.out, n, (n - 1) / fps, dist, events))


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    d = sub.add_parser("detect")
    d.add_argument("video")
    d.add_argument("out")
    d.add_argument("--start", type=float, default=0.0)
    d.add_argument("--end", type=float, default=-1.0)
    d.add_argument("--pick", default="")
    d.add_argument("--num", type=int, default=2)
    d.add_argument("--crop", default="0,0,1,1")
    d.add_argument("--rotate", type=int, default=0, choices=[0, 90, -90])
    d.add_argument("--upscale", type=float, default=1.0)
    # Below this mean grey change a frame is taken for a repeat (0: every frame is a new one,
    # for smooth slow motion of a small figure, whose frames all change little).
    d.add_argument("--repeat", type=float, default=REPEAT)
    sh = sub.add_parser("sheet")
    sh.add_argument("video")
    sh.add_argument("out")
    sh.add_argument("--count", type=int, default=24)
    sh.add_argument("--start", type=float, default=0.0)
    sh.add_argument("--end", type=float, default=-1.0)
    o = sub.add_parser("overlay")
    o.add_argument("video")
    o.add_argument("npz")
    o.add_argument("out")
    o.add_argument("--count", type=int, default=24)
    b = sub.add_parser("build")
    b.add_argument("npz")
    b.add_argument("out")
    b.add_argument("--slow", type=float, default=1.0)
    b.add_argument("--fps", type=float, default=60.0)
    b.add_argument("--confidence", type=float, default=0.3)
    # Every frame a new picture (footage at its own speed with someone nearly still, whose
    # frames differ by less than REPEAT).
    b.add_argument("--every-frame", action="store_true")
    b.add_argument("--ground-all", action="store_true")
    # Forward and up from the picture (a side view), not the model's guess of depth.
    b.add_argument("--side-view", action="store_true")
    b.add_argument("--ground-px", type=float, default=None)
    b.add_argument("--front-view", action="store_true")
    b.add_argument("--gap", default="")
    # Down on his seat (a slide): the hips this high (m) once he is sitting.
    b.add_argument("--seat", type=float, default=0.0)
    b.add_argument("--kind", default="fielding")
    b.add_argument("--side", default="R")
    b.add_argument("--source", default="video")
    b.add_argument("--mirror", action="store_true")
    b.add_argument("--events", default="")
    b.add_argument("--face", type=float, default=None)
    b.add_argument("--trim", default="")
    b.add_argument("--body-smooth", type=float, default=0.025)
    b.add_argument("--arm-smooth", type=float, default=0.0)
    args = ap.parse_args()
    {"detect": detect, "sheet": sheet, "overlay": overlay, "build": build}[args.cmd](args)


main()
