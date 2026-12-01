class_name PuppetPose
extends RefCounted
## A body pose given by where things are rather than by joint angles: pelvis position and
## heading, how the spine leans, and targets for hands and feet. Coordinates are in the
## puppet's own space: +X right, +Y up, -Z forward (the way it faces).

var hips := Vector3(0.0, 0.93, 0.0)
## Heading of the pelvis in radians about +Y; positive turns to the puppet's left.
var hips_yaw := 0.0
## Extra rotation of the shoulders relative to the pelvis.
var twist := 0.0
## Forward lean of the spine in radians.
var lean := 0.0
var r_hand := Vector3(0.25, 0.9, -0.1)
var l_hand := Vector3(-0.25, 0.9, -0.1)
var r_foot := Vector3(0.12, 0.08, 0.0)
var l_foot := Vector3(-0.12, 0.08, 0.0)
## Direction of the bat from the hands. Zero length = no bat in this pose.
var bat_dir := Vector3.ZERO


## Builds a position from (right, up, forward) which reads more naturally than -Z forward.
static func at(right: float, up: float, forward: float) -> Vector3:
	return Vector3(right, up, -forward)


func blend(to: PuppetPose, t: float) -> PuppetPose:
	var out := PuppetPose.new()
	out.hips = hips.lerp(to.hips, t)
	out.hips_yaw = lerpf(hips_yaw, to.hips_yaw, t)
	out.twist = lerpf(twist, to.twist, t)
	out.lean = lerpf(lean, to.lean, t)
	out.r_hand = r_hand.lerp(to.r_hand, t)
	out.l_hand = l_hand.lerp(to.l_hand, t)
	out.r_foot = r_foot.lerp(to.r_foot, t)
	out.l_foot = l_foot.lerp(to.l_foot, t)
	out.bat_dir = bat_dir.lerp(to.bat_dir, t)
	return out


## A recorded frame (joint positions in the figure's own space, facing -Z: MotionMatcher,
## GestureMotion) as a pose: where the pelvis is and which way it faces, how the shoulders are
## turned on it and the spine leans, and where the wrists and ankles are.
static func from_joints(frame: Dictionary[StringName, Vector3]) -> PuppetPose:
	var p := PuppetPose.new()
	if not frame.has(&"LeftUpperLeg") or not frame.has(&"RightUpperLeg"):
		return p
	var left: Vector3 = frame[&"LeftUpperLeg"]
	var right: Vector3 = frame[&"RightUpperLeg"]
	p.hips = (left + right) * 0.5
	var across := right - left
	p.hips_yaw = atan2(-across.z, across.x)
	if frame.has(&"ThoraxTop"):
		var up: Vector3 = frame[&"ThoraxTop"] - p.hips
		p.lean = atan2(-up.z, up.y)
	if frame.has(&"LeftUpperArm") and frame.has(&"RightUpperArm"):
		var shoulders: Vector3 = frame[&"RightUpperArm"] - frame[&"LeftUpperArm"]
		p.twist = wrapf(atan2(-shoulders.z, shoulders.x) - p.hips_yaw, -PI, PI)
	p.l_hand = frame.get(&"LeftHand", p.l_hand)
	p.r_hand = frame.get(&"RightHand", p.r_hand)
	p.l_foot = frame.get(&"LeftFoot", p.l_foot)
	p.r_foot = frame.get(&"RightFoot", p.r_foot)
	return p
