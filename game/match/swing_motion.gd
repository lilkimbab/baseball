class_name SwingMotion
extends RefCounted
## Plays a batting clip around a pitch: waiting in the stance, the load and stride as the
## pitch comes, the swing timed so that the barrel arrives when the game says it does, the
## finish, and back to the stance.
##
## The clip is one recorded swing with these moments marked: stride (the front foot starts to
## move), launch (the hands start forward), contact, and finish (the bat has come around).

enum Phase { IDLE, LOAD, SWING, FINISH }

## Typical time from release to the plate, used to time the stride before the pitch is thrown.
const NOMINAL_FLIGHT := 0.44
const LOAD_BLEND := 0.25
const RETURN_BLEND := 0.95
const FINISH_HOLD := 0.35
## The waiting motion. The recorded swings start well before the stride, and that stretch is
## not a stance: in many of them the hitter is still settling, rocking, waving the bat or
## lifting the front foot (up to 21 cm of chest, 45 cm of bat and 16 cm of front foot in the
## 20 forms). Played forward and back it made the batter rock and wave without end (the user:
## "the batter shakes far too much in the box before the pitch, and the stance looks odd").
## So the stance is the stillest moment of that stretch, held, with only as much of the
## recording around it as keeps the chest within IDLE_CHEST, the bat's end within IDLE_BAT and
## the feet within IDLE_FEET of it — breathing and a small waggle — swayed through slowly.
const IDLE_CHEST := 0.025
const IDLE_BAT := 0.06
const IDLE_FEET := 0.01
const IDLE_MOST := 0.4
const IDLE_PERIOD := 2.6
## On the way back from the finish the hands and the bat come down in front of him and up
## again (blend_turning): how far down and how far out in front at the middle (m), and how much
## of that the elbows follow. Straight from the finish to the stance the bat went across his
## face at the height of his helmet (the user, 2026-12-02).
const RETURN_DROP := 0.38
const RETURN_OUT := 0.2
const ELBOWS_FOLLOW := 0.5
## The upper body's joints: back from the finish they turn with the chest (blend_turning).
const UPPER: Array[StringName] = [&"ThoraxTop", &"ThoraxRight", &"RightUpperArm", &"RightLowerArm", &"RightHand", &"RightHandTip",
	&"LeftUpperArm", &"LeftLowerArm", &"LeftHand", &"LeftHandTip", &"BatGrip", &"BatSweetSpot"]
## His set is judged against the pose this long before the stride, by these joints.
const SET_BEFORE_STRIDE := 0.1
const SET_JOINTS: Array[StringName] = [&"ThoraxTop", &"BatGrip", &"BatSweetSpot", &"LeftFoot", &"RightFoot", &"LeftLowerLeg", &"RightLowerLeg", &"LeftHand", &"RightHand"]
## Joints watched for stillness.
const STILL_JOINTS: Array[StringName] = [&"ThoraxTop", &"BatGrip", &"BatSweetSpot", &"LeftFoot", &"RightFoot"]

var clip: JointClip
## The same batter's swings at a high and a low pitch, if there are any: the
## swing is blended toward one of them by the height the bat meets the ball.
var high: JointClip
var low: JointClip
var phase: Phase = Phase.IDLE
var stride := 0.0
var launch := 0.0
var contact := 0.0
var finish := 0.0

var _idle_length := 0.0
var _idle_clock := 0.0
## The stance: its moment in the clip and how far either side of it the waiting motion goes.
var set_time := 0.0
var idle_reach := 0.0
## Position in the clip while loading, swinging and finishing.
var _time := 0.0
var _rate := 1.0
var _held := 0.0
var _from: Dictionary[StringName, Vector3] = {}
var _blend := 1.0
var _blend_length := 0.1
## The blend under way is the way back from the finish (blend_turning).
var _turning := false
## How far the chest turns from the stance to the finish (radians, the way it turns): the way
## back is the same turn undone. (More than half a turn in some swings: taken the short way
## round he came back through facing the catcher.)
var swing_turn := 0.0
## The clip blended toward and how far (0 none, 1 all of it).
var _other: JointClip
var _other_weight := 0.0


