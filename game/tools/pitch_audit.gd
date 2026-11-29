extends SceneTree
## The player on the mound, checked (the user, 2026-11-24/29: "the game froze while I was pitching;
## the batters only foul off; there are many problems in the game — check it yourself"). Plays the
## match scene with the player pitching every pitch — the pitch and the spot chosen in turn, the
## accuracy ring let go near its best — and both the scene's step and its drawing each frame, as
## the game runs. Reports what should never happen:
##   stuck     the scene left in one state (not waiting on the player) for STUCK_S of game time
##   slow      a frame of the scene's own work taking more than SLOW_MS of real time
##   long PA   a plate appearance of more than LONG_PA pitches, or FOUL_RUN fouls in a row
## and the plate appearances' ends, pitch by pitch, beside the league's.
##
##   godot --headless --path game --script res://tools/pitch_audit.gd -- [--pitches 300] [--seed 7]

const STUCK_S := 25.0
const SLOW_MS := 120.0
const LONG_PA := 13
const FOUL_RUN := 6
const DT := 1.0 / 60.0

var _scene: MatchScene
var _want := 300
var _pitches := 0
var _spots: Array[Vector2] = [Vector2(0.2, 0.2), Vector2(0.8, 0.8), Vector2(0.5, 0.45), Vector2(0.15, 0.85), Vector2(0.85, 0.15), Vector2(0.5, -0.15), Vector2(1.15, 0.5)]
var _state := -1
var _state_since := 0.0
var _clock := 0.0
var _was_live := false
var _fouls_in_row := 0
var _pa_pitches := 0
var _pa_key := ""
var _counts: Dictionary = {}
var _problems: Array[String] = []
var _slowest: Array = []
var _swings: Dictionary = {}
var _orders: Dictionary = {}
var _mine := false


func _initialize() -> void:
	var args := CmdArgs.parse(OS.get_cmdline_user_args())
	_want = int(str(args.get("pitches", "300")))
	_scene = (load("res://match/match.tscn") as PackedScene).instantiate() as MatchScene
	_scene.human_team = 0
	_scene.innings = 9
	_scene.seed_value = int(str(args.get("seed", "7")))
	root.add_child(_scene)


func _process(_delta: float) -> bool:
	for i: int in 30:
		if _tick():
			_report()
			var clear := OS.get_cmdline_user_args()
			if clear.has("--clear-lines"):
				HudCanvas._lines.clear()
			if clear.has("--clear-puppet"):
				SkinnedPuppet._scenes.clear()
				SkinnedPuppet._mirror_keep.clear()
			return true
	return false


func _tick() -> bool:
	if _scene.game == null:
		return false
	if _scene.game.over:
		return true
	if _scene.broadcast.current != null and _scene.broadcast.holding():
		_scene.broadcast.skip()
	_drive()
	var t0 := Time.get_ticks_usec()
	_scene.step(DT)
	var t1 := Time.get_ticks_usec()
	_scene.refresh(DT)
	var t2 := Time.get_ticks_usec()
	_clock += DT
	var ms := (t2 - t0) / 1000.0
	if ms > SLOW_MS:
		_slowest.append([ms, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, _where()])
	# Stuck: the same state for long, when it is not the player's move.
	if int(_scene.state) != _state:
		_state = int(_scene.state)
		_state_since = _clock
	elif _clock - _state_since > STUCK_S and not (_scene.human_pitches() and _scene.state in [DuelScene.State.PRE_PITCH, DuelScene.State.CHARGE]):
		_problems.append("stuck %.0f s in %s · %s" % [_clock - _state_since, DuelScene.State.keys()[_scene.state], _where()])
		_state_since = _clock
	if _scene.state == DuelScene.State.LIVE and not _was_live:
		var o := _scene.resolver.tactics[_scene.game.batting()].order
		_orders[Tactics.Order.keys()[o]] = int(_orders.get(Tactics.Order.keys()[o], 0)) + 1
	_note_pitch()
	return _pitches >= _want


