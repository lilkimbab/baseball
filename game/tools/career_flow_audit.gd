extends SceneTree
## A career game played through as a person would (the user, 2026-11-29: "find the odd things
## yourself — on the mound it asked again after every out"): every card taken, the pitches thrown
## at spots in turn with the ring let go near its best, at bat a swing at what is near the zone. It
## counts the cards, how long the game took and how long each of his scenes lasted, and flags
## what should not happen: a card in the middle of his inning on the mound, a state that does not
## move, a game that does not end.
##
##   godot --headless --path game --script res://tools/career_flow_audit.gd -- --position SP [--seed 7]

const DT := 1.0 / 60.0
const STUCK_S := 30.0

var _scene: CareerMatch
var _clock := 0.0
var _cards := 0
var _mound_halves: Dictionary = {}
var _problems: Array[String] = []
var _state := -1
var _since := 0.0
var _mine := 0.0
var _spots: Array[Vector2] = [Vector2(0.2, 0.25), Vector2(0.8, 0.75), Vector2(0.15, 0.8), Vector2(0.85, 0.2), Vector2(0.5, -0.15), Vector2(1.15, 0.5)]
var _n := 0
var _swung := false


func _initialize() -> void:
	var args := CmdArgs.parse(OS.get_cmdline_user_args())
	var rules := CareerIO.load_default()
	var spec := PlayerCreator.Spec.new()
	spec.name = "흐름점검"
	spec.position = str(args.get("position", "SP"))
	spec.type_id = (rules.pitcher_types[0] if CareerRules.is_pitching_position(spec.position) else rules.batter_types[0]).id
	var made := PlayerCreator.create(spec, rules, PitchCatalogIO.load_default())
	CareerSession.start(made, LeagueSession.league_clubs()[3].id, 36, int(str(args.get("seed", "7"))))
	var guard := 0
	while not CareerSession.career_season.has_game() and guard < 10:
		CareerSession.career_season.next_day()
		guard += 1
	_scene = (load("res://career/career_match.tscn") as PackedScene).instantiate() as CareerMatch
	_scene.use_motion = false
	root.add_child(_scene)


func _process(_delta: float) -> bool:
	for i: int in 40:
		if _tick():
			_report()
			return true
	return false


func _tick() -> bool:
	if _scene.game == null:
		return false
	if _scene.game.over or _clock > 3600.0:
		return true
	if _scene.broadcast.current != null and _scene.broadcast.holding():
		_scene.broadcast.skip()
	if _scene.paused and _scene.my_scene_now():
		_cards += 1
		var half := _scene._half_now()
		if _scene.game.fielding() == _scene.my_team and _mound_halves.has(half):
			_problems.append("a card again in his inning on the mound (%s, %d outs)" % [half, _scene.game.outs])
		_scene.intervene()
		if _scene.game.fielding() == _scene.my_team:
			_mound_halves[half] = true
	if _scene.intervening:
		_mine += DT
		_play()
	_scene.step(DT)
	_scene.refresh(DT)
	_clock += DT
	if int(_scene.state) != _state:
		_state = int(_scene.state)
		_since = _clock
	elif _clock - _since > STUCK_S and not _scene.paused and not (_scene.human_pitches() and _scene.state in [DuelScene.State.PRE_PITCH, DuelScene.State.CHARGE]):
		_problems.append("no change for %.0f s in %s" % [_clock - _since, DuelScene.State.keys()[_scene.state]])
		_since = _clock
	return false


func _play() -> void:
	if _scene.human_pitches():
		match _scene.state:
			DuelScene.State.PRE_PITCH:
				if _scene.state_time > 0.4:
					var spot := _spots[_n % _spots.size()]
					_n += 1
					_scene.selected_pitch = _n % maxi(_scene.pitch_ids.size(), 1)
					_scene.target = _scene.duel.zone.point(spot.x, spot.y)
					_scene.press_pitch_button()
			DuelScene.State.CHARGE:
				if _scene.ring >= _scene.sweet:
					_scene.release_pitch_button()
	elif _scene.human_bats():
		if _scene.state != DuelScene.State.LIVE:
			_swung = false
		elif not _swung and _scene.duel.phase == PitchDuel.Phase.FLIGHT and _scene.duel.time >= _scene.duel.ideal_contact_time - SwingModel.swing_time(SwingAttempt.Kind.CONTACT) - 0.01:
			_swung = true
			var p := _scene.duel.pitch.plate_pos
			if _scene.duel.zone.distance_outside(p.x, p.z) < 0.05:
				_scene.swing(SwingAttempt.Kind.CONTACT)


func _report() -> void:
	print("career_flow: %s · game over %s · %.1f min of game, his scenes %.1f min · %d cards · his halves on the mound %d" % [
		CareerSession.career.position, _scene.game.over, _clock / 60.0, _mine / 60.0, _cards, _mound_halves.size()])
	print("career_flow: %d problems" % _problems.size())
	for p: String in _problems.slice(0, 20):
		print("  " + p)