func _init(source: JointClip) -> void:
	clip = source
	contact = clip.event(&"contact", clip.duration * 0.8)
	launch = clip.event(&"launch", contact - 0.13)
	stride = clip.event(&"stride", maxf(launch - 0.8, 0.0))
	finish = clip.event(&"finish", clip.duration)
	_idle_length = maxf(stride - 0.05, 0.05)
	_find_stance()
	var steps := 60
	var last := _chest_heading(clip.sample(set_time))
	for i: int in range(1, steps + 1):
		var now := _chest_heading(clip.sample(lerpf(set_time, finish, float(i) / steps)))
		swing_turn += angle_difference(last, now)
		last = now


## The stance: the stillest moment before the stride (joint movement summed over a fifth of a
## second, the later of two equally still moments preferred: less to do when the load starts)
## among those that are his set — knees as bent and the bat as high as just before the stride,
## and near that pose — and the reach of the recording around it that stays within the limits.
## (The stillest moment alone was in some recordings their first frame, the hitter still
## walking in: knees straight, feet together, the bat on his shoulder — the user, 2026-12-02:
## "what is this batting stance?".)
func _find_stance() -> void:
	var step := 1.0 / 30.0
	var times: Array[float] = []
	var t := 0.0
	while t <= _idle_length:
		times.append(t)
		t += step
	if times.size() < 3:
		set_time = _idle_length
		idle_reach = 0.0
		return
	var poses: Array = []
	for at: float in times:
		poses.append(clip.sample(at))
	var speed: Array[float] = []
	for i: int in times.size():
		var j := mini(i + 1, times.size() - 1)
		var k := maxi(i - 1, 0)
		var moved := 0.0
		for joint: StringName in STILL_JOINTS:
			if (poses[j] as Dictionary).has(joint):
				moved += ((poses[j] as Dictionary)[joint] as Vector3).distance_to((poses[k] as Dictionary)[joint])
		speed.append(moved)
	var ref := clip.sample(maxf(stride - SET_BEFORE_STRIDE, 0.0))
	var ref_knees := _knees(ref)
	var ref_tip := _bat_rise(ref)
	var best := -1
	var best_score := INF
	for i: int in times.size():
		var pose: Dictionary = poses[i]
		if _knees(pose) > maxf(ref_knees, 135.0) + 6.0 or _bat_rise(pose) < minf(ref_tip, 0.0) - 0.05:
			continue
		var sum := 0.0
		for d: int in range(-3, 4):
			sum += speed[clampi(i + d, 0, times.size() - 1)]
		var off := 0.0
		for joint: StringName in SET_JOINTS:
			if pose.has(joint) and ref.has(joint):
				off += (pose[joint] as Vector3).distance_to(ref[joint])
		var score := sum + 0.5 * off + 0.02 * (_idle_length - times[i])
		if score < best_score:
			best_score = score
			best = i
	if best < 0:
		# No moment of the stretch is his set: the pose just before the stride, held.
		set_time = maxf(stride - SET_BEFORE_STRIDE, 0.0)
		idle_reach = 0.0
		return
	set_time = times[best]
	var still: Dictionary = poses[best]
	var reach := 0
	while reach * step < IDLE_MOST:
		var lo := best - reach - 1
		var hi := best + reach + 1
		if lo < 0 or hi >= times.size():
			break
		if not _close(poses[lo], still) or not _close(poses[hi], still):
			break
		reach += 1
	idle_reach = reach * step


## How bent his knees are (the angle at each, hip to knee to ankle, both averaged: 180 straight).
static func _knees(pose: Dictionary) -> float:
	var total := 0.0
	for side: String in JointClip.SIDES:
		var hip := StringName(side + "UpperLeg")
		var knee := StringName(side + "LowerLeg")
		var ankle := StringName(side + "Foot")
		if not (pose.has(hip) and pose.has(knee) and pose.has(ankle)):
			return 0.0
		total += rad_to_deg(((pose[hip] as Vector3) - pose[knee]).angle_to((pose[ankle] as Vector3) - pose[knee]))
	return total / JointClip.SIDES.size()


## How far the bat's barrel stands above his hands (m).
static func _bat_rise(pose: Dictionary) -> float:
	if not (pose.has(&"BatSweetSpot") and pose.has(&"BatGrip")):
		return 0.0
	return (pose[&"BatSweetSpot"] as Vector3).y - (pose[&"BatGrip"] as Vector3).y


static func _close(pose: Dictionary, still: Dictionary) -> bool:
	var limits := {&"ThoraxTop": IDLE_CHEST, &"BatSweetSpot": IDLE_BAT, &"BatGrip": IDLE_BAT, &"LeftFoot": IDLE_FEET, &"RightFoot": IDLE_FEET}
	for joint: StringName in limits:
		if pose.has(joint) and still.has(joint) and (pose[joint] as Vector3).distance_to(still[joint]) > float(limits[joint]):
			return false
	return true


