extends SceneTree
## Looks for faults in how balls in play are shown: plays the match scene frame
## by frame, as it is drawn, and counts the things that should never be seen. Each is listed
## with how often it happened and a few of the places (play number, who, when), so it can be
## found again with the same seed.
##
##   godot --headless --path game --script res://tools/play_audit.gd -- --plays 150
##
## Options: --plays <n, default 120>  --seed <n>
##          --bat: the player at bat (swings scripted), the slow-motion moments as they come;
##                 with --force every fly and every first catch is made one
##          --field: the player in the field with his own fielder run at the ball
##
## What is counted (a frame is a sixtieth of a second of the play):
##   jump       someone moved faster than anyone runs (more than JUMP_SPEED m/s)
##   on the spot  someone's legs ran (a running pose) while he stayed where he was, for more
##              than SPOT_TIME s (the user, 2026-11-23: "walking on the spot in the field")
##   glide      someone moved at more than GLIDE_SPEED m/s while shown standing, for more than
##              GLIDE_TIME s
##   spin       someone turned more than SPIN_DEG degrees in one frame
##   lurch      someone's hips rose or fell more than LURCH m in one frame
##   ball jump  the ball moved further in a frame than a ball can
##   catch gap  at a catch the ball in flight was more than CATCH_GAP m from the glove
##   throw gap  at a throw's release the ball was more than THROW_GAP m from the hand
##   (the ball shown is in the glove from a catch and in the hand from a throw's start: a jump
##   between the two shows up as a ball jump)
##   overlap    two people stood inside each other for more than OVERLAP_TIME s
##   lost ball  the ball was off the screen for more than LOST_TIME s of a play
##   camera     the camera moved more than CAMERA_JUMP m in a frame without a cut being due
##   close-up   in a slow-motion moment its subject was not on the screen

const DT := 1.0 / 60.0
const JUMP_SPEED := 12.5
const SPIN_DEG := 50.0
const LURCH := 0.3
const BALL_SPEED := 75.0
const CATCH_GAP := 0.45
const THROW_GAP := 0.8
const OVERLAP := 0.3
const OVERLAP_TIME := 0.3
const LOST_TIME := 0.6
const CAMERA_JUMP := 4.0
const SPOT_SPEED := 0.35
const SPOT_TIME := 0.3
const GLIDE_SPEED := 1.6
const GLIDE_TIME := 0.3

var _scene: MatchScene
var _want := 120
var _bat := false
var _field := false
var _force := false
var _plays := 0
var _frames := 0
var _rng := Rng.new(5)
var _swung := false
var _counts := {}
var _examples := {}
## Per puppet: where it was, which way it faced and how high its hips were, last frame.
var _last := {}
var _ball_last := Vector3.INF
var _camera_last := Vector3.INF
var _time_last := -1.0
var _overlaps := {}
var _lost := 0.0
var _lost_noted := false
var _was_close := false
var _was_trot := false
var _play_seen: PlayResult
var _still := 0
var _done_moments := {}
## How long each has run on the spot, or glided, without a break (seconds; -1 once noted).
var _spot := {}
var _glide := {}


## --steals: every runner who can steals, and the running plays are looked at too.
var _steals := false
var _trot_cuts_seen := 0


func _initialize() -> void:
	var args := CmdArgs.parse(OS.get_cmdline_user_args())
	_want = int(str(args.get("plays", "120")))
	_bat = args.has("bat")
	_field = args.has("field")
	_force = args.has("force")
	_steals = args.has("steals")
	# --throwovers: a throw-over before every pitch it may come before (looked at with --steals).
	if args.has("throwovers"):
		MatchScene.throw_over_always = true
		_steals = true
	# --pickoff-keys (with --field): the player pitching throws over with the pickoff key before
	# each pitch with a runner on, as often as it lets him (MatchScene.pickoff_key): checks the
	# limit a batter, that a throw changes nothing in the count, and the plays' motion.
	# --errors k: every kind of error k times as likely (PlaySim.errors_scale).
	if args.has("errors"):
		PlaySim.errors_scale = float(str(args["errors"]))
	_pickoff_keys = args.has("pickoff-keys")
	if _pickoff_keys:
		_steals = true
	Settings.manual_fielding = _field
	Settings.highlights = true
	_scene = (load("res://match/match.tscn") as PackedScene).instantiate() as MatchScene
	_scene.human_team = 0 if _bat else (1 if _field else -1)
	_scene.innings = 9
	# The recorded deliveries and swings as the game plays them (they were left out here, and so
	# none of what the user saw of the pitcher's and the batter's motion was ever checked);
	# --no-motion for the key poses only.
	_no_motion = args.has("no-motion")
	_scene.use_motion = not _no_motion
	_scene.seed_value = int(str(args.get("seed", "31")))
	root.add_child(_scene)
	_drive_alone(_scene)


## Only this tool moves the scene on, a sixtieth of a second at a time, as the game's own
## frames would. (Left to itself the scene also stepped and redrew once per engine frame,
## with the real time since the last one: a third of a second, which finished every pose
## easing at once and showed as jumps that the game does not have.)
func _drive_alone(scene: Node) -> void:
	scene.set_process(false)
	scene.set_physics_process(false)


func _process(_delta: float) -> bool:
	for i: int in 30:
		_tick()
		if _plays >= _want:
			_report()
			return true
		if _scene.game.over:
			# Another game, on from where the seed left off.
			var seed_value := _scene.seed_value + 1
			var team := _scene.human_team
			_scene.queue_free()
			_scene = (load("res://match/match.tscn") as PackedScene).instantiate() as MatchScene
			_scene.human_team = team
			_scene.innings = 9
			_scene.use_motion = not _no_motion
			_scene.seed_value = seed_value
			root.add_child(_scene)
			_drive_alone(_scene)
			_last.clear()
			return false
	_frames += 1
	if _frames > 400000:
		_report()
		return true
	return false


