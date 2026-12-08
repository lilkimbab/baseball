extends SceneTree
## Plays the match scene (computer against computer) and saves screenshots: before a pitch
## and at moments during the first balls in play, to check the stage without a person.
##
##   ./dev tool-win match_shots build/match/shot --plays 3
##
## Options: --out <path prefix>  --plays <n, default 2>  --seed <n>  --speed <time scale,
##          default 2: waits between pitches pass faster>  --to-end: play the game out and
##          photograph the screen after it  --menus: the player's side, with the pause menu
##          and the pitch clock  --manager: the manager mode (situation board, orders menu,
##          a ball in play shown from the summary)  --moves: a close camera on each catch,
## throw and slide in the plays (--burst: five shots around each) --running: the same for steals and
##          pickoffs only, fast-forwarding to them  --fielding: the player's team in the
##          field (pitches scripted), the throw gauge held during a ball in play
##          --manual: the player's own fielder run at the ball (docs/04 2.3)  --highlight:
##          the player at bat (swings scripted), the slow-motion moments photographed; with
##          --force every fly and every first catch is made one, to see the cameras

var _scene: MatchScene
var _prefix := "user://match"
var _plays := 2
var _seen := 0
var _frames := 0
var _due: Array[String] = []
var _taken := {}
var _was_playing := false
var _to_end := false
var _menus := false
var _manager := false
var _moves := false
var _running_only := false
var _close_play := false
var _close_frames := 0
var _fielding := false
var _manual := false
var _highlight := false
var _bullpen := false
var _force := false
var _swung := false
var _play_seen: PlayResult
var _rng := Rng.new(5)
var _close: Camera3D
var _shot_moves := {}
## --burst (with --moves): each catch, throw and slide photographed at these moments around it (s).
const BURST: Array[float] = [-0.3, -0.15, 0.0, 0.15, 0.3]
var _burst := false
var _throw_down := false
var _game_cam := false
var _wild := false
var _wild_runners := false
## --walks n: the player pitches every ball wide; the n-th ball four filmed as --game-cam.
var _walks := 0
var _walks_seen := 0
var _walk_pitch := false
var _review := false
var _review_clock := 0.0
var _review_n := 0
var _review_play := 0
var _review_was := false
var _review_want := ""
var _chase_cam := false
var _review_match := true
var REVIEW_EVERY := 0.2
var _leads_shots := false
var _tags := false
var _pickoffs := false
var _lead_pitch := 0
var _leads_base := 1
var _game_frames := 0
## --lefty-after: a left-handed pitcher from his windup through the play after it and the next
## pitch's set, every third frame as the game shows it (the user, 2026-12-03: after a pitch the
## pitcher's hand briefly turned to the other one).
var _lefty_after := false
var _pitch_view := false
var _steals := false
## --change: a pitching change (made before a pitch to the batter; --change-later: chosen after
## one, so made before the next), its scene every fourth frame as the game shows it and two
## seconds after (the user, 2026-12-04: "교체 씬도 없어서 너무 심심해").
var _change := false
var _change_later := false
## --steal-key: the player at bat with a runner on first sets the steal with Shift before the
## pitch; the screen as it says so, then every third frame from the pitcher's first move.
var _steal_key := false
var _steal_set_at := -1
var _steal_frames := 0
var _change_done := false
var _change_reserved := false
## --after-replay: the player at bat (swings scripted); from the end of the first replay, every
## third frame for three seconds as the game shows it.
var _after_replay := false
var _replay_seen := false
var _after_frames := 0
var _last_play: PlayResult
## --hr-finish: the player at bat with runners on first and second, every ball he meets a home
## run (PitchDuel.probe_launch); the trot's end and the finish at the plate (the high fives)
## every second frame as the game shows it (the user, 2026-12-05: "홈런 치고 선수들과 하는
## 세레모니도 아예 이상해").
var _hr_finish := false
## --launch (see _initialize): every ball met sent off at (speed, up, spray); zero for none.
var _launch := Vector3.ZERO
var _hr_trot := false
var _hr_frames := 0
var _hr_play: PlayResult
var _change_frames := 0
var _change_after := 0
var _runner_cam := false
## --pickoff-key N: the player pitching throws over to base N (1-3) with the pickoff key, twice,
## each play every third frame as the game shows it (a runner on first is moved to N first).
var _pickoff_base := 0
var _pickoff_shots := 0
var _pickoff_frames := 0
var _pickoff_was := false
const PICKOFF_SHOTS := 2
var _lefty_frames := 0
var _pitcher_close := false
const LEFTY_FRAMES := 420
var GAME_CAM_FRAMES := 230
var _pickups := false
var _catches := false
var _args_marker := false
var _calls := false
const CATCH_SHOTS := 14
var _pitch_seen := 0
var _was_flying := false
const PICKUP_STEP := 0.1
## Per pickup: the camera's place, set at the first shot and kept for the rest.
var _pickup_eye: Dictionary[Object, Vector3] = {}
var _broadcast := false
## --hud-compare (with --hud-look): the same moments of the broadcast graphics in every look,
## to set them side by side: the controls at the start, a batter's lower third, a pitch's
## speed, a ball in play, a play's result, a hit's result, the Tab cards.
var _hud_compare := false
var _live_at := -1.0
var _segment_seen: Broadcast.Segment


