extends PhysicsTest
## Pitch flight (docs/03 section 5.3). Expected values are the engine-independent reference
## calculation in prototypes/physics-check (with the seam-shifted wake of the sinker, changeup
## and splitter since the approved proposal 1, 2026-11-21: the totals were kept, the spin's
## share lowered).

## id -> [flight time s, plate speed km/h, horizontal movement cm, vertical movement cm]
## Refitted 2026-12-01 to how the real pitches move (tools/pitch_calibrate.gd: MLB pitch
## tracking 2024, right-handers' average induced vertical and horizontal break from release to
## the plate). The curve had dropped 47 cm from its spin against a real 26, the slider moved
## 29 cm sideways against 12 (near a sweeper), the splitter ran 8 cm against 27.
const EXPECTED := {
	&"four_seam": [0.428, 131.2, -19.0, 40.1],
	&"two_seam": [0.437, 128.7, -34.3, 26.6],
	&"cutter": [0.450, 124.9, 7.6, 21.3],
	&"slider": [0.470, 119.6, 11.7, 4.3],
	&"sweeper": [0.485, 115.9, 35.3, 3.1],
	&"curve": [0.518, 108.8, 24.1, -25.6],
	&"changeup": [0.476, 118.4, -36.1, 12.2],
	&"splitter": [0.469, 120.6, -27.2, 6.4],
}

var catalog: Dictionary[StringName, PitchType]


func before_all() -> void:
	super.before_all()
	catalog = PitchCatalogIO.load_default()


func test_catalog_has_the_eight_pitch_types_four_evolved_ones_and_six_more() -> void:
	# The eight, the four a pitch can grow into, and the six more KBO pitchers throw (sinker,
	# forkball, knuckle curve, slurve, screwball, knuckleball: the user, 2026-11-23).
	assert_eq(catalog.size(), 18)
	for id: StringName in [&"sinker", &"forkball", &"knuckle_curve", &"slurve", &"screwball", &"knuckleball"]:
		assert_true(catalog.has(id), "missing %s" % id)
	for id: StringName in EXPECTED:
		assert_true(catalog.has(id), "missing %s" % id)


func test_each_pitch_matches_the_reference_calculation() -> void:
	for id: StringName in EXPECTED:
		var want: Array = EXPECTED[id]
		var flight := PitchModel.throw_type(cfg, catalog[id], RELEASE, PLATE_TARGET)
		assert_almost_eq(flight.flight_time, float(want[0]), 0.004, "%s flight time" % id)
		assert_almost_eq(flight.plate_speed_kmh(), float(want[1]), 0.6, "%s speed at plate" % id)
		assert_almost_eq(flight.movement.x * 100.0, float(want[2]), 2.0, "%s horizontal movement (cm)" % id)
		assert_almost_eq(flight.movement.y * 100.0, float(want[3]), 2.0, "%s vertical movement (cm)" % id)


func test_four_seam_meets_the_design_targets() -> void:
	var flight := PitchModel.throw_type(cfg, catalog[&"four_seam"], RELEASE, PLATE_TARGET)
	assert_between(flight.flight_time, 0.41, 0.45, "flight time (s)")
	var loss := 1.0 - flight.plate_speed_kmh() / flight.release_speed_kmh()
	assert_between(loss, 0.08, 0.10, "speed lost on the way to the plate")
	assert_between(flight.movement.y * 100.0, 38.0, 52.0, "rise from backspin (cm)")


func test_aim_solver_puts_every_pitch_on_target() -> void:
	var targets: Array[Vector3] = [
		PLATE_TARGET,
		Vector3(-0.25, Field.PLATE_FRONT_Y, 0.45),
		Vector3(0.3, Field.PLATE_FRONT_Y, 1.15),
	]
	for id: StringName in EXPECTED:
		for target: Vector3 in targets:
			var flight := PitchModel.throw_type(cfg, catalog[id], RELEASE, target)
			var miss := Vector2(flight.plate_pos.x - target.x, flight.plate_pos.z - target.z).length()
			assert_lt(miss, PitchModel.AIM_TOLERANCE, "%s residual miss (m)" % id)


func test_left_hander_mirrors_the_break() -> void:
	var slider := catalog[&"slider"]
	var right := PitchModel.throw_type(cfg, slider, RELEASE, PLATE_TARGET, false)
	var left_release := Vector3(-RELEASE.x, RELEASE.y, RELEASE.z)
	var left := PitchModel.throw_type(cfg, slider, left_release, PLATE_TARGET, true)
	assert_almost_eq(left.movement.x, -right.movement.x, 0.005, "horizontal break flips")
	assert_almost_eq(left.movement.y, right.movement.y, 0.005, "vertical break is the same")
	assert_almost_eq(left.flight_time, right.flight_time, 0.001)


func test_spin_vector_has_the_requested_rate_and_efficiency() -> void:
	var dir := (PLATE_TARGET - RELEASE).normalized()
	var spin := PitchModel.spin_vector(dir, 2400.0, 0.35, 75.0, false)
	assert_almost_eq(spin.length(), rpm(2400.0), 0.01)
	var active := (spin - dir * spin.dot(dir)).length()
	assert_almost_eq(active / spin.length(), 0.35, 0.001)