func _tick() -> void:
	if _steals and _scene.resolver != null:
		_scene.resolver.always_steal = true
	_play_for_the_player()
	var was := _scene._play_time
	_scene.step(DT)
	var playing := _scene._play_time >= 0.0 and _scene._play != null
	if playing and _scene._play != _play_seen and not _scene._play.foul:
		# How often a fielder lays out, and how often an error is made (both should be rare).
		if not _scene._play.timeline.dive_keys.is_empty():
			_counts["dives"] = int(_counts.get("dives", 0)) + 1
		if _scene._play.errors > 0:
			_counts["errors"] = int(_counts.get("errors", 0)) + 1
		_foul_look()
		# Underhand tosses (the recorded throw_toss), to know they were seen at all.
		if _scene._moves != null:
			for key: String in _scene._moves.by_key:
				for m: PlayMoves.Moment in _scene._moves.by_key[key]:
					if m.kind == PlayMoves.Kind.THROW and m.style == &"toss":
						_counts["tosses"] = int(_counts.get("tosses", 0)) + 1
		# Outfield balls, and how many had another outfielder go after it too (PlaySim._back_up).
		var tl := _scene._play.timeline
		if tl.fielded_key in ["F:LF", "F:CF", "F:RF"]:
			_counts["outfield balls"] = int(_counts.get("outfield balls", 0)) + 1
			for other: String in ["F:LF", "F:CF", "F:RF"]:
				if other != tl.fielded_key and tl.tracks.has(other) and (tl.tracks[other] as PackedVector4Array).size() > 1:
					_counts["backed up"] = int(_counts.get("backed up", 0)) + 1
					break
	if playing and _scene._play != _play_seen and _scene._play_time < 0.1:
		if _force and _scene._highlights.is_empty() and _scene._controls_running() and not _scene._play.foul:
			_force_highlights()
	if playing:
		_play_seen = _scene._play
	_scene.refresh(DT)
	_rules()
	# (Steals and pickoffs too, with --steals every runner who can goes.)
	if playing and not _scene._play.foul and (not _scene._running or _steals):
		_look()
	else:
		_forget()
	if was >= 0.0 and _scene._play_time < 0.0:
		_plays += 1
		_forget()
		_done_moments.clear()


## A ball called fair that was seen in foul ground before the call (the user, 2026-12-04:
## "파울볼 같은데 내야타·땅볼이 되는 게 있다"): one that came down short of first or third base,
## went more than FOUL_LOOK m outside the line, and was still called fair where it was fielded
## or passed the bag.
const FOUL_LOOK := 0.3


func _foul_look() -> void:
	var ctx: PlayContext = _scene.resolver.last_context if _scene.resolver != null else null
	if ctx == null or ctx.path == null or _scene._running:
		return
	var path := ctx.path
	var first := Umpire.first_touch(path)
	if first == null or Umpire.past_the_bases(first.pos):
		return
	var tl := _scene._play.timeline
	var until := tl.fielded_time if tl.fielded_key != "" else INF
	var worst := 0.0
	var worst_at := Vector3.ZERO
	for i: int in path.times.size():
		var t := path.times[i]
		if t < first.time:
			continue
		if t > until:
			break
		var q := path.points[i]
		if Umpire.past_the_bases(q):
			break
		var out := (absf(q.x) - q.y) / sqrt(2.0)
		if out > worst:
			worst = out
			worst_at = q
	if worst > FOUL_LOOK:
		var landed := first.pos
		_note("foul look", "play %d %s: down at (%.1f, %.1f), %.1f m into foul ground at (%.1f, %.1f), fielded by %s at %.2f s (%s)" % [
			_plays, PaResult.Kind.keys()[_scene._play.result], landed.x, landed.y, worst, worst_at.x, worst_at.y, tl.fielded_key, until, str(path.position_at(until)) if until < INF else "-"])


## The game's own rules, every frame (the user, 2026-12-03, found these by playing):
##   short walk   a walk (not an intentional one) after fewer than four pitches to the batter
##   hand flip    the pitcher (or the batter) shown left-handed and right-handed by turns with
##                the same man there
##   pitcher away the pitcher not facing the plate while he waits for or makes a pitch, or
##                turned more than PITCHER_SNAP in a frame outside a play (the user, 2026-12-04:
##                after a steal a left-hander stood with his back to the plate, a right-hander's
##                picture, then faced it in a frame for the next pitch)
var _pa_key := ""
var _pitcher_yaw := NAN
var _cam_last := Transform3D()
var _was_eyes := false
const PITCHER_FACING := deg_to_rad(35.0)
const PITCHER_SNAP := deg_to_rad(45.0)
var _slides := {}
const SLIDE_LOOK := 0.3
const SLIDE_STALL := 0.6
var _pa_batter := ""
var _pickoff_keys := false
var _pickoffs_taken := {}
var _pickoff_before := ""
var _pickoff_outs := 0
var _pa_pitches_from := 0
## How many results the man up had when he came up: a plate appearance cut off by the third
## out on the bases has none of its own, and his walk the time before was counted against
## this one's pitches (play_audit --steals, 2026-12-08).
var _pa_results_from := 0
var _flip_pitcher := ""
var _flip_showing := ""
var _flip_pitcher_sign := 0.0
var _flip_batter := ""
var _flip_batter_sign := 0.0


## The play-by-play lines worked out ahead (MatchScene.forecast_lines), and how many of the
## lines then written were among them.
var _foreseen := {}
var _log_seen := 0
var _lines_said := 0
var _lines_ready := 0


func _lines() -> void:
	for line: String in _scene.prefetch:
		_foreseen[line] = true
	_scene.prefetch.clear()
	while _log_seen < _scene.log.size():
		var line := _scene.log[_log_seen]
		_log_seen += 1
		# (Only a play's line: inning cards and changes are not foreseen.)
		if _scene.last_outcome == null:
			continue
		_lines_said += 1
		if _foreseen.has(line):
			_lines_ready += 1
		elif _lines_said > 1:
			_note("line late", "play %d not made ready: %s" % [_plays, line])