func _initialize() -> void:
	var args := CmdArgs.parse(OS.get_cmdline_user_args())
	_prefix = args.get("out", _prefix)
	_plays = int(str(args.get("plays", "2")))
	# --hud-style red|graphite|navy: the broadcast's plates in that colour (HudCanvas.STYLES).
	HudCanvas.style = StringName(str(args.get("hud-style", String(HudCanvas.style))))
	# --hud-look classic|tv|game|modern: the broadcast graphics in that look (HudCanvas.look).
	HudCanvas.look = StringName(str(args.get("hud-look", String(HudCanvas.look))))
	Engine.time_scale = float(str(args.get("speed", "2")))
	_manager = args.has("manager")
	var packed := load("res://match/manager_match.tscn" if _manager else "res://match/match.tscn") as PackedScene
	_scene = packed.instantiate() as MatchScene
	_to_end = args.has("to-end")
	_menus = args.has("menus")
	_moves = args.has("moves") or args.has("running")
	_running_only = args.has("running")
	# --close-play: every steal made a close one, and frames taken through its slow-motion call.
	_close_play = args.has("close-play")
	if _close_play:
		_running_only = true
		MatchScene.steal_margin_only = 0.05
	_burst = args.has("burst")
	# --throw-down: every runner steals; the catcher photographed from in front (from the mound)
	# and from the first-base side through his throw (MatchScene._throw_down).
	_throw_down = args.has("throw-down")
	_game_cam = args.has("game-cam") or args.has("wild")
	# --wild: every pitch gets by the catcher (PhysicalResolver.always_wild), filmed as --game-cam
	# from the first (the user, 2026-12-06: "아예 잘못 던지면 공이 빠져야하는데 포수가 잡고있네").
	_wild = args.has("wild")
	# (--wild-runners: from the first one that gets away with a runner on.)
	_wild_runners = args.has("wild-runners")
	if _wild_runners:
		_wild = true
		_game_cam = true
	if args.has("walks"):
		_walks = maxi(int(str(args["walks"])), 1)
	# (--frames n: how many of the game camera's frames, every third, from the first steal.)
	if args.has("frames"):
		GAME_CAM_FRAMES = int(str(args["frames"]))
	_lefty_after = args.has("lefty-after") or args.has("pitch-view")
	_pitch_view = args.has("pitch-view")
	_runner_cam = args.has("runner-cam")
	if args.has("every"):
		REVIEW_EVERY = float(str(args["every"]))
	_pitcher_close = args.has("pitcher-close")
	_pickoff_base = int(str(args.get("pickoff-key", "0")))
	# --review: the player at bat (swings scripted), every play from its first tick to its last
	# as the game shows it, a frame every REVIEW_EVERY s, each play's frames numbered on their
	# own (to see whether each scene is the one meant, start to end).
	_review = args.has("review")
	if _review:
		_highlight = true
	# --want dp|error|dive|fly|double|run|tag|pitcher (with --review): only plays of that kind, the rest hurried by.
	_review_want = str(args.get("want", ""))
	_chase_cam = args.has("chase-cam")
	# --launch speed,up,spray (m/s, °, ° from centre field; with --review): every ball met is
	# sent off so (PitchDuel.probe_launch), to see one kind of ball over and over (a pop-up
	# behind the plate: 30,84,175).
	if args.has("launch"):
		var v := str(args["launch"]).split_floats(",")
		if v.size() == 3:
			_launch = Vector3(v[0], v[1], v[2])
	if _review_want == "error":
		PlaySim.errors_scale = 12.0
	# --leads: the runner on first through a pitch, every 0.1 s from the pitcher's stride to
	# the ball at the plate, from the infield side (MatchScene._recorded_shuffle).
	_leads_shots = args.has("leads")
	# (--leads 3: the runner on third, a runner put there from another base.)
	if _leads_shots and str(args["leads"]).is_valid_int():
		_leads_base = clampi(int(str(args["leads"])), 1, 3)
	# --tags: each tag in the plays (at every base), from beside the tag spot, every 0.15 s
	# from just before the catch to after the tag; --pickoffs: a runner alone on first is
	# picked off (with --running, the pickoffs and steals only).
	_tags = args.has("tags")
	_pickoffs = args.has("pickoffs")
	# --throwovers: a throw-over to first before every pitch it may come before (no steals).
	if args.has("throwovers"):
		MatchScene.throw_over_always = true
	# --steals (with --throwovers --game-cam): every runner who can steals as well, so a steal
	# follows a throw-over (the user, 2026-12-04: the pitcher turned left-handed and back after a
	# pickoff, when the player was at bat and his runner stole).
	_steals = args.has("steals")
	_steal_key = args.has("steal-key")
	_after_replay = args.has("after-replay")
	_hr_finish = args.has("hr-finish") or args.has("hr-trot")
	if _hr_finish:
		Settings.ensure_loaded()
		Settings.broadcast = true
	_hr_trot = args.has("hr-trot")
	if _after_replay:
		_highlight = true
	_change = args.has("change") or args.has("change-later")
	_change_later = args.has("change-later")
	if _tags:
		_moves = true
	# --steal-margin s: every steal shown is decided by s seconds (safe), to see one so close.
	if args.has("steal-margin"):
		MatchScene.steal_margin_only = float(str(args["steal-margin"]))
	if _throw_down:
		_running_only = true
		_moves = true
	# --pickups: each ground ball fielded and thrown with the recorded motion (MatchScene
	# _field_throws), photographed from beside the fielder every PICKUP_STEP s from just before
	# the catch to just after the release.
	_pickups = args.has("pickups")
	# --catches: the catcher taking each pitch, from beside the plate: just before the ball
	# reaches his mitt and the frame he has it (MatchScene._show_target).
	_catches = args.has("catches")
	_args_marker = args.has("marker")
	if _args_marker:
		Settings.ensure_loaded()
		Settings.pitch_marker = true
	# --calls: each umpire's call in the plays, photographed from in front of him as he makes it.
	_calls = args.has("calls")
	_moves = _moves or _calls
	if _catches:
		Engine.time_scale = 1.0
		_close = Camera3D.new()
		_close.fov = 30.0
		root.add_child.call_deferred(_close)
	_moves = _moves or _pickups
	if _moves:
		Engine.time_scale = 1.0
		_close = Camera3D.new()
		_close.fov = 38.0
		root.add_child.call_deferred(_close)
	if (_leads_shots or _pitcher_close) and _close == null:
		_close = Camera3D.new()
		_close.fov = 40.0
		root.add_child.call_deferred(_close)
	_fielding = args.has("fielding")
	_manual = args.has("manual")
	_highlight = args.has("highlight") or _review or args.has("after-replay")
	_bullpen = args.has("bullpen")
	if _bullpen:
		Engine.time_scale = 1.0
		_close = Camera3D.new()
		_close.fov = 40.0
		root.add_child.call_deferred(_close)
	_force = args.has("force")
	_hud_compare = args.has("hud-compare")
	if _manual or _highlight:
		Engine.time_scale = 1.0
	Settings.manual_fielding = _manual
	# --view eyes|shoulder: the camera of the player's own fielder (the settings' preview pictures).
	if args.has("view"):
		Settings.ensure_loaded()
		Settings.fielding_view = str(args["view"])
	# --broadcast: the broadcast's moments (introduction, inning cards, batter cards, a pitching
	# change, a replay); the other shots are taken without them.
	_broadcast = args.has("broadcast")
	Settings.ensure_loaded()
	Settings.broadcast = _broadcast or _change or args.has("after-replay") or _hr_finish
	if _broadcast:
		Engine.time_scale = 1.0
	_scene.human_team = 0 if _highlight else (1 if _menus or _fielding or _manual or _catches else -1)
	if args.has("human"):
		_scene.human_team = int(str(args["human"]))
	if _pickoff_base > 0 or _walks > 0:
		_scene.human_team = 1
	_scene.manual_always = _manual
	_scene.innings = 9 if _review_want != "" else 3
	_scene.seed_value = int(str(args.get("seed", "20261121")))
	root.add_child(_scene)


