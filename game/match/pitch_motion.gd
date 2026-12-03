class_name PitchMotion
extends RefCounted
## Timing of a pitching clip: waiting in the set position, the delivery, the follow-through,
## and the return to the set position for the next pitch.

## The recording stops while the pitcher is still moving; the last part is slowed to a stop.
const TAIL := 0.15
## Seconds the follow-through is held, then seconds taken to get back to the set position.
const HOLD := 0.3
const RECOVER := 0.8
const STRETCH_LEAD := 0.35
## Longest step (m) the pitcher takes walking back, and how high the stepping foot comes up.
const WALK_STEP := 0.55
const STEP_LIFT := 0.07
## The part of each step's time a foot is in the air; the rest both feet are down.
const STEP_SHARE := 0.85

var clip: JointClip
## Seconds from the start of the delivery to the release of the ball.
var release_time := 0.0
## Seconds of the recording skipped at the start: none from the windup, the start of the leg
## lift from the set position.
var offset := 0.0
var _full_release := 0.0
## When (s into the recording) the hands come apart for the throw: until then the ball is in
## the glove.
var hand_break := 0.0
## Wrists further apart than this (m) have broken.
const HANDS_APART := 0.35
## Seconds over which the ball hand leaves the glove's pocket for the recording's own path.
const BREAK_EASE := 0.15


func _init(source: JointClip) -> void:
	clip = source
	_full_release = clip.event(&"release", clip.duration * 0.85)
	release_time = _full_release
	# The last moment before the release that his hands are together (some windups start with
	# the hands apart and bring them together after: from the start, the break was found before
	# the set, and the ball hand was left 20 cm off the glove in it).
	var t := _full_release
	while t > 0.0:
		var f := clip.sample(t)
		if f.has(&"LeftHand") and f.has(&"RightHand") and (f[&"LeftHand"] as Vector3).distance_to(f[&"RightHand"]) <= HANDS_APART:
			break
		t -= 1.0 / 60.0
	hand_break = maxf(t, 0.0)


## How much of the way the ball hand is held in the glove `clock` s into the delivery: wholly
## in the set and the leg lift, letting go over BREAK_EASE before the hands break.
func hands_together(clock: float) -> float:
	var at := maxf(clock, 0.0) + offset
	return 1.0 - smoothstep(hand_break - BREAK_EASE * 1.5, hand_break - BREAK_EASE * 0.5, at)


## With runners on the pitcher works from the set position: the delivery starts at the leg
## lift (STRETCH_LEAD before the knee is highest), about 1.0 to 1.4 seconds to release (a KBO
## quick motion is 1.2 to 1.5). Without runners he takes the whole delivery.
func use_stretch(stretch: bool) -> void:
	var peak := clip.event(&"knee_peak", -1.0)
	offset = clampf(_lift_start(peak), 0.0, maxf(_full_release - 0.6, 0.0)) if stretch and peak > 0.0 else 0.0
	release_time = _full_release - offset


## When his front foot leaves the ground for the leg lift (s into the recording), at most
## STRETCH_LEAD before the knee is highest: the set position starts from both feet down (from
## a fixed STRETCH_LEAD some of them stood waiting with the knee already half up, the user
## 2026-12-04).
const FOOT_DOWN := 0.03
const STRETCH_LEAD_MOST := 0.5


func _lift_start(peak: float) -> float:
	var ground := INF
	var t := 0.0
	while t <= peak:
		var f := clip.sample(t)
		if f.has(&"LeftFoot"):
			ground = minf(ground, (f[&"LeftFoot"] as Vector3).y)
		t += 1.0 / 60.0
	if ground == INF:
		return peak - STRETCH_LEAD
	t = peak
	while t > maxf(peak - 1.2, 0.0):
		if (clip.sample(t)[&"LeftFoot"] as Vector3).y <= ground + FOOT_DOWN:
			break
		t -= 1.0 / 60.0
	# (Not longer than STRETCH_LEAD_MOST from the lift to the knee at its highest: a windup's slow
	# high kick made a stretch delivery 1.6 s to the plate, where a set's is about 1.2 to 1.4.)
	return clampf(t, peak - STRETCH_LEAD_MOST, peak - STRETCH_LEAD)


## Seconds after the start of the delivery at which the pitcher is back in the set position.
func length() -> float:
	return clip.duration - offset + TAIL + HOLD + RECOVER


## Joint positions `clock` seconds after the delivery started. Zero or less is the set
## position the pitcher waits in.
func frame(clock: float) -> Dictionary[StringName, Vector3]:
	clock += offset
	if clock <= offset:
		return set_hands(clip.sample(offset), 1.0)
	var slow_from := clip.duration - TAIL
	if clock <= slow_from:
		return set_hands(clip.sample(clock), _set_hands_weight(clock))
	# Decelerate through the last TAIL seconds of the recording over twice that time.
	var u := clampf((clock - slow_from) / (TAIL * 2.0), 0.0, 1.0)
	var finish := clip.sample(slow_from + TAIL * (1.0 - (1.0 - u) * (1.0 - u)))
	var back := (clock - clip.duration - TAIL - HOLD) / RECOVER
	if back <= 0.0:
		return finish
	return walk_back(finish, set_hands(clip.sample(offset), 1.0), minf(back, 1.0))