## The bat through the batter's own body (the user, 2026-12-03: "방망이가 몸을 관통해"): the
## part past his hands this far (m) inside the line of his spine and head.
const BAT_THROUGH := 0.06
var _bat_noted := ""


func _bat_check() -> void:
	var b := _scene.batter as SkinnedPuppet
	if b == null or not b.visible or not b.show_bat or b.bat_dir.length() < 0.1 or not b.joints.has(&"Hips"):
		return
	var dir := b.bat_dir.normalized()
	var a := b.bat_grip + dir * 0.15
	var tip := b.bat_grip + dir * (PuppetClips.BAT_LENGTH - Puppet.BAT_GRIP_FROM_KNOB)
	var hips: Vector3 = b.joints[&"Hips"]
	var shoulders: Vector3 = (b.joints[&"LeftUpperArm"] as Vector3).lerp(b.joints[&"RightUpperArm"], 0.5)
	var up := (shoulders - hips).normalized()
	var near := Geometry3D.get_closest_points_between_segments(a, tip, hips + up * 0.05, shoulders + up * 0.25)
	var into := 0.14 - near[0].distance_to(near[1])
	# (And the shoulders with the top of the back: a bat rested on the shoulder went through it.)
	var l: Vector3 = b.joints[&"LeftUpperArm"]
	var r: Vector3 = b.joints[&"RightUpperArm"]
	var across := (r - l).normalized()
	var by := Geometry3D.get_closest_points_between_segments(a, tip, l - across * 0.04, r + across * 0.04)
	into = maxf(into, 0.08 - by[0].distance_to(by[1]))
	var key := "%d %s" % [_plays, _scene.game.batter_id() if _scene.game != null else ""]
	if into > BAT_THROUGH and key != _bat_noted:
		_bat_noted = key
		_note("bat through", "play %d %.0f cm, state %s t %.2f" % [_plays, into * 100.0, DuelScene.State.keys()[_scene.state], _scene.state_time])


## What the user found by playing on 2026-12-04, checked every frame ("고쳤다 하고 안 고쳐진 게
##한두 개가 아니야, 게임을 돌리면서 이상한 걸 꼼꼼하게 찾아봐"):
##   ball pops       the ball drawn again after not being drawn, in a delivery or a play (it
##                   appeared from nowhere)
##   ball off glove  the pitcher's ball more than BALL_OFF_GLOVE m off his glove's pocket while
##                   his hands are together (in the set and the leg lift)
##   umpire turned   the plate umpire's shoulders more than UMPIRE_TURN degrees off square to
##                   the pitcher
##   mitt drift      the catcher's mitt moving more than MITT_DRIFT m in a pitch's flight before
##                   its last MITT_LATE s
##   mitt waiting    the catcher's mitt already within MITT_WAITING m of where the pitch arrives
##                   as it leaves the pitcher's hand (the user, 2026-12-05: "투수가 던질 때 이미
##                   그 위치에 손이 가 있다")
##   stride hitch    a running man's recording jumping to another moment twice within 0.5 s
##   bat left        a dropped bat lying by the plate as a pitch starts
##   bat gone        the batter in the box without his bat, from his set through the pitch
const BALL_OFF_GLOVE := 0.06
const UMPIRE_TURN := 15.0
const MITT_DRIFT := 0.12
const MITT_LATE := 0.3
const MITT_WAITING := 0.15
var _mitt_release := Vector3.INF
var _ball_shown := false
var _no_motion := false
var _pitch_key := ""
var _noted_this := {}
var _mitt_from := Vector3.INF
var _stride := {}


func _once(what: String, where: String) -> void:
	var key := what + "|" + _pitch_key
	if _noted_this.has(key):
		return
	_noted_this[key] = true
	_note(what, where)


