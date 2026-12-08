extends GutTest
## The match scene headless: a three-inning game between two computer teams
## plays to the end, and its books add up.

const MATCH := preload("res://match/match.tscn")
const DT := 1.0 / 120.0


func _start(seed_value: int) -> MatchScene:
	var scene := MATCH.instantiate() as MatchScene
	scene.human_team = -1
	scene.innings = 3
	scene.seed_value = seed_value
	scene.use_motion = false
	add_child_autofree(scene)
	return scene


func test_a_three_inning_game_plays_to_the_end() -> void:
	var scene := _start(11)
	var ticks := 0
	while not scene.game.over and ticks < 200000:
		for i: int in 500:
			scene.step(DT)
		ticks += 500
	assert_true(scene.game.over, "the game finished in %d ticks" % ticks)
	var g := scene.game
	for t: int in 2:
		var runs := 0
		for r: int in g.line[t]:
			runs += r
		assert_eq(runs, g.score[t], "line score adds up")
		assert_eq(scene.scorer.book.team_batting(t).runs, g.score[t])
	assert_gte(g.line[0].size(), 3, "at least three innings")
	assert_gt(scene.log.size(), 10, "a play-by-play was kept")


func test_a_ball_in_play_is_shown_before_it_counts() -> void:
	var scene := _start(12)
	var saw_play := false
	var ticks := 0
	while not saw_play and ticks < 60000:
		scene.step(DT)
		ticks += 1
		if scene._play_time > 0.0 and scene._play != null and not scene._play.foul:
			saw_play = true
			var outs_before := scene.game.outs
			var pa_before := scene.scorer.book.team_batting(scene.game.batting()).pa
			# Nothing is applied until the play has been shown.
			scene.step(DT)
			assert_eq(scene.scorer.book.team_batting(scene.game.batting()).pa, pa_before)
			assert_eq(scene.game.outs, outs_before)
			scene.refresh(DT)
	assert_true(saw_play, "a ball was put in play")


func test_the_manager_s_menu_stops_the_game_and_changes_the_pitcher() -> void:
	var scene := MATCH.instantiate() as MatchScene
	scene.human_team = 1
	scene.innings = 3
	scene.seed_value = 13
	scene.use_motion = false
	add_child_autofree(scene)
	# The home team takes the field in the top of the first: the player is pitching.
	assert_true(scene.human_pitches())
	scene.toggle_menu()
	assert_true(scene.menu.visible)
	var before := scene.state_time
	scene.step(0.5)
	assert_eq(scene.state_time, before, "nothing moves while the menu is open")
	var team := scene.game.teams[1]
	var starter := team.pitcher_id
	var reliever := SubstitutionOptions.relievers(team)[0]
	scene.menu._apply(SubstitutionOptions.pitcher_change(scene.game, 1, reliever))
	assert_eq(team.pitcher_id, reliever)
	assert_false(SubstitutionOptions.relievers(team).has(reliever), "no longer offered")
	assert_eq(scene.duel.settings.command, team.player(reliever).pitching.control, "the next pitch is his")
	assert_ne(starter, reliever)
	assert_false(scene.menu.visible, "closed, so the change is seen made")


## Plays the player's side with scripted input: pitches with a full gauge on varied targets,
## swings on time at what is in the zone.
func _script_player(scene: MatchScene, rng: Rng, swung: Array[bool]) -> void:
	var duel := scene.duel
	if scene.human_pitches():
		match scene.state:
			DuelScene.State.PRE_PITCH:
				if scene.state_time > 0.3:
					scene.target = duel.zone.point(rng.next_range(-0.1, 1.1), rng.next_range(-0.1, 1.1))
					scene.press_pitch_button()
			DuelScene.State.CHARGE:
				if scene.ring >= scene.sweet - 0.02:
					scene.release_pitch_button()
	if scene.human_bats() and scene.state == DuelScene.State.LIVE and duel.phase == PitchDuel.Phase.FLIGHT and not swung[0]:
		var at := duel.pitch.plate_pos
		if duel.zone.contains(at.x, at.z) and duel.time >= duel.ideal_contact_time - SwingModel.swing_time(SwingAttempt.Kind.CONTACT):
			scene.swing(SwingAttempt.Kind.CONTACT)
			swung[0] = true
	if scene.state != DuelScene.State.LIVE:
		swung[0] = false


func test_a_player_can_play_a_three_inning_game_to_the_end() -> void:
	var scene := MATCH.instantiate() as MatchScene
	scene.human_team = 1
	scene.innings = 3
	scene.seed_value = 21
	scene.use_motion = false
	add_child_autofree(scene)
	var rng := Rng.new(3)
	var swung: Array[bool] = [false]
	var ticks := 0
	var batted := 0
	var pitched := 0
	while not scene.game.over and ticks < 400000:
		_script_player(scene, rng, swung)
		if scene.human_bats():
			batted += 1
		elif scene.human_pitches():
			pitched += 1
		scene.step(DT)
		ticks += 1
	assert_true(scene.game.over, "the game finished in %d ticks" % ticks)
	assert_gt(batted, 0, "the player batted")
	assert_gt(pitched, 0, "the player pitched")
	var book := scene.scorer.book
	for t: int in 2:
		var b := book.team_batting(t)
		assert_eq(b.runs, scene.game.score[t])
		assert_eq(b.pa, b.ab + b.walks + b.intentional_walks + b.hit_by_pitch + b.sac_bunts + b.sac_flies)
	assert_eq(book.team_pitching(1).outs, scene.game.line[0].size() * 3, "three outs in every top half")


func test_the_pitch_clock_calls_a_ball_when_the_player_takes_too_long() -> void:
	var scene := MATCH.instantiate() as MatchScene
	scene.human_team = 1
	scene.innings = 3
	scene.seed_value = 31
	scene.use_motion = false
	add_child_autofree(scene)
	assert_true(scene.human_pitches())
	var limit := float(scene.game.rules.pitch_clock_empty)
	for i: int in roundi((limit - 1.0) / DT):
		scene.step(DT)
	assert_eq(scene.game.balls, 0, "still within the clock")
	assert_gt(scene.pitch_clock, 0.0)
	for i: int in roundi(2.0 / DT):
		scene.step(DT)
	assert_eq(scene.game.balls, 1, "the clock ran out: ball one")


