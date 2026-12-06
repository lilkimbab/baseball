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
	return done_at() - offset


## The same, in the recording's own time (frame_at).
func done_at() -> float:
	if recover != null:
		return clip.duration + (recover.duration - _rec_from) / RECOVER_RATE + RECOVER_SETTLE
	return clip.duration + TAIL + HOLD + RECOVER


## Joint positions `clock` seconds after the delivery started. Zero or less is the set
## position the pitcher waits in.
func frame(clock: float) -> Dictionary[StringName, Vector3]:
	return frame_at(clock + offset)


## Joint positions `clock` seconds into the recording (frame() counts from where this delivery
## starts in it: a pitcher still on his way back when the next pitch is set up keeps his place
## in the recording, whether that one is from the windup or the stretch).
func frame_at(clock: float) -> Dictionary[StringName, Vector3]:
	if clock <= offset:
		return set_hands(clip.sample(offset), 1.0)
	if recover != null and clock > clip.duration - RECOVER_JOIN:
		return _recovering(clock)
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


## After the delivery, recorded (GestureMotion pitch_recover, CMU 124_02's first pitch: the
## back foot coming round and down, the steps back to the rubber; tools/mocap/fix_gestures.py)
## when the pack has it. The delivery recordings stop in the follow-through; he had been held
## there, frozen with his back leg in the air, for 0.6 s and then drawn straight across to his
## set, the leg sweeping through the air (the user, 2026-12-06: "투수가 공을 던지고 자세가 다시
## 투구폼으로 돌아올때 뭔가 불안전해"). The recovery is joined to the delivery over its last
## RECOVER_JOIN s at the same time after the release, played at RECOVER_RATE (the recorded
## pitcher walks back slowly), and settles into the set over RECOVER_SETTLE. Each foot is carried
## from where this delivery leaves it to where its set has it as the recording moves that foot,
## so a foot that is down stays down; the trunk and arms go with the middle of the two, and
## every foot is kept on the slope of the mound (the recording was made on a flat floor).
var recover: JointClip
const RECOVER_RATE := 1.2
const RECOVER_JOIN := 0.2
const RECOVER_SETTLE := 0.35
var _rec_from := 0.0
var _rec_scale := 1.0
var _rec_floor := 0.0
var _rec_start: Dictionary[String, Vector3] = {}
var _rec_end: Dictionary[StringName, Vector3] = {}
var _rec_path: Dictionary[String, PackedFloat32Array] = {}
const PATH_STEP := 1.0 / 60.0


func set_recover(source: JointClip) -> void:
	recover = source
	if source == null:
		return
	_rec_scale = clip.leg_length / maxf(source.leg_length, 0.1)
	_rec_from = clampf(source.event(&"release") + clip.duration - _full_release, RECOVER_JOIN * RECOVER_RATE, source.duration)
	# The recording's floor: the lowest its feet come.
	_rec_floor = INF
	var u := 0.0
	while u <= source.duration:
		var f := source.sample(u)
		_rec_floor = minf(_rec_floor, minf(f[&"LeftFoot"].y, f[&"RightFoot"].y) * _rec_scale)
		u += PATH_STEP
	# How far each foot has gone (over the ground) from the join, to carry it by.
	for side: String in JointClip.SIDES:
		var foot := StringName(side + "Foot")
		var path := PackedFloat32Array([0.0])
		var last := source.sample(_rec_from)[foot]
		u = _rec_from + PATH_STEP
		while u <= source.duration + PATH_STEP * 0.5:
			var at := source.sample(minf(u, source.duration))[foot]
			path.append(path[-1] + Vector2(at.x - last.x, at.z - last.z).length())
			last = at
			u += PATH_STEP
		_rec_path[side] = path
	var finish := clip.sample(clip.duration)
	var joined := _recorded(_rec_from)
	for side: String in JointClip.SIDES:
		var foot := StringName(side + "Foot")
		_rec_start[side] = finish[foot] - joined[foot]
	_rec_end = _recorded(source.duration)


## The recovery's frame `u` s into its recording, at this pitcher's size, standing on the floor
## of the recording (y from the floor, as this delivery's feet are).
func _recorded(u: float) -> Dictionary[StringName, Vector3]:
	var f := recover.sample(u)
	var out: Dictionary[StringName, Vector3] = {}
	for joint: StringName in f:
		if joint == &"Root":
			continue
		var p: Vector3 = f[joint] * _rec_scale
		out[joint] = Vector3(p.x, p.y - _rec_floor, p.z)
	# (The deliveries turn the chest by a point on its right; the recovery has the shoulders.)
	if out.has(&"ThoraxTop") and not out.has(&"ThoraxRight"):
		out[&"ThoraxRight"] = out[&"ThoraxTop"] + (out[&"RightUpperArm"] - out[&"LeftUpperArm"]) * 0.5
	return out


## How much of its way back (0 to 1) a foot has gone `u` s into the recovery.
func _went(side: String, u: float) -> float:
	var path: PackedFloat32Array = _rec_path[side]
	if path.size() < 2 or path[-1] < 0.05:
		return clampf((u - _rec_from) / maxf(recover.duration - _rec_from, 0.01), 0.0, 1.0)
	var k := clampf((u - _rec_from) / PATH_STEP, 0.0, float(path.size() - 1))
	var i := mini(int(k), path.size() - 2)
	return lerpf(path[i], path[i + 1], k - float(i)) / path[-1]


func _recovering(at: float) -> Dictionary[StringName, Vector3]:
	var set_frame := set_hands(clip.sample(offset), 1.0)
	var u := _rec_from + (at - clip.duration) * RECOVER_RATE
	var now := _carried(clampf(u, 0.0, recover.duration), set_frame)
	if at < clip.duration:
		return JointClip.blend(clip.sample(at), now, smoothstep(clip.duration - RECOVER_JOIN, clip.duration, at))
	var past := (u - recover.duration) / RECOVER_RATE
	if past <= 0.0:
		return now
	return JointClip.blend(now, set_frame, smoothstep(0.0, RECOVER_SETTLE, past))


## The recovery at `u`, each foot carried from the delivery's end toward the set by how far the
## recording has taken it, the rest with the middle of the feet; every joint raised by the
## mound's height under it (the line from the stride foot's landing up to the rubber).
func _carried(u: float, set_frame: Dictionary[StringName, Vector3]) -> Dictionary[StringName, Vector3]:
	var f := _recorded(u)
	var finish := clip.sample(clip.duration)
	var landing: Vector3 = finish[&"LeftFoot"]
	var rubber := minf(set_frame[&"LeftFoot"].y, set_frame[&"RightFoot"].y)
	var by: Dictionary[String, Vector3] = {}
	for side: String in JointClip.SIDES:
		var foot := StringName(side + "Foot")
		var to_set: Vector3 = set_frame[foot] - _rec_end[foot]
		by[side] = _rec_start[side].lerp(to_set, _went(side, u))
		by[side].y = 0.0
	var middle := (by["Left"] + by["Right"]) * 0.5
	var out: Dictionary[StringName, Vector3] = {}
	for joint: StringName in f:
		var move := middle
		for side: String in JointClip.SIDES:
			if joint == StringName(side + "Foot"):
				move = by[side]
			elif joint == StringName(side + "LowerLeg"):
				move = (by[side] + middle) * 0.5
		var p: Vector3 = f[joint] + move
		# The mound under him: the rubber's height at the rubber, the landing's where he landed.
		var down := clampf(p.z / minf(landing.z, -0.1), 0.0, 1.0)
		p.y += lerpf(rubber, landing.y, down)
		out[joint] = p
	return out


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