func _scene_checks() -> void:
	var g := _scene.game
	if g == null or g.over:
		return
	var key := "%d%s%s-%d" % [g.inning, g.top, g.batter_id(), _scene._pitch_count]
	if key != _pitch_key:
		_pitch_key = key
		_mitt_from = Vector3.INF
		_mitt_release = Vector3.INF
	var state := _scene.state
	var where := "play %d %s t %.2f" % [_plays, DuelScene.State.keys()[state], _scene.state_time]
	# The ball popping into sight.
	var shown := _scene.ball_actor.visible
	var playing := _scene._play_time > 0.1 and _scene._play != null
	if shown and not _ball_shown and (state == DuelScene.State.WINDUP or (state == DuelScene.State.LIVE and _scene._play_time < 0.0) or playing):
		_once("ball pops", where + (" play_t %.2f" % _scene._play_time))
	_ball_shown = shown
	# The batter in the box without his bat (the user, 2026-12-06: "갑자기 타격하는데 방망이가
	# 실종됐어"): from his set through the pitch's flight, with no broadcast moment on.
	var b := _scene.batter
	var in_box := state == DuelScene.State.WINDUP or (state == DuelScene.State.PRE_PITCH and _scene.state_time > 0.3) \
		or (state == DuelScene.State.LIVE and _scene.duel.phase == PitchDuel.Phase.FLIGHT)
	if in_box and _scene._play_time < 0.0 and b != null and b.visible and _scene.broadcast.current == null:
		var bat: Node3D = b._parts.get(&"Bat")
		if not b.show_bat or bat == null or not bat.visible:
			_once("bat gone", "%s show_bat %s bat_dir %.2f trot '%s'" % [where, b.show_bat, b.bat_dir.length(), _scene._trot])
	# The ball in the pitcher's glove in his set.
	var pm := _scene.pitch_motion
	var pitcher := _scene.pitcher as SkinnedPuppet
	# (Not while he is still on his way back from the last pitch, nor in the quarter second his
	# hands take to meet as he comes set from it (DuelScene._pose_players): the recorded recovery
	# ends with them apart, and every pitch after a quick result was counted there. The same with
	# the button pressed at once, in that quarter second.)
	var coming_back: bool = _scene._pitch_clock < 0.0 and (state == DuelScene.State.PRE_PITCH or state == DuelScene.State.CHARGE) and pm != null and pitcher != null \
		and ((_scene._after_at >= 0.0 and _scene._after_at < pm.done_at()) or float(pitcher.get("_ease_left")) > 0.0)
	if pm != null and pitcher != null and _scene._play_time < 0.0 and not coming_back and (state == DuelScene.State.PRE_PITCH or state == DuelScene.State.CHARGE or state == DuelScene.State.WINDUP):
		var clock := _scene._pitch_clock if state == DuelScene.State.WINDUP else 0.0
		if pm.hands_together(clock) >= 0.95:
			var ball: Vector3 = pitcher.global_transform * pitcher.ball_spot(_scene._throwing_hand)
			var pocket: Vector3 = pitcher.global_transform * pitcher.glove_pocket()
			if ball.distance_to(pocket) > BALL_OFF_GLOVE:
				_once("ball off glove", where + " %.0f cm (ease_left %.2f)" % [ball.distance_to(pocket) * 100.0, float(pitcher.get("_ease_left"))])
	# The plate umpire square to the pitcher.
	var u := _scene.umpire
	if u.joints.has(&"LeftUpperArm") and (state == DuelScene.State.PRE_PITCH or state == DuelScene.State.WINDUP) and _scene._play_time < 0.0:
		var across: Vector3 = u.global_transform.basis * ((u.joints[&"RightUpperArm"] as Vector3) - (u.joints[&"LeftUpperArm"] as Vector3))
		across.y = 0.0
		var to_pitcher := _scene.pitcher.global_position - u.global_position
		to_pitcher.y = 0.0
		if across.length() > 0.01 and to_pitcher.length() > 0.01:
			var off := rad_to_deg(asin(clampf(absf(across.normalized().dot(to_pitcher.normalized())), 0.0, 1.0)))
			if off > UMPIRE_TURN:
				_once("umpire turned", where + " %.0f deg" % off)
	# The catcher's mitt still through the flight until the end.
	var duel := _scene.duel
	if state == DuelScene.State.LIVE and duel != null and duel.phase == PitchDuel.Phase.FLIGHT and duel.ball.vel.y < -1.0:
		var coming := (duel.ball.pos.y - PitchDuel.CATCH_Y) / -duel.ball.vel.y
		var mitt: Vector3 = _scene.catcher.global_transform * _scene.catcher.glove_pocket()
		if not _mitt_release.is_finite():
			_mitt_release = mitt
		elif coming < 0.03 and _mitt_release.y < 100.0:
			var arrives: Vector3 = Field.to_world(duel.catch_point())
			if _mitt_release.distance_to(arrives) < MITT_WAITING:
				_once("mitt waiting", where + " %.0f cm from where it arrives" % (_mitt_release.distance_to(arrives) * 100.0))
			_mitt_release.y = 1000.0
		if coming > MITT_LATE:
			if not _mitt_from.is_finite():
				_mitt_from = mitt
			elif mitt.distance_to(_mitt_from) > MITT_DRIFT:
				_once("mitt drift", where + " %.0f cm with %.2f s to come" % [mitt.distance_to(_mitt_from) * 100.0, coming])
	# A dropped bat by the plate as the next pitch starts.
	if state == DuelScene.State.PRE_PITCH and _scene.state_time > 0.1 and _scene._dropped_bat.visible:
		_once("bat left", where)
	# Runs that hitch: the recording jumping to another moment while he runs straight on.
	for p: Puppet in _scene._playbacks:
		var pb: MotionMatcher.Playback = _scene._playbacks[p]
		var last: Array = _stride.get(p, [])
		# (A new playback for him is a fresh start after another action, eased as any change of
		# what he does: not a jump within his stride.)
		if not last.is_empty() and last.size() > 3 and last[3] != pb:
			last = []
		if not last.is_empty() and last[0] == pb.clip:
			var expected: float = last[1] + DT * pb.rate
			# (A jump that lands on the same pose, a recording looped by a whole stride, is
			# seamless: only one that puts the feet somewhere else counts.)
			var rec: JointClip = MotionMatcher.shared().clips[pb.clip]
			var was_f := rec.sample(minf(expected, rec.duration))
			var now_f := rec.sample(pb.time)
			var feet_moved := (was_f[&"LeftFoot"] - now_f[&"LeftFoot"]).length() + (was_f[&"RightFoot"] - now_f[&"RightFoot"]).length()
			if absf(pb.time - expected) > 0.05 and feet_moved > 0.2 and p.visible and _scene._play_time > 0.3:
				var jumps: Array = last[2]
				jumps.append(_scene._play_time)
				while not jumps.is_empty() and _scene._play_time - float(jumps[0]) > 0.5:
					jumps.pop_front()
				if jumps.size() >= 2:
					_once("stride hitch", where + " play_t %.2f %s in %s: %.3f -> %.3f (expected %.3f) feet %.2f, rate %.2f, blend %.2f" % [_scene._play_time, p.name, rec.source, float(last[1]), pb.time, expected, feet_moved, pb.rate, pb.blend])
				_stride[p] = [pb.clip, pb.time, jumps, pb]
				continue
		_stride[p] = [pb.clip, pb.time, last[2] if not last.is_empty() and last[0] == pb.clip else [], pb]


## The recordings the fielders run with (MotionMatcher), counted by frames.
var _run_clips := {}