## Picks the high or low swing for a ball met at `height` metres: none at the main swing's own
## contact height, all of the other at its contact height, in proportion between.
func aim_height(height: float) -> void:
	_other = null
	_other_weight = 0.0
	var own := _contact_height(clip)
	var other := high if height > own else low
	if other == null:
		return
	var there := _contact_height(other)
	if absf(there - own) < 0.03:
		return
	_other = other
	_other_weight = clampf((height - own) / (there - own), 0.0, 1.0)


## How much higher (m) the barrel is at contact with the other swing mixed in (aim_height)
## than in the main swing alone.
func contact_shift() -> float:
	if _other == null:
		return 0.0
	return (_contact_height(_other) - _contact_height(clip)) * _other_weight


static func _contact_height(c: JointClip) -> float:
	var t := c.event(&"contact", c.duration * 0.8)
	var pose := c.sample(t)
	return pose[&"BatSweetSpot"].y if pose.has(&"BatSweetSpot") else 0.8


## The swing as it is now (the blend toward the high or low swing), kept at contact for a
## replay of it (replay_frame).
func keep() -> Dictionary:
	return {"other": _other, "weight": _other_weight}


## The swing `t` s from contact (negative before it) as kept() at contact, for a replay: played
## at the recording's own pace from just before the launch to the finish.
func replay_frame(kept: Dictionary, t: float) -> Dictionary[StringName, Vector3]:
	var time := clampf(contact + t, launch - 0.25, finish)
	var pose := clip.sample(time)
	var other: JointClip = kept.get("other")
	var weight: float = kept.get("weight", 0.0)
	if other != null and weight > 0.0:
		pose = JointClip.blend(pose, other.sample(_other_time(time, other)), weight)
	return pose


## How much of the reach to the ball the hands take at `t` s from contact (reach_weight, for a
## replay).
func replay_reach_weight(t: float) -> float:
	var time := contact + t
	return smoothstep(launch - 0.03, contact, time) if time < contact else 1.0 - smoothstep(contact, contact + 0.22, time)


## The other clip's time for a time in the main clip, matching the swing's marked moments.
func _other_time(t: float, other: JointClip = null) -> float:
	var a: Array[float] = [0.0, stride, launch, contact, finish, clip.duration]
	var o := other if other != null else _other
	var oc := o.event(&"contact", o.duration * 0.8)
	var ol := o.event(&"launch", oc - 0.13)
	var b: Array[float] = [0.0, o.event(&"stride", maxf(ol - 0.8, 0.0)), ol, oc, o.event(&"finish", o.duration), o.duration]
	for i: int in range(1, a.size()):
		if t <= a[i] or i == a.size() - 1:
			var span := maxf(a[i] - a[i - 1], 1e-4)
			return lerpf(b[i - 1], b[i], clampf((t - a[i - 1]) / span, 0.0, 1.0))
	return t


## How long before the release the load should start, so that the batter reaches the launch
## position as an ordinary fastball gets close.
func load_lead() -> float:
	return (launch - stride) - (NOMINAL_FLIGHT - (contact - launch))


## Starts the load and stride. The batter then waits in the launch position.
func begin_load() -> void:
	if phase != Phase.IDLE:
		return
	_start_blend(LOAD_BLEND)
	phase = Phase.LOAD
	_time = stride


## Starts the swing so that the barrel reaches contact `seconds` from now.
func begin_swing(seconds: float) -> void:
	if phase == Phase.SWING or phase == Phase.FINISH:
		return
	if phase == Phase.IDLE:
		# No load happened (a quick pitch): go straight to just before the launch.
		_start_blend(0.06)
		_time = maxf(launch - 0.05, stride)
	phase = Phase.SWING
	_rate = (contact - _time) / maxf(seconds, 0.02)


## The pitch is over. A batter who did not swing steps back into the stance; one who did
## finishes the swing first.
func relax() -> void:
	if phase == Phase.LOAD:
		_start_blend(RETURN_BLEND)
		phase = Phase.IDLE


## A new man in the box: in his stance at once. (The swing of the man before him, its way back
## to the stance not played out while the play's camera was away, went on in the next man of
## the same form under his card: his first second in the box the end of a swing — match_shots
## --hr-finish, 2026-12-06.)
func stand() -> void:
	phase = Phase.IDLE
	_blend = 1.0
	_time = set_time
	_other_weight = 0.0


