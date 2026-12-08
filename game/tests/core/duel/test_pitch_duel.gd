extends PhysicsTest
## A single pitch: flight, swing timing, contact and the result.

var field: AnalyticField
var catalog: Dictionary[StringName, PitchType]


func before_all() -> void:
	super.before_all()
	field = standard_field()
	catalog = PitchCatalogIO.load_default()


func _duel(seed_value: int = 1) -> PitchDuel:
	var settings := DuelSettings.new()
	return PitchDuel.new(cfg, field, settings, Rng.new(seed_value))


func _pitch(type_id: StringName, target: Vector3, quality: float = 1.0) -> PitchDecision:
	var d := PitchDecision.new()
	d.type = catalog[type_id]
	d.target = target
	d.quality = quality
	return d


func _run(duel: PitchDuel) -> void:
	var guard := 0
	while not duel.is_over() and guard < 20000:
		duel.tick(BallFlight.DT)
		guard += 1


func test_strike_zone_scales_with_the_batter() -> void:
	var zone := StrikeZone.for_batter(1.82)
	assert_almost_eq(zone.top, 1.015, 0.002)
	assert_almost_eq(zone.bottom, 0.492, 0.002)
	assert_almost_eq(zone.half_width, 0.2359, 0.0005)
	assert_true(zone.contains(0.0, 0.75))
	assert_false(zone.contains(0.30, 0.75))
	assert_false(zone.contains(0.0, 1.10))
	assert_gt(StrikeZone.for_batter(1.95).top, zone.top)


func test_a_pitch_down_the_middle_taken_is_a_called_strike() -> void:
	var duel := _duel()
	duel.throw_pitch(_pitch(&"four_seam", duel.zone.center()), true)
	_run(duel)
	assert_eq(duel.result, PitchDuel.Result.CALLED_STRIKE)
	assert_between(duel.time, 0.40, 0.55, "the ball reaches the catcher")


func test_a_pitch_well_outside_taken_is_a_ball() -> void:
	var duel := _duel()
	duel.throw_pitch(_pitch(&"four_seam", Vector3(0.6, Field.PLATE_FRONT_Y, 0.75)), true)
	_run(duel)
	assert_eq(duel.result, PitchDuel.Result.BALL)


func test_a_curve_that_drops_below_the_zone_is_a_ball() -> void:
	var duel := _duel()
	duel.throw_pitch(_pitch(&"curve", Vector3(0.0, Field.PLATE_FRONT_Y, 0.25)), true)
	_run(duel)
	assert_eq(duel.result, PitchDuel.Result.BALL)


func test_a_well_timed_swing_puts_the_ball_in_play() -> void:
	var fair := 0
	var total := 0
	for seed_value: int in 40:
		var duel := _duel(seed_value)
		duel.throw_pitch(_pitch(&"four_seam", duel.zone.center()), true)
		duel.swing_at(duel.ideal_contact_time, SwingAttempt.Kind.CONTACT)
		_run(duel)
		total += 1
		assert_eq(duel.swing.judgment, &"perfect")
		if duel.result == PitchDuel.Result.IN_PLAY or duel.result == PitchDuel.Result.HOME_RUN:
			fair += 1
			if duel.contact.exit_speed_kmh() > 130.0:
				assert_lt(absf(duel.contact.spray_deg()), 12.0, "a well-struck, well-timed ball goes up the middle")
	assert_gt(float(fair), total * 0.6, "perfect timing is usually a fair ball")


func test_swinging_far_too_early_or_late_misses() -> void:
	for offset: float in [-0.20, 0.20] as Array[float]:
		var duel := _duel()
		duel.throw_pitch(_pitch(&"four_seam", duel.zone.center()), true)
		duel.swing_at(duel.ideal_contact_time + offset, SwingAttempt.Kind.CONTACT)
		_run(duel)
		assert_eq(duel.result, PitchDuel.Result.SWINGING_STRIKE)
		assert_eq(duel.swing.judgment, &"miss")