## The player's moves: a pitch and a spot in turn, the ring let go near its best.
func _drive() -> void:
	if _scene.human_pitches():
		match _scene.state:
			DuelScene.State.PRE_PITCH:
				if _scene.state_time > 0.4:
					var spot := _spots[_pitches % _spots.size()]
					_scene.selected_pitch = _pitches % maxi(_scene.pitch_ids.size(), 1)
					_scene.target = _scene.duel.zone.point(spot.x, spot.y)
					_scene.press_pitch_button()
			DuelScene.State.CHARGE:
				if _scene.ring >= _scene.sweet:
					_scene.release_pitch_button()


func _note_pitch() -> void:
	var live := _scene.state == DuelScene.State.LIVE
	if live and not _was_live:
		_mine = _scene.human_pitches()
	# (Only the player's own pitches: in the other halves he is at bat himself, and takes.)
	if _was_live and not live and _mine and _scene.duel != null and _scene.duel.result != PitchDuel.Result.NONE:
		_pitches += 1
		var r := _scene.duel.result
		var name: String = PitchDuel.Result.keys()[r]
		_counts[name] = int(_counts.get(name, 0)) + 1
		var p := _scene.duel.pitch.plate_pos
		var where := "zone" if _scene.duel.zone.contains(p.x, p.z, 0.0) else "out"
		var swung := _scene.duel.swing != null
		var row: Dictionary = _swings.get(where, {})
		row["n"] = int(row.get("n", 0)) + 1
		row["swing"] = int(row.get("swing", 0)) + (1 if swung else 0)
		row["contact"] = int(row.get("contact", 0)) + (1 if swung and _scene.duel.swing.made_contact else 0)
		_swings[where] = row
		var key := "%d%s%d" % [_scene.game.inning, _scene.game.top, _scene.game.batter_id().hash()]
		if key != _pa_key:
			_pa_key = key
			_pa_pitches = 0
			_fouls_in_row = 0
		_pa_pitches += 1
		if r == PitchDuel.Result.FOUL or r == PitchDuel.Result.FOUL_TIP:
			_fouls_in_row += 1
			if _fouls_in_row == FOUL_RUN:
				_problems.append("%d fouls in a row · %s" % [FOUL_RUN, _where()])
		else:
			_fouls_in_row = 0
		if _pa_pitches == LONG_PA:
			_problems.append("a plate appearance of %d pitches · %s" % [LONG_PA, _where()])
	_was_live = live


func _where() -> String:
	var g := _scene.game
	return "%d회%s %d아웃 %d-%d 투구 %d (%.0f s)" % [g.inning, "초" if g.top else "말", g.outs, g.balls, g.strikes, _pitches, _clock]


func _report() -> void:
	print("pitch_audit: %d pitches, %.0f s of game" % [_pitches, _clock])
	var total := 0
	for k: String in _counts:
		total += int(_counts[k])
	var line := PackedStringArray()
	for k: String in _counts:
		line.append("%s %.0f%%" % [k.to_lower(), 100.0 * int(_counts[k]) / maxf(total, 1)])
	print("pitch_audit: ends " + " · ".join(line))
	for where: String in _swings:
		var row: Dictionary = _swings[where]
		print("pitch_audit: %s %d pitches · swing %.0f%% · contact %.0f%% of swings" % [where, row["n"], 100.0 * row["swing"] / maxf(row["n"], 1), 100.0 * row["contact"] / maxf(row["swing"], 1)])
	print("pitch_audit: batting orders at release %s" % _orders)
	_slowest.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("pitch_audit: %d slow frames (> %.0f ms)" % [_slowest.size(), SLOW_MS])
	for s: Array in _slowest.slice(0, 10):
		print("  slow %.0f ms (step %.0f, draw %.0f) at %s" % [s[0], s[1], s[2], s[3]])
	print("pitch_audit: %d problems" % _problems.size())
	for p: String in _problems.slice(0, 30):
		print("  " + p)