func _runs() -> void:
	if MotionMatcher.shared() == null or not _scene._running and _scene._play == null:
		return
	for kind: Position.Kind in _scene.fielders:
		var f: Puppet = _scene.fielders[kind]
		if _scene._doing.get(f, &"") != &"matched":
			continue
		var pb: MotionMatcher.Playback = _scene._playbacks.get(f)
		if pb != null and pb.clip >= 0:
			var name := MotionMatcher.shared().clips[pb.clip].source
			_run_clips[name] = int(_run_clips.get(name, 0)) + 1


func _rules() -> void:
	_lines()
	_runs()
	_bat_check()
	_scene_checks()
	var g := _scene.game
	if g == null or g.over:
		return
	var pitched := 0
	for id: String in g.pitch_counts:
		pitched += int(g.pitch_counts[id])
	var key := "%d%s%s" % [g.inning, g.top, g.batter_id()]
	if key != _pa_key:
		if _pa_key != "" and _scene.pa_results.has(_pa_batter):
			var results: PackedStringArray = _scene.pa_results[_pa_batter]
			var pitches := pitched - _pa_pitches_from
			if results.size() > _pa_results_from and results[-1] == "볼넷" and pitches < 4:
				_note("short walk", "play %d %s walked after %d pitches" % [_plays, _pa_batter, pitches])
		_pa_key = key
		_pa_batter = g.batter_id()
		_pa_pitches_from = pitched
		_pa_results_from = (_scene.pa_results[_pa_batter] as PackedStringArray).size() if _scene.pa_results.has(_pa_batter) else 0
	# (Over a replay or another broadcast moment the figures may be the last play's: what they
	# show then is checked against the man up after it.)
	var showing := "%s %s" % [DuelScene.State.keys()[_scene.state], (Broadcast.Kind.keys()[_scene.broadcast.current.kind] if _scene.broadcast.current != null else "-")]
	if _scene._replay_play != null:
		showing += " replay"
	# (Who is drawn, not who is up: at the end of a play the next batter, or the next half's
	# pitcher, is up before he is put on the field, and the change of man is not a flip.)
	var drawn := _scene._people_key.split("/")
	if drawn.size() < 2:
		return
	var pitcher := drawn[0]
	var sign := signf(_scene.pitcher.scale.x)
	if pitcher == _flip_pitcher and sign != _flip_pitcher_sign and _scene._play_time < 0.0:
		_note("hand flip", "play %d pitcher %s %s -> %s (%s, was %s) t %.1f" % [_plays, pitcher, _flip_pitcher_sign, sign, showing, _flip_showing, _scene.state_time])
	var yaw := _scene.pitcher.rotation.y
	var waiting := _scene.state in [DuelScene.State.PRE_PITCH, DuelScene.State.WINDUP, DuelScene.State.CHARGE, DuelScene.State.ACCURACY]
	# (A turn made as the picture cuts to another camera is not seen as one.)
	var cam := _scene.get_viewport().get_camera_3d()
	var cut := false
	var cam_cut := false
	if cam != null:
		var ct := cam.global_transform
		cam_cut = _cam_last.origin.distance_to(ct.origin) > 1.5 or rad_to_deg((_cam_last.basis.z).angle_to(ct.basis.z)) > 15.0
		cut = cam_cut or not _scene.pitcher.visible
		_cam_last = ct
	if waiting and _scene._play_time < 0.0 and _scene.pitcher.visible and absf(wrapf(yaw - PI, -PI, PI)) > PITCHER_FACING:
		_note("pitcher away", "pitcher %s yaw %.0f (%s) t %.1f" % [pitcher, rad_to_deg(yaw), showing, _scene.state_time])
	elif pitcher == _flip_pitcher and not is_nan(_pitcher_yaw) and not cut and _scene._play_time < 0.0 and absf(wrapf(yaw - _pitcher_yaw, -PI, PI)) > PITCHER_SNAP:
		_note("pitcher away", "pitcher %s turned %.0f -> %.0f in a frame (%s, was %s) t %.1f" % [pitcher, rad_to_deg(_pitcher_yaw), rad_to_deg(yaw), showing, _flip_showing, _scene.state_time])
	_pitcher_yaw = yaw if pitcher == _flip_pitcher or _flip_pitcher == "" else NAN
	_flip_pitcher = pitcher
	_flip_pitcher_sign = sign
	var batter := drawn[1]
	var bsign := signf(_scene.batter.scale.x)
	# (Also as he runs; not into a home run's finish, which comes after a cut, nor as the picture
	# cuts to another camera: a left-hander back in the box for his home run's replay, after the
	# cheering stands.)
	if batter == _flip_batter and bsign != _flip_batter_sign and not _scene.hr_trot_on() and _scene.batter.visible and not cam_cut:
		_note("hand flip", "play %d batter %s %s -> %s (%s, was %s) t %.1f" % [_plays, batter, _flip_batter_sign, bsign, showing, _flip_showing, _scene.state_time])
	_flip_batter = batter
	_flip_batter_sign = bsign
	_flip_showing = showing


func _forget() -> void:
	_last.clear()
	_slides.clear()
	_spot.clear()
	_glide.clear()
	_overlaps.clear()
	_ball_last = Vector3.INF
	_camera_last = Vector3.INF
	_time_last = -1.0
	_lost = 0.0
	_lost_noted = false
	_was_close = false
	_was_trot = false


func _note(what: String, where: String) -> void:
	_counts[what] = int(_counts.get(what, 0)) + 1
	var list: Array = _examples.get(what, [])
	if list.size() < 8:
		list.append("play %d %s" % [_plays, where])
	_examples[what] = list


func _people() -> Dictionary[String, Puppet]:
	var all: Dictionary[String, Puppet] = {}
	for kind: Position.Kind in _scene.fielders:
		all["F:%s" % Position.code(kind)] = _scene.fielders[kind]
	for i: int in _scene.runner_puppets.size():
		if _scene.runner_puppets[i].visible and _scene._runners_at_start[i] != "":
			all["R%d" % (i + 1)] = _scene.runner_puppets[i]
	if _scene.batter.visible:
		all["B"] = _scene.batter
	return all