func test_early_swings_are_pulled_and_late_swings_go_the_other_way() -> void:
	var early_sum := 0.0
	var late_sum := 0.0
	var n := 0
	for seed_value: int in 30:
		var early := _duel(seed_value)
		early.throw_pitch(_pitch(&"four_seam", early.zone.center()), true)
		early.swing_at(early.ideal_contact_time - 0.025, SwingAttempt.Kind.CONTACT)
		_run(early)
		var late := _duel(seed_value)
		late.throw_pitch(_pitch(&"four_seam", late.zone.center()), true)
		late.swing_at(late.ideal_contact_time + 0.025, SwingAttempt.Kind.CONTACT)
		_run(late)
		if early.contact != null and early.contact.made_contact and late.contact != null and late.contact.made_contact:
			early_sum += early.contact.spray_deg()
			late_sum += late.contact.spray_deg()
			n += 1
	assert_gt(n, 15)
	assert_lt(early_sum / n, -5.0, "a right-handed batter pulls toward third base")
	assert_gt(late_sum / n, 5.0, "late contact goes to right field")


func test_power_swings_hit_harder_and_higher_than_contact_swings() -> void:
	var speed := [0.0, 0.0]
	var angle := [0.0, 0.0]
	var count := [0, 0]
	for seed_value: int in 60:
		for kind: int in 2:
			var duel := _duel(seed_value)
			duel.throw_pitch(_pitch(&"four_seam", duel.zone.center()), true)
			duel.swing_at(duel.ideal_contact_time, kind as SwingAttempt.Kind)
			_run(duel)
			if duel.contact != null and duel.contact.made_contact:
				speed[kind] += duel.contact.exit_speed_kmh()
				angle[kind] += duel.contact.launch_deg()
				count[kind] += 1
	# The power swing is faster but aims higher on the ball, which gives some speed back.
	assert_gt(speed[1] / count[1], speed[0] / count[0] + 2.0, "exit speed")
	assert_gt(angle[1] / count[1], angle[0] / count[0] + 3.0, "launch angle")


func test_aiming_above_the_ball_tops_it_and_aiming_below_lifts_it() -> void:
	var high_aim := 0.0
	var low_aim := 0.0
	var n := 0
	for seed_value: int in 30:
		var over := _duel(seed_value)
		over.throw_pitch(_pitch(&"four_seam", over.zone.center()), true)
		over.swing_at(over.ideal_contact_time, SwingAttempt.Kind.CONTACT, Vector2(0.0, over.ideal_contact_pos.z + 0.08), true)
		_run(over)
		var under := _duel(seed_value)
		under.throw_pitch(_pitch(&"four_seam", under.zone.center()), true)
		under.swing_at(under.ideal_contact_time, SwingAttempt.Kind.CONTACT, Vector2(0.0, under.ideal_contact_pos.z - 0.08), true)
		_run(under)
		if over.contact != null and over.contact.made_contact and under.contact != null and under.contact.made_contact:
			high_aim += over.contact.launch_deg()
			low_aim += under.contact.launch_deg()
			n += 1
	assert_gt(n, 15)
	assert_lt(high_aim / n, low_aim / n - 10.0, "swinging over the ball drives it into the ground")


func test_only_one_swing_per_pitch_and_none_before_release() -> void:
	var duel := _duel()
	assert_false(duel.start_swing(SwingAttempt.Kind.CONTACT), "nothing to swing at yet")
	duel.throw_pitch(_pitch(&"four_seam", duel.zone.center()), true)
	assert_true(duel.start_swing(SwingAttempt.Kind.CONTACT))
	assert_false(duel.start_swing(SwingAttempt.Kind.POWER))