func test_the_pause_menu_stops_the_game_and_the_clock_can_be_turned_off() -> void:
	var scene := MATCH.instantiate() as MatchScene
	scene.human_team = 1
	scene.innings = 3
	scene.seed_value = 32
	scene.use_motion = false
	add_child_autofree(scene)
	scene._menu_key(KEY_ESCAPE)
	assert_true(scene.pause_menu.visible)
	var before := scene.state_time
	scene.step(1.0)
	assert_eq(scene.state_time, before, "paused")
	scene.pitch_clock_on = false
	scene._menu_key(KEY_ESCAPE)
	assert_false(scene.pause_menu.visible)
	for i: int in roundi(30.0 / DT):
		scene.step(DT)
	assert_eq(scene.game.balls, 0, "no clock: the player may take his time")


func test_with_manual_changes_the_computer_leaves_the_player_s_pitcher_in() -> void:
	var scene := MATCH.instantiate() as MatchScene
	scene.human_team = 1
	scene.innings = 3
	scene.seed_value = 33
	scene.use_motion = false
	add_child_autofree(scene)
	scene.set_auto_changes(false)
	assert_eq(scene.manager.manual_team, 1)
	var g := scene.game
	# A starter far past his limit would be taken out by the computer manager.
	g.pitch_counts[g.teams[1].pitcher_id] = 160
	assert_null(scene.manager.next_change(g), "the player's own pitcher stays until he changes him")
	scene.set_auto_changes(true)
	assert_not_null(scene.manager.next_change(g), "with the computer's help he is relieved")


func test_the_catcher_s_mitt_takes_the_pitch_where_it_arrives() -> void:
	# the pocket of the mitt is on the ball as it is caught.
	var scene := _start(13)
	var checked := 0
	var ticks := 0
	var half := ""
	while checked < 3 and ticks < 60000:
		if scene.state == DuelScene.State.LIVE:
			half = scene._half_name()
		scene.step(DT)
		scene.refresh(DT)
		ticks += 1
		if scene.state != DuelScene.State.RESULT or scene.state_time > 0.02 or scene._play_time >= 0.0:
			continue
		if scene.duel.bounced or scene.duel.result not in [PitchDuel.Result.BALL, PitchDuel.Result.CALLED_STRIKE, PitchDuel.Result.SWINGING_STRIKE]:
			continue
		# (A third out changes sides at once: the catcher is then the other club's, crouched anew.)
		if scene._half_name() != half:
			while scene.state == DuelScene.State.RESULT:
				scene.step(DT)
			continue
		var pocket := scene.catcher.global_transform * scene.catcher.glove_pocket()
		assert_lt(pocket.distance_to(Field.to_world(scene.duel.ball.pos)), 0.05, "pitch %d" % checked)
		checked += 1
		while scene.state == DuelScene.State.RESULT:
			scene.step(DT)
	assert_eq(checked, 3, "three caught pitches looked at")


func test_the_player_s_throw_or_running_call_is_taken_when_the_fielder_has_the_ball() -> void:
	# docs/04 2.3, 2.4: keys pressed while the ball is on its way count once it is fielded.
	var scene := MATCH.instantiate() as MatchScene
	scene.human_team = 1
	scene.innings = 3
	scene.seed_value = 14
	scene.use_motion = false
	add_child_autofree(scene)
	var rng := Rng.new(3)
	var swung: Array[bool] = [false]
	var taken := 0
	var ticks := 0
	while taken < 2 and ticks < 120000 and not scene.game.over:
		_script_player(scene, rng, swung)
		scene.step(DT)
		ticks += 1
		if not scene.choice_open() or scene._play_time > 0.05:
			continue
		var fielding := scene._controls_fielding()
		assert_true(scene.choice_key(KEY_RIGHT if fielding else KEY_E, true))
		if fielding:
			for i: int in 30:
				scene.step(DT)
			assert_true(scene.choice_key(KEY_RIGHT, false))
		while scene.choice_open():
			scene.step(DT)
		if fielding:
			assert_eq(scene.choice().throw_to, 1)
			assert_between(scene.choice().gauge, 0.3, 0.7, "a quarter second of gauge")
		else:
			assert_eq(scene.choice().running, 1)
		assert_eq(scene._play, scene.resolver.last_play, "the play shown is the one played again")
		taken += 1
		while scene._play_time >= 0.0:
			scene.step(DT)
	assert_eq(taken, 2, "two plays with a choice")
	# The game goes on to the end with its books straight.
	while not scene.game.over and ticks < 400000:
		_script_player(scene, rng, swung)
		scene.step(DT)
		ticks += 1
	assert_true(scene.game.over)
	for t: int in 2:
		assert_eq(scene.scorer.book.team_batting(t).runs, scene.game.score[t])


func test_the_player_sets_a_steal_and_his_runner_goes_with_the_pitch() -> void:
	# docs/04 2.4: Shift sets the steal, Shift again takes it back; he goes with the pitcher's
	# first move.
	var scene := MATCH.instantiate() as MatchScene
	scene.human_team = 0
	scene.innings = 3
	scene.seed_value = 16
	scene.use_motion = false
	add_child_autofree(scene)
	while scene.state != DuelScene.State.PRE_PITCH:
		scene.step(DT)
	var team := scene.game.batting_team()
	var runner_id := team.lineup[8].player_id
	scene.game.bases[0] = BaseRunner.make(runner_id, scene.game.pitcher_id())
	assert_eq(scene.steal_base(), 1)
	assert_true(scene.steal_key(true))
	assert_eq(scene.steal_reserved(), 1, "set")
	assert_true(scene.steal_key(true))
	assert_eq(scene.steal_reserved(), 0, "taken back")
	assert_true(scene.steal_key(true))
	assert_true(is_nan(scene.steal_jump()), "not gone before the pitcher moves")
	while scene._pitch_clock < 0.05:
		scene.step(DT)
	assert_almost_eq(scene.steal_jump(), MatchScene.RESERVED_JUMP, 0.01, "off with the pitcher's first move")
	assert_eq(scene.resolver.human_steal, 1)
	var outs := scene.game.outs
	var ticks := 0
	while scene.state != DuelScene.State.RESULT and ticks < 6000:
		scene.step(DT)
		ticks += 1
	if scene._play != null and not scene._running:
		pass_test("the pitch was put in play; the runner's start went into it")
		return
	if not scene._running:
		# The throw got away: he is on third, and it is only reported.
		assert_not_null(scene.game.runner_on(3), "a wild throw takes him to third")
		return
	assert_true(scene._running, "the catcher's throw is shown")
	gut.p("steal play shown")
	while scene._play_time >= 0.0:
		scene.step(DT)
	var on_second: bool = scene.game.runner_on(2) != null and scene.game.runner_on(2).player_id == runner_id
	assert_true(on_second or scene.game.outs == outs + 1 or scene.game.top == false, "safe at second or out")


