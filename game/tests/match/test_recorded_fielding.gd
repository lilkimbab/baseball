extends GutTest
## Fielding recorded from video (FieldingMotion): what is read off a recording to fit it to a
## play, on a made-up recording whose moments are known.


## A fielder facing -Z who takes the ball low in front of him at 0.4 s, brings his hands
## together at 0.7 s and throws to his right (+X), the left foot striding that way, at 1.2 s.
func _recording() -> JointClip:
	var frames: Array[Dictionary] = []
	var fps := 50.0
	for i: int in 81:
		var t := i / fps
		var stride := smoothstep(0.8, 1.1, t)
		var together := 1.0 - absf(t - 0.7) / 0.3
		var gap := 0.5 - 0.4 * clampf(together, 0.0, 1.0)
		var low := 1.0 - smoothstep(0.2, 0.6, absf(t - 0.4) + 0.2)
		frames.append({
			&"LeftUpperLeg": Vector3(-0.1, 0.9, 0.0), &"RightUpperLeg": Vector3(0.1, 0.9, 0.0),
			&"LeftLowerLeg": Vector3(-0.15, 0.5, -0.1), &"RightLowerLeg": Vector3(0.15, 0.5, -0.1),
			&"LeftFoot": Vector3(-0.2 + 0.7 * stride, 0.08, 0.0), &"RightFoot": Vector3(0.2 - 0.3 * stride, 0.08, 0.0),
			&"LeftUpperArm": Vector3(-0.2, 1.4, 0.0), &"RightUpperArm": Vector3(0.2, 1.4, 0.0),
			&"LeftLowerArm": Vector3(-0.25, 1.15, -0.15), &"RightLowerArm": Vector3(0.25, 1.15, -0.15),
			&"LeftHand": Vector3(-gap * 0.5, 1.0 - 0.8 * low, -0.4), &"RightHand": Vector3(gap * 0.5, 1.0, -0.3),
			&"ThoraxTop": Vector3(0.0, 1.4, 0.0), &"ThoraxBottom": Vector3(0.0, 1.15, 0.0),
		})
	var clip := JointClip.from_frames(frames, fps, {&"catch": 0.4, &"release": 1.2})
	clip.kind = &"field_throw"
	return clip


func test_the_catch_and_release_are_the_recording_s_own() -> void:
	var f := FieldingMotion.read_field_throw(_recording())
	assert_almost_eq(f.catch_at, 0.4, 0.001)
	assert_almost_eq(f.release, 1.2, 0.001)


func test_the_ball_goes_to_the_throwing_hand_when_the_hands_come_together() -> void:
	var f := FieldingMotion.read_field_throw(_recording())
	assert_almost_eq(f.hands_join, 0.7, 0.03, "the hands are closest at 0.7 s")


func test_the_throw_s_heading_is_the_stride_s_and_the_catch_s_the_glove_s() -> void:
	var f := FieldingMotion.read_field_throw(_recording())
	# Straight ahead is 0, to the left positive: a throw to his right is about -90 degrees.
	assert_almost_eq(rad_to_deg(f.throw_yaw), -90.0, 5.0)
	# The glove out in front and to the left (0.25 m left, 0.4 m ahead of the hips): 32 degrees.
	assert_almost_eq(rad_to_deg(f.catch_yaw), rad_to_deg(atan2(0.25, 0.4)), 2.0)


func test_the_recording_chosen_turns_most_like_the_play() -> void:
	var lib := FieldingMotion.new()
	var right := FieldingMotion.read_field_throw(_recording())
	var ahead := FieldingMotion.read_field_throw(_recording())
	ahead.throw_yaw = ahead.catch_yaw
	lib.field_throws.assign([right, ahead])
	assert_eq(lib.field_throw_for(deg_to_rad(-80.0)), right, "a throw well round to the right")
	assert_eq(lib.field_throw_for(deg_to_rad(10.0)), ahead, "a throw back the way the ball came")