func test_the_live_ball_follows_the_forecast() -> void:
	var duel := _duel(7)
	duel.throw_pitch(_pitch(&"four_seam", duel.zone.center()), true)
	duel.swing_at(duel.ideal_contact_time, SwingAttempt.Kind.POWER)
	while duel.phase == PitchDuel.Phase.FLIGHT:
		duel.tick(1.0 / 240.0)
	if duel.path == null:
		pass_test("no contact with this seed")
		return
	assert_almost_eq(duel.path.times[0], 0.0, 1e-9, "the forecast's clock starts at contact")
	var contact_at := duel.time
	for i: int in 48:
		duel.tick(1.0 / 240.0)
	# A fifth of a second after contact the ball is where the forecast says, not still at the bat.
	assert_lt(duel.ball.pos.distance_to(duel.path.position_at(duel.time - contact_at)), 0.01)
	assert_gt(duel.ball.pos.distance_to(duel.path.points[0]), 2.0, "the ball has left the bat")
	_run(duel)
	if duel.result != PitchDuel.Result.FOUL:
		assert_almost_eq(Trajectory.ground_distance(duel.ball.pos), Trajectory.ground_distance(duel.path.end_point()), 0.05)


func test_same_seed_replays_the_same_pitch() -> void:
	var outcomes: Array[String] = []
	for attempt: int in 2:
		var duel := _duel(99)
		var rng := Rng.new(5)
		duel.throw_pitch(AiPitcher.choose(catalog, duel.zone, rng))
		AiBatter.react(duel, rng)
		_run(duel)
		outcomes.append("%d %s %s" % [duel.result, duel.ball.pos, duel.time])
	assert_eq(outcomes[0], outcomes[1])


func test_ai_against_ai_produces_a_believable_mix_of_results() -> void:
	var counts := {}
	var rng := Rng.new(2026)
	var pitches := 1500
	var exit_speed := 0.0
	var contacts := 0
	for i: int in pitches:
		var duel := PitchDuel.new(cfg, field, DuelSettings.new(), rng.fork(i))
		duel.throw_pitch(AiPitcher.choose(catalog, duel.zone, rng))
		AiBatter.react(duel, rng)
		_run(duel)
		counts[duel.result] = int(counts.get(duel.result, 0)) + 1
		if duel.contact != null and duel.contact.made_contact:
			exit_speed += duel.contact.exit_speed_kmh()
			contacts += 1
	var balls: int = counts.get(PitchDuel.Result.BALL, 0)
	var called: int = counts.get(PitchDuel.Result.CALLED_STRIKE, 0)
	var whiffs: int = counts.get(PitchDuel.Result.SWINGING_STRIKE, 0)
	var fouls: int = counts.get(PitchDuel.Result.FOUL, 0)
	var in_play: int = counts.get(PitchDuel.Result.IN_PLAY, 0) + int(counts.get(PitchDuel.Result.HOME_RUN, 0))
	var hit_by: int = counts.get(PitchDuel.Result.HIT_BY_PITCH, 0)
	var tips: int = counts.get(PitchDuel.Result.FOUL_TIP, 0)
	gut.p("balls %d, called %d, whiffs %d, fouls %d, tips %d, hit by pitch %d, in play %d (home runs %d), mean exit speed %.0f km/h" % [
		balls, called, whiffs, fouls, tips, hit_by, in_play, int(counts.get(PitchDuel.Result.HOME_RUN, 0)), exit_speed / maxi(contacts, 1)])
	# Loose bounds: this minimal AI only has to be plausible. Stage S5 calibrates it properly.
	assert_eq(balls + called + whiffs + fouls + tips + hit_by + in_play, pitches, "every pitch has a result")
	assert_between(float(balls) / pitches, 0.28, 0.44, "balls")
	# (Every pitch at 1-1, where he goes after three strikes in four, as the league's batters do:
	# fewer taken for strikes than over all counts.)
	assert_between(float(called) / pitches, 0.06, 0.26, "called strikes")
	assert_between(float(whiffs) / pitches, 0.05, 0.16, "swinging strikes")
	assert_between(float(fouls) / pitches, 0.07, 0.25, "fouls")
	assert_between(float(in_play) / pitches, 0.12, 0.30, "balls in play")
	assert_between(exit_speed / contacts, 118.0, 156.0, "mean exit speed (km/h)")


