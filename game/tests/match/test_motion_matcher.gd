extends GutTest
## Motion matching for running fielders and runners (approved proposal 4) over the CMU
## recordings (approved proposal 3) in the local content pack.


func _matcher() -> MotionMatcher:
	var mm := MotionMatcher.shared()
	if mm == null:
		pass_test("no CMU recordings in the local content pack")
	return mm


func test_the_database_holds_the_recorded_running() -> void:
	var mm := _matcher()
	if mm == null:
		return
	assert_gt(mm.clips.size(), 30, "runs, jogs, turns and stops")
	assert_gt(mm.size(), 1000, "frames to choose from")
	# Every frame faces -Z: across the hips is +X.
	for clip: JointClip in mm.clips:
		var f := clip.sample(clip.duration * 0.5)
		var across := f[&"RightUpperLeg"] - f[&"LeftUpperLeg"]
		assert_lt(absf(across.z), 0.02, clip.source)


func test_it_picks_motion_that_goes_where_he_is_going() -> void:
	var mm := _matcher()
	if mm == null:
		return
	# Running straight ahead fast: a run, going ahead.
	var fast := mm.search(Vector2(0.0, -7.0), Vector2(0.0, -1.4), Vector2(0.0, -2.8), PackedFloat32Array())
	assert_gt(mm.entry_speed[fast], 2.5, "a run, not a walk")
	var o := fast * MotionMatcher.FEATURES
	assert_lt(mm.features[o + 1], 0.0, "going ahead")
	# Slowing to a stop: something slow.
	var stopping := mm.search(Vector2(0.0, -1.0), Vector2(0.0, -0.1), Vector2(0.0, -0.1), PackedFloat32Array())
	assert_lt(mm.entry_speed[stopping], mm.entry_speed[fast])
	# Veering right: the future lies to the right.
	var veer := mm.search(Vector2(1.0, -3.5), Vector2(0.4, -0.6), Vector2(1.0, -1.1), PackedFloat32Array())
	assert_gt(mm.features[veer * MotionMatcher.FEATURES + 4], 0.0)


func test_playback_gives_finite_poses_and_blends() -> void:
	var mm := _matcher()
	if mm == null:
		return
	var pb := MotionMatcher.Playback.new(mm)
	var last: Dictionary[StringName, Vector3] = {}
	for i: int in 120:
		var turn := Vector2(sin(i * 0.05), -cos(i * 0.05)) * 6.0
		var pose := pb.step(1.0 / 60.0, turn, turn * 0.2, turn * 0.4)
		assert_false(pose.has(&"Root"))
		for joint: StringName in pose:
			assert_true(pose[joint].is_finite())
		if not last.is_empty():
			# No jumps: the hips move a few centimetres a frame at most.
			var hips := pose[&"LeftUpperLeg"].lerp(pose[&"RightUpperLeg"], 0.5)
			var was := last[&"LeftUpperLeg"].lerp(last[&"RightUpperLeg"], 0.5)
			assert_lt(hips.distance_to(was), 0.12, "frame %d" % i)
		last = pose


## An outfielder goes after a ball swinging his arms at his sides, as a runner does, not with
## both hands carried in front of his chest (the user, 2026-12-08: "외야수 수비하러가는 어기적
## 모션"): at a jog, a run and a sprint, each hand swings fore and aft, and on the whole is no
## further ahead of his shoulder than a runner's.
func test_a_fielder_runs_with_his_arms_swinging() -> void:
	var mm := _matcher()
	if mm == null:
		return
	var names: Array[String] = MatchScene.FIELDER_AVOID.duplicate()
	names.append_array(MatchScene.FIELDER_JOGS)
	var avoid := mm.clip_indices(names)
	for speed: float in [3.0, 5.0, 7.0]:
		var pb := MotionMatcher.Playback.new(mm)
		pb.avoid = avoid
		var vel := Vector2(0.0, -speed)
		for side: String in ["Left", "Right"]:
			var low := INF
			var high := -INF
			var ahead := 0.0
			var n := 0
			for i: int in 120:
				var pose := pb.step(1.0 / 60.0, vel, vel * 0.2, vel * 0.4)
				if i < 40:
					continue
				var hand := pose[StringName(side + "Hand")] - pose[StringName(side + "UpperArm")]
				low = minf(low, hand.z)
				high = maxf(high, hand.z)
				ahead += -hand.z
				n += 1
			var on := mm.clips[pb.clip].source
			assert_gt(high - low, 0.2, "%s hand swings at %.0f m/s (%s)" % [side, speed, on])
			assert_lt(ahead / n, 0.15, "%s hand not carried ahead at %.0f m/s (%s)" % [side, speed, on])