func test_a_one_inning_practice_game_is_one_half_batting_and_one_pitching() -> void:
	# The player as the visitors: he bats in the top of the first and pitches in the bottom,
	# and the game ends there, tied or not.
	var scene := MATCH.instantiate() as MatchScene
	scene.human_team = 0
	scene.innings = 1
	scene.seed_value = 18
	scene.use_motion = false
	add_child_autofree(scene)
	var rng := Rng.new(9)
	var swung: Array[bool] = [false]
	var batted := false
	var pitched := false
	var ticks := 0
	while not scene.game.over and ticks < 200000:
		_script_player(scene, rng, swung)
		scene.step(DT)
		ticks += 1
		if scene.state == DuelScene.State.PRE_PITCH and not scene.game.over:
			batted = batted or scene.human_bats()
			pitched = pitched or scene.human_pitches()
	assert_true(scene.game.over, "finished")
	assert_true(batted, "the player batted")
	assert_eq(scene.game.inning, 1, "no extra innings")
	assert_eq(scene.game.line[0].size(), 1)
	# The bottom half is always played: the home side cannot lead before it.
	assert_true(pitched, "the player pitched the bottom half")


func test_the_ball_leaves_from_the_pitcher_s_hand() -> void:
	# The release point was measured through the pitcher as he happened to stand when his
	# delivery was picked: after fielding a ball he was still turned away and the pitch came
	# from behind him. Now it is his hand at the moment of release, for every pitch.
	if MotionLibrary.find(&"pitch") == null:
		pass_test("no recorded deliveries here")
		return
	var scene := MATCH.instantiate() as MatchScene
	scene.human_team = -1
	scene.innings = 3
	scene.seed_value = 5
	add_child_autofree(scene)
	var checked := 0
	var ticks := 0
	while checked < 14 and ticks < 120000 and not scene.game.over:
		var before := scene.state
		scene.step(1.0 / 240.0)
		ticks += 1
		if not (before == DuelScene.State.WINDUP and scene.state == DuelScene.State.LIVE):
			continue
		var start := scene.duel.ball.pos
		assert_lt(start.y, Field.RUBBER_Y, "pitch %d leaves in front of the rubber" % checked)
		scene.pitcher.apply_joints(scene.pitch_motion.frame(scene.release_time()), scene.pitch_motion.clip)
		var hand := Field.to_field(scene.pitcher.global_transform * scene.pitcher.ball_spot(scene._throwing_hand))
		assert_lt(hand.distance_to(start), 0.2, "pitch %d leaves from his hand" % checked)
		checked += 1
	assert_eq(checked, 14)


func test_the_catcher_stays_put_while_the_pitcher_aims() -> void:
	var scene := MATCH.instantiate() as MatchScene
	scene.human_team = 1
	scene.innings = 3
	scene.seed_value = 19
	scene.use_motion = false
	add_child_autofree(scene)
	while not scene.human_pitches() or scene.state != DuelScene.State.PRE_PITCH:
		scene.step(DT)
	var middle := scene.catcher.position
	var mitts: Array[Vector3] = []
	for corner: Vector3 in [Vector3(0.3, Field.PLATE_FRONT_Y, 0.5), Vector3(-0.3, Field.PLATE_FRONT_Y, 1.1)]:
		scene.pointer_override = scene.camera.unproject_position(Field.to_world(corner))
		scene.refresh(DT)
		assert_lt(scene.catcher.position.distance_to(middle), 0.001, "he does not move to the target")
		mitts.append(scene.catcher.global_transform * scene.catcher.glove_pocket())
	# Nor his mitt: it waited where the pitch was aimed, as if he knew (the user, 2026-12-05).
	assert_lt(mitts[0].distance_to(mitts[1]), 0.01, "his mitt does not follow the aim")


# --- The player's own fielding and the slow-motion moments (docs/04 2.3, 3.4) ---


func _human(team: int, seed_value: int) -> MatchScene:
	var scene := MATCH.instantiate() as MatchScene
	scene.human_team = team
	scene.innings = 3
	scene.seed_value = seed_value
	scene.use_motion = false
	add_child_autofree(scene)
	return scene


## Runs the player's own fielder at where the ball is going.
func _chase(scene: MatchScene) -> void:
	scene.manual_push = Vector2.ZERO
	if not scene.manual_chasing():
		return
	var own := scene.manual_fielder()
	var t := scene._play_time
	# The catch key when the prompt shows (C), as a player would.
	if own.catch_soon(t, scene.duel.path) and not own.glove_up(t):
		scene.manual_key(KEY_C, true)
	var going := scene.duel.path.position_at(t + 0.35)
	if scene.landing_known and t < scene.landing_time:
		going = scene.landing_point
	var to := Vector2(going.x, going.y) - own.pos
	if to.length() > 0.3:
		scene.manual_push = to.normalized()