func _look() -> void:
	var t := _scene._play_time
	var step := t - _time_last if _time_last >= 0.0 else 0.0
	var h := _scene.highlight()
	var close := h != null
	# The home run trot is cut to, beside the runner, with the ball gone: not a camera jump.
	var trot := _scene.hr_trot_on()
	# What moved, and how.
	var people := _people()
	if step > 1e-5:
		for key: String in people:
			var p := people[key]
			var at := Field.to_field(p.global_position)
			var now := [at, p.rotation.y, p.shown_hips_height(), str(_scene._doing.get(p, &""))]
			if _last.has(key):
				var before: Array = _last[key]
				var moved := Vector2(at.x - before[0].x, at.y - before[0].y).length()
				if moved / step > JUMP_SPEED and moved > 0.35:
					var track: Variant = _scene._play.timeline.tracks.get(key, PackedVector4Array())
					_note("jump", "%s t=%.2f moved %.1f m (doing %s after %s, result %s by %s, fielded %s at %.2f, hard %s at %.2f, track %s)" % [key, t, moved, str(_scene._doing.get(p, &"")), str(before[3]), PaResult.Kind.keys()[_scene._play.result], _scene._play.fielders, _scene._play.timeline.fielded_key, _scene._play.timeline.fielded_time, Position.code(_scene._play.hard_fielder), _scene._play.hard_time, str(track).substr(0, 160)])
				# A slide begun where he stands (the user, 2026-12-03: "running in, then he slides on
				# the spot"): under SLIDE_STALL m covered in the first SLIDE_LOOK s of it.
				if str(now[3]) == "slide" and str(before[3]) != "slide":
					_slides[key] = [t, at]
				if _slides.has(key) and t - float(_slides[key][0]) >= SLIDE_LOOK:
					var from: Vector3 = _slides[key][1]
					var went := Vector2(at.x - from.x, at.y - from.y).length()
					if str(now[3]) == "slide" and went < SLIDE_STALL:
						_note("slide stall", "%s t=%.2f went %.2f m in the first %.1f s of the slide (result %s by %s)" % [key, t, went, SLIDE_LOOK, PaResult.Kind.keys()[_scene._play.result], _scene._play.fielders])
					_slides.erase(key)
				# Legs running under a man who stays put; a man carried along while he stands.
				var doing := str(now[3])
				var running := doing == "run" or doing == "backpedal" or doing == "matched" or doing.ends_with("_on_the_run")
				for check: Array in [[_spot, running and moved / step < SPOT_SPEED, SPOT_TIME, "on the spot"], [_glide, doing == "ready" and moved / step > GLIDE_SPEED, GLIDE_TIME, "glide"]]:
					var held: Dictionary = check[0]
					if not bool(check[1]):
						held[key] = 0.0
					elif float(held.get(key, 0.0)) >= 0.0:
						held[key] = float(held.get(key, 0.0)) + step
						if float(held[key]) > float(check[2]):
							held[key] = -1.0
							_note(str(check[3]), "%s t=%.2f doing %s at %.2f m/s (result %s by %s)" % [key, t, doing, moved / step, PaResult.Kind.keys()[_scene._play.result], _scene._play.fielders])
				var turned := absf(rad_to_deg(wrapf(p.rotation.y - float(before[1]), -PI, PI))) * (DT / step)
				if turned > SPIN_DEG and step > DT * 0.5:
					_note("spin", "%s t=%.2f turned %.0f deg" % [key, t, turned])
				var hips := float(now[2])
				if absf(hips - float(before[2])) > LURCH and step > DT * 0.5:
					_note("lurch", "%s t=%.2f hips %.2f to %.2f (%s -> %s)" % [key, t, float(before[2]), hips, before[3], now[3]])
			_last[key] = now
	# The ball.
	var ball := _scene.shown_ball(t)
	if _ball_last.is_finite() and step > 1e-5:
		var went := ball.distance_to(_ball_last)
		if went > maxf(BALL_SPEED * step, 1.2):
			# (And the fielders' takes and tags round it: who the ball was going to.)
			var near: Array[String] = []
			for key: String in _scene._moves.by_key:
				for m: PlayMoves.Moment in _scene._moves.by_key[key]:
					if absf(m.time - t) < 1.0 and m.kind in [PlayMoves.Kind.CATCH, PlayMoves.Kind.TAG, PlayMoves.Kind.DROP, PlayMoves.Kind.THROW]:
						near.append("%s %s %.2f" % [key, PlayMoves.Kind.keys()[m.kind], m.time])
			_note("ball jump", "t=%.2f moved %.1f m from %s to %s (throws %s; moments %s)" % [t, went, _ball_last, ball, _scene._play.timeline.throws, near])
	_ball_last = ball
	# Catches and throws as they happen.
	if _scene._moves != null and _time_last >= 0.0:
		for key: String in _scene._moves.by_key:
			if not people.has(key):
				continue
			for m: PlayMoves.Moment in _scene._moves.by_key[key]:
				var tag := "%d|%s|%d|%.2f" % [_plays, key, m.kind, m.time]
				if _done_moments.has(tag) or not (_time_last < m.time and t >= m.time):
					continue
				_done_moments[tag] = true
				var p := people[key]
				if m.kind == PlayMoves.Kind.CATCH:
					# The glove against the ball in flight (the ball shown is in the glove from
					# the catch on).
					var glove := Field.to_field(p.global_transform * p.glove_pocket())
					var gap := glove.distance_to(_scene._ball_at(_scene._play.timeline, t))
					if gap > CATCH_GAP:
						var tl := _scene._play.timeline
						var him := Field.to_field(p.global_position)
						_note("catch gap", "%s t=%.2f (last %.3f) (moment %.2f) ball %.2f m from the glove, doing %s; catch at %s, he at %s, glove at %s, ball now %s, throws %s" % [key, t, _time_last, m.time, gap, str(_scene._doing.get(p, &"")), m.at, him, glove, _scene._ball_at(tl, t), tl.throws])
				elif m.kind == PlayMoves.Kind.THROW:
					var hand := Field.to_field(p.global_transform * p.ball_spot(&"RightHand"))
					# (Where it left from: the ball shown less the way the throw has gone since its
					# release, a frame or two back; the ball flies from the hand at the throw's
					# speed, a metre in a thirtieth of a second.)
					var tl := _scene._play.timeline
					var left_from := ball - (_scene._ball_at(tl, t) - _scene._ball_at(tl, m.time))
					var gap := hand.distance_to(left_from)
					if gap > THROW_GAP:
						_note("throw gap", "%s t=%.2f (moment %.2f) ball %.2f m from the hand, doing %s: he is at %s, the ball at %s, track %s" % [key, t, m.time, gap, str(_scene._doing.get(p, &"")), Field.to_field(p.global_position), ball, _scene._play.timeline.tracks[key]])
	# People inside each other.
	var keys := people.keys()
	for i: int in keys.size():
		for j: int in range(i + 1, keys.size()):
			var a := Field.to_field(people[keys[i]].global_position)
			var b := Field.to_field(people[keys[j]].global_position)
			var pair := "%s+%s" % [keys[i], keys[j]]
			if Vector2(a.x - b.x, a.y - b.y).length() < OVERLAP:
				_overlaps[pair] = float(_overlaps.get(pair, 0.0)) + step
				if float(_overlaps[pair]) > OVERLAP_TIME and float(_overlaps[pair]) - step <= OVERLAP_TIME:
					_note("overlap", "%s t=%.2f" % [pair, t])
			else:
				_overlaps.erase(pair)
	# The camera.
	var cam := _scene.camera
	# (A steal cuts once, from behind the pitcher to behind the plate, as the catcher takes the
	# pitch.)
	var shot := _scene._running_bag_shot()
	var steal_cut := not shot.is_empty() and t >= float(shot["caught"]) and t - step < float(shot["caught"]) + 0.02
	# (A home run's trot cuts between its pieces, and into its finish.)
	var plan := _scene._finish_plan()
	var finish_cut := not plan.is_empty() and t >= float(plan["home"]) - MatchScene.FINISH_SHOWN_BEFORE and t - step < float(plan["home"]) - MatchScene.FINISH_SHOWN_BEFORE + 0.02
	var trot_cut := _scene.trot_cuts != _trot_cuts_seen
	_trot_cuts_seen = _scene.trot_cuts
	# (Into and out of the player's own fielder's eyes, Settings.fielding_view "eyes": a cut.)
	var eyes := _scene.fielder_view_on()
	var eyes_cut := eyes != _was_eyes
	_was_eyes = eyes
	if _camera_last.is_finite() and close == _was_close and trot == _was_trot and not steal_cut and not trot_cut and not finish_cut and not eyes_cut:
		var swung := cam.global_position.distance_to(_camera_last)
		if swung > CAMERA_JUMP:
			_note("camera", "t=%.2f moved %.1f m" % [t, swung])
	_camera_last = cam.global_position
	# (A close-up is on the fielder: the ball may go by out of it.)
	# (A ball high in the air may go out of the top of the picture: the camera keeps where it
	# comes down and the man going for it, and the ball is marked at the edge.)
	var above := ball.z > MatchScene.FLY_LOOK_UP and cam.unproject_position(Field.to_world(ball)).y < 0.0
	# (A pickoff is seen from beside its bag: the ball comes into the picture on its way there.)
	var coming := _scene.pickoff_on() and not shot.is_empty() and t < float(shot["arrive"]) - 0.25
	if not close and not trot and not above and not coming and not cam.is_position_in_frustum(Field.to_world(ball)) and t < _scene._play.timeline.duration:
		_lost += step
		if _lost > LOST_TIME and not _lost_noted:
			_lost_noted = true
			_note("lost ball", "t=%.2f ball at %s" % [t, ball])
	else:
		_lost = 0.0
	# (A steal's slow tag is in the steal's own picture, from behind the plate.)
	if close and not _scene._running:
		var subject := Field.to_world(Vector3(0.0, 0.3, 1.0))
		var who := "the batter"
		if h.kind == PlayHighlight.Kind.CONTACT:
			subject = _scene.batter.global_position + Vector3.UP * 1.2
		else:
			var man := _scene._play.timeline.position(h.key, t)
			subject = Field.to_world(Vector3(man.x, man.y, 1.0))
			who = h.key
		_counts["close-up frames"] = int(_counts.get("close-up frames", 0)) + 1
		if not cam.is_position_in_frustum(subject):
			_note("close-up", "t=%.2f %s is off the screen (%s) eye %s look %s him %s spot %s from %.2f until %.2f" % [t, who, PlayHighlight.Kind.keys()[h.kind], Field.to_field(cam.global_position), _scene._follow_target, Field.to_field(subject), h.at, h.from, h.until])
		elif cam.global_position.distance_to(subject) > 16.0:
			_note("close-up", "t=%.2f %s is %.0f m away" % [t, who, cam.global_position.distance_to(subject)])
	_was_close = close
	_was_trot = trot
	_time_last = t


