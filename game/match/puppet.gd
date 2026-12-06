class_name Puppet
extends Node3D
## Greybox mannequin: capsules and spheres placed between joint positions that are worked
## out from a PuppetPose with two-bone IK. Joint names follow the final skeleton's bone names
## so the same poses can drive the real player model from stage S3b on.

const HEAD_RADIUS := 0.115
## How far along the bat from the knob the hands' midpoint and the sweet spot are (m).
const BAT_GRIP_FROM_KNOB := 0.09
const BAT_SWEET_FROM_KNOB := 0.68

## Body proportions in metres. SkinnedPuppet replaces these with the model's own.
var spine := 0.5
var shoulder_half := 0.19
## How far below the top of the spine the shoulder joints sit.
var shoulder_drop := 0.07
var hip_half := 0.1
var upper_arm := 0.29
var lower_arm := 0.27
var upper_leg := 0.44
var lower_leg := 0.43

@export var jersey := Color(0.9, 0.9, 0.93)
@export var pants := Color(0.82, 0.82, 0.85)
@export var cap := Color(0.1, 0.15, 0.35)
@export var skin := Color(0.85, 0.66, 0.52)
@export var show_bat := false
@export var show_glove := true

## How a hand is held. Only the skinned model has fingers; the mannequin ignores this.
enum Grip { RELAXED, BAT, BALL, GLOVE }

var left_grip: Grip = Grip.RELAXED
var right_grip: Grip = Grip.RELAXED
## &"cap" or &"helmet".
var headgear: StringName = &"cap"
## Extra equipment worn over the uniform: any of SkinnedPuppet.OPTIONAL_GEAR (the umpire's
## mask, the catcher's helmet, cage, throat guard, chest protector and shin guards).
var gear: Array[StringName] = []
## Point the head should face, in the puppet's space. Used when has_look_target is true.
var look_target := Vector3.ZERO
var has_look_target := false

## Seconds between this pose and the one before it. A recorded hand's speed is worked out
## from it. Set it before posing when frames are not a sixtieth of a second apart.
var frame_time := 1.0 / 60.0

## Joint positions from the last apply(), keyed by bone name, in the puppet's space.
var joints: Dictionary[StringName, Vector3] = {}
## Pelvis and chest frames and the line of the spine from the last pose, in the puppet's space.
var hip_basis := Basis.IDENTITY
var chest_basis := Basis.IDENTITY
var spine_dir := Vector3.UP
## Where the bat is held and which way it points, in the puppet's space, from the last pose.
var bat_grip := Vector3.ZERO
## Where along the line from the left hand to the right the bat is held (0 the left hand, 1 the
## right): between them with both hands on it, at the one still holding it when the other has
## let go (a recorded swing's own grip, SkinnedPuppet; the key poses hold it in both).
var bat_grip_share := 0.5
var bat_dir := Vector3.ZERO

var _parts: Dictionary[StringName, MeshInstance3D] = {}


func _ready() -> void:
	_limb(&"Torso", 0.16, spine + 0.1, jersey)
	_ball(&"Hips", 0.15, pants)
	_ball(&"Head", HEAD_RADIUS, skin)
	_ball(&"Cap", HEAD_RADIUS * 1.04, cap)
	for side: String in ["Left", "Right"]:
		_limb(StringName(side + "UpperArm"), 0.052, upper_arm, jersey)
		_limb(StringName(side + "LowerArm"), 0.043, lower_arm, skin)
		_limb(StringName(side + "UpperLeg"), 0.078, upper_leg, pants)
		_limb(StringName(side + "LowerLeg"), 0.058, lower_leg, pants)
		_ball(StringName(side + "Hand"), 0.05, skin)
		_box(StringName(side + "Foot"), Vector3(0.1, 0.07, 0.26), Color(0.08, 0.08, 0.08))
	_build_props()
	apply(PuppetClips.fielder_ready())


func _build_props() -> void:
	_limb(&"Bat", 0.03, PuppetClips.BAT_LENGTH, Color(0.72, 0.56, 0.36))
	_ball(&"Glove", 0.085, Color(0.42, 0.25, 0.12))


func set_colors(jersey_color: Color, pants_color: Color, cap_color: Color) -> void:
	jersey = jersey_color
	pants = pants_color
	cap = cap_color


## Makes the head face a point given in world space.
func look_at_world(world_point: Vector3) -> void:
	look_target = to_local(world_point)
	has_look_target = true


## Name and number shown on the back of the jersey. The mannequin has no jersey to print on.
func set_back_lettering(_number: int, _player_name: String, _ink: Color = Color.BLACK) -> void:
	pass