func test_the_player_fields_the_ball_himself_when_he_chooses_to() -> void:
	var was := Settings.manual_fielding
	Settings.manual_fielding = true
	var scene := _human(1, 21)
	scene.manual_always = true
	var rng := Rng.new(3)
	var swung: Array[bool] = [false]
	var ticks := 0
	var plays := 0
	var fielded := 0
	var seen: PlayResult = null
	while not scene.game.over and ticks < 400000:
		_script_player(scene, rng, swung)
		_chase(scene)
		var own := scene.manual_fielder()
		var had := own != null and own.got
		scene.step(DT)
		ticks += 1
		if scene._play != null and scene._play != seen and scene._play_time >= 0.0 and scene._controls_fielding() and scene.manual_fielder() != null:
			if scene._play_time < 0.05:
				plays += 1
				assert_eq(scene.banner, "", "how it turns out is not told beforehand")
				assert_true(scene.choice_open())
			seen = scene._play
		if own != null and own.got and not had:
			fielded += 1
			# The ball is in his glove until the play goes on from there.
			scene.refresh(DT)
			var glove := scene.shown_ball(scene._play_time)
			assert_lt(Vector2(glove.x - own.pos.x, glove.y - own.pos.y).length(), 1.6)
			var number := Position.scoring_number(own.kind)
			while scene.manual_fielder() != null and scene._play_time >= 0.0:
				scene.step(DT)
			if scene._play != null:
				assert_eq(scene._play.direction, number, "the play is his")
				var he := scene._play.timeline.position("F:%s" % Position.code(own.kind), scene._play_time)
				assert_lt(Vector2(he.x - own.pos.x, he.y - own.pos.y).length(), 1.0, "and he goes on from where he stood")
	Settings.manual_fielding = was
	assert_true(scene.game.over, "the game finished in %d ticks" % ticks)
	assert_gt(plays, 5, "balls the player had to field")
	assert_gt(fielded, plays / 2, "running at the ball, he gets most of them (%d of %d)" % [fielded, plays])
	var book := scene.scorer.book
	for t: int in 2:
		assert_eq(book.team_batting(t).runs, scene.game.score[t])
	assert_eq(book.team_pitching(1).outs, scene.game.line[0].size() * 3, "three outs in every top half")


func test_a_ball_the_player_leaves_alone_is_backed_up_and_the_game_goes_on() -> void:
	var was := Settings.manual_fielding
	Settings.manual_fielding = true
	var scene := _human(1, 22)
	scene.manual_always = true
	var rng := Rng.new(5)
	var swung: Array[bool] = [false]
	var ticks := 0
	var left := 0
	var was_his := false
	while not scene.game.over and ticks < 400000:
		_script_player(scene, rng, swung)
		scene.step(DT)
		ticks += 1
		var his := scene.manual_fielder() != null
		if his and not was_his:
			left += 1
		was_his = his
	Settings.manual_fielding = was
	assert_true(scene.game.over, "the game finished in %d ticks" % ticks)
	assert_gt(left, 5, "balls he stood and watched")
	for t: int in 2:
		assert_eq(scene.scorer.book.team_batting(t).runs, scene.game.score[t])


func test_fielding_is_automatic_unless_the_player_asks() -> void:
	var was := Settings.manual_fielding
	Settings.manual_fielding = false
	var scene := _human(1, 21)
	var rng := Rng.new(3)
	var swung: Array[bool] = [false]
	var ticks := 0
	var plays := 0
	while plays < 6 and ticks < 200000 and not scene.game.over:
		_script_player(scene, rng, swung)
		scene.step(DT)
		ticks += 1
		if scene._play_time >= 0.0 and scene._play_time < 0.02 and scene._controls_fielding():
			plays += 1
			assert_null(scene.manual_fielder())
			assert_true(scene._highlights.is_empty(), "no slow motion on the player's own fielding")
	Settings.manual_fielding = was
	assert_eq(plays, 6)


func test_a_highlight_slows_the_play_and_brings_the_camera_close() -> void:
	var scene := _human(0, 23)
	var rng := Rng.new(7)
	var swung: Array[bool] = [false]
	var ticks := 0
	# The first ball the player puts in play that takes a while.
	while ticks < 200000 and not (scene._play_time >= 0.0 and scene._play != null and not scene._play.foul \
			and scene._controls_running() and scene._play.timeline.duration > 2.5 and scene.chasing_fielder() != Position.Kind.DH):
		_script_player(scene, rng, swung)
		scene.step(DT)
		ticks += 1
	assert_true(scene._play_time >= 0.0, "a ball in play")
	if scene._play_time < 0.0:
		return
	scene._highlights.clear()
	scene._freeze = 0.0
	var key := "F:%s" % Position.code(scene.chasing_fielder())
	var h := PlayHighlight.new()
	h.kind = PlayHighlight.Kind.CHANCE
	h.from = scene._play_time + 0.5
	h.until = h.from + 0.5
	h.pace = 0.2
	h.key = key
	h.at = scene._play.timeline.position(key, h.until)
	scene._highlights = [h]
	scene.refresh(DT)
	assert_null(scene.highlight(), "not yet")
	# At its own speed up to the highlight, then a fifth of it.
	var before := scene._play_time
	for i: int in 12:
		scene.step(DT)
	assert_almost_eq(scene._play_time - before, 12 * DT, 1e-6)
	while scene._play_time < h.from + 0.1:
		scene.step(DT)
	before = scene._play_time
	for i: int in 12:
		scene.step(DT)
	assert_almost_eq(scene._play_time - before, 12 * DT * 0.2, 1e-4, "slow")
	assert_eq(scene.highlight(), h)
	scene.refresh(DT)
	var near := Field.to_field(scene.camera.position)
	assert_lt(Vector2(near.x - h.at.x, near.y - h.at.y).length(), 11.0, "the camera stands by the fielder")
	assert_lt(scene.camera.fov, 36.0, "a close lens")
	assert_almost_eq(scene._frame_time, DT * 0.2, 1e-4, "and everyone moves as slowly")
	# The picture stands still while a contact is held.
	scene._freeze = 0.1
	before = scene._play_time
	for i: int in 6:
		scene.step(DT)
	assert_eq(scene._play_time, before)
	# Afterwards the play is at its own speed and the camera is back where it was.
	while scene.highlight() != null and scene._play_time >= 0.0:
		scene.step(DT)
	if scene._play_time >= 0.0:
		before = scene._play_time
		scene.step(DT)
		assert_almost_eq(scene._play_time - before, DT, 1e-6)
		scene.refresh(DT)
		var back := Field.to_field(scene.camera.position)
		assert_almost_eq(back.y, -14.0, 0.01, "cut back to the high camera behind the plate")
		assert_almost_eq(back.z, 16.0, 0.01)
		# (Drawn in on the outfield, the further off the tighter: game_film, 2026-12-05.)
		assert_between(scene.camera.fov, MatchScene.OUTFIELD_FOV_TIGHT, 48.0, "the outfield framed from there")