func _process(_delta: float) -> bool:
	_frames += 1
	for name: String in _due:
		root.get_texture().get_image().save_png("%s_%s.png" % [_prefix, name])
	_due.clear()
	if _frames > (200000 if _to_end or _running_only or _highlight else 20000):
		print("match_shots: gave up after %d frames" % _frames)
		return true
	if _leads_shots:
		return _lead_shots()
	if _walks > 0:
		return _walk_shots()
	if _wild:
		_scene.resolver.always_wild = true
	elif _game_cam and (not MatchScene.throw_over_always or _steals):
		_scene.resolver.always_steal = true
	# --game-cam: from the first steal on, every third frame for GAME_CAM_FRAMES frames as the
	# game shows it (the cuts in and out of the play included).
	# (With --throwovers, from the first throw-over.)
	var started := (_scene._running and _scene._play_time >= 0.0 and _scene._pickoff_play) if MatchScene.throw_over_always else ((_scene._running and _scene._play_time >= 0.0) or not is_nan(_scene.steal_jump()))
	if _wild_runners and started and (_scene.runner_ids_in_play().is_empty() or not _scene._loose_play):
		started = false
	if _game_cam and (_game_frames > 0 or started):
		Engine.time_scale = 1.0
		if _close != null and _close.current:
			_scene.camera.make_current()
		if _game_frames % 3 == 0 and _game_frames < GAME_CAM_FRAMES * 3:
			_shoot("%d_game_%04d" % [_seen, _game_frames / 3])
			var hh := _scene.highlight()
			var pp := _scene.pitcher
			print("match_shots: f%04d state %s running %s play_t %.2f hl %s bc %s pitcher %s scale %.0f yaw %.0f doing %s steal %s shot %s" % [_game_frames / 3, DuelScene.State.keys()[_scene.state], _scene._running, _scene._play_time, (PlayHighlight.Kind.keys()[hh.kind] if hh != null else "-"), (Broadcast.Kind.keys()[_scene.broadcast.current.kind] if _scene.broadcast.current != null else "-"), _scene._people_key, pp.scale.x, rad_to_deg(pp.rotation.y), String(_scene._doing.get(pp, &"")), _scene.steal_jump(), str(_scene._running_bag_shot()).substr(0, 60)])
		_game_frames += 1
		return _game_frames >= GAME_CAM_FRAMES * 3 and _due.is_empty()
	# (--wild-runners: nothing else is filmed while waiting for a runner to be on.)
	if _wild_runners:
		Engine.time_scale = 4.0
		return false
	if _pickoff_base > 0:
		return _pickoff_key_shots()
	if _change:
		return _change_shots()
	if _steal_key:
		return _steal_key_shots()
	if _hr_finish:
		return _hr_finish_shots()
	if _after_replay:
		var b := _scene.broadcast
		if b.showing(Broadcast.Kind.REPLAY):
			_replay_seen = true
			Engine.time_scale = 1.0
		if not _replay_seen:
			Engine.time_scale = 4.0
			_highlight_shots()
			# (A play put in play, just over: its replay, as a home run's or a catch's would be.)
			if _scene._play_time >= 0.0 and _scene._play != null and not _scene._play.foul and not _scene._running and _scene._play.result != PaResult.Kind.HOME_RUN:
				_last_play = _scene._play
			elif _last_play != null and _scene._play_time < 0.0 and _scene.state == DuelScene.State.RESULT and b.current == null:
				print("match_shots: replay of a %s pushed" % PaResult.Kind.keys()[_last_play.result])
				_scene._push_replay(_last_play, &"home_run")
				_last_play = null
			return false
		if not b.showing(Broadcast.Kind.REPLAY) or b.time > b.current.duration - 0.2:
			if _after_frames % 3 == 0:
				_shoot("after_%04d" % (_after_frames / 3))
				var bats := ""
				for n: Node in _scene.find_children("*", "Node3D", true, false):
					var n3 := n as Node3D
					var vi := n3 as VisualInstance3D
					if vi != null and vi.is_visible_in_tree() and _after_frames == 51:
						var box := vi.get_aabb()
						var c := Field.to_field(vi.global_transform * box.get_center())
						if c.x > -1.2 and c.x < 1.5 and c.y > -0.5 and c.y < 3.0 and c.z > 0.3 and c.z < 1.6 and box.size.length() < 1.5:
							bats += " %s@(%.2f,%.2f,%.2f)" % [String(vi.get_path()).substr(maxi(String(vi.get_path()).length() - 70, 0)), c.x, c.y, c.z]
				print("match_shots: after f%04d state %s replay %s people %s batter at %s scale %.0f bats%s" % [_after_frames / 3, DuelScene.State.keys()[_scene.state], b.showing(Broadcast.Kind.REPLAY), _scene._people_key, Field.to_field(_scene.batter.global_position), _scene.batter.scale.x, bats])
			_after_frames += 1
		return _after_frames > 180 and _due.is_empty()
	if _lefty_after:
		if _scene.human_pitches():
			match _scene.state:
				DuelScene.State.PRE_PITCH:
					if _scene.state_time > 0.1 and _scene.state_time < 0.2:
						_scene.target = _scene.duel.zone.point(_rng.next_range(0.1, 0.9), _rng.next_range(0.1, 0.9))
					if _scene.state_time > (1.2 if _pitch_view else 0.3):
						_scene.press_pitch_button()
				DuelScene.State.CHARGE:
					if _scene.ring >= _scene.sweet - 0.02:
						_scene.release_pitch_button()
		# (--pitch-view: any pitcher, from the moment he stands in his set with the target up.)
		var start := (_scene.state == DuelScene.State.PRE_PITCH and _scene.state_time > 0.2) if _pitch_view else (_scene.state == DuelScene.State.WINDUP and _scene.settings.throws_left)
		if _lefty_frames == 0 and not start:
			Engine.time_scale = 8.0
			return false
		Engine.time_scale = 1.0
		if _pitcher_close:
			# (--pitcher-close: from in front of him on the first-base side, as the batter sees him.)
			var at := Field.to_field(_scene.pitcher.global_position)
			_close.fov = 30.0
			_close.look_at_from_position(Field.to_world(at + Vector3(2.2, -4.5, 1.5)), Field.to_world(at + Vector3(0.0, 0.0, 1.2)))
			_close.make_current()
		if _lefty_frames % 3 == 0:
			_shoot("lefty_%04d" % (_lefty_frames / 3))
			var p := _scene.pitcher
			var hand := Field.to_field(p.global_transform * p.ball_spot(_scene._throwing_hand)) - Field.to_field(p.global_position)
			var facing := Vector2(sin(p.global_rotation.y), cos(p.global_rotation.y))
			print("match_shots: f%04d state %s scale %.0f play_t %.2f hand %s side %.2f yaw %.0f" % [_lefty_frames / 3, DuelScene.State.keys()[_scene.state], p.scale.x, _scene._play_time, _scene._throwing_hand, Vector2(hand.x, hand.y).cross(facing), rad_to_deg(p.global_rotation.y)])
		_lefty_frames += 1
		return _lefty_frames >= LEFTY_FRAMES and _due.is_empty()
	if _broadcast:
		return _broadcast_shots()
	if _menus:
		return _menu_shots()
	if _catches:
		# (Pitched for by the fielding shots: the catcher is only on the screen when the player
		# pitches.)
		_catcher_close()
		_fielding_shots()
		return _pitch_seen >= CATCH_SHOTS and _due.is_empty()
	# --marker: the pitch's crossing marker (투구 도착 지점) photographed halfway to the plate.
	if _args_marker and _scene.state == DuelScene.State.LIVE and _scene.duel.phase == PitchDuel.Phase.FLIGHT and _scene.duel.ball.pos.y < 9.0 and not _taken.has("marker"):
		_shoot("marker")
	if _args_marker and not _fielding and not _manual:
		return _taken.has("marker") and _due.is_empty()
	if _fielding:
		return _fielding_shots()
	if _manual:
		return _manual_shots()
	if _bullpen:
		return _bullpen_shots()
	if _highlight:
		return _highlight_shots()
	if _manager:
		return _manager_shots()
	if _hud_compare:
		return _hud_shots()
	if _to_end:
		if _scene.game.over and not _taken.has("postgame"):
			if _scene.profile_lines.is_empty():
				_scene.profile_lines = PackedStringArray(["승리 +195P  (올스타 ×1.3)", "목표 달성: 안타 3개 +40P", "업적: 첫 홈런 +100P", "레벨 업! Lv.4  +120P"])
			_shoot("postgame")
		return _taken.has("postgame") and _due.is_empty()
	if _scene.state == DuelScene.State.LIVE and _scene.duel.phase == PitchDuel.Phase.FLIGHT and not _taken.has("pitch"):
		_shoot("pitch")
	# The Tab detail cards, once, a moment before the second pitch.
	if _taken.has("pitch") and _scene.state == DuelScene.State.PRE_PITCH and _scene.state_time > 0.5 and not _taken.has("detail"):
		_scene.bottom_bar.detail = true
		_shoot("detail")
	elif _taken.has("detail") and _due.is_empty():
		_scene.bottom_bar.detail = false
	# A left-handed batter (mirrored model) and a left-handed pitcher, once each.
	if _scene.state == DuelScene.State.WINDUP and _scene.settings.bats_left and not _taken.has("lefty_batter"):
		_shoot("lefty_batter")
	if _scene.state == DuelScene.State.WINDUP and _scene.settings.throws_left and not _taken.has("lefty_pitcher"):
		_shoot("lefty_pitcher")
	if _frames % 600 == 0:
		print("match_shots: fps %.0f" % Engine.get_frames_per_second())
	var playing := _scene._play_time >= 0.0 and _scene._play != null and not _scene._play.foul
	if _running_only:
		playing = playing and _scene._running
		Engine.time_scale = 1.0 if playing else 8.0
	if _close_play or _throw_down:
		_scene.resolver.always_steal = true
	if _pickoffs:
		_scene.resolver.always_pickoff = true
	if _close_play:
		var h := _scene.highlight()
		if h != null and h.kind == PlayHighlight.Kind.CLOSE_PLAY and _frames % 3 == 0:
			_shoot("%d_close_%02d" % [_seen, _close_frames])
			_close_frames += 1
	elif _moves:
		_close_up(playing)
	elif playing:
		for at: float in [0.5, 1.5, 3.0, 5.0]:
			var tag := "%d_play_%.1f" % [_seen, at]
			if _scene._play_time >= at and not _taken.has(tag) and _scene._play_time < _scene._play.timeline.duration + 0.5:
				_shoot(tag)
	if _was_playing and not playing:
		_seen += 1
		_shoot("%d_after" % (_seen - 1))
	_was_playing = playing
	return _seen >= _plays and _due.is_empty()


## The pitch clock running, then the pause menu, then the manager's menu.
func _menu_shots() -> bool:
	if _scene.pitch_clock >= 0.0 and _scene.pitch_clock < 12.0 and not _taken.has("clock"):
		_shoot("clock")
	elif _taken.has("clock") and not _taken.has("pause") and _due.is_empty():
		_scene._menu_key(KEY_ESCAPE)
		_shoot("pause")
	elif _taken.has("pause") and not _taken.has("subs") and _due.is_empty():
		_scene.pause_menu.close()
		_scene.toggle_menu()
		_shoot("subs")
	return _taken.has("subs") and _due.is_empty()


## The board between pitches, the orders menu, then a ball in play from the summary.
func _manager_shots() -> bool:
	var m := _scene as ManagerMatch
	if m.board_visible() and m.log.size() >= 4 and not _taken.has("board"):
		_shoot("board")
	elif _taken.has("board") and not _taken.has("orders") and _due.is_empty() and m.state == DuelScene.State.PRE_PITCH and m._play_time < 0.0:
		m.open_orders()
		_shoot("orders")
	elif _taken.has("orders") and _due.is_empty() and m.orders.visible:
		m.orders.close()
	var playing := m._play_time >= 1.5 and m._play != null and not m._play.foul
	if _taken.has("orders") and playing and not _taken.has("play"):
		_shoot("play")
	return _taken.has("play") and _due.is_empty()


## Cuts to a close camera on whoever is catching, throwing or sliding, a moment into it.
func _close_up(playing: bool) -> void:
	if not playing or _scene._moves == null:
		if _close.current:
			_scene.camera.make_current()
		return
	var tl := _scene._play.timeline
	var t := _scene._play_time
	if _pickups:
		_close_up_pickups(t)
		return
	if _calls:
		_close_up_calls(t)
		return
	if _throw_down:
		_close_up_throw_down(t)
		return
	if _tags:
		_close_up_tags(t)
		return
	for key: String in _scene._moves.by_key:
		for m: PlayMoves.Moment in _scene._moves.by_key[key]:
			for step: float in (BURST if _burst else ([0.0] as Array[float])):
				var at := m.time + (0.0 if m.kind == PlayMoves.Kind.CATCH else 0.12) + step
				var tag := "%d_%s_%s%s_%.1f" % [_seen, key.replace(":", ""), PlayMoves.Kind.keys()[m.kind], ("_" + String(m.style)) if m.kind == PlayMoves.Kind.THROW else "", m.time]
				if _burst:
					tag += "_%+.2f" % step
				if m.kind == PlayMoves.Kind.SLIDE:
					at = m.time + 0.25 + step
				if t >= at and t < at + 0.2 and not _shot_moves.has(tag):
					_shot_moves[tag] = true
					var who := tl.position(key, t)
					var spot := Field.to_world(Vector3(who.x, who.y, 0.0))
					var side := Field.to_world(Vector3(who.x, who.y, 0.0) + Vector3(who.y, -who.x, 0.0).normalized() * 4.0)
					_close.look_at_from_position(side + Vector3.UP * 1.4, spot + Vector3.UP * 0.8)
					_close.make_current()
					_shoot(tag)
					return


