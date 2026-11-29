extends GutTest
## A career game on screen: only his scenes, a card before each, the result and
## growth points back to the career.

const MATCH := preload("res://career/career_match.tscn")
const DT := 1.0 / 60.0


func after_all() -> void:
	CareerSession.career_season = null
	CareerSession.last_report = null


func _start(position: String, type_id: String) -> void:
	var r := CareerIO.load_default()
	var spec := PlayerCreator.Spec.new()
	spec.name = "화면신인"
	spec.position = position
	spec.type_id = type_id
	var c := PlayerCreator.create(spec, r, PitchCatalogIO.load_default())
	var clubs := LeagueSession.league_clubs()
	CareerSession.start(c, clubs[4].id, 36, 7)
	# Wait for a game day.
	var guard := 0
	while not CareerSession.career_season.has_game() and guard < 10:
		CareerSession.career_season.next_day()
		guard += 1


func test_a_hitter_s_game_stops_for_his_scenes_and_reports_back() -> void:
	_start("CF", "speed")
	var scene := MATCH.instantiate() as CareerMatch
	scene.use_motion = false
	add_child_autofree(scene)
	assert_eq(scene.me, CareerSession.career.player.id)
	assert_eq(scene.game.teams[scene.my_team].team_id, CareerSession.career.team_id)
	var scenes := 0
	var t := 0.0
	while not scene.game.over and t < 1800.0:
		scene.step(DT)
		t += DT
		if scene.paused and scene.my_scene_now():
			assert_not_null(scene.goal)
			assert_string_contains(scene.alert, scene.goal.label())
			scenes += 1
			scene.intervene()
			assert_true(scene.human_bats())
	assert_true(scene.game.over, "the game ended")
	assert_between(scenes, 3, 6, "four or five turns at bat")
	gut.p("a fielder's career game: %.1f min, %d scenes" % [t / 60.0, scenes])
	assert_lt(t, 8.5 * 60.0, "six to eight minutes")
	assert_not_null(scene.report, "the result went to the career")
	assert_eq(CareerSession.last_report, scene.report)
	assert_eq(CareerSession.career_season.futures_games, 1, "a second-team game")


func test_the_derby_throws_batting_practice_and_ends_after_ten_outs() -> void:
	_start("1B", "power")
	var cs := CareerSession.career_season
	cs.derby_waiting = true
	var scene := (load(CareerSession.DERBY) as PackedScene).instantiate() as HomeRunDerby
	scene.use_motion = false
	add_child_autofree(scene)
	assert_true(scene.human_bats())
	var d := scene._ai_pitch_decision()
	assert_eq(d.type.id, &"four_seam")
	assert_almost_eq(d.type.speed_kmh * d.effort, 112.0, 0.5)
	assert_almost_eq(scene.settings.power, cs.career.player.batting.power(), 0.01)
	var guard := 0
	while not scene.done and guard < 60:
		scene._new_duel()
		scene.duel.throw_pitch(scene._ai_pitch_decision())
		# A swing far too late: never a home run.
		scene.duel.swing_at(scene.duel.ideal_contact_time + 0.25, SwingAttempt.Kind.CONTACT)
		while scene.duel.phase == PitchDuel.Phase.FLIGHT:
			scene.duel.tick(DuelScene.TICK)
		scene._finish_pitch()
		guard += 1
	assert_true(scene.done)
	assert_eq(scene.outs, scene.limit)
	assert_false(cs.derby_waiting, "his count went back to the career")
	assert_true(cs.derby.has(cs.career.player.id))


## On the mound he keeps the ball for the inning he went in for: no card after each out (the
## user, 2026-11-29), and it is over when the side is out.
func test_a_pitcher_who_goes_in_keeps_the_ball_to_the_end_of_the_inning() -> void:
	_start("SP", "power_arm")
	var scene := MATCH.instantiate() as CareerMatch
	scene.use_motion = false
	add_child_autofree(scene)
	var half := ""
	var batters := 0
	var last_batter := ""
	var t := 0.0
	while not scene.game.over and t < 1800.0:
		if half == "":
			if scene.paused and scene.my_scene_now() and scene.game.fielding() == scene.my_team:
				scene.intervene()
				half = scene._half_now()
				assert_true(scene.human_pitches(), "he pitches")
		else:
			if scene._half_now() != half:
				break
			assert_false(scene.paused and not scene.card_lines().is_empty(), "no card in the middle of his inning (%d batters in)" % batters)
			assert_true(scene.intervening, "still his inning")
			if scene.game.batter_id() != last_batter:
				last_batter = scene.game.batter_id()
				batters += 1
			if scene.human_pitches():
				if scene.state == DuelScene.State.PRE_PITCH and scene.state_time > 0.3:
					scene.target = scene.duel.zone.point(0.5, 0.5)
					scene.press_pitch_button()
				elif scene.state == DuelScene.State.CHARGE and scene.ring >= scene.sweet:
					scene.release_pitch_button()
		scene.step(DT)
		t += DT
	assert_ne(half, "", "he went in")
	assert_gte(batters, 3, "three outs take three batters at least")
	# (It ends as the next plate appearance begins, his side at bat.)
	for i: int in 900:
		if scene.state == DuelScene.State.PRE_PITCH and scene.state_time > 0.2:
			break
		scene.step(DT)
	assert_false(scene.intervening and scene.game.fielding() != scene.my_team, "the side out, it is over")