func test_the_game_is_played_in_its_weather() -> void:
	# the air and the wind of the day are the ones the ball flies through, in the
	# resolver and in the scene alike; the flags fly with the wind; the first line says it.
	var scene := _start(31)
	var w := scene.weather
	assert_not_null(w)
	var park := scene.stadium if scene.stadium != null else scene.park.def
	assert_eq(scene.resolver.cfg.wind, w.wind_field(park.orientation_deg))
	assert_eq(scene.cfg, scene.resolver.cfg, "the scene's physics are the resolver's")
	assert_almost_eq(scene.resolver.cfg.air_density, Air.density(w.temp_c, 0.0, w.humidity), 1e-6)
	# The day's weather is told once, small, on the card before the game (the user, 2026-11-
	# 23: not on the screen during the game).
	var card: Dictionary = scene.broadcast.current.data if scene.broadcast.current != null else {}
	if card.has("weather"):
		assert_string_contains(str(card["weather"]), "°")
	assert_false(scene.last_text.contains("날씨"), "not in the game's own line")
	assert_almost_eq(scene.resolver.wind_out, w.wind_out(park.orientation_deg), 1e-6)
	# Two games on different seeds are not all the same day.
	var temps := {}
	for s: int in [32, 33, 34, 35]:
		var other := _start(s)
		temps[roundi(other.weather.temp_c * 10.0)] = true
	assert_gt(temps.size(), 1)


func test_outfielders_play_deeper_with_the_wind_blowing_out() -> void:
	var scene := _start(36)
	var resolver := scene.resolver
	var state := scene.game
	while scene.duel == null:
		scene.step(DT)
	var duel := scene.duel
	var orders: Tactics = resolver.tactics[state.fielding()]
	var still := resolver.alignment.positions(state, resolver.fence, duel.settings.bats_left, false, orders)
	resolver.wind_out = 4.0
	duel.path = BallFlight.run(duel.ball.clone(), resolver.field)
	var ctx_out := resolver.play_ball(state, duel)
	var cf_out: Vector2 = resolver.last_context.fielders[Position.Kind.CF].pos
	assert_gt(cf_out.length(), still[Position.Kind.CF].length() + 3.0, "deeper with the wind out")
	assert_not_null(ctx_out)


func test_the_hud_key_line_splits_into_keys_and_actions() -> void:
	# the HUD shows its keys as caps, as the menus' bottom bar does.
	var items := HudCanvas.key_items("Space 번트   F 작전·교체   Shift+→ 이닝 넘기기  1·2·4 속도")
	assert_eq(items.size(), 4)
	assert_eq(items[0], PackedStringArray(["Space", "번트"]))
	assert_eq(items[1], PackedStringArray(["F", "작전·교체"]))
	assert_eq(items[2], PackedStringArray(["Shift+→", "이닝 넘기기"]))
	assert_eq(items[3], PackedStringArray(["1·2·4", "속도"]))
	var plate := HudCanvas.plate_shape(Rect2(0.0, 0.0, 100.0, 40.0), 10.0)
	assert_eq(plate.size(), 6, "two corners cut")
	assert_eq(plate[0], Vector2(10.0, 0.0))
	assert_eq(plate[3], Vector2(90.0, 40.0))


func test_the_player_fields_only_the_balls_that_need_him() -> void:
	# A routine fly: the fielder gets under it by himself.
	var fly := PlayResult.new()
	fly.short_of_fence = 30.0
	assert_false(MatchScene.own_to_field(fly, Position.Kind.CF), "a routine fly is fielded for him")
	# A ball in the gap he has to dive for: his.
	fly.hard_fielder = Position.Kind.CF
	assert_true(MatchScene.own_to_field(fly, Position.Kind.CF), "a diving chance is his")
	assert_false(MatchScene.own_to_field(fly, Position.Kind.LF), "but only the man whose chance it is")
	# A ground ball to an infielder: he picks it up and throws.
	var grounder := PlayResult.new()
	assert_true(MatchScene.own_to_field(grounder, Position.Kind.SS), "a grounder to short is his to throw")
	# A ground ball through to the outfield is a hit: nothing to do.
	assert_false(MatchScene.own_to_field(grounder, Position.Kind.RF), "a clean single is not")


func test_a_walk_off_mobs_the_hero() -> void:
	var scene := _start(3)
	var hero := scene.game.teams[GameState.HOME].batter_at(0)
	scene._plan_walk_off(hero)
	assert_eq(scene._rush_plan.size(), MatchScene.RUSH_MOB + 1, "the hero and nine of his side")
	assert_eq((scene._rush_plan[0] as Array)[4], &"hero")
	scene._show_rush(4.0)
	assert_false(scene.batter.visible, "the batter's own figure steps aside for the hero")
	var near := 0
	for i: int in scene._rush_plan.size():
		var at := Field.to_field(scene._rush[i].position)
		if Vector2(at.x, at.y - 0.8).length() < 2.2:
			near += 1
	assert_eq(near, scene._rush_plan.size(), "all of them round the plate by then")
	scene._show_rush(-1.0)
	assert_true(scene.batter.visible)
	for fig: Puppet in scene._rush:
		assert_false(fig.visible)


func test_a_walk_off_mob_leaves_the_camera_its_view_and_comes_bare_handed() -> void:
	# (Ringed all round, the near ones' backs hid him; out of the dugout with fielders' gloves on:
	# walk-off film, 2026-12-05.)
	var scene := _start(3)
	scene._plan_walk_off(scene.game.teams[GameState.HOME].batter_at(0))
	var open := (Vector2(9.0, -5.0) - Vector2(0.0, 0.8)).angle()
	for i: int in scene._rush_plan.size():
		assert_false(scene._rush[i].show_glove, "bare hands")
		if i == 0:
			continue
		var to: Vector3 = (scene._rush_plan[i] as Array)[2]
		var off := absf(angle_difference(open, Vector2(to.x, to.y - 0.8).angle()))
		assert_gt(off, MatchScene.WALK_OFF_GAP * 0.5 - 0.01, "none of them between the camera and him")