## Each tag: from TAG_SHOTS before the tag to after it, from beside the tag spot, square to the
## way the ball comes in.
const TAG_SHOTS: Array[float] = [-0.45, -0.3, -0.15, 0.0, 0.15, 0.35]


func _close_up_tags(t: float) -> void:
	for key: String in _scene._moves.by_key:
		for m: PlayMoves.Moment in _scene._moves.by_key[key]:
			if m.kind != PlayMoves.Kind.TAG:
				continue
			for i: int in TAG_SHOTS.size():
				var at: float = m.time + TAG_SHOTS[i]
				var tag := "%d_tag_%s_%.1f_%d" % [_seen, key.replace(":", ""), m.time, i]
				if t < at or t > at + 0.1 or _shot_moves.has(tag):
					continue
				_shot_moves[tag] = true
				var spot := Vector2(m.at.x, m.at.y)
				var from := spot.normalized() if spot.length() > 1.0 else Vector2(0.0, 1.0)
				var side := Vector2(-from.y, from.x)
				if side.dot(Vector2(0.0, 20.0) - spot) < 0.0:
					side = -side
				var eye := spot + side * 4.5 - from * 1.5
				_close.look_at_from_position(Field.to_world(Vector3(eye.x, eye.y, 1.3)), Field.to_world(Vector3(spot.x, spot.y, 0.6)))
				_close.make_current()
				_shoot(tag)
				return


## The runner on first through each pitch's secondary lead, until three pitches are taken.
func _lead_shots() -> bool:
	var b := _leads_base
	var g := _scene.game
	if b != 1 and g.runner_on(b) == null and g.runners_on() > 0 and _scene.state == DuelScene.State.PRE_PITCH and _scene.state_time > 0.1:
		var on: BaseRunner = g.bases[0] if g.bases[0] != null else (g.bases[1] if g.bases[1] != null else g.bases[2])
		g.bases = [null, null, null] as Array[BaseRunner]
		g.bases[b - 1] = on
		_scene._place_cast()
	Engine.time_scale = 1.0 if g.runner_on(b) != null else 6.0
	var r: Puppet = _scene.runner_puppets[b - 1]
	if g.runner_on(b) == null or not r.visible or _scene._pitch_clock < 0.0 or _scene._leads.size() < b:
		if _close.current:
			_scene.camera.make_current()
		return _lead_pitch >= 3 and _due.is_empty()
	var release := _scene.release_time()
	var lead: Vector2 = _scene._leads[b - 1]
	var toward := (PlaySim.base_xy(b + 1) - PlaySim.base_xy(b)).normalized()
	var side := Vector2(-toward.y, toward.x)
	if side.dot(-lead) < 0.0:
		side = -side
	var mid := lead + toward * 0.6
	for i: int in 16:
		var at := release - 0.9 + i * 0.1
		var tag := "lead%d_%02d" % [_lead_pitch, i]
		if _scene._pitch_clock < at or _scene._pitch_clock > at + 0.05 or _taken.has(tag):
			continue
		_close.look_at_from_position(Field.to_world(Vector3(mid.x + side.x * 6.5, mid.y + side.y * 6.5, 1.6)), Field.to_world(Vector3(mid.x, mid.y, 0.8)))
		_close.make_current()
		_shoot(tag)
		if i == 15:
			_lead_pitch += 1
		return false
	return false


## The catcher's throw on a steal: from the catch to just after the release, in front of him
## and beside him; and the runner's break off his lead (MatchScene._steal_start), every 0.1 s
## from just before it into his strides, from the infield side of his path.
func _close_up_throw_down(t: float) -> void:
	var tl := _scene._play.timeline
	# --game-cam: every second frame of the play as the game shows it.
	for key: String in tl.tracks:
		if not key.begins_with("R:"):
			continue
		var left := MatchScene._left_at(tl, key)
		if left < 0.0:
			continue
		for i: int in 12:
			var at := left + (i - 1) * 0.05
			var tag := "%d_break_%02d" % [_seen, i]
			if t < at or t > at + 0.04 or _shot_moves.has(tag):
				continue
			_shot_moves[tag] = true
			var start := tl.position(key, left)
			var bag := tl.position(key, tl.duration)
			var along := Vector3(bag.x - start.x, bag.y - start.y, 0.0).normalized()
			var side := Vector3(-along.y, along.x, 0.0)
			if side.dot(Vector3(-start.x, -start.y, 0.0)) < 0.0:
				side = -side
			var mid := start + along * 1.5
			_close.look_at_from_position(Field.to_world(mid + side * 6.0 + Vector3(0.0, 0.0, 3.2)), Field.to_world(mid + Vector3(0.0, 0.0, 0.6)))
			_close.make_current()
			_shoot(tag)
			return
	var fit := _scene._throw_down()
	if fit.is_empty():
		return
	if not _taken.has("throwdown_fit"):
		_taken["throwdown_fit"] = true
		print("match_shots: throw-down caught %.2f release %.2f" % [fit["caught"], (fit["m"] as PlayMoves.Moment).time])
	var caught: float = fit["caught"]
	var release: float = (fit["m"] as PlayMoves.Moment).time
	var times: Array[float] = []
	for i: int in 6:
		times.append(lerpf(caught, release, float(i) / 5.0))
	times.append(release + 0.12)
	times.append(release + 0.3)
	for i: int in times.size():
		for view: int in 2:
			var tag := "%d_throwdown_%d_%s" % [_seen, i, "front" if view == 0 else "side"]
			if t < times[i] or t > times[i] + 0.2 or _shot_moves.has(tag):
				continue
			_shot_moves[tag] = true
			var eye := Vector3(-2.2, 6.0, 1.5) if view == 0 else Vector3(4.6, -1.6, 1.2)
			_close.look_at_from_position(Field.to_world(eye), Field.to_world(Vector3(0.0, -1.0, 0.85)))
			_close.make_current()
			_shoot(tag)
			return


func _close_up_calls(t: float) -> void:
	for i: int in _scene._play.calls.size():
		var c: PlayCall = _scene._play.calls[i]
		for step: float in [0.0, 0.4, 0.8]:
			var at := c.time + 0.05 + step
			var tag := "%d_call%d_%s_%.1f" % [_seen, i, "out" if c.out else "safe", step]
			if t < at or t > at + 0.3 or _shot_moves.has(tag):
				continue
			_shot_moves[tag] = true
			# The official who makes it: the plate umpire at home, else the nearest on the bases.
			var u: Puppet = _scene.umpire
			if c.base != 4:
				var base := PlaySim.base_xy(c.base)
				var best := INF
				for b: Puppet in _scene.base_umpires:
					var f := Field.to_field(b.position)
					var d := Vector2(f.x - base.x, f.y - base.y).length()
					if d < best:
						best = d
						u = b
			var ahead := u.global_basis * Vector3(0.0, 0.0, -1.0)
			_close.look_at_from_position(u.global_position + ahead * 5.0 + Vector3.UP * 1.3, u.global_position + Vector3.UP * 1.0)
			_close.make_current()
			_shoot(tag)
			return


func _catcher_close() -> void:
	if _close == null or not _close.is_inside_tree() or _scene.duel == null or _scene._play_time >= 0.0:
		return
	var flying := _scene.state == DuelScene.State.LIVE and _scene.duel.phase == PitchDuel.Phase.FLIGHT
	# Beside the plate on the first-base side, at the mitt's height.
	_close.look_at_from_position(Field.to_world(Vector3(4.2, -0.8, 1.0)), Field.to_world(Vector3(0.0, -1.0, 0.65)))
	# (Only pitches he takes: one hit is the play's, and he turns to it.)
	if not flying and _was_flying and not _scene._catcher_ball().is_finite():
		_due.erase("catch_%d_a" % _pitch_seen)
		_taken.erase("catch_%d_a" % _pitch_seen)
	if flying and _scene.duel.ball.pos.y < 2.2 and not _taken.has("catch_%d_a" % _pitch_seen):
		_close.make_current()
		_shoot("catch_%d_a" % _pitch_seen)
	elif _was_flying and not flying and _scene.state == DuelScene.State.RESULT and _scene._catcher_ball().is_finite():
		_close.make_current()
		_shoot("catch_%d_b" % _pitch_seen)
		_pitch_seen += 1
	elif not flying and _close.current and _scene.state != DuelScene.State.RESULT:
		_scene.camera.make_current()
	_was_flying = flying


