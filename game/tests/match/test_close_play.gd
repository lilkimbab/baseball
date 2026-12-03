extends GutTest
## A close play at a base is shown slowly from beside the bag (the user, 2026-12-02: "a bang-bang
## call in slow motion, the ball into the glove and the runner in, for the tension").


func _steal(margin: float, safe: bool) -> PlayResult:
	return RunningPlay.steal(1, "r1", safe, margin, Position.Kind.SS, PlaySim.base_xy(2), MotionModel.new(), false)


func test_a_close_steal_is_shown_slowly_at_the_bag_and_a_clear_one_is_not() -> void:
	var close := PlayHighlight.close_play(_steal(0.05, true))
	assert_not_null(close, "a steal decided by a twentieth of a second")
	assert_eq(close.kind, PlayHighlight.Kind.CLOSE_PLAY)
	assert_eq(close.base, 2)
	assert_eq(close.key, "R:r1", "on the runner")
	assert_lt(close.pace, 0.5)
	var call: PlayCall = _steal(0.05, true).calls[0]
	assert_between(call.time, close.from, close.until, "the call inside the slow part")
	assert_null(PlayHighlight.close_play(_steal(0.6, false)), "out by a stride: no replay")


func test_a_close_play_does_not_overlap_another_highlight() -> void:
	var play := _steal(0.05, false)
	var other := PlayHighlight.new()
	other.from = play.calls[0].time - 0.2
	other.until = play.calls[0].time + 0.2
	assert_null(PlayHighlight.close_play(play, [other] as Array[PlayHighlight]))


func test_a_steal_is_replayed_within_a_wider_margin() -> void:
	# (The tag is the whole of a steal: a quarter of a second is close enough to see again.)
	var play := _steal(0.25, false)
	assert_null(PlayHighlight.close_play(play), "not a close call after a ball in play")
	var replay := PlayHighlight.close_play(play, [], PlayHighlight.CLOSE_RUNNING)
	assert_not_null(replay, "but replayed after a steal")
	assert_gt(PlayHighlight.REPLAY_PACE, PlayHighlight.CLOSE_PACE - 0.001, "and not slower than a live one")


func test_a_runner_from_his_lead_gets_up_to_speed_and_still_arrives_on_time() -> void:
	var motion := MotionModel.new()
	# (Thrown out by a stride: he sets off after the play opens.)
	var play := RunningPlay.steal(1, "r1", false, 0.4, Position.Kind.SS, PlaySim.base_xy(2), motion)
	var tl := play.timeline
	var left := MatchScene._left_at(tl, "R:r1")
	assert_gt(left, 0.0, "he waits off his base, then sets off")
	var spot := tl.position("R:r1", 0.0)
	var bag := PlaySim.base_xy(2)
	var dist := Vector2(spot.x, spot.y).distance_to(bag)
	var reach := left + dist / RunningPlay.RUNNER_SPEED
	assert_almost_eq(Vector2(tl.position("R:r1", reach).x, tl.position("R:r1", reach).y).distance_to(bag), 0.0, 0.05, "at the bag when he was at full stride throughout")
	var early := Vector2(tl.position("R:r1", left + 0.3).x, tl.position("R:r1", left + 0.3).y).distance_to(Vector2(spot.x, spot.y))
	assert_lt(early, RunningPlay.RUNNER_SPEED * 0.3 * 0.5, "slow over his first steps")
	assert_gt(early, 0.3, "but moving")
	var top := RunningPlay.top_speed(dist)
	assert_between(top, 8.0, 9.6, "a fast man's top speed, not a sprinter's")
	assert_almost_eq(RunningPlay.run_distance(dist / RunningPlay.RUNNER_SPEED, top), dist, 0.01)