# --- Pitches nobody can hit ---


func test_distance_outside_the_zone_is_measured_from_its_edge() -> void:
	var zone := StrikeZone.for_batter(1.82)
	assert_eq(zone.distance_outside(0.0, 0.75), 0.0, "inside")
	assert_almost_eq(zone.distance_outside(zone.half_width + 0.1, 0.75), 0.1, 1e-5, "off the side")
	assert_almost_eq(zone.distance_outside(0.0, zone.top + 0.2), 0.2, 1e-5, "above")
	assert_almost_eq(zone.distance_outside(-zone.half_width - 0.3, zone.top + 0.4), 0.5, 1e-5, "up and in")


func test_a_perfectly_timed_swing_cannot_hit_a_pitch_at_the_batters_head() -> void:
	var misses := 0
	for seed_value: int in 20:
		var duel := _duel(seed_value)
		var zone := duel.zone
		duel.throw_pitch(_pitch(&"four_seam", Vector3(-zone.half_width - 0.3, Field.PLATE_FRONT_Y, zone.top + 0.4)), true)
		duel.swing_at(duel.ideal_contact_time, SwingAttempt.Kind.POWER)
		_run(duel)
		if duel.result == PitchDuel.Result.SWINGING_STRIKE and duel.swing.judgment == &"miss" and not duel.swing.made_contact:
			misses += 1
	assert_eq(misses, 20, "out of reach is a swing and a miss every time")


func test_a_pitch_just_off_the_plate_can_still_be_reached() -> void:
	var contacts := 0
	for seed_value: int in 40:
		var duel := _duel(seed_value)
		var zone := duel.zone
		var target := Vector3(zone.half_width + 0.1, Field.PLATE_FRONT_Y, 0.75)
		duel.throw_pitch(_pitch(&"four_seam", target), true)
		duel.swing_at(duel.ideal_contact_time, SwingAttempt.Kind.CONTACT, Vector2(duel.ideal_contact_pos.x, duel.ideal_contact_pos.z), true)
		_run(duel)
		if duel.swing.made_contact:
			contacts += 1
	assert_gt(contacts, 30, "ten centimetres outside is within a bat's reach")


func test_the_ai_batter_leaves_pitches_far_from_the_zone_alone() -> void:
	var rng := Rng.new(77)
	var swings_far := 0
	var swings_near := 0
	for i: int in 300:
		var far := PitchDuel.new(cfg, field, DuelSettings.new(), rng.fork(i))
		var zone := far.zone
		far.throw_pitch(_pitch(&"four_seam", Vector3(-zone.half_width - 0.3, Field.PLATE_FRONT_Y, zone.top + 0.4)), true)
		AiBatter.react(far, rng)
		if far.swing != null:
			swings_far += 1
		var near := PitchDuel.new(cfg, field, DuelSettings.new(), rng.fork(1000 + i))
		near.throw_pitch(_pitch(&"four_seam", Vector3(zone.half_width + 0.06, Field.PLATE_FRONT_Y, 0.75)), true)
		AiBatter.react(near, rng)
		if near.swing != null:
			swings_near += 1
	assert_eq(swings_far, 0, "nobody swings at a pitch at his head")
	assert_between(swings_near, 60, 200, "but pitches just off the edge are chased some of the time")


# --- The zone as the KBO's automatic system calls it ---


func _flight(front: Vector3, velocity: Vector3) -> PitchFlight:
	var flight := PitchFlight.new()
	flight.plate_pos = front
	flight.plate_vel = velocity
	return flight