func apply(pose: PuppetPose) -> void:
	bat_grip_share = 0.5
	solve(pose)
	_show(pose.bat_dir)


## Eases the next poses in from the one shown now over `seconds` (the player model; the
## mannequin changes at once).
func ease_from_shown(_seconds: float) -> void:
	pass


## Moves an easing begun by ease_from_shown on by a frame.
func ease_step(_dt: float) -> void:
	pass


## Ends an easing under way: the next pose is shown as it is.
func ease_stop() -> void:
	pass


## How high the hips are as shown (m, in the puppet's space).
func shown_hips_height() -> float:
	return (joints.get(&"Hips", Vector3.ZERO) as Vector3).y


## Poses the figure from recorded joint positions (a JointClip frame, in the puppet's space).
## hands_offset moves both hands, for a swing that has to reach a pitch off the recorded path.
## The mannequin shows the recorded joints as they are; the player model fits them to itself.
func apply_joints(frame: Dictionary[StringName, Vector3], _source: JointClip, hands_offset: Vector3 = Vector3.ZERO) -> void:
	for side: String in JointClip.SIDES:
		for part: String in ["UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot"]:
			joints[StringName(side + part)] = frame[StringName(side + part)]
		joints[StringName(side + "Hand")] += hands_offset
	var hips := frame[&"LeftUpperLeg"].lerp(frame[&"RightUpperLeg"], 0.5)
	var across_hips := frame[&"RightUpperLeg"] - frame[&"LeftUpperLeg"]
	var across_chest := frame[&"RightUpperArm"] - frame[&"LeftUpperArm"]
	hip_basis = Basis(Vector3.UP, atan2(-across_hips.z, across_hips.x))
	chest_basis = Basis(Vector3.UP, atan2(-across_chest.z, across_chest.x))
	spine_dir = (frame[&"ThoraxTop"] - hips).normalized()
	joints[&"Hips"] = hips
	joints[&"Chest"] = frame[&"ThoraxTop"]
	joints[&"Head"] = frame[&"ThoraxTop"] + spine_dir * (0.1 + HEAD_RADIUS)
	_show(bat_direction(frame))


## Where a caught ball sits in the glove, in the puppet's space: the mannequin's glove is a
## ball on its hand.
func glove_pocket() -> Vector3:
	return joints[&"LeftHand"]


## The glove's pocket in the pose last given, before easing (the mannequin does not ease).
func target_glove_pocket() -> Vector3:
	return glove_pocket()


## Where a ball held in a hand (&"RightHand" or &"LeftHand") is, in the puppet's space.
func ball_spot(hand: StringName) -> Vector3:
	return joints[hand]


## Forgets anything carried over from earlier recorded frames. The mannequin keeps nothing.
func reset_motion() -> void:
	pass


## Direction of the bat in a recorded frame, or zero if the recording has no bat.
static func bat_direction(frame: Dictionary[StringName, Vector3]) -> Vector3:
	if not frame.has(&"BatSweetSpot") or not frame.has(&"BatGrip"):
		return Vector3.ZERO
	return (frame[&"BatSweetSpot"] - frame[&"BatGrip"]).normalized()


func _show(bat_direction_now: Vector3) -> void:
	var hips := joints[&"Hips"]
	_place_limb(&"Torso", hips - spine_dir * 0.05, joints[&"Chest"] + spine_dir * 0.05)
	_place(&"Hips", hips)
	_place(&"Head", joints[&"Head"])
	_place(&"Cap", joints[&"Head"] + spine_dir * 0.035 + chest_basis * Vector3.FORWARD * 0.012)
	for side: String in ["Left", "Right"]:
		_place_limb(StringName(side + "UpperArm"), joints[StringName(side + "UpperArm")], joints[StringName(side + "LowerArm")])
		_place_limb(StringName(side + "LowerArm"), joints[StringName(side + "LowerArm")], joints[StringName(side + "Hand")])
		_place(StringName(side + "Hand"), joints[StringName(side + "Hand")])
		_place_limb(StringName(side + "UpperLeg"), joints[StringName(side + "UpperLeg")], joints[StringName(side + "LowerLeg")])
		_place_limb(StringName(side + "LowerLeg"), joints[StringName(side + "LowerLeg")], joints[StringName(side + "Foot")])
		var foot := _parts[StringName(side + "Foot")]
		foot.transform = Transform3D(hip_basis, joints[StringName(side + "Foot")] + hip_basis * Vector3.FORWARD * 0.07 - Vector3.UP * 0.045)
	_place_props(bat_direction_now)


