extends GutTest
## Recorded motion: reading clips, sampling between frames, and the timing of a delivery and
## a swing around the events the game synchronises to.

const DT := 1.0 / 240.0


func _advance(motion: SwingMotion, seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		motion.advance(DT)


func test_a_clip_is_read_from_its_dictionary_form() -> void:
	var clip := JointClip.from_dictionary({
		"format": 1, "kind": "pitch", "side": "L", "fps": 10.0, "ankle_height": 0.07, "source": "test",
		"events": {"release": 0.2}, "joints": ["RightHand", "LeftHand"],
		"frames": [[0, 1, 0, 1, 1, 0], [2, 1, 0, 1, 1, 0], [4, 1, 0, 1, 3, 0]],
	})
	assert_not_null(clip)
	assert_eq(clip.kind, &"pitch")
	assert_eq(clip.side, &"L")
	assert_eq(clip.frame_count(), 3)
	assert_almost_eq(clip.duration, 0.2, 1e-6)
	assert_almost_eq(clip.event(&"release"), 0.2, 1e-6)
	assert_almost_eq(clip.event(&"missing", 9.0), 9.0, 1e-6, "an unmarked moment gives the fallback")
	assert_almost_eq(clip.ankle_height, 0.07, 1e-6)


func test_sampling_interpolates_between_frames_and_holds_the_ends() -> void:
	var clip := JointClip.from_dictionary({"fps": 10.0, "joints": ["RightHand"], "frames": [[0, 1, 0], [2, 1, 0], [4, 3, 0]]})
	assert_almost_eq(clip.sample(0.05)[&"RightHand"], Vector3(1.0, 1.0, 0.0), Vector3.ONE * 1e-5)
	assert_almost_eq(clip.sample(0.15)[&"RightHand"], Vector3(3.0, 2.0, 0.0), Vector3.ONE * 1e-5)
	assert_almost_eq(clip.sample(-1.0)[&"RightHand"], Vector3(0.0, 1.0, 0.0), Vector3.ONE * 1e-5)
	assert_almost_eq(clip.sample(5.0)[&"RightHand"], Vector3(4.0, 3.0, 0.0), Vector3.ONE * 1e-5)


func test_an_empty_clip_is_refused() -> void:
	assert_null(JointClip.from_dictionary({"fps": 60.0, "joints": ["RightHand"], "frames": []}))
	assert_null(JointClip.load_file("res://no/such/clip.json"))


func test_limb_lengths_are_measured_from_the_recording() -> void:
	var still: Array[Dictionary] = [SyntheticMotion.standing(), SyntheticMotion.standing()]
	var clip := JointClip.from_frames(still, 60.0)
	assert_almost_eq(clip.leg_length, 0.872, 0.005, "hip to knee to ankle")
	assert_almost_eq(clip.arm_length, 0.556, 0.005, "shoulder to elbow to wrist")


func test_blending_frames_moves_every_joint_part_of_the_way() -> void:
	var half := JointClip.blend(SyntheticMotion.standing(), SyntheticMotion.release(), 0.5)
	var expected := SyntheticMotion.standing()[&"RightHand"].lerp(SyntheticMotion.release()[&"RightHand"], 0.5)
	assert_almost_eq(half[&"RightHand"], expected, Vector3.ONE * 1e-5)
	assert_eq(half.size(), SyntheticMotion.standing().size())


func test_a_delivery_waits_in_the_set_position_and_returns_to_it() -> void:
	var motion := PitchMotion.new(SyntheticMotion.pitch_clip())
	assert_almost_eq(motion.release_time, 1.0, 1e-6)
	# (In the set his hands are together at his belt, whatever the recording's first frame has.)
	var set_hand := PitchMotion.set_hands(motion.clip.sample(0.0), 1.0)[&"RightHand"]
	assert_almost_eq(motion.frame(-1.0)[&"RightHand"], set_hand, Vector3.ONE * 1e-5, "before the delivery")
	assert_almost_eq(motion.frame(1.0)[&"RightHand"], motion.clip.sample(1.0)[&"RightHand"], Vector3.ONE * 1e-5, "the recording plays at its own speed")
	var rest := motion.frame(-1.0)
	var chest: Vector3 = rest[&"ThoraxBottom"]
	assert_lt(absf(rest[&"RightHand"].y - chest.y), 0.15, "the hands at his belt in the set, not up at his head")
	assert_lt(rest[&"RightHand"].distance_to(rest[&"LeftHand"]), 0.2, "together")
	var finish := motion.frame(motion.clip.duration + PitchMotion.TAIL + PitchMotion.HOLD * 0.5)[&"RightHand"]
	assert_almost_eq(finish, motion.clip.sample(motion.clip.duration)[&"RightHand"], Vector3.ONE * 1e-4, "the follow-through is held")
	assert_almost_eq(motion.frame(motion.length())[&"RightHand"], set_hand, Vector3.ONE * 1e-5, "and he is back for the next pitch")


func test_a_delivery_never_jumps_between_frames() -> void:
	var motion := PitchMotion.new(SyntheticMotion.pitch_clip())
	var last := motion.frame(0.0)[&"RightHand"]
	var worst := 0.0
	for i: int in roundi((motion.length() + 0.2) * 240.0):
		var now := motion.frame(i * DT)[&"RightHand"]
		worst = maxf(worst, now.distance_to(last))
		last = now
	assert_lt(worst, 0.03, "the hand moves less than 3 cm in 1/240 s")


func test_a_batter_waits_in_the_first_part_of_the_clip() -> void:
	var motion := SwingMotion.new(SyntheticMotion.swing_clip())
	var latest := 0.0
	for i: int in 2400:
		motion.advance(DT)
		latest = maxf(latest, motion.clip_time())
	assert_eq(motion.phase, SwingMotion.Phase.IDLE)
	assert_lt(latest, motion.stride, "the waiting motion stops short of the stride")
	assert_gt(latest, motion.stride * 0.5, "in the stance just before it")
	assert_almost_eq(motion.reach_weight(), 0.0, 1e-6)


func test_a_batter_who_rocked_in_the_recording_stands_still_in_the_box() -> void:
	# A recording whose stretch before the stride rocks the chest 15 cm and waves the bat 40 cm
	# (as some of the real forms do), still for a moment in the middle of it.
	var frames: Array[Dictionary] = []
	for i: int in 97:
		var t := i / 60.0
		var frame := SyntheticMotion.stance()
		# Still from 0.1 to 0.3 s, rocking more and more either side of it.
		var rock := sin(t * TAU * 1.3) * clampf(absf(t - 0.2) / 0.05 - 2.0, 0.0, 1.0)
		if t < 0.4:
			for joint: StringName in [&"ThoraxTop", &"BatGrip", &"BatSweetSpot"]:
				if frame.has(joint):
					frame[joint] += Vector3(0.15 if joint == &"ThoraxTop" else 0.4, 0.0, 0.0) * rock
		frames.append(frame)
	var clip := JointClip.from_frames(frames, 60.0, {&"stride": 0.4, &"launch": 0.8, &"contact": 0.95, &"finish": 1.3})
	var motion := SwingMotion.new(clip)
	assert_between(motion.set_time, 0.13, 0.27, "the still moment")
	var stance := clip.sample(motion.set_time)
	var worst_chest := 0.0
	var worst_bat := 0.0
	for i: int in 2400:
		motion.advance(DT)
		var pose := motion.frame()
		worst_chest = maxf(worst_chest, (pose[&"ThoraxTop"] as Vector3).distance_to(stance[&"ThoraxTop"]))
		worst_bat = maxf(worst_bat, (pose[&"BatSweetSpot"] as Vector3).distance_to(stance[&"BatSweetSpot"]))
	assert_lte(worst_chest, SwingMotion.IDLE_CHEST + 0.002, "the chest hardly moves")
	assert_lte(worst_bat, SwingMotion.IDLE_BAT + 0.005, "nor the bat")


func test_the_load_runs_to_the_launch_position_and_waits_there() -> void:
	var motion := SwingMotion.new(SyntheticMotion.swing_clip())
	motion.begin_load()
	assert_eq(motion.phase, SwingMotion.Phase.LOAD)
	_advance(motion, 0.2)
	assert_between(motion.clip_time(), motion.stride + 0.15, motion.stride + 0.21, "it plays at the recorded speed")
	_advance(motion, 2.0)
	assert_almost_eq(motion.clip_time(), motion.launch, 0.01)
	assert_eq(motion.phase, SwingMotion.Phase.LOAD)


func test_the_load_starts_early_enough_to_be_ready_for_a_fastball() -> void:
	var motion := SwingMotion.new(SyntheticMotion.swing_clip())
	# Load (0.4 s) must end a swing's length (0.15 s) before the ball arrives (0.44 s after release).
	assert_almost_eq(motion.load_lead(), 0.4 - (SwingMotion.NOMINAL_FLIGHT - 0.15), 1e-5)


func test_the_swing_reaches_contact_exactly_when_asked() -> void:
	for seconds: float in [0.11, 0.13, 0.2] as Array[float]:
		var motion := SwingMotion.new(SyntheticMotion.swing_clip())
		motion.begin_load()
		_advance(motion, 1.5)
		motion.begin_swing(seconds)
		_advance(motion, seconds - DT)
		assert_lt(motion.clip_time(), motion.contact, "not there yet after %.3f s" % (seconds - DT))
		assert_gt(motion.reach_weight(), 0.9, "nearly at full reach")
		_advance(motion, 2.0 * DT)
		assert_gte(motion.clip_time(), motion.contact, "contact %.2f s after the swing began" % seconds)
		assert_eq(motion.phase, SwingMotion.Phase.FINISH)


func test_a_new_man_stands_in_his_stance_at_once() -> void:
	# A swing stopped in its finish (its way back not played out while the play's camera was
	# away) went on in the next man of the same form under his card (match_shots --hr-finish,
	# 2026-12-06): stand() puts him in the stance outright.
	var motion := SwingMotion.new(SyntheticMotion.swing_clip())
	var stance := motion.frame()
	motion.begin_load()
	_advance(motion, 1.0)
	motion.begin_swing(0.13)
	_advance(motion, 0.3)
	assert_eq(motion.phase, SwingMotion.Phase.FINISH)
	motion.stand()
	assert_eq(motion.phase, SwingMotion.Phase.IDLE)
	var now := motion.frame()
	for joint: StringName in [&"BatSweetSpot", &"ThoraxTop", &"LeftFoot"] as Array[StringName]:
		assert_lt((now[joint] as Vector3).distance_to(stance[joint]), SwingMotion.IDLE_BAT + 0.01, "%s in the stance" % joint)


func test_a_swing_without_a_load_still_arrives_on_time() -> void:
	var motion := SwingMotion.new(SyntheticMotion.swing_clip())
	motion.begin_swing(0.12)
	_advance(motion, 0.12 + DT)
	assert_gte(motion.clip_time(), motion.contact)


func test_after_the_finish_the_batter_returns_to_the_stance() -> void:
	var motion := SwingMotion.new(SyntheticMotion.swing_clip())
	motion.begin_load()
	_advance(motion, 1.0)
	motion.begin_swing(0.11)
	_advance(motion, 0.11 + (motion.finish - motion.contact) + SwingMotion.FINISH_HOLD + SwingMotion.RETURN_BLEND + 0.3)
	assert_eq(motion.phase, SwingMotion.Phase.IDLE)
	assert_lt(motion.clip_time(), motion.stride)
	assert_almost_eq(motion.reach_weight(), 0.0, 1e-6)


func test_a_batter_who_takes_the_pitch_steps_back_without_swinging() -> void:
	var motion := SwingMotion.new(SyntheticMotion.swing_clip())
	motion.begin_load()
	_advance(motion, 1.0)
	var loaded := motion.frame()[&"RightHand"]
	motion.relax()
	assert_eq(motion.phase, SwingMotion.Phase.IDLE)
	assert_almost_eq(motion.frame()[&"RightHand"], loaded, Vector3.ONE * 1e-4, "no jump at the moment he relaxes")
	motion.relax()
	motion.begin_swing(0.1)
	assert_eq(motion.phase, SwingMotion.Phase.SWING, "and he can swing at the next one")


func test_the_swing_never_jumps_between_frames() -> void:
	var motion := SwingMotion.new(SyntheticMotion.swing_clip())
	var last := motion.frame()[&"LeftFoot"]
	var worst := 0.0
	for i: int in 1400:
		if i == 300:
			motion.begin_load()
		if i == 560:
			motion.begin_swing(0.11)
		motion.advance(DT)
		var now := motion.frame()[&"LeftFoot"]
		worst = maxf(worst, now.distance_to(last))
		last = now
	assert_lt(worst, 0.02, "the front foot moves less than 2 cm in 1/240 s through every transition")


func test_a_replay_shows_the_swing_as_it_met_the_ball() -> void:
	# A home run's replay plays the swing again from before contact (the play itself starts at
	# contact: replayed from there he only dropped his bat and looked up: game_film, 2026-12-06).
	var clip := SyntheticMotion.swing_clip()
	var motion := SwingMotion.new(clip)
	var kept := motion.keep()
	assert_almost_eq(motion.replay_frame(kept, 0.0)[&"BatSweetSpot"], clip.sample(motion.contact)[&"BatSweetSpot"], Vector3.ONE * 1e-4, "at contact as recorded")
	var before := motion.replay_frame(kept, -0.3)[&"BatSweetSpot"]
	assert_gt(before.distance_to(clip.sample(motion.contact)[&"BatSweetSpot"]), 0.2, "the bat still to come through 0.3 s before")
	assert_almost_eq(motion.replay_reach_weight(0.0), 1.0, 1e-4, "the hands reach the ball at contact")
	assert_almost_eq(motion.replay_reach_weight(-1.0), 0.0, 1e-4, "and not before the launch")


func test_a_cycled_gesture_runs_on_without_a_jump() -> void:
	# A celebration's jump played forward again and again, its end blended into its start (the
	# recorded hops end with the arms up to 0.67 m from where they began).
	var frames: Array[Dictionary] = []
	for i: int in 121:
		var f := SyntheticMotion.standing()
		f[&"RightHand"] += Vector3(0.0, 0.6 * float(i) / 120.0, 0.0)
		frames.append(f)
	var clip := JointClip.from_frames(frames, 60.0)
	clip.kind = &"gesture_cycle"
	var lib := GestureMotion.new()
	lib.clips[&"hop"] = clip
	var last := lib.frame(&"hop", 0.0)[&"RightHand"]
	var worst := 0.0
	var t := 0.0
	while t < clip.duration * 3.0:
		t += 1.0 / 120.0
		var now := lib.frame(&"hop", t)[&"RightHand"]
		worst = maxf(worst, now.distance_to(last))
		last = now
	assert_lt(worst, 0.03, "no jump where it starts again")


func test_a_delivery_with_a_recorded_recovery_comes_back_to_the_set_without_a_jump() -> void:
	# The way back after the pitch is a recording (GestureMotion pitch_recover: a man's
	# follow-through, his step back up and the walk to the rubber), joined to the delivery and
	# carried to where his set has his feet (the user, 2026-12-06: "투수가 공을 던지고 자세가
	# 다시 투구폼으로돌아올때 뭔가 불안전해").
	var frames: Array[Dictionary] = []
	for i: int in 180:
		var t := i / 60.0
		var pose := JointClip.blend(SyntheticMotion.release(), SyntheticMotion.standing(), smoothstep(0.3, 2.2, t))
		# (Off to one side as he walks back: his own place, not the set's.)
		for joint: StringName in pose:
			pose[joint] += Vector3(0.3 * smoothstep(0.8, 2.5, t), 0.0, 0.0)
		frames.append(pose)
	var recover := JointClip.from_frames(frames, 60.0, {&"release": 0.1})
	recover.kind = &"gesture"
	var motion := PitchMotion.new(SyntheticMotion.pitch_clip())
	motion.set_recover(recover)
	var set_frame := motion.frame(-1.0)
	var worst := {}
	var last := motion.frame(0.0)
	for i: int in roundi((motion.length() + 0.3) * 240.0):
		var now := motion.frame(i * DT)
		for joint: StringName in [&"RightHand", &"LeftHand", &"LeftFoot", &"RightFoot", &"ThoraxTop"]:
			worst[joint] = maxf(float(worst.get(joint, 0.0)), now[joint].distance_to(last[joint]))
		last = now
	for joint: StringName in worst:
		assert_lt(float(worst[joint]), 0.03, "%s moves less than 3 cm in 1/240 s" % joint)
	var back := motion.frame(motion.length())
	for joint: StringName in [&"RightHand", &"LeftFoot", &"RightFoot"]:
		assert_almost_eq(back[joint], set_frame[joint], Vector3.ONE * 0.01, "%s back in the set" % joint)