func test_height_is_judged_at_the_middle_and_the_back_of_the_plate() -> void:
	var zone := StrikeZone.for_batter(1.82)
	# Level through the heart of the zone.
	assert_true(zone.is_strike(_flight(Vector3(0.0, Field.PLATE_FRONT_Y, 0.75), Vector3(0.0, -36.0, 0.0))))
	# A breaking ball that is in the zone at the middle but has dropped under it by the back.
	var dropping := _flight(Vector3(0.0, Field.PLATE_FRONT_Y, zone.bottom + 0.045), Vector3(0.0, -30.0, -5.0))
	assert_gt(StrikeZone.crossing(dropping, StrikeZone.MID_PLANE_Y).z, zone.bottom, "in the zone at the middle")
	assert_lt(StrikeZone.crossing(dropping, 0.0).z, zone.bottom, "under it at the back")
	assert_false(zone.is_strike(dropping), "so it is a ball")
	# A pitch that clips the top at the front but is above the zone at the middle is a ball too.
	assert_false(zone.is_strike(_flight(Vector3(0.0, Field.PLATE_FRONT_Y, zone.top + 0.03), Vector3(0.0, -36.0, 0.0))))


func test_width_is_judged_only_at_the_middle_of_the_plate() -> void:
	var zone := StrikeZone.for_batter(1.82)
	assert_almost_eq(zone.half_width * 2.0, 0.4718, 1e-4, "the plate plus 2 cm each side")
	# Running in: outside the edge at the front, inside it at the middle.
	var running_in := _flight(Vector3(zone.half_width + 0.02, Field.PLATE_FRONT_Y, 0.75), Vector3(-5.0, -36.0, 0.0))
	assert_true(zone.is_strike(running_in))
	# Running away: inside at the front, outside by the middle.
	var running_out := _flight(Vector3(zone.half_width - 0.02, Field.PLATE_FRONT_Y, 0.75), Vector3(5.0, -36.0, 0.0))
	assert_false(zone.is_strike(running_out))
	assert_almost_eq(zone.top / 1.82, 0.5575, 1e-6, "top at 55.75% of height")
	assert_almost_eq(zone.bottom / 1.82, 0.2704, 1e-6, "bottom at 27.04%")


func test_the_pitch_track_marks_a_pitch_where_it_was_called() -> void:
	# (The user, 2026-12-08: the calls looked wrong. The track marked where the pitch crossed the
	# front of the plate; the call is at the middle and the back.)
	var zone := StrikeZone.for_batter(1.82)
	var dropping := _flight(Vector3(0.0, Field.PLATE_FRONT_Y, zone.bottom + 0.045), Vector3(0.0, -30.0, -5.0))
	var high_in := _flight(Vector3(0.0, Field.PLATE_FRONT_Y, zone.top + 0.01), Vector3(0.0, -30.0, -2.0))
	var running_in := _flight(Vector3(zone.half_width + 0.02, Field.PLATE_FRONT_Y, 0.75), Vector3(-5.0, -36.0, 0.0))
	var running_out := _flight(Vector3(zone.half_width - 0.02, Field.PLATE_FRONT_Y, 0.75), Vector3(5.0, -36.0, 0.0))
	var heart := _flight(Vector3(0.0, Field.PLATE_FRONT_Y, 0.75), Vector3(0.0, -36.0, 0.0))
	for f: PitchFlight in [dropping, high_in, running_in, running_out, heart]:
		var at := zone.judged_point(f)
		assert_eq(zone.contains(at.x, at.y), zone.is_strike(f), "marked in the zone exactly when called a strike")
	assert_true(zone.contains(dropping.plate_pos.x, dropping.plate_pos.z), "in the zone at the front")
	assert_false(zone.is_strike(dropping), "called a ball")
	assert_true(zone.is_strike(high_in), "a high one dropping in is a strike")


