extends SceneTree
## Films a whole game as the game shows it, to be looked through scene by scene (the user,
## 2026-12-05: "실제 경기를 너가 돌려보면서 이상한 부분을 제대로 찾고 수정해"). The person plays
## one side with scripted hands (swings at strikes, pitches to varied targets, sets a steal now
## and then, changes his pitcher once); the broadcast is on. A frame is saved every PLAY_EVERY s
## of a play, every SCENE_EVERY s of whatever comes between (a batter's card, the walk to first,
## the change of sides, a pitching change, the end of the game), and a few of every pitch. Each
## frame's line in the log says what it shows; tools/film_sheets.py lays them out by scene.
##
##   ./dev tool-win game_film build/film/f [--innings 3] [--human 0] [--seed n] [--from-scene n]
##
## Run with --fixed-fps 30 so that the game's time does not depend on the machine.

const PLAY_EVERY := 0.2
const SCENE_EVERY := 0.3
const DUEL_EVERY := 0.6

var _scene: MatchScene
var _prefix := "user://film/f"
var _rng := Rng.new(11)
var _due: Array[String] = []
var _scene_no := -1
var _scene_key := ""
var _frame_no := 0
var _since := 0.0
var _swung := false
var _changed := false
var _stole := 0
var _frames := 0
var _over_for := 0.0
var _max_scenes := 100000


func _initialize() -> void:
	var args := CmdArgs.parse(OS.get_cmdline_user_args())
	_prefix = str(args.get("out", _prefix))
	Engine.time_scale = 1.0
	Settings.ensure_loaded()
	_scene = (load("res://match/match.tscn") as PackedScene).instantiate() as MatchScene
	_scene.human_team = int(str(args.get("human", "0")))
	_scene.innings = int(str(args.get("innings", "3")))
	_scene.seed_value = int(str(args.get("seed", "20261205")))
	_max_scenes = int(str(args.get("scenes", "100000")))
	root.add_child(_scene)


## What is on the screen now: a key that changes when the scene does, and a word for it.
func _showing() -> Array:
	var b := _scene.broadcast
	if _scene.game.over and b.current == null and _scene._play_time < 0.0:
		return ["over", "over"]
	if b.current != null:
		return ["bc%d:%s" % [b.current.get_instance_id(), Broadcast.Kind.keys()[b.current.kind]], String(Broadcast.Kind.keys()[b.current.kind]).to_lower()]
	if _scene._play_time >= 0.0 and _scene._play != null:
		var what := "running" if _scene._running else String(PaResult.Kind.keys()[_scene._play.result]).to_lower()
		if _scene._running:
			what = "pickoff" if _scene._pickoff_play else "steal"
		elif _scene._play.foul:
			what = "foul"
		return ["play%d" % _scene._play.get_instance_id(), what]
	if _scene.trot_showing():
		return ["trot%d" % _scene._pitch_count, "walk_" + _scene._trot]
	var g := _scene.game
	return ["duel:%d%s%s" % [g.inning, g.top, g.batter_id()], "duel"]


func _process(delta: float) -> bool:
	_frames += 1
	for name: String in _due:
		root.get_texture().get_image().save_png("%s_%s.png" % [_prefix, name])
	_due.clear()
	if _scene.game == null or Loading.covering():
		return false
	_play_the_person()
	_check_bat()
	var showing := _showing()
	if showing[0] != _scene_key:
		_scene_key = showing[0]
		_scene_no += 1
		_frame_no = 0
		_since = INF
	if _scene_no >= _max_scenes:
		return true
	var kind: String = showing[1]
	var every := PLAY_EVERY if _scene._play_time >= 0.0 else (DUEL_EVERY if kind == "duel" else SCENE_EVERY)
	_since += delta
	if _since >= every and (kind != "over" or _over_for < 0.1):
		_since = 0.0
		var name := "%03d_%03d" % [_scene_no, _frame_no]
		_due.append(name)
		var g := _scene.game
		print("film: %s | %s | %d%s %do %d-%d | %s t %.2f play %.2f | %s" % [name, kind, g.inning, "T" if g.top else "B", g.outs, g.balls, g.strikes,
			DuelScene.State.keys()[_scene.state], _scene.state_time, _scene._play_time, _scene.last_text.substr(0, 60)])
		_frame_no += 1
	if kind == "over":
		_over_for += delta
		return _over_for > 2.0 and _due.is_empty()
	return _frames > 400000