## Works out every joint position for a pose with two-bone IK and stores them in `joints`.
func solve(pose: PuppetPose) -> void:
	hip_basis = Basis(Vector3.UP, pose.hips_yaw)
	chest_basis = Basis(Vector3.UP, pose.hips_yaw + pose.twist)
	var forward := hip_basis * Vector3.FORWARD
	spine_dir = (Vector3.UP * cos(pose.lean) + forward * sin(pose.lean)).normalized()
	var chest_top := pose.hips + spine_dir * spine
	var chest_right := chest_basis * Vector3.RIGHT
	var chest_forward := chest_basis * Vector3.FORWARD
	var hip_right := hip_basis * Vector3.RIGHT

	joints[&"Hips"] = pose.hips
	joints[&"Chest"] = chest_top
	joints[&"Head"] = chest_top + spine_dir * (0.1 + HEAD_RADIUS)
	for side: int in [-1, 1] as Array[int]:
		var name := "Right" if side > 0 else "Left"
		var shoulder := chest_top - spine_dir * shoulder_drop + chest_right * (shoulder_half * side)
		var hand_target := pose.r_hand if side > 0 else pose.l_hand
		var elbow_hint := chest_right * (0.5 * side) - Vector3.UP - chest_forward * 0.5
		var hand := _reach(shoulder, hand_target, upper_arm + lower_arm)
		joints[StringName(name + "UpperArm")] = shoulder
		joints[StringName(name + "LowerArm")] = _two_bone(shoulder, hand, upper_arm, lower_arm, elbow_hint)
		joints[StringName(name + "Hand")] = hand

		var hip := pose.hips + hip_right * (hip_half * side)
		var foot_target := pose.r_foot if side > 0 else pose.l_foot
		var ankle := _reach(hip, foot_target, upper_leg + lower_leg)
		joints[StringName(name + "UpperLeg")] = hip
		joints[StringName(name + "LowerLeg")] = _two_bone(hip, ankle, upper_leg, lower_leg, forward + hip_right * (0.3 * side))
		joints[StringName(name + "Foot")] = ankle


## How far (m) the bat, past his hands, is kept from the line of his spine and head.
const BAT_BODY_CLEARANCE := 0.17
## ... and from the middle of his head, helmet and all.
const BAT_HEAD_CLEARANCE := 0.17
## The shoulders' and upper back's line (between the shoulder joints, BAT_SHOULDER_OUT past each)
## the bat keeps BAT_SHOULDER_CLEARANCE off: a shoulder with its jersey on.
const BAT_SHOULDER_CLEARANCE := 0.085
const BAT_SHOULDER_OUT := 0.04


## The bat's direction turned about his hands, as little as will do, out of his own body (the
## line from his hips up through his head, BAT_BODY_CLEARANCE round it). The recording's bat
## laid in the game's man's hands — built and placed otherwise than the man recorded — went
## through his chest on the way back from the finish, and through his helmet in some stances
## (the user, 2026-12-03: "방망이가 몸을 관통해"). Through the swing the bat is out in front of
## him and is not moved.
func bat_clear_of_body(direction: Vector3) -> Vector3:
	if direction.length() < 0.1:
		return direction
	for joint: StringName in [&"Hips", &"LeftUpperArm", &"RightUpperArm", &"LeftHand", &"RightHand"]:
		if not joints.has(joint):
			return direction
	var hips: Vector3 = joints[&"Hips"]
	var left: Vector3 = joints[&"LeftUpperArm"]
	var right: Vector3 = joints[&"RightUpperArm"]
	var shoulders := left.lerp(right, 0.5)
	var up := (shoulders - hips).normalized()
	var spine_from := hips + up * 0.05
	var crown := shoulders + up * 0.3
	# The shoulders and the top of the back, from one shoulder's outside to the other's (a bat
	# rested on the shoulder in the stance went in at the shoulder and out of the back, off the
	# spine's line by more than its clearance: the user, 2026-12-04, "몇몇 타자는 아직도 배트
	# 관통").
	var across := (right - left).normalized()
	var shoulder_l := left - across * BAT_SHOULDER_OUT
	var shoulder_r := right + across * BAT_SHOULDER_OUT
	var grip: Vector3 = (joints[&"LeftHand"] as Vector3).lerp(joints[&"RightHand"], bat_grip_share)
	var dir := direction.normalized()
	var end := PuppetClips.BAT_LENGTH - BAT_GRIP_FROM_KNOB
	var head: Vector3 = joints.get(&"Head", Vector3.INF)
	for i: int in 20:
		var a := grip + dir * BAT_PAST_HANDS
		var b := grip + dir * end
		# The deepest it is into any of them: the trunk's line, the shoulders, the head.
		var worst := 0.0
		var out_to := Vector3.ZERO
		var on_bat := Vector3.ZERO
		var near := Geometry3D.get_closest_points_between_segments(a, b, spine_from, crown)
		var depth := BAT_BODY_CLEARANCE - near[0].distance_to(near[1])
		if depth > worst:
			worst = depth
			on_bat = near[0]
			out_to = near[0] - near[1]
			if out_to.length() < 0.001:
				var to_hands := grip - spine_from
				out_to = to_hands - up * to_hands.dot(up)
				if out_to.length() < 0.001:
					out_to = across.cross(up)
		near = Geometry3D.get_closest_points_between_segments(a, b, shoulder_l, shoulder_r)
		depth = BAT_SHOULDER_CLEARANCE - near[0].distance_to(near[1])
		if depth > worst:
			worst = depth
			on_bat = near[0]
			out_to = near[0] - near[1]
			if out_to.length() < 0.001:
				out_to = up
		if head.is_finite():
			var by_head := Geometry3D.get_closest_point_to_segment(head, a, b)
			depth = BAT_HEAD_CLEARANCE - by_head.distance_to(head)
			if depth > worst:
				worst = depth
				on_bat = by_head
				out_to = by_head - head
				if out_to.length() < 0.001:
					out_to = Vector3.UP
		if worst <= 0.0:
			break
		# (Never a pushed point on the grip itself: its direction is none, and a bat with none is
		# hidden — the user, 2026-12-06, "타격하는데 방망이가 실종됐어".)
		var next := on_bat + out_to.normalized() * (worst + 0.01) - grip
		if not next.is_finite() or next.length() < 0.05:
			break
		dir = next.normalized()
	return dir