func _play_for_the_player() -> void:
	var duel := _scene.duel
	if _scene.human_pitches():
		match _scene.state:
			DuelScene.State.PRE_PITCH:
				var g := _scene.game
				var pa := "%d%s%s" % [g.inning, g.top, g.batter_id()]
				if _pickoff_before != "" and _scene.state_time > 0.1:
					var now := "%d-%d %s" % [g.balls, g.strikes, pa]
					var picked := g.outs != _pickoff_outs or not now.ends_with(_pickoff_before.substr(_pickoff_before.find(" ", 5) + 1))
					if picked:
						_counts["picked off"] = int(_counts.get("picked off", 0)) + 1
					elif _pickoff_before.substr(5) != now:
						_note("pickoff", "play %d the count moved on a throw-over: %s -> %s" % [_plays, _pickoff_before.substr(5), now])
					_pickoff_before = ""
				if _pickoff_keys and _scene.state_time > 0.15 and _scene.state_time < 0.3 and g.runners_on() > 0:
					var lead := 3 if g.runner_on(3) != null else (2 if g.runner_on(2) != null else 1)
					var left := _scene.pickoffs_left()
					var before := "%d-%d %s" % [g.balls, g.strikes, pa]
					var outs := g.outs
					if _scene.pickoff_key([0, KEY_D, KEY_W, KEY_A][lead]):
						_pickoffs_taken[pa] = int(_pickoffs_taken.get(pa, 0)) + 1
						_counts["pickoff throws"] = int(_counts.get("pickoff throws", 0)) + 1
						if left <= 0 or int(_pickoffs_taken[pa]) > MatchScene.PICKOFFS_A_BATTER:
							_note("pickoff", "play %d throw %d to the same batter" % [_plays, _pickoffs_taken[pa]])
						_pickoff_before = "safe " + before
						_pickoff_outs = outs
						return
				if _scene.state_time > 0.3:
					_scene.target = duel.zone.point(_rng.next_range(0.1, 0.9), _rng.next_range(0.1, 0.9))
					_scene.press_pitch_button()
			DuelScene.State.CHARGE:
				if _scene.ring >= _scene.sweet - 0.02:
					_scene.release_pitch_button()
	if _scene.human_bats() and _scene.state == DuelScene.State.LIVE and duel.phase == PitchDuel.Phase.FLIGHT and not _swung:
		var at := duel.pitch.plate_pos
		if duel.zone.contains(at.x, at.z) and duel.time >= duel.ideal_contact_time - SwingModel.swing_time(SwingAttempt.Kind.POWER):
			_scene.swing(SwingAttempt.Kind.POWER)
			_swung = true
	if _scene.state != DuelScene.State.LIVE:
		_swung = false
	# The catch key when the prompt shows, as a player would.
	var own_fielder := _scene.manual_fielder()
	if own_fielder != null and _scene.manual_chasing() and own_fielder.catch_soon(_scene._play_time, duel.path) and not own_fielder.glove_up(_scene._play_time):
		own_fielder.press_catch(_scene._play_time)
	_scene.manual_push = Vector2.ZERO
	if _scene.manual_chasing():
		var own := _scene.manual_fielder()
		var t := _scene._play_time
		var going := duel.path.position_at(t + 0.35)
		if _scene.landing_known and t < _scene.landing_time:
			going = _scene.landing_point
		var to := Vector2(going.x, going.y) - own.pos
		if to.length() > 0.3:
			_scene.manual_push = to.normalized()