## The set: the hands together in front of him at the belt, the glove over the ball (the user,
## 2026-12-04: "투수 손 모양이 이상해" — a pitcher in the stretch waited with his hands up
## behind his head: the stretch starts a windup recording at its leg lift, where its hands are
## over the head, and the windup's own first frame has them up for some). Held through the
## leg lift from the stretch until SET_HANDS_LET_GO s before the hands break, and from the
## windup for the first WINDUP_HANDS_UP s of the delivery; the recording's own hands from then.
const SET_HANDS_LET_GO := 0.3
const WINDUP_HANDS_UP := 0.4
## Where the hands rest (m, from the bottom of his rib cage): this far in front and up.
const SET_HANDS_AHEAD := 0.24
const SET_HANDS_UP := 0.02


func _set_hands_weight(at: float) -> float:
	if offset > 0.0:
		return 1.0 - smoothstep(hand_break - SET_HANDS_LET_GO, hand_break, at)
	return 1.0 - smoothstep(0.0, WINDUP_HANDS_UP, at)


static func set_hands(f: Dictionary[StringName, Vector3], weight: float) -> Dictionary[StringName, Vector3]:
	if weight <= 0.0 or not f.has(&"ThoraxTop") or not f.has(&"ThoraxBottom") or not f.has(&"LeftUpperArm"):
		return f
	var up := (f[&"ThoraxTop"] - f[&"ThoraxBottom"]).normalized()
	var across := (f[&"RightUpperArm"] - f[&"LeftUpperArm"])
	across = (across - up * across.dot(up)).normalized()
	# (The figure faces -Z: forward is up crossed with his right.)
	var ahead := up.cross(across)
	var rest := f[&"ThoraxBottom"] + up * SET_HANDS_UP + ahead * SET_HANDS_AHEAD
	var out := f.duplicate()
	# The glove hand a little to the glove side, its fingers up; the ball hand's wrist behind
	# and to its side, its fingers in the glove (DuelScene.pose_delivery finishes the ball
	# into the pocket).
	var glove := rest - across * 0.04
	var ball := rest + across * 0.08 - ahead * 0.04
	var want := {&"LeftHand": glove, &"LeftHandTip": glove + up * 0.07 + ahead * 0.05,
		&"RightHand": ball, &"RightHandTip": ball - across * 0.07 + ahead * 0.05}
	for side: String in ["Left", "Right"]:
		var shoulder: Vector3 = f[StringName(side + "UpperArm")]
		var wrist: Vector3 = want[StringName(side + "Hand")]
		var out_side := -across if side == "Left" else across
		want[StringName(side + "LowerArm")] = shoulder.lerp(wrist, 0.5) - up * 0.1 + out_side * 0.08
	for joint: StringName in want:
		if out.has(joint):
			out[joint] = (out[joint] as Vector3).lerp(want[joint], weight)
	return out


## The glove's pocket toward the ball hand, that hand's palm into it, for as long as the hands are
## together (`together` above a half): the glove hides the hand from the batter (left to the
## arm's own roll, the pocket faced out and the bare hand sat in front of it with its fingers
## spread: the user, 2026-12-04, "투수 공 던지기 전 손 모양이 아예 이상하다"; given only in the
## set, the pocket turned away a fifth of a second into the windup and the ball was 20 cm out).
static func palms(f: Dictionary[StringName, Vector3], together: float) -> Dictionary[StringName, Vector3]:
	if together < 0.5 or not f.has(&"ThoraxTop") or not f.has(&"ThoraxBottom") or not f.has(&"LeftUpperArm"):
		return f
	var up := (f[&"ThoraxTop"] - f[&"ThoraxBottom"]).normalized()
	var across := (f[&"RightUpperArm"] - f[&"LeftUpperArm"])
	across = (across - up * across.dot(up)).normalized()
	var ahead := up.cross(across)
	var out := f.duplicate()
	out[&"LeftPalm"] = f[&"LeftHand"] + across * 0.3 - ahead * 0.1
	out[&"RightPalm"] = f[&"RightHand"] - across * 0.3 + ahead * 0.05
	return out


## From the follow-through back to the set position, `back` from 0 to 1. The
## body goes back at an even pace while the feet take turns, the farther one first: one stays
## planted while the other is picked up and put down nearer the rubber, so neither slides.
static func walk_back(finish: Dictionary[StringName, Vector3], set_frame: Dictionary[StringName, Vector3], back: float) -> Dictionary[StringName, Vector3]:
	var out := JointClip.blend(finish, set_frame, smoothstep(0.0, 1.0, back))
	if not finish.has(&"LeftFoot") or not set_frame.has(&"LeftFoot"):
		return out
	var away: Dictionary[String, float] = {}
	for side: String in JointClip.SIDES:
		var d := set_frame[StringName(side + "Foot")] - finish[StringName(side + "Foot")]
		away[side] = Vector2(d.x, d.z).length()
	var first := "Left" if away["Left"] >= away["Right"] else "Right"
	var steps := clampi(ceili(maxf(away["Left"], away["Right"]) / WALK_STEP) * 2, 2, 6)
	for side: String in JointClip.SIDES:
		var turn := 0 if side == first else 1
		@warning_ignore("integer_division")
		var own := (steps + 1 - turn) / 2
		var done := 0.0
		var lift := 0.0
		for k: int in range(turn, steps, 2):
			# Each step ends a little before the next begins: both feet are down between.
			var u := clampf((back * steps - k) / STEP_SHARE, 0.0, 1.0)
			done += smoothstep(0.0, 1.0, u) / own
			lift = maxf(lift, sin(PI * u))
		var foot := StringName(side + "Foot")
		var at := finish[foot].lerp(set_frame[foot], minf(done, 1.0)) + Vector3.UP * (STEP_LIFT * lift)
		var moved := at - out[foot]
		out[foot] = at
		var knee := StringName(side + "LowerLeg")
		out[knee] += moved * 0.5
	return out