## The part of the bat by the grip that is in his hands (m past the grip).
const BAT_PAST_HANDS := 0.12


## Places the bat along its direction from the hands, and the glove on the left hand.
func _place_props(direction: Vector3) -> void:
	# (Out of his own body, key poses too: the recorded swings are cleared as they are fitted.)
	direction = bat_clear_of_body(direction)
	var bat := _parts[&"Bat"]
	bat.visible = show_bat and direction.length() > 0.1
	bat_dir = direction
	bat_grip = joints[&"LeftHand"].lerp(joints[&"RightHand"], bat_grip_share)
	if bat.visible:
		_place_limb(&"Bat", bat_grip - direction * BAT_GRIP_FROM_KNOB, bat_grip + direction * (PuppetClips.BAT_LENGTH - BAT_GRIP_FROM_KNOB))
	var glove := _parts[&"Glove"]
	glove.visible = show_glove and not bat.visible
	glove.position = joints[&"LeftHand"]


## The sweet spot of the bat's barrel in the puppet's space, from the last pose.
func sweet_spot() -> Vector3:
	return bat_grip + bat_dir * (BAT_SWEET_FROM_KNOB - BAT_GRIP_FROM_KNOB)


static func _reach(root: Vector3, target: Vector3, max_length: float) -> Vector3:
	var to := target - root
	var d := to.length()
	if d <= max_length * 0.999:
		return target
	return root + to / d * (max_length * 0.999)


## Middle joint of a two-bone chain from a to c; hint says which way the joint bends.
static func _two_bone(a: Vector3, c: Vector3, l1: float, l2: float, hint: Vector3) -> Vector3:
	var ac := c - a
	var d := clampf(ac.length(), 0.001, l1 + l2 - 0.0005)
	var dir := ac / maxf(ac.length(), 0.001)
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	var perp := hint - dir * hint.dot(dir)
	if perp.length() < 1e-5:
		perp = dir.cross(Vector3.RIGHT)
	return a + dir * x + perp.normalized() * h


func _material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.7
	return m


func _add_part(part: StringName, mesh: Mesh, color: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _material(color)
	add_child(mi)
	_parts[part] = mi


func _limb(part: StringName, radius: float, length: float, color: Color) -> void:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = length + radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 4
	_add_part(part, mesh, color)


func _ball(part: StringName, radius: float, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	_add_part(part, mesh, color)


func _box(part: StringName, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add_part(part, mesh, color)


func _place(part: StringName, at: Vector3) -> void:
	_parts[part].position = at


func _place_limb(part: StringName, from: Vector3, to: Vector3) -> void:
	var axis := to - from
	var length := axis.length()
	if length < 1e-5:
		return
	var y := axis / length
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 1e-4:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	_parts[part].transform = Transform3D(Basis(x, y, x.cross(y)), from + axis * 0.5)