func test_the_scenes_dress_their_men_for_the_part() -> void:
	# Gloves on the fielding side only; the catcher in his gear and mitt, his mask off; the
	# medics bare-handed (they knelt at the man down in fielders' gloves: injury capture,
	# 2026-12-05).
	var scene := _start(5)
	scene._plan_bench_clear()
	var fs := scene.field_scenes
	var fielding := scene.game.fielding()
	var catcher_id := scene.game.teams[fielding].fielder_at(Position.Kind.C)
	for i: int in fs.plan.size():
		var e: Dictionary = fs.plan[i]
		assert_eq(scene._rush[i].show_glove, int(e["side"]) == fielding, "a glove only on the fielding side")
		if (e["player"] as Player).id == catcher_id:
			assert_true(scene._rush[i].gear.has(&"ChestProtector"), "the catcher in his gear")
			assert_false(scene._rush[i].gear.has(&"CatcherCage"), "his mask off")
		else:
			assert_true(scene._rush[i].gear.is_empty(), "the others in their uniforms")
	fs.show(-1.0)
	scene._plan_injury(scene.game.batter_id(), scene.game.batting())
	for i: int in fs.plan.size():
		assert_false(scene._rush[i].show_glove, "the man down, his trainer and the medics bare-handed")
		assert_true(scene._rush[i].gear.is_empty(), "nothing left on from the brawl")


func test_the_umpire_and_the_catcher_stand_in_the_scenes() -> void:
	# Posed after the duel's own posing (the umpire had crouched in his stance inside the
	# brawl, the catcher in his beside the man down: film, 2026-12-05).
	var scene := _start(5)
	scene._plan_bench_clear()
	var fs := scene.field_scenes
	fs.show(FieldScenes.BRAWL_LENGTH - 0.5)
	fs.late(FieldScenes.BRAWL_LENGTH - 0.5)
	var ump := Field.to_field(scene.umpire.position)
	var from_knot := Vector2(ump.x - FieldScenes.BRAWL_AT.x, ump.y - FieldScenes.BRAWL_AT.y).length()
	assert_between(from_knot, 0.8, 2.5, "the umpire at the edge of the knot")
	assert_gt(scene.umpire.shown_hips_height(), 0.8, "standing")
	fs.show(-1.0)
	scene._plan_injury(scene.game.batter_id(), scene.game.batting())
	fs.show(3.0)
	fs.late(3.0)
	assert_gt(scene.catcher.shown_hips_height(), 0.8, "the catcher up out of his crouch")
	assert_gt(scene.umpire.shown_hips_height(), 0.8)
	fs.show(-1.0)


func test_a_hurt_man_is_carried_off_to_an_ambulance() -> void:
	var scene := _start(4)
	var side := scene.game.batting()
	var hurt := scene.game.batter_id()
	scene._plan_injury(hurt, side)
	var fs := scene.field_scenes
	assert_eq(fs.kind, &"medical")
	assert_eq(fs.plan.size(), 5, "he, his trainer and three medics")
	assert_eq(scene.injury_shots().size(), 5)
	fs.show(1.0)
	assert_false(scene.batter.visible, "his own figure steps aside")
	var down := Field.to_field(scene._rush[0].position)
	fs.show(FieldScenes.LIFTED + 1.5)
	var carried := Field.to_field(scene._rush[0].position)
	assert_gt(Vector2(carried.x - down.x, carried.y - down.y).length(), 1.0, "carried toward the ambulance")
	assert_gt(carried.z, 0.5, "on the stretcher, off the ground")
	fs.show(FieldScenes.AT_DOORS + 1.0)
	assert_false(scene._rush[0].visible, "aboard")
	fs.show(-1.0)
	assert_true(scene.batter.visible)
	assert_eq(fs.kind, &"")


func test_the_benches_clear_into_one_knot() -> void:
	var scene := _start(5)
	scene._plan_bench_clear()
	var fs := scene.field_scenes
	assert_eq(fs.kind, &"brawl")
	assert_gt(fs.plan.size(), 20, "both sides: the men on the field and the benches")
	fs.show(FieldScenes.BRAWL_LENGTH - 0.2)
	var near := 0
	for i: int in fs.plan.size():
		var at := Field.to_field(scene._rush[i].position)
		if Vector2(at.x - FieldScenes.BRAWL_AT.x, at.y - FieldScenes.BRAWL_AT.y).length() < 4.5:
			near += 1
	assert_gt(near, fs.plan.size() * 0.8, "nearly all of them in the knot by the end")
	assert_false(scene.pitcher.visible, "the game's own cast hidden meanwhile")
	fs.show(-1.0)
	assert_true(scene.pitcher.visible)


func test_a_change_chosen_during_a_turn_at_bat_is_made_before_the_next() -> void:
	# KBO 5.10: made while the ball is dead, before the next batter (the user, 2026-12-04).
	var scene := MATCH.instantiate() as MatchScene
	scene.human_team = 1
	scene.innings = 3
	scene.seed_value = 13
	scene.use_motion = false
	add_child_autofree(scene)
	var team := scene.game.teams[1]
	var starter := team.pitcher_id
	var reliever := SubstitutionOptions.relievers(team)[0]
	# A pitch has been thrown to this batter.
	scene.pa_pitches.append(MatchScene.TrackedPitch.new())
	assert_eq(scene.substitute(SubstitutionOptions.pitcher_change(scene.game, 1, reliever)), "다음 타석 교체 예약")
	assert_eq(team.pitcher_id, starter, "he pitches on to this batter")
	assert_eq(scene.pending_subs.size(), 1)
	# This batter's turn is over: the next one is up.
	scene._apply(GameEvent.plate_appearance(PaResult.Kind.STRIKEOUT, [RunnerMove.out_at_base(0, 1, RunnerMove.OutKind.STRIKEOUT)] as Array[RunnerMove], 3))
	scene._make_pending_changes()
	assert_eq(team.pitcher_id, reliever, "in for the next batter")
	assert_true(scene.pending_subs.is_empty())


func test_a_pitching_change_waiting_at_the_end_of_the_half_is_made_as_his_side_goes_back_out() -> void:
	var scene := MATCH.instantiate() as MatchScene
	scene.human_team = 1
	scene.innings = 3
	scene.seed_value = 13
	scene.use_motion = false
	add_child_autofree(scene)
	var team := scene.game.teams[1]
	var reliever := SubstitutionOptions.relievers(team)[0]
	scene.pa_pitches.append(MatchScene.TrackedPitch.new())
	scene.substitute(SubstitutionOptions.pitcher_change(scene.game, 1, reliever))
	# Three out: his side comes in to bat.
	while scene.game.top:
		scene._apply(GameEvent.plate_appearance(PaResult.Kind.STRIKEOUT, [RunnerMove.out_at_base(0, 1, RunnerMove.OutKind.STRIKEOUT)] as Array[RunnerMove], 3))
	scene._make_pending_changes()
	assert_ne(team.pitcher_id, reliever, "not while his side bats")
	assert_eq(scene.pending_subs.size(), 1, "still waiting")
	while not scene.game.top:
		scene._apply(GameEvent.plate_appearance(PaResult.Kind.STRIKEOUT, [RunnerMove.out_at_base(0, 1, RunnerMove.OutKind.STRIKEOUT)] as Array[RunnerMove], 3))
	scene._make_pending_changes()
	assert_eq(team.pitcher_id, reliever, "he starts the next half")