func test_a_perfect_release_still_misses_by_the_pitcher_s_control() -> void:
	# The user: a perfect release goes where aimed, but the pitcher's control still moves it a
	# little. An ace's perfect pitches cluster on the spot, a wild arm's spread about a ball.
	var spread := func(command: float) -> float:
		var total := 0.0
		for i: int in 200:
			var duel := _duel(100 + i)
			duel.settings.command = command
			var d := _pitch(&"four_seam", Vector3(0.0, Field.PLATE_FRONT_Y, 0.75))
			d.by_hand = true
			d.quality = 1.0
			duel.throw_pitch(d)
			total += Vector2(duel.pitch.plate_pos.x, duel.pitch.plate_pos.z - 0.75).length()
		return total / 200.0
	var ace: float = spread.call(90.0)
	var wild: float = spread.call(25.0)
	assert_lt(ace, 0.03, "an ace within a few centimetres")
	assert_gt(wild, 0.05, "a wild arm about a ball's width off")
	assert_gt(wild, ace * 2.5)


## Bat tracking: swings at pitches off the plate, and swings that change on the way, are slower.
## (2026-11-30: at full speed whatever the swing, ground balls left the bat 8 km/h faster than
## Statcast's and too few batted balls were weak.)
func test_a_fooled_or_reaching_swing_meets_the_ball_with_a_slower_bat() -> void:
	assert_eq(SwingModel.adjusted_speed_share(0.0, 0.0), 1.0)
	assert_almost_eq(SwingModel.adjusted_speed_share(0.04, 0.0), 1.0, 0.001, "a small miss costs nothing")
	assert_almost_eq(SwingModel.adjusted_speed_share(-0.3, 0.0), 1.0 - SwingModel.FOOLED_SPEED_LOSS, 0.001, "fooled under or over")
	assert_almost_eq(SwingModel.adjusted_speed_share(0.0, SwingModel.REACH_OUTSIDE_ZONE), 1.0 - SwingModel.REACH_SPEED_LOSS, 0.001)
	assert_lt(SwingModel.adjusted_speed_share(0.15, 0.1), SwingModel.adjusted_speed_share(0.1, 0.05))


func test_a_swing_begun_as_the_arrival_ring_closes_is_on_time() -> void:
	# The ring closes when a contact swing must begin, not when the ball reaches the plate (it
	# closed a whole swing late, 0.11 s against a window of ±0.06: the user, 2026-12-06, "내가
	# 타격을 못하겠어").
	for type_id: StringName in [&"four_seam", &"curve", &"changeup"]:
		var duel := _duel()
		duel.throw_pitch(_pitch(type_id, duel.zone.center()), true)
		var cue := DuelHud.swing_cue(duel)
		while duel.time < cue:
			duel.tick(BallFlight.DT)
		duel.swing_at(duel.time + SwingModel.swing_time(SwingAttempt.Kind.CONTACT), SwingAttempt.Kind.CONTACT)
		assert_lt(absf(duel.swing.contact_time - duel.ideal_contact_time), 0.03, String(type_id))
		_run(duel)
		assert_true(duel.swing.judgment == &"perfect" or duel.swing.judgment == &"good", "%s: %s" % [type_id, duel.swing.judgment])


## Its line is made ready as it leaves the hand: a pitch into the batter is known at release.
func test_a_pitch_into_the_batter_is_known_as_it_leaves_the_hand() -> void:
	var rng := Rng.new(77)
	var hit := 0
	var foreseen := 0
	var wrongly := 0
	for i: int in 600:
		var duel := _duel(i)
		duel.settings.bats_left = i % 2 == 0
		var side := 1.0 if duel.settings.bats_left else -1.0
		var target := Vector3(side * rng.next_range(0.0, 1.0), Field.PLATE_FRONT_Y, rng.next_range(0.2, 1.9))
		duel.throw_pitch(_pitch(&"four_seam" if i % 3 != 0 else &"curve", target, 0.5))
		var heading := duel.heading_at_batter()
		_run(duel)
		var was := duel.result == PitchDuel.Result.HIT_BY_PITCH
		hit += int(was)
		foreseen += int(was and heading)
		wrongly += int(heading and not was)
	assert_gt(hit, 40)
	assert_gte(foreseen, int(hit * 0.97), "%d of %d foreseen" % [foreseen, hit])
	assert_lte(wrongly, int(hit * 0.05), "%d foreseen that did not hit" % wrongly)