func _close_up_pickups(t: float) -> void:
	for c: Object in _scene._field_throws:
		var fit: Dictionary = _scene._field_throws[c]
		# (Fitted in this play: the scene keeps those of earlier plays.)
		if not _scene._moves.by_key.get(String(fit["key"]), []).has(c):
			continue
		var from: float = fit["catch_time"] - 0.4
		var to: float = fit["release_time"] + 0.4
		if t < from or t > to:
			continue
		var step := int((t - from) / PICKUP_STEP)
		var tag := "%d_%s_pickup_%02d" % [_seen, String(fit["key"]).replace(":", ""), step]
		if _shot_moves.has(tag):
			return
		_shot_moves[tag] = true
		var p: Puppet = _scene.fielders[Position.from_code(String(fit["key"]).substr(2))]
		if not _pickup_eye.has(c):
			# Beside him, square to the line from the ball to the throw.
			var side := Basis(Vector3.UP, float(fit["face"]) + PI * 0.5) * Vector3(0.0, 0.0, -4.5)
			_pickup_eye[c] = p.global_position + side + Vector3.UP * 1.2
		_close.look_at_from_position(_pickup_eye[c], p.global_position + Vector3.UP * 0.8)
		_close.make_current()
		_shoot(tag)
		return
	if _close.current:
		_scene.camera.make_current()


## Pitches for the player; in the first ball in play holds → (first base), photographs the
## gauge, lets go in the green, and photographs the throw.
func _fielding_shots() -> bool:
	if _scene.human_pitches():
		match _scene.state:
			DuelScene.State.PRE_PITCH:
				if _scene.state_time > 0.3:
					_scene.target = _scene.duel.zone.point(_rng.next_range(-0.1, 1.1), _rng.next_range(-0.1, 1.1))
					_scene.press_pitch_button()
			DuelScene.State.CHARGE:
				if _scene.ring >= _scene.sweet - 0.02:
					_scene.release_pitch_button()
	if _scene.choice_open() and _scene._controls_fielding():
		if _scene.charge() < 0.0 and not _taken.has("gauge"):
			_scene.choice_key(KEY_RIGHT, true)
		elif _scene.charge() > 0.55 and not _taken.has("gauge"):
			_shoot("gauge")
		elif _scene.charge() > 0.85 and _taken.has("gauge"):
			_scene.choice_key(KEY_RIGHT, false)
	if _taken.has("gauge") and not _taken.has("throw") and not _scene.choice_open() and _scene._play_time > 0.0:
		for m: PlayMoves.Moment in _scene._moves.by_key.values().reduce(func(acc: Array, a: Array) -> Array: return acc + a, []):
			if m.kind == PlayMoves.Kind.THROW and _scene._play_time > m.time + 0.3:
				_shoot("throw")
				break
	if _taken.has("throw") and _scene._play_time < 0.0 and not _taken.has("after"):
		_shoot("after")
	return _taken.has("after") and _due.is_empty()


## --bullpen: two men warming on each side, photographed from beside each bullpen's mound.
func _bullpen_shots() -> bool:
	var g := _scene.game
	if _frames == 30:
		for t: int in 2:
			var team := g.teams[t]
			g.set_warming(t, PackedStringArray(team.bullpen.slice(0, 2)))
	for side: int in [1, -1]:
		var tag := "bullpen_%s" % ("right" if side == 1 else "left")
		var at := 90 if side == 1 else 150
		if _frames == at - 20:
			for spot: Array in _scene.park.bullpen_spots:
				if float(spot[0]) == float(side) and int(spot[1]) == 0:
					var centre: Vector2 = spot[2]
					var facing: float = spot[3]
					var forward := Vector2(sin(facing), cos(facing))
					var beside := Vector2(forward.y, -forward.x) * 7.0 * side
					var eye := Field.to_world(Vector3(centre.x + beside.x + forward.x * 4.0, centre.y + beside.y + forward.y * 4.0, 2.4))
					_close.look_at_from_position(eye, Field.to_world(Vector3(centre.x + forward.x * 1.5, centre.y + forward.y * 1.5, 1.2)))
					_close.make_current()
		if _frames == at:
			_shoot(tag)
	return _frames > 160 and _due.is_empty()


func _pitch_for_the_player() -> void:
	if not _scene.human_pitches():
		return
	match _scene.state:
		DuelScene.State.PRE_PITCH:
			if _scene.state_time > 0.3:
				_scene.target = _scene.duel.zone.point(_rng.next_range(0.1, 0.9), _rng.next_range(0.1, 0.9))
				_scene.press_pitch_button()
		DuelScene.State.CHARGE:
			if _scene.ring >= _scene.sweet - 0.02:
				_scene.release_pitch_button()


## The player's own fielder run at where the ball is going: photographed on the way, with the
## ball in his glove, and when the throw is on its way.
func _manual_shots() -> bool:
	_pitch_for_the_player()
	var playing := _scene._play_time >= 0.0 and _scene._play != null
	Engine.time_scale = 1.0 if playing else 6.0
	_scene.manual_push = Vector2.ZERO
	var own := _scene.manual_fielder()
	if own != null:
		var t := _scene._play_time
		if _scene.manual_chasing():
			# The catch key when the prompt shows, as a player would.
			if own.catch_soon(t, _scene.duel.path) and not own.glove_up(t):
				if not _taken.has("%d_prompt" % _seen):
					_shoot("%d_prompt" % _seen)
				own.press_catch(t + 0.1)
			var going := _scene.duel.path.position_at(t + 0.35)
			if _scene.landing_known and t < _scene.landing_time:
				going = _scene.landing_point
			var to := Vector2(going.x, going.y) - own.pos
			if to.length() > 0.3:
				_scene.manual_push = to.normalized()
		for at: float in [0.5, 1.2, 2.2]:
			var tag := "%d_chase_%.1f" % [_seen, at]
			if t >= at and not own.got and not _taken.has(tag):
				_shoot(tag)
		if own.got and not _taken.has("%d_got" % _seen):
			_shoot("%d_got" % _seen)
	elif playing and _taken.has("%d_got" % _seen) and not _taken.has("%d_thrown" % _seen):
		for m: PlayMoves.Moment in _scene._moves.by_key.values().reduce(func(acc: Array, a: Array) -> Array: return acc + a, []):
			if m.kind == PlayMoves.Kind.THROW and _scene._play_time > m.time + 0.25:
				_shoot("%d_thrown" % _seen)
				break
	if _was_playing and not playing:
		_seen += 1
	_was_playing = playing
	return _seen >= _plays and _due.is_empty()


