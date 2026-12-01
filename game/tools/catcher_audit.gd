extends SceneTree
## The catcher's mitt against the pitch (the user, 2026-12-01: "check the catcher's catch:
## sometimes the ball and his hand do not match"). Plays the match scene computer against
## computer, a sixtieth of a second at a time as it is drawn, and for every pitch that reaches
## him (not hit, not off the batter, not in the dirt) measures:
##   arrival   how far the mitt's pocket is, in the last frame before he has the ball, from
##             where the ball crosses his catching plane (sideways and up)
##   pop       how far from that point the ball is drawn once he has it (it is then drawn in
##             the mitt: a mitt short of the ball shows as the ball jumping into it)
## and lists the worst with where the pitch crossed and where the mitt was.
##
##   godot --headless --path game --script res://tools/catcher_audit.gd -- [--pitches 200] [--seed 5] [--player]

const DT := 1.0 / 60.0
## More than this (m) is listed as a miss.
const MISS := 0.08

var _scene: MatchScene
var _want := 200
var _seen := 0
var _was_flying := false
var _last_ball := Vector3.ZERO
var _last_gap := 0.0
var _last_mitt := Vector3.ZERO
## Where the catcher meant to take it, in that last frame (MatchScene._catcher_ball).
var _last_aim := Vector3.ZERO
var _arrivals: Array[float] = []
var _pops: Array[float] = []
var _worst: Array[String] = []
var _frames := 0
var _player := false
var _rng := Rng.new(3)


func _initialize() -> void:
	var args := CmdArgs.parse(OS.get_cmdline_user_args())
	_want = int(str(args.get("pitches", "200")))
	_scene = (load("res://match/match.tscn") as PackedScene).instantiate() as MatchScene
	# --player: the player pitching (the catcher is only on the screen then), the ring let go
	# at its best and the target moved about the zone.
	_player = args.has("player")
	_scene.human_team = 1 if _player else -1
	_scene.innings = 9
	_scene.use_motion = false
	_scene.seed_value = int(str(args.get("seed", "5")))
	root.add_child(_scene)
	_scene.set_process(false)
	_scene.set_physics_process(false)


func _process(_delta: float) -> bool:
	for i: int in 30:
		_tick()
		if _seen >= _want or _scene.game.over:
			_report()
			return true
	_frames += 1
	if _frames > 200000:
		_report()
		return true
	return false


func _tick() -> void:
	if _scene.broadcast.current != null and _scene.broadcast.holding():
		_scene.broadcast.skip()
	if _player and _scene.human_pitches() and _scene._play_time < 0.0:
		match _scene.state:
			DuelScene.State.PRE_PITCH:
				if _scene.state_time > 0.3:
					_scene.target = _scene.duel.zone.point(_rng.next_range(-0.1, 1.1), _rng.next_range(-0.1, 1.1))
					_scene.press_pitch_button()
			DuelScene.State.CHARGE:
				if _scene.ring >= _scene.sweet - 0.02:
					_scene.release_pitch_button()
	_scene.step(DT)
	_scene.refresh(DT)
	if _scene.duel == null or _scene._play_time >= 0.0:
		_was_flying = false
		return
	var flying := _scene.state == DuelScene.State.LIVE and _scene.duel.phase == PitchDuel.Phase.FLIGHT
	var ball := Field.to_field(_scene.ball_actor._ball.global_position)
	var mitt := Field.to_field(_scene.catcher.global_transform * _scene.catcher.glove_pocket())
	if flying:
		_last_ball = ball
		_last_mitt = mitt
		_last_gap = ball.distance_to(mitt)
		_last_aim = _scene._catcher_ball()
	elif _was_flying and _scene.state == DuelScene.State.RESULT and _scene._catcher_ball().is_finite() and not _scene._in_the_dirt():
		_seen += 1
		# Across his catching plane only (sideways and up): along the pitch the ball goes some
		# 0.6 m a frame, and is never just at the mitt in the last frame of its flight.
		var crossed := _scene.duel.ball.pos
		var arrival := Vector2(crossed.x - _last_mitt.x, crossed.z - _last_mitt.z).length()
		var pop := Vector2(ball.x - crossed.x, ball.z - crossed.z).length()
		_arrivals.append(arrival)
		_pops.append(pop)
		if arrival > MISS or pop > MISS:
			_worst.append("pitch %d: mitt %.2f m off where it crossed (aimed %.2f m off it, mitt %.2f m off the aim), drawn %.2f m off it in the mitt; crossed at %s, mitt was at %s, then %s, %.0f km/h, %s" % [_seen, arrival, Vector2(_last_aim.x - crossed.x, _last_aim.z - crossed.z).length(), _last_aim.distance_to(_last_mitt), pop, crossed, _last_mitt, ball, _scene.duel.ball.vel.length() * 3.6, PitchDuel.Result.keys()[_scene.duel.result]])
	_was_flying = flying


func _report() -> void:
	print("catcher_audit: %d pitches caught" % _seen)
	for pair: Array in [["arrival", _arrivals], ["pop", _pops]]:
		var v: Array[float] = pair[1]
		if v.is_empty():
			continue
		v.sort()
		var over := v.filter(func(x: float) -> bool: return x > MISS).size()
		print("catcher_audit: %-8s median %.3f m, 90%% %.3f m, worst %.3f m, over %.2f m: %d" % [pair[0], v[v.size() >> 1], v[int(v.size() * 0.9)], v[-1], MISS, over])
	for line: String in _worst.slice(0, 12):
		print("catcher_audit:   ", line)