func test_a_pitching_change_brings_the_reliever_in_from_the_bullpen() -> void:
	var scene := _start(6)
	var side := scene.game.fielding()
	var team := scene.game.teams[side]
	var out_id := team.pitcher_id
	var in_id := SubstitutionOptions.relievers(team)[0]
	scene._field_scenes().plan_change(side, out_id, in_id)
	var fs := scene.field_scenes
	assert_eq(fs.kind, &"change")
	assert_eq(fs.plan.size(), 4, "the reliever, the man going off, the catcher and the manager")
	assert_eq(fs.change_shots().size(), 3)
	fs.show(0.5)
	assert_false(scene.pitcher.visible, "the game's pitcher steps aside")
	assert_false(scene._rush[0].visible, "the reliever is not seen before the cut to him")
	fs.show(FieldScenes.CHANGE_JOG_AT + 0.1)
	var running := Field.to_field(scene._rush[0].position)
	fs.show(FieldScenes.CHANGE_MOUND_AT - 0.1)
	var later := Field.to_field(scene._rush[0].position)
	assert_lt(Vector2(later.x, later.y - Field.RUBBER_Y).length(), Vector2(running.x, running.y - Field.RUBBER_Y).length() - 8.0, "running in toward the mound")
	fs.show(FieldScenes.CHANGE_LENGTH - 0.1)
	var there := Field.to_field(scene._rush[0].position)
	assert_lt(Vector2(there.x, there.y - Field.RUBBER_Y).length(), 1.0, "on the mound at the end")
	var gone := Field.to_field(scene._rush[1].position)
	assert_gt(Vector2(gone.x, gone.y - Field.RUBBER_Y).length(), 6.0, "the man he relieved walking off")
	fs.show(-1.0)
	assert_true(scene.pitcher.visible)
	assert_eq(fs.kind, &"")
	assert_eq(scene._rush[0].scale.x, 1.0, "the figures put back as the other scenes have them")


func test_a_replay_ending_as_the_next_man_comes_up_leaves_him_in_the_box() -> void:
	# The replay's putting back was left to the picture's next frame: when the duel's step had
	# begun the next man's turn first, it emptied the box after him, and he was gone for his whole
	# first pitch, the aiming bat hanging over the plate under his card (match_shots --hr-finish,
	# 2026-12-06).
	var scene := _start(7)
	scene._replay_shown = true
	scene._bat_before_replay = true
	scene.batter.show_bat = false
	scene._new_duel()
	scene.refresh(DT)
	assert_true(scene.batter.visible, "the new man is in the box")
	assert_false(scene._box_empty)
	assert_true(scene.batter.show_bat, "with his bat")
	assert_false(scene._replay_shown, "the replay put back once")


func test_the_replay_s_last_picture_holds_till_the_next_man_is_up() -> void:
	# Put back as the replay ended, under its camera, the pitcher swung round to the plate in a
	# frame before the cut to the next man (play_audit pitcher away, 2026-12-06).
	var scene := _start(8)
	scene.state = DuelScene.State.RESULT
	scene._play_shown = true
	scene._replay_shown = true
	scene.pitcher.rotation.y = 0.7
	scene.refresh(DT)
	assert_almost_eq(scene.pitcher.rotation.y, 0.7, 1e-6, "the replay's picture held")
	assert_true(scene._replay_shown, "not yet put back")
	scene._new_duel()
	assert_false(scene._replay_shown)
	assert_almost_eq(scene.pitcher.rotation.y, PI, 1e-6, "on the rubber facing the plate for the next pitch")
	assert_true(scene.batter.visible)


func test_ball_four_s_walk_to_first_is_shown_with_that_pitch() -> void:
	# (The user, 2026-12-08, "볼넷 출루나 등등이 다 판정이 이상해": the walk was taken just before
	# the next pitch, so the walk to first came after the next batter's first pitch, him setting
	# off for first in the walker's place.)
	var scene := _human(1, 41)
	var pitch_live := -1
	var set_since := false
	var since_live := 0.0
	var walks := 0
	var trotting := false
	var from := Vector3.ZERO
	var went := 0.0
	for i: int in roundi(300.0 / DT):
		if scene.human_pitches():
			if scene.state == DuelScene.State.PRE_PITCH and scene.state_time > 0.2:
				# High over the plate, well out of the zone and nowhere near him.
				scene.target = scene.duel.zone.point(0.5, 1.9)
				scene.press_pitch_button()
			elif scene.state == DuelScene.State.CHARGE and scene.ring >= scene.sweet - 0.02:
				scene.release_pitch_button()
		scene.step(DT)
		scene.refresh(DT)
		since_live += DT
		if scene.state == DuelScene.State.LIVE:
			pitch_live = scene._pitch_count
			set_since = false
			since_live = 0.0
		elif scene.state == DuelScene.State.PRE_PITCH:
			set_since = true
		var now := scene._trot == "walk"
		if now and not trotting:
			assert_false(set_since, "the walk to first straight after ball four, not a pitch later")
			# (In ball four's own picture: he lets the bat go as it comes in.)
			assert_lt(since_live, 0.3, "with the pitch, not after its result")
			assert_eq(scene._pitch_count, pitch_live)
			assert_eq(scene.state, DuelScene.State.RESULT)
			from = Field.to_field(scene.batter.global_position)
			went = 0.0
		if now:
			went = maxf(went, Field.to_field(scene.batter.global_position).distance_to(from))
		if trotting and not now:
			assert_gt(went, 4.0, "he went off toward first in it")
			walks += 1
			if walks >= 2:
				break
		trotting = now
	assert_gte(walks, 2, "two walks seen")