func _force_highlights() -> void:
	var play := _scene._play
	var found: Array[PlayHighlight] = []
	if duel_launch() > 15.0:
		var c := PlayHighlight.new()
		c.kind = PlayHighlight.Kind.CONTACT
		c.until = PlayHighlight.CONTACT_SPAN
		c.pace = PlayHighlight.CONTACT_PACE
		c.freeze = PlayHighlight.CONTACT_FREEZE
		found.append(c)
		_scene._freeze = c.freeze
	var key := "F:%s" % Position.code(_scene.chasing_fielder())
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


func duel_launch() -> float:
	return _scene.duel.contact.launch_deg() if _scene.duel.contact != null else 0.0


func _report() -> void:
	var mode := "the player at bat" if _bat else ("the player in the field" if _field else "computer against computer")
	print("audit: %d plays, %s" % [_plays, mode])
	var order := ["jump", "on the spot", "glide", "spin", "lurch", "ball jump", "catch gap", "throw gap", "overlap", "lost ball", "camera", "close-up", "short walk", "hand flip", "pitcher away", "slide stall", "pickoff", "line late", "bat through", "foul look", "ball pops", "ball off glove", "umpire turned", "mitt drift", "mitt waiting", "stride hitch", "bat left", "bat gone"]
	for what: String in order:
		var n := int(_counts.get(what, 0))
		print("audit: %-10s %5d  (%.2f a play)" % [what, n, float(n) / maxi(_plays, 1)])
		for where: String in _examples.get(what, []):
			print("audit:      %s" % where)
	print("audit: plays with a dive: %d, with an error: %d" % [int(_counts.get("dives", 0)), int(_counts.get("errors", 0))])
	print("audit: outfield balls: %d, another outfielder backing up: %d" % [int(_counts.get("outfield balls", 0)), int(_counts.get("backed up", 0))])
	print("audit: underhand tosses: %d" % int(_counts.get("tosses", 0)))
	if not _run_clips.is_empty():
		var names := _run_clips.keys()
		names.sort_custom(func(a: String, b: String) -> bool: return int(_run_clips[a]) > int(_run_clips[b]))
		print("audit: fielders' running recordings (frames): %s" % ", ".join(names.slice(0, 12).map(func(n: String) -> String: return "%s %d" % [n, _run_clips[n]])))
	if _lines_said > 0:
		print("audit: lines made ready ahead: %d of %d" % [_lines_ready, _lines_said])
	print("audit: computer's throw-overs to first: %d before %d pitches with a runner alone on first (%.3f a pitch, %.3f expected), in %d plays" % [_scene.throw_over_count, _scene.throw_over_chances, float(_scene.throw_over_count) / maxf(_scene.throw_over_chances, 1.0), _scene.throw_over_expected / maxf(_scene.throw_over_chances, 1.0), _plays])
	if _counts.has("pickoff throws"):
		print("audit: pickoff throws: %d, runners picked off: %d" % [int(_counts["pickoff throws"]), int(_counts.get("picked off", 0))])
	if _counts.has("close-up frames"):
		print("audit: close-up frames looked at: %d" % int(_counts["close-up frames"]))
	quit(0)