## The player at bat: every slow-motion moment photographed as it starts, in its middle and
## as it ends.
func _highlight_shots() -> bool:
	_pitch_for_the_player()
	# The bat aimed where the pitch arrives (the real pointer is wherever the mouse is).
	if _scene.human_bats() and _scene.state == DuelScene.State.LIVE and _scene.duel.pitch != null:
		_scene.pointer_override = _scene.camera.unproject_position(Field.to_world(_scene.duel.pitch.plate_pos))
	if _scene.human_bats() and _scene.state == DuelScene.State.LIVE and _scene.duel.phase == PitchDuel.Phase.FLIGHT and not _swung:
		var at := _scene.duel.pitch.plate_pos
		if _scene.duel.zone.contains(at.x, at.z) and _scene.duel.time >= _scene.duel.ideal_contact_time - SwingModel.swing_time(SwingAttempt.Kind.POWER):
			_scene.swing(SwingAttempt.Kind.POWER)
			_swung = true
	if _scene.state != DuelScene.State.LIVE:
		_swung = false
	var playing := _scene._play_time >= 0.0 and _scene._play != null and not _scene._play.foul
	if playing and _scene._play != _play_seen:
		_play_seen = _scene._play
		if _force and _scene._highlights.is_empty() and _scene._controls_running():
			_force_highlights()
	var h := _scene.highlight()
	# (At its own speed while a pitch is on its way, so that a play is seen from its first
	# tick: the highlights are forced before anything of it is shown.)
	Engine.time_scale = 1.0 if h != null or _scene.state == DuelScene.State.LIVE else 6.0
	if _review:
		if _launch != Vector3.ZERO and _scene.duel != null:
			_scene.duel.probe_launch = _launch
		# (--want dp: a runner put on first before each pitch with fewer than two out.)
		var gs := _scene.game
		if (_review_want == "dp" or _review_want == "dpdive") and _scene.state == DuelScene.State.PRE_PITCH and _scene.state_time < 0.05 and gs.runner_on(1) == null and gs.outs < 2:
			for slot: LineupSlot in gs.batting_team().lineup:
				var id := slot.player_id
				if id != gs.batter_id() and gs.runner_on(2) == null or (gs.runner_on(2) != null and gs.runner_on(2).player_id != id):
					if id != gs.batter_id() and (gs.runner_on(3) == null or gs.runner_on(3).player_id != id):
						gs.bases[0] = BaseRunner.make(id, gs.pitcher_id())
						_scene._place_cast()
						print("match_shots: runner put on first (%d out)" % gs.outs)
						break
		var showing := _scene._play_time >= 0.0 and _scene._play != null
		if showing and not _review_was:
			var pl := _scene._play
			match _review_want:
				"dp":
					_review_match = pl.result == PaResult.Kind.DOUBLE_PLAY
				"error":
					_review_match = pl.errors > 0
				"dive":
					_review_match = not pl.timeline.dive_keys.is_empty()
				"fly":
					_review_match = pl.result == PaResult.Kind.FLY_OUT or pl.result == PaResult.Kind.DOUBLE or pl.result == PaResult.Kind.TRIPLE
				"double":
					# The ball thrown in to second with the batter standing on it (the man taking it
					# had stood in him: play_audit overlap, 2026-12-06).
					_review_match = pl.result == PaResult.Kind.DOUBLE
				"run":
					_review_match = pl.result in [PaResult.Kind.GROUND_OUT, PaResult.Kind.SINGLE, PaResult.Kind.DOUBLE, PaResult.Kind.TRIPLE, PaResult.Kind.FIELDERS_CHOICE, PaResult.Kind.DOUBLE_PLAY]
				"dpdive":
					_review_match = pl.result == PaResult.Kind.DOUBLE_PLAY or not pl.timeline.dive_keys.is_empty()
				"pitcher":
					# A ball the pitcher fields (the user, 2026-12-06: "투수 정면으로 날아오는 공 잡아서
					# 1루 던질때도" the motion was wrong).
					_review_match = pl.timeline.fielded_key == "F:P"
				"tag":
					# A man who takes a throw and tags with it (the ball had jumped out of his glove
					# at the tag: play_audit 2026-12-06).
					_review_match = _takes_and_tags(_scene._moves)
				_:
					_review_match = true
		var watched := _review_match or _review_want == ""
		Engine.time_scale = 1.0 if watched and (playing or _scene.state == DuelScene.State.LIVE or _scene.broadcast.current != null) else 8.0
		# (Every pitch in flight at its own speed: whether its play is one wanted is known only at
		# contact, and the play's first frame ran eight times as long, a third of an ease in it.)
		if _scene.state == DuelScene.State.LIVE:
			Engine.time_scale = 1.0
		if showing and watched and _review_want == "pitcher" and _scene._play_time < 0.6:
			print("match_shots:   pitcher t %.3f doing %s hips %.3f ease_left %s" % [_scene._play_time, _scene._doing.get(_scene.pitcher, &"-"), _scene.pitcher.shown_hips_height(), str(_scene.pitcher.get("_ease_left"))])
		# --chase-cam: from beside the man who will take the ball, 8 m off his path (a fly's
		# chase, as close as a broadcast's cut to him).
		var chase_key := _scene._play.timeline.fielded_key if showing else ""
		# (--runner-cam: beside the batter running.)
		if showing and _runner_cam and _scene._batter_at_start != "" and _scene._play.timeline.tracks.has("R:%s" % _scene._batter_at_start):
			chase_key = "R:%s" % _scene._batter_at_start
		if showing and watched and (_chase_cam or _runner_cam) and chase_key != "":
			var key := chase_key
			var tl := _scene._play.timeline
			var here := tl.position(key, _scene._play_time)
			var ahead := tl.position(key, _scene._play_time + 0.3)
			var way := Vector2(ahead.x - here.x, ahead.y - here.y)
			if way.length() < 0.05:
				way = Vector2(-here.x, -here.y)
			var side := Vector2(-way.y, way.x).normalized() * 8.0
			# The infield side, so a run along the fence isn't shot from behind it.
			if Vector2(here.x + side.x, here.y + side.y).length() > Vector2(here.x - side.x, here.y - side.y).length():
				side = -side
			if _close == null:
				_close = Camera3D.new()
				root.add_child(_close)
			_close.fov = 30.0
			_close.look_at_from_position(Field.to_world(Vector3(here.x + side.x, here.y + side.y, 1.6)), Field.to_world(Vector3(here.x, here.y, 1.0)))
			_close.make_current()
		if showing and watched:
			if not _review_was:
				_review_n = 0
				_review_clock = REVIEW_EVERY
			_review_clock += 1.0 / 60.0
			if _review_clock >= REVIEW_EVERY:
				_review_clock = 0.0
				_shoot("r%02d_%03d" % [_review_play, _review_n])
				var hh := _scene.highlight()
				# The fielder nearest the ball, and what he is doing.
				var ball_now := _scene.shown_ball(_scene._play_time)
				var near_kind := Position.Kind.P
				var near_d := INF
				for fk: Position.Kind in _scene.fielders:
					var fd := Vector2(Field.to_field(_scene.fielders[fk].global_position).x - ball_now.x, Field.to_field(_scene.fielders[fk].global_position).y - ball_now.y).length()
					if fd < near_d:
						near_d = fd
						near_kind = fk
				var fp: Puppet = _scene.fielders[near_kind]
				if _scene._play.timeline.fielded_key != "":
					var fk2 := Position.from_code(_scene._play.timeline.fielded_key.substr(2))
					fp = _scene.fielders[fk2]
					near_kind = fk2
				if _runner_cam:
					fp = _scene.batter
					var bk := "R:%s" % _scene._batter_at_start
					var tl2 := _scene._play.timeline
					if tl2.tracks.has(bk):
						var a := tl2.position(bk, _scene._play_time)
						var b := tl2.position(bk, _scene._play_time + 0.1)
						print("match_shots:   runner speed %.1f m/s" % (Vector2(b.x - a.x, b.y - a.y).length() / 0.1))
				var pb: MotionMatcher.Playback = _scene._playbacks.get(fp)
				if pb != null and MotionMatcher.shared() != null:
					var fkey := "F:%s" % Position.code(near_kind)
					var tl3 := _scene._play.timeline
					var fa := tl3.position(fkey, _scene._play_time) if tl3.tracks.has(fkey) else Vector3.ZERO
					var fb := tl3.position(fkey, _scene._play_time + 0.1) if tl3.tracks.has(fkey) else Vector3.ZERO
					print("match_shots:   clip %s t %.3f rate %.2f blend %.2f speed %.1f m/s" % [MotionMatcher.shared().clips[pb.clip].source, pb.time, pb.rate, pb.blend, Vector2(fb.x - fa.x, fb.y - fa.y).length() / 0.1])
				print("match_shots: r%02d_%03d t %.2f pace %.2f hl %s ball %s | %s %.1f m doing %s" % [_review_play, _review_n, _scene._play_time, _scene._pace, (PlayHighlight.Kind.keys()[hh.kind] if hh != null else "-"), ball_now, Position.code(near_kind), near_d, _scene._doing.get(fp, &"-")])
				_review_n += 1
		elif _review_was and watched:
			print("match_shots: review play %d: %s, %d frames, calls %s" % [_review_play, _scene.last_text, _review_n, str(_scene._play.calls.map(func(c: PlayCall) -> String: return "%.2f@%d %s" % [c.time, c.base, "out" if c.out else "safe"])) if _scene._play != null else ""])
			_review_play += 1
		_review_was = showing
		return _review_play >= _plays and _due.is_empty()
	if h != null:
		var kind: String = PlayHighlight.Kind.keys()[h.kind]
		var t := _scene._play_time
		var marks := {"a": h.from - 0.02, "b": lerpf(h.from, h.until, 0.45), "c": h.until - 0.02, "d": h.until + 0.12}
		if h.kind == PlayHighlight.Kind.CONTACT:
			marks = {"a": 0.0, "b": 0.03, "c": 0.09, "d": h.until}
		for mark: String in marks:
			var tag := "%d_%s_%s" % [_seen, kind, mark]
			if t >= float(marks[mark]) and not _taken.has(tag):
				_shoot(tag)
				print("match_shots: %s at %.2f pace %.2f  eye %s target %s batter %s ball %s" % [tag, t, _scene._pace, Field.to_field(_scene.camera.global_position), _scene._follow_target, Field.to_field(_scene.batter.global_position), _scene.shown_ball(t)])
				break
	if _was_playing and not playing:
		if not _taken.keys().filter(func(k: String) -> bool: return k.begins_with("%d_" % _seen)).is_empty():
			_seen += 1
	_was_playing = playing
	return _seen >= _plays and _due.is_empty()


func _force_highlights() -> void:
	var play := _scene._play
	var found: Array[PlayHighlight] = []
	if _scene.duel.contact != null and _scene.duel.contact.launch_deg() > 15.0:
		var c := PlayHighlight.new()
		c.kind = PlayHighlight.Kind.CONTACT
		c.until = PlayHighlight.CONTACT_SPAN
		c.pace = PlayHighlight.CONTACT_PACE
		c.freeze = PlayHighlight.CONTACT_FREEZE
		found.append(c)
		_scene._freeze = c.freeze
	var kind := _scene.chasing_fielder()
	var key := "F:%s" % Position.code(kind)
	var when := play.hard_time if play.has_hard_chance() else -1.0
	var where := play.hard_at
	if play.has_hard_chance():
		key = "F:%s" % Position.code(play.hard_fielder)
	else:
		for m: PlayMoves.Moment in _scene._moves.by_key.get(key, []):
			if m.kind == PlayMoves.Kind.CATCH and when < 0.0:
				when = m.time
				where = m.at
	if when > 1.0:
		var h := PlayHighlight.new()
		h.kind = PlayHighlight.Kind.CHANCE
		h.from = when - PlayHighlight.CHANCE_BEFORE
		h.until = when + PlayHighlight.CHANCE_AFTER
		h.pace = PlayHighlight.CHANCE_PACE
		h.at = where
		h.key = key
		found.append(h)
	_scene._highlights = found