func test_a_computer_pitching_change_s_line_is_made_ready_before_it_is_said() -> void:
	# (The user, 2026-12-08, "남은 해설 늦음": the manager's change was decided as the next
	# batter came up, and its line was made only as it was said.) Every pitcher tired out, the
	# manager changes him as each plate appearance ends.
	var scene := _start(23)
	var foreseen := {}
	var seen := 0
	var said := 0
	var played := false
	for i: int in roundi(900.0 / DT):
		if scene.game.over:
			break
		for t: int in 2:
			var id := scene.game.teams[t].pitcher_id
			scene.game.pitch_counts[id] = maxi(int(scene.game.pitch_counts.get(id, 0)), 200)
		scene.step(DT)
		scene.refresh(DT)
		for line: String in scene.prefetch:
			foreseen[line] = true
		scene.prefetch.clear()
		while seen < scene.log.size():
			var line := scene.log[seen]
			seen += 1
			if played and line.contains("투수 교체"):
				assert_true(foreseen.has(line), "made ready ahead: %s" % line)
				said += 1
			played = played or scene.last_outcome != null
		if said >= 3:
			break
	assert_gte(said, 3, "three pitching changes said")


func test_a_computer_steal_with_the_throw_away_goes_with_the_pitch() -> void:
	# Drawn as thrown away before the pitch, it was reported then: the runner moved two bases
	# with nothing shown and its line said with none made ready (the user, 2026-12-08), and the
	# throw getting away was drawn a second time when the pitch was caught.
	var scene := _start(16)
	while scene.state != DuelScene.State.PRE_PITCH:
		scene.step(DT)
	var team := scene.game.batting_team()
	scene.game.bases[0] = BaseRunner.make(team.lineup[8].player_id, scene.game.pitcher_id())
	var away := PhysicalResolver.stolen_on_wild_throw(scene.game, 1)
	assert_true(scene._arm_steal(away), "set to go with the pitch")
	assert_eq(scene._ai_steal, 1)
	assert_not_null(scene.game.runner_on(1), "still on first until the pitch")
	scene._ai_steal = 0
	scene.game.bases[1] = BaseRunner.make(team.lineup[7].player_id, scene.game.pitcher_id())
	var both := PhysicalResolver.double_steal(scene.game, 1.0, false)
	assert_false(scene._arm_steal(both), "a double steal is reported as before")
	# Going, the line for the throw getting away is made ready.
	scene.game.bases[1] = null
	scene.prefetch.clear()
	scene._go_steal(1, 0.0)
	var line := scene.forecast_lines([away] as Array[GameEvent], scene._last_pitch_result)
	assert_eq(line.size(), 1)
	assert_true(Array(scene.prefetch).has(line[0]), "made ready as he goes: %s" % line[0])


func test_a_runner_going_on_a_pitch_that_settles_the_plate_appearance_is_not_thrown_on() -> void:
	# (play_audit --steals, 2026-12-08: thrown out at second on ball four, and caught stealing
	# for the third out after strike three, the strikeout lost.)
	var scene := _start(16)
	while scene.state != DuelScene.State.PRE_PITCH:
		scene.step(DT)
	var g := scene.game
	var team := g.batting_team()
	g.bases[0] = BaseRunner.make(team.lineup[8].player_id, g.pitcher_id())
	scene._go_steal(1, 0.0)
	g.balls = 4
	assert_false(scene._finish_steal(), "ball four: no throw")
	assert_not_null(g.runner_on(1), "still his to walk to second")
	scene._take_walk()
	assert_eq(g.runner_on(2).player_id, team.lineup[8].player_id, "walked to second")
	assert_not_null(g.runner_on(1), "the batter on first")
	# Two out, strike three: the inning is over with it.
	g.bases = [BaseRunner.make(team.lineup[8].player_id, g.pitcher_id()), null, null] as Array[BaseRunner]
	g.balls = 1
	g.strikes = 3
	g.outs = 2
	var top := g.top
	scene._go_steal(1, 0.0)
	assert_false(scene._finish_steal(), "strike three for the third out: no throw")
	var k := scene.resolver.before_pitch(g)
	assert_eq(k.kind, GameEvent.Kind.PLATE_APPEARANCE)
	assert_eq(k.result, PaResult.Kind.STRIKEOUT, "the third out is the strikeout")
	scene._apply(k)
	assert_ne(g.top, top, "and the half is over")


func test_a_strikeout_said_after_the_steal_on_its_pitch_is_made_ready() -> void:
	# (Strike three with one out, the runner going: the steal's line comes first and the
	# strikeout's after it, worded by the lines before it; it was made ready as if said first.)
	var scene := _start(16)
	while scene.state != DuelScene.State.PRE_PITCH:
		scene.step(DT)
	var g := scene.game
	g.bases[0] = BaseRunner.make(g.batting_team().lineup[8].player_id, g.pitcher_id())
	g.outs = 1
	g.strikes = 3
	# (The catcher's throw held, not thrown away.)
	scene.resolver.motion.bad_throw = 0.0
	scene._go_steal(1, 0.0)
	scene.prefetch.clear()
	assert_true(scene._finish_steal(), "the throw to second is shown")
	var e: GameEvent = scene._pending[0]
	var lines := scene.forecast_lines([e] as Array[GameEvent], scene._last_pitch_result, scene._strikeout_events)
	assert_gte(lines.size(), 2)
	for line: String in lines:
		assert_true(Array(scene.prefetch).has(line), "made ready: %s" % line)


func test_the_change_after_a_runner_put_out_for_the_third_out_is_made_ready_with_it() -> void:
	# (play_audit --steals, 2026-12-08: a pickoff or a man caught stealing for the third out
	# ends the half as a plate appearance does, and the next half's pitching change came late.)
	var scene := _start(23)
	while scene.state != DuelScene.State.PRE_PITCH:
		scene.step(DT)
	var g := scene.game
	for t: int in 2:
		g.pitch_counts[g.teams[t].pitcher_id] = 200
	g.outs = 2
	g.bases[0] = BaseRunner.make(g.batting_team().lineup[8].player_id, g.pitcher_id())
	var m := RunnerMove.out_at_base(1, 1, RunnerMove.OutKind.TAG)
	var picked := GameEvent.running(GameEvent.Kind.PICKOFF, [m] as Array[RunnerMove])
	picked.fielders = "1-3"
	var lines := scene.forecast_lines([picked] as Array[GameEvent], scene._last_pitch_result)
	assert_gte(lines.size(), 2, "the pickoff, then the change: %s" % [lines])