func advance(delta: float) -> void:
	_idle_clock += delta
	if _blend < 1.0:
		_blend = minf(_blend + delta / _blend_length, 1.0)
	match phase:
		Phase.LOAD:
			# Ease into the launch position and wait there.
			_time = minf(_time + delta * clampf((launch - _time) / 0.1, 0.05, 1.0), launch)
		Phase.SWING:
			_time += delta * _rate
			if _time >= contact:
				phase = Phase.FINISH
				_held = 0.0
		Phase.FINISH:
			_rate = move_toward(_rate, 1.0, delta * 6.0)
			_time = minf(_time + delta * _rate, finish)
			if _time >= finish:
				_held += delta
				if _held >= FINISH_HOLD:
					_start_blend(RETURN_BLEND, true)
					phase = Phase.IDLE


func frame() -> Dictionary[StringName, Vector3]:
	var pose := clip.sample(_idle_time() if phase == Phase.IDLE else _time)
	if phase == Phase.IDLE:
		pose = stance_bat(pose)
	if _other != null and _other_weight > 0.0 and (phase == Phase.SWING or phase == Phase.FINISH):
		pose = JointClip.blend(pose, _other.sample(_other_time(_time)), _other_weight)
	if _blend < 1.0:
		var w := smoothstep(0.0, 1.0, _blend)
		var target := pose
		pose = blend_turning(_from, pose, w, -swing_turn) if _turning else JointClip.blend(_from, pose, w)
		if _turning:
			pose = bat_over_the_top(_from, target, pose, w)
	return pose


## The bat in the stance stands at least STANCE_BAT_RISE up (the sine of its angle above level),
## its heading kept. The recordings start a little before the stride, and in some the hitter is
## already in his load there, the bat laid back flat behind his head or its barrel dipped below
## his hands (b04, b05, b07, b10, b17: from 0.09 down to -0.56): held as the stance, the bat
## lay flat or hung down (the user, 2026-12-05: "몇몇 타자들의 방망이 들고 타격 대기하는 자세가
## 이상해"). The well-set ones hold it 0.55-0.9 up; from this stance the load (LOAD_BLEND) takes it
## down to the recording's, as a hitter lays his bat back as he loads.
const STANCE_BAT_RISE := 0.55


static func stance_bat(pose: Dictionary[StringName, Vector3]) -> Dictionary[StringName, Vector3]:
	if not pose.has(&"BatGrip") or not pose.has(&"BatSweetSpot"):
		return pose
	var grip: Vector3 = pose[&"BatGrip"]
	var along: Vector3 = pose[&"BatSweetSpot"] - grip
	var length := along.length()
	if length < 0.01:
		return pose
	var was := along / length
	if was.y >= STANCE_BAT_RISE:
		return pose
	var level := Vector3(was.x, 0.0, was.z)
	if level.length() < 0.05:
		level = Vector3.BACK
	var dir := level.normalized() * sqrt(1.0 - STANCE_BAT_RISE * STANCE_BAT_RISE) + Vector3.UP * STANCE_BAT_RISE
	var out := pose.duplicate()
	out[&"BatSweetSpot"] = grip + dir * length
	# The hands turned with it about the grip, each as far up the handle as it was.
	var turn := Quaternion(was, dir) if was.cross(dir).length() > 1e-4 else Quaternion.IDENTITY
	for joint: StringName in [&"LeftHand", &"RightHand", &"LeftHandTip", &"RightHandTip"]:
		if pose.has(joint):
			out[joint] = grip + turn * (pose[joint] - grip)
	return out