func _walk_shots() -> bool:
	if _scene.human_pitches():
		match _scene.state:
			DuelScene.State.PRE_PITCH:
				if _scene.state_time > 0.1 and _scene.state_time < 0.2:
					_scene.target = _scene.duel.zone.point(_rng.next_range(-0.9, -0.6), _rng.next_range(0.3, 0.7))
				if _scene.state_time > 0.3:
					_scene.press_pitch_button()
			DuelScene.State.CHARGE:
				if _scene.ring >= _scene.sweet - 0.02:
					_scene.release_pitch_button()
	var pitching := _scene.state == DuelScene.State.WINDUP and _scene.game.balls == 3
	if pitching and not _walk_pitch:
		_walks_seen += 1
	_walk_pitch = pitching
	if _game_frames == 0 and not (pitching and _walks_seen >= _walks):
		Engine.time_scale = 8.0
		return false
	Engine.time_scale = 1.0
	if _game_frames % 3 == 0 and _game_frames < GAME_CAM_FRAMES * 3:
		_shoot("walk_%04d" % (_game_frames / 3))
		print("match_shots: f%04d state %s t %.2f count %d-%d on %s trot %s batter %s" % [_game_frames / 3, DuelScene.State.keys()[_scene.state], _scene.state_time, _scene.game.balls, _scene.game.strikes, [_scene.game.base_empty(1), _scene.game.base_empty(2), _scene.game.base_empty(3)], _scene._trot, Field.to_field(_scene.batter.global_position)])
	_game_frames += 1
	return _game_frames >= GAME_CAM_FRAMES * 3 and _due.is_empty()


func _shoot(tag: String) -> void:
	_taken[tag] = true
	_due.append(tag)
	print("match_shots: %s  %s  %s" % [tag, _scene.banner, _scene.last_text])


## Each kind of broadcast moment once, a moment into it; the game hurried between them.
func _hr_finish_shots() -> bool:
	var g := _scene.game
	if _scene.duel != null and _scene.human_bats():
		_scene.duel.probe_launch = Vector3(47.0, 28.0, -12.0)
	if _hr_play == null:
		# Runners on first and second before the pitch.
		if _scene.human_bats() and _scene.state == DuelScene.State.PRE_PITCH and _scene._play_time < 0.0 and _scene.state_time < 0.1 and (g.runner_on(1) == null or g.runner_on(2) == null):
			var team := g.batting_team()
			for base: int in [1, 2]:
				if g.runner_on(base) == null:
					g.bases[base - 1] = BaseRunner.make(team.batter_at(g.order[g.batting()] + base + 2), g.pitcher_id())
			_scene._place_cast()
		_highlight_shots()
		Engine.time_scale = 4.0 if _scene.state != DuelScene.State.LIVE else 1.0
		if _scene._play_time >= 0.0 and _scene._play != null and _scene._play.result == PaResult.Kind.HOME_RUN and not _scene._running:
			_hr_play = _scene._play
			print("match_shots: home run, runners %s" % str(_scene._runners_at_start))
		return false
	Engine.time_scale = 1.0
	var plan := _scene._finish_plan()
	# (--hr-trot: the whole trot, from its first piece.)
	if _scene._play == _hr_play and not plan.is_empty() and (_scene._play_time >= float(plan["home"]) - 1.0 or (_hr_trot and _scene.hr_trot_on())):
		if _hr_frames % 2 == 0:
			_shoot("hr_%04d" % (_hr_frames / 2))
			var line := "match_shots: hr f%04d t %.2f home %.2f B %s %s" % [_hr_frames / 2, _scene._play_time, float(plan["home"]), Field.to_field(_scene.batter.global_position), String(_scene._doing.get(_scene.batter, &""))]
			for i: int in 3:
				var r := _scene.runner_puppets[i]
				if r.visible:
					line += "  R%d %s %s" % [i + 1, Field.to_field(r.global_position), String(_scene._doing.get(r, &""))]
			line += "  deck %s %s" % [Field.to_field(_scene.on_deck.global_position), String(_scene._doing.get(_scene.on_deck, &""))]
			print(line)
		_hr_frames += 1
	elif _hr_frames > 0 and _scene._play != _hr_play:
		# (And what the broadcast shows after it: the fans, the replay.)
		var b := _scene.broadcast
		if b.current != null:
			if _hr_frames % 3 == 0:
				_shoot("hr_%04d" % (_hr_frames / 2))
				print("match_shots: hr f%04d after: %s t %.2f%s" % [_hr_frames / 2, Broadcast.Kind.keys()[b.current.kind], b.time, _bats_shown()])
			_hr_frames += 1
			return false
		return _due.is_empty() and _scene.state == DuelScene.State.PRE_PITCH
	return false


## The bats in the picture: whose, and where (field m). (A bat hung in the air over the plate
## in the next batter's close-up after a home run, 2026-12-06.)
func _bats_shown() -> String:
	var out := ""
	for m: Node in _scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := m as MeshInstance3D
		if mesh.mesh != _scene._dropped_bat.mesh or not mesh.is_visible_in_tree():
			continue
		var whose := mesh.get_parent()
		while whose != null and not whose is Puppet and whose != _scene:
			whose = whose.get_parent()
		out += "  bat %s %s" % [String(whose.name) if whose != null else "?", Field.to_field(mesh.global_position)]
	return out


func _steal_key_shots() -> bool:
	var g := _scene.game
	if _steal_set_at < 0:
		Engine.time_scale = 6.0
		if not _scene.human_bats() or g.over:
			return false
		# A runner of his own on first, second open.
		if g.runner_on(1) == null and g.base_empty(2) and _scene.state == DuelScene.State.PRE_PITCH and _scene._play_time < 0.0 and _scene.broadcast.current == null:
			g.bases[0] = BaseRunner.make(g.batting_team().batter_at(g.order[g.batting()] + 4), g.pitcher_id())
			_scene._place_cast()
			return false
		if _scene.steal_base() == 1 and _scene.state == DuelScene.State.PRE_PITCH and _scene.state_time > 0.3:
			Engine.time_scale = 1.0
			print("match_shots: steal key: %s, reserved %d, keys \"%s\"" % [_scene.steal_key(true), _scene.steal_reserved(), _scene.help_keys()])
			_steal_set_at = _frames
			_shoot("steal_set")
		return false
	if _steal_frames % 3 == 0:
		_shoot("steal_%04d" % (_steal_frames / 3))
		print("match_shots: steal f%04d state %s clock %.2f jump %s reserved %d running %s play_t %.2f" % [_steal_frames / 3, DuelScene.State.keys()[_scene.state], _scene._pitch_clock, _scene.steal_jump(), _scene.steal_reserved(), _scene._running, _scene._play_time])
	_steal_frames += 1
	return _steal_frames > 600 and _due.is_empty()


func _change_shots() -> bool:
	var b := _scene.broadcast
	if b.current != null and b.current.kind in [Broadcast.Kind.PREGAME, Broadcast.Kind.HALF, Broadcast.Kind.BATTER] and not _change_done:
		b.skip()
		return false
	var g := _scene.game
	if not _change_done:
		Engine.time_scale = 4.0
		if _change_later:
			# Chosen after a pitch to this batter: made, with its scene, before the next.
			if not _change_reserved and _scene.pa_under_way() and _scene.state == DuelScene.State.PRE_PITCH and _scene._play_time < 0.0:
				_change_reserved = true
				var f := g.fielding()
				print("match_shots: reserved: %s (batter %s, count %d-%d)" % [_scene.substitute(SubstitutionOptions.pitcher_change(g, f, SubstitutionOptions.relievers(g.teams[f])[0])), g.batter_id(), g.balls, g.strikes])
			if b.showing(Broadcast.Kind.PITCHER_CHANGE):
				print("match_shots: made for batter %s, count %d-%d" % [g.batter_id(), g.balls, g.strikes])
				_change_done = true
				Engine.time_scale = 1.0
			return false
		if _scene.state == DuelScene.State.PRE_PITCH and _scene.state_time > 0.5 and _scene._play_time < 0.0 and g.inning == 1 and not _scene.pa_under_way():
			_change_done = true
			var f := g.fielding()
			_scene.substitute(SubstitutionOptions.pitcher_change(g, f, SubstitutionOptions.relievers(g.teams[f])[0]))
			Engine.time_scale = 1.0
		return false
	var showing := b.showing(Broadcast.Kind.PITCHER_CHANGE)
	if not showing and _change_frames > 0:
		_change_after += 1
	if _change_frames % 4 == 0 and (showing or _change_after > 0):
		_shoot("change_%04d" % (_change_frames / 4))
		var line := "match_shots: change f%04d t %.2f kind %s" % [_change_frames / 4, b.time if showing else -1.0, String(_scene.field_scenes.kind) if _scene.field_scenes != null else "-"]
		for i: int in mini(_scene._rush.size(), 4):
			var fig := _scene._rush[i]
			var at := Field.to_field(fig.global_position)
			line += "  [%d %s (%.1f,%.1f) %s]" % [i, "on" if fig.visible else "off", at.x, at.y, str(_scene._playbacks[fig].clip) if _scene._playbacks.has(fig) else ""]
		print(line)
	_change_frames += 1
	return _change_after > 120 and _due.is_empty()