## The batter in the box with his bat in his hands, every frame of a pitch (the user, 2026-12-06:
## "갑자기 타격하는데 방망이가 실종됐어"): a line for each pitch it is gone in.
var _bat_noted := -1


func _check_bat() -> void:
	var s := _scene
	if s.broadcast.current != null or s._play_time >= 0.0 or s.trot_showing() or not s.batter.visible:
		return
	var st := s.state
	if not (st == DuelScene.State.WINDUP or st == DuelScene.State.CHARGE or (st == DuelScene.State.PRE_PITCH and s.state_time > 0.3) or (st == DuelScene.State.LIVE and s.duel.phase == PitchDuel.Phase.FLIGHT)):
		return
	var b := s.batter
	if b.show_bat and b._parts[&"Bat"].visible:
		return
	if _bat_noted == s._pitch_count:
		return
	_bat_noted = s._pitch_count
	var g := s.game
	print("film: BAT GONE scene %03d | %d%s %d-%d | %s t %.2f | show_bat %s bat_dir %s human bats %s swing %s" % [_scene_no, g.inning, "T" if g.top else "B", g.balls, g.strikes,
		DuelScene.State.keys()[st], s.state_time, b.show_bat, b.bat_dir, s.human_bats(), s.swing_motion != null])


## The person's hands: pitches, swings, a steal now and then, one pitching change.
func _play_the_person() -> void:
	var s := _scene
	if s.broadcast.holding():
		return
	var duel := s.duel
	if s.human_pitches():
		match s.state:
			DuelScene.State.PRE_PITCH:
				# One change of pitchers by the person, from the sixth pitch of an inning on.
				if not _changed and s.game.inning >= 2 and s.state_time > 0.2 and s.pa_under_way() and s._play_time < 0.0:
					_changed = true
					var f := s.game.fielding()
					var men := SubstitutionOptions.relievers(s.game.teams[f])
					if not men.is_empty():
						print("film: the person changes his pitcher: %s" % s.substitute(SubstitutionOptions.pitcher_change(s.game, f, men[0])))
				if s.state_time > 0.9:
					s.target = duel.zone.point(_rng.next_range(0.05, 0.95), _rng.next_range(0.05, 0.95))
					s.press_pitch_button()
			DuelScene.State.CHARGE:
				if s.ring >= s.sweet - 0.02:
					s.release_pitch_button()
	if s.human_bats():
		if s.state == DuelScene.State.PRE_PITCH and s.steal_base() > 0 and s.steal_reserved() == 0 and s.state_time > 0.3 and s.state_time < 0.4 and _stole < 3 and _rng.next_float() < 0.02:
			_stole += 1
			print("film: the person sets a steal: %s" % s.steal_key(true))
		if s.state == DuelScene.State.LIVE and duel.phase == PitchDuel.Phase.FLIGHT and not _swung and duel.pitch != null:
			s.pointer_override = s.camera.unproject_position(Field.to_world(duel.pitch.plate_pos))
			var at := duel.pitch.plate_pos
			if duel.zone.contains(at.x, at.z) and duel.time >= duel.ideal_contact_time - SwingModel.swing_time(SwingAttempt.Kind.CONTACT) + _rng.next_range(-0.015, 0.02):
				s.swing(SwingAttempt.Kind.CONTACT)
				_swung = true
	if s.state != DuelScene.State.LIVE:
		_swung = false