func test_execution_error_spreads_with_sigma_and_is_reproducible() -> void:
	var rng := Rng.new(404)
	var n := 4000
	var sum := Vector2.ZERO
	var sum_sq := 0.0
	var plane_ok := true
	for i: int in n:
		var p := PitchModel.apply_execution_error(PLATE_TARGET, 0.20, rng)
		plane_ok = plane_ok and is_equal_approx(p.y, PLATE_TARGET.y)
		var off := Vector2(p.x - PLATE_TARGET.x, p.z - PLATE_TARGET.z)
		sum += off
		sum_sq += off.x * off.x
	assert_true(plane_ok, "the miss stays in the plane of the plate")
	assert_almost_eq(sum.x / n, 0.0, 0.015, "no horizontal bias")
	assert_almost_eq(sqrt(sum_sq / n), 0.20, 0.015, "horizontal spread equals sigma")
	var again := PitchModel.apply_execution_error(PLATE_TARGET, 0.20, Rng.new(404))
	var first := PitchModel.apply_execution_error(PLATE_TARGET, 0.20, Rng.new(404))
	assert_eq(again, first)


func test_better_command_means_a_smaller_miss() -> void:
	assert_almost_eq(PitchModel.command_sigma(0.0), 0.26, 0.001)
	assert_almost_eq(PitchModel.command_sigma(100.0), 0.09, 0.001)
	assert_gt(PitchModel.command_sigma(40.0), PitchModel.command_sigma(80.0))


func test_the_seam_shifted_wake_adds_what_spin_does_not_explain() -> void:
	# Two pitchers, the same changeup: the one with more feel for the seams gets more run and
	# sink from the same spin.
	var change := catalog[&"changeup"]
	var little := PitchModel.throw_type(cfg, change, RELEASE, PLATE_TARGET, false, 0.6)
	var plenty := PitchModel.throw_type(cfg, change, RELEASE, PLATE_TARGET, false, 1.4)
	assert_lt(plenty.movement.x, little.movement.x - 0.04, "more run to the arm side (cm)")
	assert_lt(plenty.movement.y, little.movement.y - 0.01, "and more sink")
	# Without it the spin alone moves the ball less than the measured totals.
	var none := PitchModel.throw_type(cfg, change, RELEASE, PLATE_TARGET, false, 0.0)
	var total := PitchModel.throw_type(cfg, change, RELEASE, PLATE_TARGET)
	assert_gt(none.movement.x, total.movement.x + 0.03, "the spin alone runs it less than the total")
	assert_gt(none.movement.y, total.movement.y + 0.05, "and sinks it less")
	# A four-seamer has none, whatever the pitcher.
	var four := catalog[&"four_seam"]
	assert_almost_eq(PitchModel.throw_type(cfg, four, RELEASE, PLATE_TARGET, false, 1.5).movement.x, PitchModel.throw_type(cfg, four, RELEASE, PLATE_TARGET, false, 0.5).movement.x, 1e-6)
	# A left-hander's runs the other way.
	var lefty := PitchModel.throw_type(cfg, change, Vector3(-RELEASE.x, RELEASE.y, RELEASE.z), PLATE_TARGET, true, 1.0)
	assert_gt(lefty.movement.x, 0.25)


func test_every_pitch_moves_as_the_real_ones_do_on_average() -> void:
	# MLB pitch tracking 2024, right-handers (inches, release to plate): [IVB, HB toward first
	# base]. The game's pitches at their own speeds land within an inch of these.
	var real := {&"four_seam": [15.8, -7.5], &"sinker": [7.2, -14.9], &"cutter": [8.4, 3.0], &"slider": [1.7, 4.6],
		&"sweeper": [1.2, 13.9], &"curve": [-10.1, 9.5], &"changeup": [4.8, -14.2], &"splitter": [2.5, -10.7]}
	for id: StringName in real:
		var m := PitchModel.throw_type(cfg, catalog[id], RELEASE, PLATE_TARGET).movement / 0.0254
		assert_almost_eq(m.y, float(real[id][0]), 1.0, "%s induced vertical break (in)" % id)
		assert_almost_eq(m.x, float(real[id][1]), 1.0, "%s horizontal break (in)" % id)


func test_pitchers_bend_the_same_pitch_their_own_ways() -> void:
	# Two pitchers' sliders differ as real ones do (a few inches), the same man's never.
	var slider := catalog[&"slider"]
	var shapes: Array[Vector2] = []
	for id: String in ["p001", "p002", "p003", "p004", "p005", "p006"]:
		var own := AiPitcher.own_shape(id, slider)
		assert_eq(own, AiPitcher.own_shape(id, slider), "the same every time")
		assert_between(own.x, -2.0, 2.0)
		shapes.append(own)
	var spread := 0.0
	for s: Vector2 in shapes:
		spread = maxf(spread, s.distance_to(shapes[0]))
	assert_gt(spread, 0.5, "different men, different shapes")
	assert_gt(slider.tilt_sd, 10.0, "a slider's direction varies a lot (gyro to sweepy)")
	assert_lt(catalog[&"four_seam"].tilt_sd, 15.0, "a four-seamer's less")


func test_a_pitchers_own_pitches_keep_the_wake_and_the_flutter() -> void:
	# They were left out of AiPitcher.options_for: in a game sinkers and changeups lost the run
	# the wake gives them and the knuckleball did not knuckle.
	var p := Player.new()
	p.id = "p900"
	p.pitching = PitchingRatings.new()
	for id: StringName in [&"sinker", &"changeup", &"knuckleball"]:
		var a := ArsenalPitch.new()
		a.type = id
		p.pitching.arsenal.append(a)
	var options := AiPitcher.options_for(p, catalog)
	assert_eq(options.size(), 3)
	assert_almost_eq(options[0].type.ssw_accel, catalog[&"sinker"].ssw_accel, 1e-6, "the sinker's wake")
	assert_almost_eq(options[1].type.ssw_deg, catalog[&"changeup"].ssw_deg, 1e-6, "the changeup's wake")
	assert_gt(options[2].type.knuckle, 0.0, "the knuckleball's flutter")