## The bat on the way back from the finish into the stance: lifted up and over, its direction
## turned from the finish's through straight up to the stance's, not drawn straight from one
## to the other (the user, 2026-12-03/04: it went through his back and hips on the way).
static func bat_over_the_top(from: Dictionary[StringName, Vector3], to: Dictionary[StringName, Vector3], pose: Dictionary[StringName, Vector3], w: float) -> Dictionary[StringName, Vector3]:
	for joint: StringName in [&"BatGrip", &"BatSweetSpot"]:
		if not from.has(joint) or not to.has(joint) or not pose.has(joint):
			return pose
	var start := (from[&"BatSweetSpot"] - from[&"BatGrip"]).normalized()
	var finish := (to[&"BatSweetSpot"] - to[&"BatGrip"]).normalized()
	var length := (pose[&"BatSweetSpot"] - pose[&"BatGrip"]).length()
	var up := Vector3.UP
	var dir := (start.slerp(up, w * 2.0) if w < 0.5 else up.slerp(finish, w * 2.0 - 1.0)).normalized()
	var was := (pose[&"BatSweetSpot"] - pose[&"BatGrip"]).normalized()
	var grip: Vector3 = pose[&"BatGrip"]
	var out := pose.duplicate()
	out[&"BatSweetSpot"] = grip + dir * length
	# The hands turned with it, each as far up the handle as it was (they were left where they
	# were, off the bat).
	var turn := Quaternion(was, dir) if was.cross(dir).length() > 1e-4 else Quaternion.IDENTITY
	for joint: StringName in [&"LeftHand", &"RightHand", &"LeftHandTip", &"RightHandTip"]:
		if pose.has(joint):
			out[joint] = grip + turn * (pose[joint] - grip)
	return out


## A mix of two poses in which the upper body turns between them about the foot of the spine —
## its shape mixed as seen from the chest, the chest's heading turned — rather than each joint
## going in a straight line: back from the finish (the chest turned to the pitcher, the bat
## round the far shoulder) straight lines drew the shoulders in, bent him over and swept his
## hands and the bat across his head (the user, 2026-12-02: "at the end, after he hits, he
## twists his body grotesquely coming back").
## The legs go straight, as before: the feet stay where they are.
## `around`: about how far the chest should turn on the way (radians, signed); the way round
## nearest it is taken (by default the shorter).
static func blend_turning(from: Dictionary[StringName, Vector3], to: Dictionary[StringName, Vector3], weight: float, around: float = 0.0) -> Dictionary[StringName, Vector3]:
	var out := JointClip.blend(from, to, weight)
	for joint: StringName in [&"ThoraxBottom", &"RightUpperArm", &"LeftUpperArm"]:
		if not from.has(joint) or not to.has(joint):
			return out
	var turn_from := _chest_heading(from)
	var turn_to := _chest_heading(to)
	var way := angle_difference(turn_from, turn_to)
	for other: float in [way + TAU, way - TAU]:
		if absf(other - around) < absf(way - around):
			way = other
	var turn := turn_from + way * weight
	var base_from: Vector3 = from[&"ThoraxBottom"]
	var base_to: Vector3 = to[&"ThoraxBottom"]
	var base := base_from.lerp(base_to, weight)
	# (In front of the chest is -z once its turn is taken off: the shoulders' line along +x.)
	var dip := sin(PI * weight) * Vector3(0.0, -RETURN_DROP, -RETURN_OUT)
	for joint: StringName in UPPER:
		if not from.has(joint) or not to.has(joint):
			continue
		var a := (from[joint] - base_from).rotated(Vector3.UP, -turn_from)
		var b := (to[joint] - base_to).rotated(Vector3.UP, -turn_to)
		var local := a.lerp(b, weight)
		var name := String(joint)
		if name.ends_with("Hand") or name.ends_with("HandTip") or name.begins_with("Bat"):
			local += dip
		elif name.ends_with("LowerArm"):
			local += dip * ELBOWS_FOLLOW
		out[joint] = base + local.rotated(Vector3.UP, turn)
	return out


## Which way the chest faces: the turn of the line across the shoulders (as Puppet reads it).
static func _chest_heading(pose: Dictionary[StringName, Vector3]) -> float:
	var across: Vector3 = pose[&"RightUpperArm"] - pose[&"LeftUpperArm"]
	return atan2(-across.z, across.x)


## How strongly the hands should be drawn toward the point the batter swings at: nothing
## before the launch, full at contact, fading out through the finish.
func reach_weight() -> float:
	match phase:
		Phase.SWING:
			return smoothstep(launch - 0.03, contact, _time)
		Phase.FINISH:
			return 1.0 - smoothstep(contact, contact + 0.22, _time)
	return 0.0


## Position in the clip (seconds) of the pose being shown, for tools and tests.
func clip_time() -> float:
	return _idle_time() if phase == Phase.IDLE else _time


func _start_blend(seconds: float, turning: bool = false) -> void:
	_from = frame()
	_blend = 0.0
	_blend_length = seconds
	_turning = turning


func _idle_time() -> float:
	return set_time + idle_reach * sin(TAU * _idle_clock / IDLE_PERIOD)