func _broadcast_shots() -> bool:
	var b := _scene.broadcast
	var c := b.current
	if c != null:
		Engine.time_scale = 1.0
		var names := {Broadcast.Kind.PREGAME: "pregame", Broadcast.Kind.HALF: "half", Broadcast.Kind.BATTER: "batter", Broadcast.Kind.PITCHER_CHANGE: "pitcher", Broadcast.Kind.REPLAY: "replay", Broadcast.Kind.GAME_END: "end"}
		var name: String = names.get(c.kind, String(Broadcast.Kind.keys()[c.kind]).to_lower())
		if c.kind == Broadcast.Kind.PREGAME:
			# The match-up, the starter, each club's line-up building on the field (and done).
			for at: float in [2.5, 6.2, 9.4, 13.8, 19.5]:
				var tag := "pregame_%.0f" % at
				if b.time >= at and not _taken.has(tag):
					_shoot(tag)
		elif c.kind == Broadcast.Kind.REPLAY:
			var tag := "replay_%s" % str(c.data.get("kind", "home_run"))
			if b.time >= 1.6 and not _taken.has(tag):
				_shoot(tag)
		elif b.time >= minf(1.2, c.duration * 0.5) and not _taken.has(name):
			_shoot(name)
	else:
		Engine.time_scale = 6.0
	var done := 0
	for n: String in ["pregame_9", "half", "batter", "replay_home_run", "end"]:
		if _taken.has(n):
			done += 1
	if _scene.game.over and _scene.broadcast.current == null and _taken.has("end"):
		if not _taken.has("postgame"):
			# (A tool's game pays nothing: sample lines, to see the earnings laid out.)
			if _scene.profile_lines.is_empty():
				_scene.profile_lines = PackedStringArray(["승리 +195P  (올스타 ×1.3)", "목표 달성: 안타 3개 +40P", "업적: 첫 홈런 +100P", "레벨 업! Lv.4  +120P"])
			_shoot("postgame")
		return _due.is_empty()
	return false


func _hud_shots() -> bool:
	var hud := _scene.broadcast_hud
	var live := _scene.state != DuelScene.State.RESULT and not _scene.pregame_showing()
	if not _taken.has("start") and live and _scene.state == DuelScene.State.WINDUP:
		_shoot("start")
	# (The same moments in every look: from a second after the controls have gone.)
	if _live_at < 0.0 and live:
		_live_at = _scene.hud_clock
	var clear := _live_at >= 0.0 and _scene.hud_clock - _live_at > BroadcastHud.HINTS_FIRST + 1.0
	if clear:
		var intro := hud.batter_intro() if hud != null else 0.0
		if not _taken.has("intro") and (intro >= 0.99 if hud != null else (_scene.state == DuelScene.State.PRE_PITCH and _scene.state_time > 0.6 and _scene.pa_pitches.is_empty())):
			_shoot("intro")
		var call := str(_scene.last_pitch.get("call", ""))
		var after := _scene.hud_clock - float(_scene.last_pitch.get("at", -100.0))
		if _taken.has("intro") and not _taken.has("pitch") and call != "" and _scene.pa_pitches.size() >= 3 and after > 0.5 and after < 0.9 and _scene._play_time < 0.0:
			_shoot("pitch")
		if _scene._play_time >= 1.6 and _scene._play != null and not _scene._play.foul and not _taken.has("play"):
			_shoot("play")
		var res := _scene.last_result
		if not res.is_empty() and _scene.hud_clock - float(res.get("at", -100.0)) > 0.6 and _scene.hud_clock - float(res.get("at", -100.0)) < 1.4:
			var hit := PaResult.is_hit(int(res.get("kind", -1)) as PaResult.Kind) if int(res.get("kind", -1)) >= 0 else false
			if not _taken.has("result") and not hit:
				_shoot("result")
			elif hit and not _taken.has("hit"):
				_shoot("hit")
	if _taken.has("result") and _taken.has("hit") and _taken.has("pitch") and not _taken.has("tab") and _scene.state == DuelScene.State.PRE_PITCH and _scene.state_time > 0.4:
		_scene.bottom_bar.detail = true
		_shoot("tab")
	elif _taken.has("tab") and _due.is_empty():
		_scene.bottom_bar.detail = false
	return _taken.has("tab") and _due.is_empty()


## The player's pickoff throws (--pickoff-key): pitched for until a runner is on, then thrown
## over with the key; each throw from its first frame to after it, as the game shows it.
func _pickoff_key_shots() -> bool:
	var g := _scene.game
	var playing := _scene._running and _scene._play_time >= 0.0
	if playing or (_pickoff_was and _pickoff_frames < 150):
		Engine.time_scale = 1.0
		if _pitcher_close:
			# (With --pitcher-close: the pitcher from in front of him on the first-base side, as
			# in --lefty-after, to see which hand he throws with through the pickoff and after.)
			var at := Field.to_field(_scene.pitcher.global_position)
			_close.fov = 30.0
			_close.look_at_from_position(Field.to_world(at + Vector3(2.2, -4.5, 1.5)), Field.to_world(at + Vector3(0.0, 0.0, 1.2)))
			_close.make_current()
		if _pickoff_frames % 3 == 0:
			_shoot("%d_pk_%03d" % [_pickoff_shots, _pickoff_frames / 3])
			var pp := _scene.pitcher
			var hand := Field.to_field(pp.global_transform * pp.ball_spot(_scene._throwing_hand)) - Field.to_field(pp.global_position)
			var facing := Vector2(sin(pp.global_rotation.y), cos(pp.global_rotation.y))
			print("match_shots: pitcher f%03d scale %.0f det %.0f hand %s side %.2f yaw %.0f doing %s" % [_pickoff_frames / 3, pp.scale.x, pp.global_transform.basis.determinant(), _scene._throwing_hand, Vector2(hand.x, hand.y).cross(facing), rad_to_deg(pp.global_rotation.y), str(_scene._doing.get(pp, ""))])
			var tl := _scene._play.timeline if _scene._play != null else null
			var runner := ""
			var cover := ""
			if tl != null:
				for k: String in tl.tracks:
					if k.begins_with("R:"):
						runner = str(Field.to_field(_scene.runner_puppets[_pickoff_base - 1].global_position))
					elif k.begins_with("F:") and k != "F:P":
						cover = "%s %s" % [k, str(tl.position(k, _scene._play_time))]
			print("match_shots: f%03d state %s play_t %.2f ball %s runner %s cover %s" % [_pickoff_frames / 3, DuelScene.State.keys()[_scene.state], _scene._play_time, str(_scene.shown_ball(_scene._play_time)), runner, cover])
		_pickoff_frames += 1
		_pickoff_was = true
		return false
	if _pickoff_was:
		_pickoff_was = false
		_pickoff_frames = 0
		_pickoff_shots += 1
	if _pickoff_shots >= PICKOFF_SHOTS:
		return _due.is_empty()
	Engine.time_scale = 8.0
	if not _scene.human_pitches():
		return false
	match _scene.state:
		DuelScene.State.PRE_PITCH:
			if _scene.state_time > 0.3 and g.runners_on() > 0 and _scene.pickoffs_left() > 0:
				if g.runner_on(_pickoff_base) == null:
					var on: BaseRunner = g.bases[0] if g.bases[0] != null else (g.bases[1] if g.bases[1] != null else g.bases[2])
					g.bases = [null, null, null] as Array[BaseRunner]
					g.bases[_pickoff_base - 1] = on
					_scene._place_cast()
				Engine.time_scale = 1.0
				if _scene.pickoff_key([0, KEY_D, KEY_W, KEY_A][_pickoff_base]):
					print("match_shots: pickoff %d to %d (left %d)" % [_pickoff_shots, _pickoff_base, _scene.pickoffs_left()])
			elif _scene.state_time > 0.3:
				_scene.target = _scene.duel.zone.point(_rng.next_range(-0.1, 1.1), _rng.next_range(-0.1, 1.1))
				_scene.press_pitch_button()
		DuelScene.State.CHARGE:
			if _scene.ring >= _scene.sweet - 0.02:
				_scene.release_pitch_button()
	return false


## Whether a fielder in the play takes the ball and then tags with it, nobody else having it
## between (--want tag).
static func _takes_and_tags(moves: PlayMoves) -> bool:
	if moves == null:
		return false
	for key: String in moves.by_key:
		var caught := false
		for m: PlayMoves.Moment in moves.by_key[key]:
			if m.kind == PlayMoves.Kind.CATCH:
				caught = true
			elif m.kind == PlayMoves.Kind.TAG and caught:
				return true
	return false
